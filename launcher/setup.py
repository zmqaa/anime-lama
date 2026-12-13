"""Unpack verified Windows runtime wheels into this isolated Python distribution."""
import os
from pathlib import Path
import sys
import zipfile

runtime = Path(sys.executable).parent
app = Path(__file__).parent
packages = runtime / "packages"
for wheel in (runtime / "wheels.txt").read_text("utf-8-sig").splitlines():
    with zipfile.ZipFile(runtime.parent / "cache" / wheel) as archive:
        archive.extractall(packages)

(runtime / "python313._pth").write_text(
    "python313.zip\n.\npackages\n../app\nimport site\n", encoding="ascii"
)
sys.path.extend([str(packages), str(app)])
os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_QUICK_BACKEND"] = "software"
from desktop import QGuiApplication, create_editor
from inpaint import load_model, repair_image
from PIL import Image

gui = QGuiApplication([])
engine, editor = create_editor()
if not engine.rootObjects():
    raise RuntimeError("无法加载桌面界面")
editor.shutdown()
model, info = load_model()
mask = Image.new("L", (96, 64))
mask.paste(255, (30, 20, 50, 40))
repair_image(model, Image.new("RGB", mask.size, "#789abc"), mask)
(runtime / "backend.txt").write_text(info["device"], encoding="ascii")
del engine
