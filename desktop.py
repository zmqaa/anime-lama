from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
from queue import SimpleQueue
import shutil
import sys
import tempfile
from threading import Event

from PySide6.QtCore import QByteArray, QMimeData, QObject, Property, QTimer, QUrl, Signal, Slot, Qt
from PySide6.QtGui import QGuiApplication, QIcon, QImage
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtQuick import QQuickImageProvider
from PySide6.QtQuickControls2 import QQuickStyle
from PIL import Image, ImageOps, ImageQt


DIRECTORY = Path(__file__).resolve().parent
PRESET = DIRECTORY / "desktop-preset.json"
CLIPBOARD_FILENAME = "application/x-anime-lama-filename"


def open_image(path):
    with Image.open(path) as image:
        return ImageOps.exif_transpose(image)


def pixel_boxes(size, boxes):
    width, height = size
    for left, top, right, bottom in boxes:
        x, y = int(left * width), int(top * height)
        yield x, y, max(x + 1, round(right * width)), max(y + 1, round(bottom * height))


def make_mask(size, boxes):
    mask = Image.new("L", size)
    for rect in pixel_boxes(size, boxes):
        mask.paste(255, rect)
    return mask


class GpuWorker:
    def __init__(self):
        self.model = None

    def repair(self, image, boxes, subtitles=False):
        if subtitles:
            from subtitles import subtitle_mask
            mask, refined = subtitle_mask(image, pixel_boxes(image.size, boxes))
        else:
            mask = make_mask(image.size, boxes)
        result, stats = self.infer(image, mask)
        if subtitles:
            stats["fallback_boxes"] = len(boxes) - refined
        return result, stats

    def infer(self, image, mask):
        from inpaint import load_model, repair_image

        if self.model is None:
            self.model, _ = load_model()
        return repair_image(self.model, image, mask)

    def batch_one(self, file, boxes, target, subtitles):
        with open_image(file) as image:
            if subtitles:
                from subtitles import batch_subtitle_mask
                mask = batch_subtitle_mask(image, pixel_boxes(image.size, boxes))
            else:
                mask = make_mask(image.size, boxes)
            repair = mask.getbbox() is not None
            if not repair:
                target = target.with_suffix(file.suffix)
            partial = target.parent / "current.part"
            try:
                if repair:
                    output, _ = self.infer(image, mask)
                    output.save(partial, format="PNG", **output.info)
                else:
                    shutil.copyfile(file, partial)
                partial.rename(target)
            finally:
                partial.unlink(missing_ok=True)
            return repair

    def batch(self, files, boxes, destination, subtitles, cancel, progress):
        folder = Path(tempfile.mkdtemp(prefix="anime-lama-", dir=destination))
        errors, originals = [], []
        width = max(3, len(str(len(files))))
        saved = 0
        for index, file in enumerate(files, start=1):
            if cancel.is_set():
                break
            progress(dict(done=index - 1, name=file.name,
                          counts=f"修复 {saved} · 保留原图 {len(originals)} · 失败 {len(errors)}"))
            number = f"{index:0{width}d}"
            target = folder / f"{number}-{file.stem}.png"
            oom = False
            try:
                if self.batch_one(file, boxes, target, subtitles):
                    saved += 1
                else:
                    originals.append(f"{number}-{file.name}")
            except Exception as exc:
                errors.append(f"{number} {file} — {type(exc).__name__}: {exc}")
                oom = "out of memory" in str(exc).lower()
            # Release unused CUDA blocks after the failed frame has unwound.
            if oom and "torch" in sys.modules:
                import torch
                torch.cuda.empty_cache()
        done = saved + len(originals) + len(errors)
        pending = len(files) - done
        report = [
            "Anime LaMa 批量处理汇总",
            "模式：字幕消除" if subtitles else "模式：区域消除（整框）",
            "状态：已取消" if pending else "状态：已完成",
            f"输入：{len(files)} 张　输出：{saved + len(originals)} 张",
            f"已修复：{saved} 张　保留原图：{len(originals)} 张",
            f"失败：{len(errors)} 张　未处理：{pending} 张",
        ]
        if originals:
            report.extend(["", "未检测到字幕，已跳过修复并保留原图", *originals])
        if errors:
            report.extend(["", "处理失败，未输出", *errors])
        if pending:
            report.extend(["", "因取消未处理"])
            report.extend(f"{i:0{width}d} {files[i - 1]}" for i in range(done + 1, len(files) + 1))
        note = "处理汇总.txt"
        try:
            (folder / note).write_text("\n".join(report) + "\n", encoding="utf-8")
        except OSError as exc:
            note = f"汇总写入失败：{exc}"
        return folder, saved, len(originals), len(errors), pending, note


class PreviewImages(QQuickImageProvider):
    def __init__(self):
        super().__init__(QQuickImageProvider.ImageType.Image)
        self.images = {}

    def set_image(self, kind, image):
        if image is None:
            self.images.pop(kind, None)
            return
        preview = image.copy()
        preview.thumbnail((4096, 4096), Image.Resampling.LANCZOS)
        self.images[kind] = ImageQt.ImageQt(preview.convert("RGBA"))

    def requestImage(self, image_id, size, requested_size):
        image = self.images.get(image_id.split("/")[0], QImage())
        if size is not None:
            size.setWidth(image.width())
            size.setHeight(image.height())
        return image


class Editor(QObject):
    changed = Signal()
    sourceChanged = Signal()
    message = Signal(str, str)
    toast = Signal(str)

    def __init__(self, previews):
        super().__init__()
        self.previews = previews
        self.worker = GpuWorker()
        self.subtitle_mode = True
        self.executor = ThreadPoolExecutor(max_workers=1)
        self.timer = QTimer(self, interval=40)
        self.timer.timeout.connect(self.poll)
        self.future = self.on_done = None
        self.batch_cancel = None
        self.batch_updates = SimpleQueue()
        self.batch_info = {}
        self.source = self.result = None
        self.latest_repair = None
        self.source_path = None
        self.source_filename = ""
        self.source_url = self.result_url = ""
        self.source_version = self.result_version = 0
        self.name = "clipboard"
        self.round = 1
        self.boxes = []
        self.undo_history = []
        self.redo_history = []
        self.view = "source"
        self.status = "首次修复时加载模型"
        self.inference = ""
        try:
            self.preset = json.loads(PRESET.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            self.preset = []
        self.use_preset = bool(self.preset)

    @Property("QVariantMap", notify=changed)
    def state(self):
        return {
            "busy": self.future is not None,
            "batch": self.batch_info,
            "subtitleMode": self.subtitle_mode,
            "hasImage": self.source is not None,
            "hasResult": self.result is not None,
            "canCopy": self.latest_repair is not None,
            "sourceUrl": self.source_url,
            "resultUrl": self.result_url,
            "view": self.view,
            "boxes": self.boxes,
            "canUndo": bool(self.undo_history),
            "canRedo": bool(self.redo_history),
            "presetCount": len(self.preset) if self.preset else 0,
            "usePreset": self.use_preset,
            "fileName": self.source_filename or "剪贴板截图",
            "round": self.round,
            "imageWidth": self.source.width if self.source else 0,
            "imageHeight": self.source.height if self.source else 0,
            "inference": self.inference,
            "status": self.status,
        }

    def set_status(self, text):
        self.status = text
        self.changed.emit()

    def show_message(self, title, text):
        self.set_status(title)
        self.message.emit(title, text)

    def set_source(self, image, path=None, *, filename="", next_round=False):
        if not next_round:
            self.latest_repair = None
            self.source_path = path
            self.source_filename = path.name if path else filename
            self.name = Path(self.source_filename).stem if self.source_filename else "clipboard"
        self.source = image
        self.source_version += 1
        self.previews.set_image("source", image)
        self.source_url = f"image://preview/source/{self.source_version}"
        self.round = self.round + 1 if next_round else 1
        self.boxes = list(self.preset) if not next_round and self.use_preset else []
        self.undo_history = [[]] if self.boxes else []
        self.redo_history.clear()
        self.reset_result()
        self.set_status(
            f"第 {self.round} 轮 · 框选需要补修的区域 · Ctrl+C 复制上一轮结果" if next_round else
            "已套用预设 · 按 Enter 修复" if self.boxes else "在画布上拖动框选字幕"
        )
        self.sourceChanged.emit()

    @Slot(QUrl)
    def openFile(self, url):
        if self.future is not None or not url.isLocalFile():
            return
        path = Path(url.toLocalFile())
        try:
            self.set_source(open_image(path), path)
        except (OSError, ValueError) as exc:
            self.show_message("打不开图片", str(exc))

    @Slot()
    def paste(self):
        if self.future is not None:
            return
        clipboard = QGuiApplication.clipboard()
        mime = clipboard.mimeData()
        if mime and mime.hasImage():
            image = clipboard.image().convertToFormat(QImage.Format.Format_RGBA8888)
            if not image.isNull():
                source = Image.frombytes(
                    "RGBA", (image.width(), image.height()), image.constBits().tobytes(),
                    "raw", "RGBA", image.bytesPerLine(),
                )
                filename = bytes(mime.data(CLIPBOARD_FILENAME)).decode("utf-8", errors="replace")
                if not filename:
                    urls = mime.urls()
                    if len(urls) == 1 and urls[0].isLocalFile():
                        filename = Path(urls[0].toLocalFile()).name
                if not filename or any(char in filename for char in '/\\:*?"<>|') or not filename.isprintable():
                    filename = ""
                self.set_source(source, filename=filename)
                return
        if mime:
            for url in mime.urls():
                if url.isLocalFile():
                    self.openFile(url)
                    return
        self.set_status("剪贴板里没有图片")
        self.toast.emit("剪贴板里没有图片")

    def reset_result(self):
        self.result = None
        self.result_url = self.inference = ""
        self.previews.set_image("result", None)
        self.view = "source"

    def set_boxes(self, boxes):
        self.undo_history.append(self.boxes)
        self.redo_history.clear()
        self.boxes = boxes
        self.boxes_changed()

    def boxes_changed(self):
        self.reset_result()
        self.set_status("按 Enter 开始修复" if self.boxes else "在画布上拖动框选字幕")

    @Slot(float, float, float, float)
    def addBox(self, x1, y1, x2, y2):
        if self.future is not None or self.source is None or self.view != "source":
            return
        left, right = sorted((max(0.0, min(1.0, x1)), max(0.0, min(1.0, x2))))
        top, bottom = sorted((max(0.0, min(1.0, y1)), max(0.0, min(1.0, y2))))
        if (right - left) * self.source.width >= 2 and (bottom - top) * self.source.height >= 2:
            self.set_boxes([*self.boxes, [left, top, right, bottom]])

    @Slot(int)
    def removeBox(self, index):
        if self.future is not None or self.source is None or self.view != "source":
            return
        if 0 <= index < len(self.boxes):
            self.set_boxes([box for i, box in enumerate(self.boxes) if i != index])

    @Slot()
    def undo(self):
        if self.future is None and self.undo_history:
            self.redo_history.append(self.boxes)
            self.boxes = self.undo_history.pop()
            self.boxes_changed()

    @Slot()
    def redo(self):
        if self.future is None and self.redo_history:
            self.undo_history.append(self.boxes)
            self.boxes = self.redo_history.pop()
            self.boxes_changed()

    @Slot()
    def clear(self):
        if self.future is None and self.boxes:
            self.set_boxes([])

    @Slot(str)
    def setView(self, view):
        if view == "source" or (view in ("compare", "result") and self.result is not None):
            self.view = view
            if self.future is None and self.result is not None:
                self.status = {
                    "source": "在底图上拖动可修改框选",
                    "compare": "拖动分界线，或使用左右方向键对比",
                    "result": "Ctrl+C 复制结果 · Ctrl+S 保存 PNG",
                }[view]
            self.changed.emit()

    @Slot()
    def continueRepair(self):
        if self.future is None and self.result is not None:
            self.set_source(self.result, next_round=True)

    @Slot(bool)
    def setUsePreset(self, enabled):
        self.use_preset = enabled
        self.changed.emit()

    @Slot()
    def savePreset(self):
        if self.future is not None or not self.boxes:
            return
        try:
            PRESET.write_text(json.dumps(self.boxes), encoding="utf-8")
        except OSError as exc:
            self.show_message("无法保存预设", str(exc))
            return
        self.preset = self.boxes.copy()
        self.use_preset = True
        self.set_status(f"已保存 {len(self.preset)} 处框选，新图可直接回车修复")
        self.toast.emit(f"已保存 {len(self.preset)} 处框选预设")

    @Slot(bool)
    def setSubtitleMode(self, enabled):
        if self.future is None:
            self.subtitle_mode = enabled
            self.changed.emit()

    @Slot()
    def run(self):
        if self.future is not None or self.source is None or not self.boxes:
            return
        self.submit(self.worker.repair, self.finished, "正在修复…",
                    self.source, self.boxes.copy(), self.subtitle_mode)

    def finished(self, output):
        self.result, stats = output
        self.latest_repair = self.result
        self.result_version += 1
        self.previews.set_image("result", self.result)
        self.result_url = f"image://preview/result/{self.result_version}"
        self.view = "compare"
        device = "CPU" if stats["device"] == "cpu" else "GPU"
        self.inference = f"{device} {stats['image_inference_seconds']:.2f} 秒"
        fallback = stats.get("fallback_boxes", 0)
        if fallback:
            self.set_status(f"修复完成 · {fallback} 处未能提取字幕，已按整框修复")
        else:
            mode = "字幕" if "fallback_boxes" in stats else "整框"
            self.set_status(f"{mode}修复完成 · 拖动分界线对比")

    def submit(self, work, callback, status, *args):
        self.on_done = callback
        self.future = self.executor.submit(work, *args)
        self.set_status(status)
        self.timer.start()

    def poll(self):
        if self.batch_cancel is not None and not self.batch_updates.empty():
            while not self.batch_updates.empty():
                self.batch_info.update(self.batch_updates.get())
            self.changed.emit()
        if not self.future.done():
            return
        self.timer.stop()
        job, self.future = self.future, None
        self.batch_cancel = None
        self.batch_info = {}
        try:
            self.on_done(job.result())
        except Exception as exc:
            self.show_message("处理失败", str(exc))

    @Slot("QVariantList", QUrl, bool)
    def batch(self, urls, destination, subtitles):
        if self.future is not None or not destination.isLocalFile():
            return
        files = [Path(url.toLocalFile()) for url in urls if url.isLocalFile()]
        boxes = self.boxes or self.preset
        if boxes and files:
            self.batch_cancel = Event()
            self.batch_updates = SimpleQueue()
            self.batch_info = dict(total=len(files), done=0, name="正在准备…", counts="",
                                   stopping=False, mode="批量字幕消除" if subtitles else "批量区域消除")
            self.submit(
                self.worker.batch, self.batch_finished, f"正在批量处理 {len(files)} 张图片…",
                files, boxes.copy(), Path(destination.toLocalFile()), subtitles,
                self.batch_cancel, self.batch_updates.put,
            )

    @Slot()
    def cancelBatch(self):
        if self.batch_cancel is not None:
            self.batch_cancel.set()
            self.batch_info["stopping"] = True
            self.changed.emit()

    def batch_finished(self, summary):
        folder, success, originals, errors, pending, note = summary
        text = f"已修复 {success} 张，保留原图 {originals} 张，失败 {errors} 张"
        if pending:
            text += f"，未处理 {pending} 张"
        self.set_status(text)
        self.message.emit("批量处理已取消" if pending else "批量处理完成",
                          "\n".join([text, str(folder), note]))

    @Slot(result=QUrl)
    def suggestedOutput(self):
        directory = self.source_path.parent if self.source_path else Path.home() / "Pictures"
        if not directory.is_dir():
            directory = Path.home()
        return QUrl.fromLocalFile(str(directory / f"{self.name}-repaired.png"))

    @Slot(QUrl)
    def save(self, url):
        if self.future is not None or self.result is None or not url.isLocalFile():
            return
        output = Path(url.toLocalFile())
        if output.suffix.lower() != ".png" or (self.source_path and output.resolve() == self.source_path.resolve()):
            self.show_message("无法保存", "请选择一个与原图不同的 PNG 路径。")
            return
        try:
            self.result.save(output, **self.result.info)
            self.set_status(f"已保存 {output.name}")
            self.toast.emit(f"已导出 {output.name}")
        except OSError as exc:
            self.show_message("无法保存", str(exc))

    @Slot()
    def copy(self):
        if self.latest_repair is not None:
            mime = QMimeData()
            mime.setImageData(ImageQt.ImageQt(self.latest_repair.convert("RGBA")))
            if self.source_filename:
                mime.setData(CLIPBOARD_FILENAME, QByteArray(self.source_filename.encode("utf-8")))
            QGuiApplication.clipboard().setMimeData(mime)
            if self.future is None:
                self.set_status("结果已复制到剪贴板")
            self.toast.emit("结果已复制到剪贴板")

    @Slot(result=bool)
    def canClose(self):
        if self.future is None:
            return True
        self.set_status("正在处理，完成后即可关闭窗口")
        return False

    def shutdown(self):
        self.timer.stop()
        self.executor.shutdown()


def create_editor():
    QQuickStyle.setStyle("Basic")
    previews = PreviewImages()
    editor = Editor(previews)
    engine = QQmlApplicationEngine()
    engine.addImageProvider("preview", previews)
    engine.setInitialProperties({"editor": editor})
    engine.load(QUrl.fromLocalFile(str(DIRECTORY / "Desktop.qml")))
    return engine, editor


def main():
    if sys.platform == "win32":
        # Keep the taskbar group independent of other pythonw applications.
        import ctypes

        ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID("AnimeLaMa.Desktop")

    app = QGuiApplication(sys.argv)
    app.setApplicationName("Anime LaMa")
    app.setWindowIcon(QIcon(str(DIRECTORY / "anime-lama.svg")))
    app.styleHints().setColorScheme(Qt.ColorScheme.Dark)
    engine, editor = create_editor()
    app.aboutToQuit.connect(editor.shutdown)
    if not engine.rootObjects():
        return 1
    if len(sys.argv) > 1:
        path = Path(sys.argv[1]).resolve()
        editor.openFile(QUrl.fromLocalFile(str(path)))
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
