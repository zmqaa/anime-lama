# 源码运行与便携版构建

## 源码环境

在 Windows x64 项目目录打开 PowerShell。以下示例使用 Python 3.13 和 CPU 版 PyTorch。NVIDIA 用户可将第一条安装命令中的 `/cpu` 改成 `/cu128`。

```powershell
py -3.13 -m venv .venv
.\.venv\Scripts\python.exe -m pip install torch==2.9.1 --index-url https://download.pytorch.org/whl/cpu
.\.venv\Scripts\python.exe -m pip install PySide6-Essentials==6.9.3 numpy==2.3.5 Pillow==12.2.0
New-Item -ItemType Directory -Force models | Out-Null
curl.exe -fL --retry 3 -o models/anime-manga-big-lama.pt.part https://github.com/Sanster/models/releases/download/AnimeMangaInpainting/anime-manga-big-lama.pt
if ($LASTEXITCODE -ne 0) { throw "Download failed" }
$digest = (Get-FileHash models/anime-manga-big-lama.pt.part -Algorithm SHA256).Hash
if ($digest -ne '479d3afdcb7ed2fd944ed4ebcc39ca45b33491f0f2e43eb1000bd623cfb41823') { throw "Model checksum mismatch" }
Move-Item -Force -LiteralPath models/anime-manga-big-lama.pt.part -Destination models/anime-manga-big-lama.pt
.\desktop.cmd
```

默认自动选择设备。可在启动前设置 `$env:ANIME_LAMA_DEVICE = 'cpu'` 强制 CPU，设为 `cuda` 可诊断 GPU 错误，设为 `auto` 恢复自动选择。

`requirements-lock.txt` 记录原开发环境（Python 3.14、PyTorch 2.14.1+cu130）。该组合加载 TorchScript 时会给出兼容性警告。便携版独立使用 Python 3.13.12 和 PyTorch 2.9.1。

## 测试与命令行

```powershell
.\.venv\Scripts\python.exe -X utf8 -m unittest -v
.\.venv\Scripts\python.exe -X utf8 smoke_test.py
.\run.ps1 .\demo\input.png .\demo\mask.png .\demo\repaired.png
```

单元测试覆盖字幕蒙版及批量处理。合成测试需要模型，会重新生成 demo 示例并检查原尺寸、蒙版外像素和蒙版内误差。命令行按「原图、蒙版、输出 PNG」传参。蒙版必须与原图同尺寸，灰度值大于零的像素参与修复。输出文件须与输入不同。

## 构建便携包

使用 Windows 自带的 .NET Framework 4.x 编译器和装有 PySide6、Pillow 的 Python 3.11+ 环境。构建本身无需显卡或模型。

```powershell
.\.venv\Scripts\python.exe -X utf8 launcher/build.py
```

构建脚本按文件清单打包，在 dist 下生成 ZIP 和 SHA-256 校验文件。发布时将两者作为 Release 附件上传。项目不包含私钥、签名证书或自动上传步骤。

启动器内嵌 `launcher/components.json`。更新依赖时需核对来源、版本、Windows x64 ABI、文件大小与 SHA-256 并重新编译。运行组件直接从 Python、PyPI、PyTorch 及模型上游下载。启动器校验后解压到独立目录，不执行 pip，不修改系统 PATH。仅支持可直接解压的 wheel，更新组件前须检查依赖和安装布局。第三方组件遵循各自的许可。

## 构建 CPU 离线版

先生成最新的普通便携包，再运行 `.\.venv\Scripts\python.exe -X utf8 launcher/build_cpu.py`。构建器会在临时目录安装 CPU 组件并验证推理，优先复用项目 models 中的权重。此过程需要联网。生成的 `Anime-LaMa-CPU-Offline-Windows-x64.zip` 包含 CPU 运行环境、模型和第三方许可文本。发布前请将成品解压至新目录并断网检查。

## 验证发布包

解压至新的可写目录。可通过启动器的 `--install-cpu` 或 `--install-cu128` 参数无界面执行安装验证，进程退出码 0 表示安装完成。该操作会下载组件、加载 Qt 窗口并进行小图试推理。查看对应 runtime 目录的 `backend.txt` 确认实际设备。随后断网重开，检查粘贴、单图修复、批量处理和 PNG 导出。
