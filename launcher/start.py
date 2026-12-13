import ctypes
from pathlib import Path
import sys
import traceback

log = Path(__file__).resolve().parents[1] / "app.log"
with log.open("a", encoding="utf-8") as stream:
    sys.stderr = stream
    try:
        import desktop
        code = desktop.main()
        if code:
            raise RuntimeError("Qt startup failed")
    except Exception:
        traceback.print_exc()
        ctypes.windll.user32.MessageBoxW(
            None, f"启动失败，按住 Shift 重新打开可修复组件。\n日志位于 {log}", "Anime LaMa", 16
        )
        sys.exit(1)
