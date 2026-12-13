# CPU 离线版第三方组件

- [dreMaz / AnimeMangaInpainting](https://huggingface.co/dreMaz/AnimeMangaInpainting) 的模型卡标注 MIT。使用 [Sanster 发布的 TorchScript 权重](https://github.com/Sanster/models/releases/tag/AnimeMangaInpainting)。MIT.txt 为标准许可文本。
- [LaMa](https://github.com/advimman/lama) 和 [IOPaint](https://github.com/Sanster/IOPaint) 的项目许可见 Apache-2.0.txt。图像预处理和推理参考 IOPaint。
- 运行时动态加载 Qt、PySide6 和 Shiboken 6.9.3。相关许可见 LGPL-3.0-only.txt 和 GPL-3.0-only.txt。上游源码见 [Qt 6.9.3](https://download.qt.io/archive/qt/6.9/6.9.3/single/) 和 [Qt for Python 6.9.3](https://code.qt.io/cgit/pyside/pyside-setup.git/tree/?h=v6.9.3)。可替换运行目录中的兼容动态库，并可为调试修改后的库进行逆向工程。
- CPython 的许可位于运行目录的 LICENSE.txt。PyTorch、NumPy、Pillow 等依赖随附的许可文件位于 packages 下各自的 dist-info 目录中。
- data/components.json 列出了上游版本、下载地址和 SHA-256。离线版只预装 CPU 组件和模型。
