# Anime LaMa

Anime LaMa 是一款基于 Anime-Manga-Big-LaMa 的 Windows 本地动漫截图去字幕工具。粘贴截图、框选字幕后即可修复，再将结果复制到剪贴板或保存为 PNG。支持连续补修和批量处理。

## Windows 便携版

从 Releases 选择一个压缩包，完整解压到可写目录。两个版本均适用于 Windows 10/11 x64，使用 .NET Framework 4.8。

| 版本 | 适用场景 | 首次运行 |
| --- | --- | --- |
| `Anime-LaMa-CPU-Offline-Windows-x64.zip` | 偶尔修复截图、无独显或离线电脑 | 已含模型和 CPU 环境，双击 `Anime LaMa.exe` 直接使用 |
| `Anime-LaMa-Windows-x64.zip` | NVIDIA 加速、大图、批量处理或按需安装 | 选择设备后联网下载组件 |

CPU 离线版请保留整个 `data` 目录。按住 Shift 启动可选装 GPU 加速组件，此时需要网络。

### 按需下载版

1. 下载 `Anime-LaMa-Windows-x64.zip`，完整解压到可写目录。
2. 双击 `Anime LaMa.exe`，选择运行方式，点击「下载并启动」。
3. 首次运行会下载并校验运行组件及模型。完成后可离线使用，之后双击直接进入编辑器。

适用于 Windows 10/11 x64，启动器使用 .NET Framework 4.8。无需手动安装 Python、PyTorch 或 CUDA Toolkit。GitHub 的「Download ZIP」提供源码，便携包单独构建。

| 运行方式 | 首次下载约 | 建议预留空间 | 设备 |
| --- | ---: | ---: | --- |
| CPU 通用 | 413 MiB | 2 GB | 无独立显卡、AMD、Intel 或 NVIDIA 设备 |
| NVIDIA GPU | 2.97 GiB | 10 GB | 支持 CUDA 12.8 运行环境的 NVIDIA 显卡和驱动 |

两种大小均包含约 196 MiB 的模型。NVIDIA 模式在 CUDA 初始化或模型试运行失败时尝试使用 CPU。可在修复后的状态栏查看实际设备和耗时。AMD 和 Intel 显卡目前使用 CPU 推理。

- **切换设备**　关闭程序，按住 Shift 双击启动器。两个环境分别存放，共用模型。
- **下载中断**　再次选择相同模式，程序复用已校验文件，并在服务器支持时续传。模型和 PyTorch 提供备用下载源。
- **已有模型**　把匹配的 `anime-manga-big-lama.pt` 放在 `data/app/models/` 后再安装，启动器会核对 SHA-256。
- **修复环境**　关闭编辑器，按住 Shift 启动，在已安装的模式下按住 Ctrl 点击「启动」。错误记录位于 `data/setup.log` 或 `data/app.log`。

## 单张修复

按 **Ctrl+V** 粘贴截图，拖动框住字幕及描边，按 **Enter** 修复。拖动分界线检查结果，按 **Ctrl+C** 复制或 **Ctrl+S** 保存 PNG。

| 模式 | 处理范围 |
| --- | --- |
| 字幕消除（默认） | 优先提取浅色文字及深色或彩色描边。未能提取时按整框修复并提示。 |
| 区域消除 | 重绘整个选区，适合清除残影或修补色块。 |

「工具」可用同一底图和选区切换模式重修。「继续修复」会将当前结果作为下一轮底图。输出保持原图尺寸，仅替换蒙版内的 RGB，保留原有透明通道。

| 操作 | 快捷键 |
| --- | --- |
| 打开图片 | Ctrl+O，或拖入文件 |
| 框选、删除选区 | B、框内右键 |
| 平移、缩放 | 按住空格拖动、滚轮 |
| 适应窗口、原始尺寸 | Ctrl+0、Ctrl+1 |
| 撤销、重做 | Ctrl+Z、Ctrl+Y |
| 原图、对比、结果 | 1、2、3 |

## 批量处理

先在代表图上框住字幕可能出现的范围，覆盖最长一行及双行字幕。程序按宽高比例套用当前框选，无选区时使用已保存的预设。建议按画面比例和字幕位置分组。

- **工具 → 批量字幕消除**　逐张提取框内字幕，未命中的框保持原样。整张未命中时直接复制原文件，保留格式。
- **工具 → 批量区域消除**　逐张重绘所有矩形选区。

选择输入文件和输出目录后，程序新建 `anime-lama-*` 子目录，按输入顺序编号并写入 `处理汇总.txt`。取消时会先完成当前图片。原文件不会被覆盖。

单字、低对比度、无描边字幕可能漏检，复杂背景可能被误选。修复结果由模型推测，细线和纹理可能模糊。批量处理前建议先抽样检查。

## 参考项目

本项目使用现成的修复模型，未自行训练模型。字幕蒙版提取、批量处理和桌面交互在本项目中实现。程序根据亮度、描边颜色和笔画分布，在框选范围内定位字幕并生成蒙版，再由模型补全蒙版内的背景。

- [LaMa](https://github.com/advimman/lama) 提供基础图像修复方法。
- [dreMaz / AnimeMangaInpainting](https://huggingface.co/dreMaz/AnimeMangaInpainting) 提供基于 Big-LaMa 微调的动漫和漫画修复模型。
- [Sanster/models](https://github.com/Sanster/models/releases/tag/AnimeMangaInpainting) 发布了本项目使用的 TorchScript 权重。
- 模型输入预处理和推理流程参考了 [IOPaint 的 LaMa 实现](https://github.com/Sanster/IOPaint/blob/main/iopaint/model/lama.py)。

[源码运行与打包](BUILD.md) · [运行组件、下载地址与 SHA-256](launcher/components.json)

本项目主要由 OpenAI Codex 开发。
