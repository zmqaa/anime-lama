"""Build the Windows x64 bootstrapper with the .NET Framework compiler."""
import hashlib
import os
from pathlib import Path
import subprocess
import zipfile
from PySide6.QtGui import QImage, QPainter
from PySide6.QtSvg import QSvgRenderer
from PIL import Image

root = Path(__file__).resolve().parents[1]
os.chdir(root)
stage = Path("build/portable")
stage.mkdir(parents=True, exist_ok=True)
Path("dist").mkdir(exist_ok=True)
icon = QImage(256, 256, QImage.Format.Format_RGBA8888)
icon.fill(0)
with QPainter(icon) as painter:
    QSvgRenderer("anime-lama.svg").render(painter)
Image.frombytes("RGBA", (256, 256), bytes(icon.bits())).save("build/icon.ico")
exe = stage / "Anime LaMa.exe"
csc = Path(os.environ["WINDIR"]) / "Microsoft.NET/Framework64/v4.0.30319/csc.exe"
subprocess.run([str(csc), "/nologo", "/platform:x64", "/target:winexe", "/optimize+",
                "/utf8output", "/codepage:65001", r"/win32icon:build\icon.ico", "/out:" + str(exe),
                r"/resource:launcher\components.json,components.json",
                "/r:System.Management.dll", "/r:System.Web.Extensions.dll",
                "/r:System.IO.Compression.dll", "/r:System.IO.Compression.FileSystem.dll",
                r"launcher\Launcher.cs", r"launcher\Runtime.cs"], check=True)

archive = Path("dist/Anime-LaMa-Windows-x64.zip")
with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as output:
    output.write(exe, exe.name)
    for f in ("desktop.py", "subtitles.py", "inpaint.py", "Desktop.qml", "EditorButton.qml",
              "EditorCanvas.qml", "VectorIcon.qml", "anime-lama.svg", "launcher/setup.py",
              "launcher/start.py"):
        output.write(f, "data/app/" + Path(f).name)
    readme = Path("README.md").read_text(encoding="utf-8")
    output.writestr("README.md", readme.replace("launcher/components.json", "data/components.json"))
    output.write("BUILD.md")
    output.write("launcher/components.json", "data/components.json")
with archive.open("rb") as source:
    digest = hashlib.file_digest(source, "sha256").hexdigest()
archive.with_suffix(".zip.sha256").write_text(f"{digest}  {archive.name}\n", encoding="ascii")
print(archive, archive.stat().st_size, digest)
