"""Build an offline CPU ZIP from the ordinary release, in a clean staging directory."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
ONLINE = DIST / "Anime-LaMa-Windows-x64.zip"
OFFLINE = DIST / "Anime-LaMa-CPU-Offline-Windows-x64.zip"


def package_file(path):
    # Retain the complete Qt Quick runtime, software renderer and license files.
    if "__pycache__" in path.parts or path.suffix in {".pdb", ".pyc", ".lib", ".pyi"}:
        return False
    if path.parts[:2] == ("packages", "PySide6"):
        if path.suffix == ".exe" or path.parts[2] in {
            "doc", "include", "typesystems", "glue", "metatypes", "scripts", "resources",
        }:
            return False
        if path.name.startswith(("Qt6Designer", "Qt6Help", "Qt6QmlCompiler")):
            return False
        if path.suffix == ".pyd" and path.stem not in {
            "QtCore", "QtGui", "QtQuick", "QtQml", "QtNetwork", "QtQuickControls2", "QtSvg", "QtOpenGL",
        }:
            return False
        if path.parts[2:4] in {("plugins", "designer"), ("plugins", "qmllint")}:
            return False
        if path.parts[2] == "translations" and "_zh_CN" not in path.name:
            return False
    if path.parts[:3] in {("packages", "torch", "include"), ("packages", "torch", "bin")}:
        return False
    return True


def build():
    (ROOT / "build").mkdir(exist_ok=True)
    with TemporaryDirectory(dir=ROOT / "build") as tmp:
        stage = Path(tmp)
        with ZipFile(ONLINE) as source:
            source.extractall(stage)
        data = stage / "data"
        manifest = (data / "components.json").read_bytes()
        model = next(c for c in json.loads(manifest) if c["group"] == "model")
        weights = data / "app/models" / model["name"]
        local = ROOT / "models" / model["name"]
        if local.is_file():
            weights.parent.mkdir(exist_ok=True)
            shutil.copyfile(local, weights)
        subprocess.run([str(stage / "Anime LaMa.exe"), "--install-cpu"], check=True, cwd=stage)
        runtime = next(data.glob("runtime-cpu-*"))
        if (runtime / "backend.txt").read_text() != "cpu":
            raise RuntimeError("CPU validation failed")
        with ZipFile(OFFLINE, "w", ZIP_DEFLATED, compresslevel=6) as z:
            with ZipFile(ONLINE) as source:
                for name in source.namelist():
                    if name not in ("README.md", "BUILD.md"):
                        z.writestr(name, source.read(name))
            readme = (ROOT / "README.md").read_text(encoding="utf-8")
            z.writestr("README.md", readme.replace("launcher/components.json", "data/components.json"))
            z.write(ROOT / "BUILD.md", "BUILD.md")
            z.write(weights, weights.relative_to(stage))
            z.write(data / "device.txt", "data/device.txt")
            for file in sorted(runtime.rglob("*")):
                if file.is_file() and package_file(file.relative_to(runtime)):
                    z.write(file, file.relative_to(stage))
            for file in (ROOT / "launcher/notices").glob("*"):
                z.write(file, "notices/" + file.name)
    with OFFLINE.open("rb") as f:
        digest = hashlib.file_digest(f, "sha256").hexdigest()
    OFFLINE.with_suffix(".zip.sha256").write_text(f"{digest}  {OFFLINE.name}\n", encoding="ascii")
    print(OFFLINE, OFFLINE.stat().st_size, digest)


if __name__ == "__main__":
    build()
