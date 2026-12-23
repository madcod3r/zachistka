# Zachistka (zch): keeps the X-Ray engine log. The engine overwrites xray_*.log on every start, so a crash
# trace was lost as soon as the game was started again (2026-12-22). Right before MO2 starts the game the
# previous log is copied to appdata/logs/xray_history/xray_<last write time>.log, the newest KEEP stay.
# Installed into GAMMA/plugins by tools/mo2_setup.sh. A failure never stops the game from starting.
import re
import shutil
import sys
import time
from pathlib import Path

KEEP = 10
GAME_EXE = re.compile(r"^anomaly(dx\d+(avx)?|launcher)\.exe$", re.IGNORECASE)
COPY_NAME = re.compile(r"^xray_.+_\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d\.log$")


def logs_dir(app_path):
    """.../ANOMALY/bin/AnomalyDX11AVX.exe or .../ANOMALY/AnomalyLauncher.exe -> .../ANOMALY/appdata/logs"""
    path = Path(str(app_path).replace("\\", "/"))
    if not GAME_EXE.match(path.name):
        return None
    root = path.parent
    if root.name.lower() == "bin":
        root = root.parent
    return root / "appdata" / "logs"


def keep_logs(logs, keep=KEEP):
    """Copy every engine log not copied yet; returns the new files."""
    made = []
    history = logs / "xray_history"
    for src in sorted(logs.glob("xray_*.log")):
        stat = src.stat()
        if stat.st_size == 0:
            continue
        stamp = time.strftime("%Y-%m-%d_%H-%M-%S", time.localtime(stat.st_mtime))
        dst = history / f"{src.stem}_{stamp}.log"
        if dst.exists():
            continue
        history.mkdir(exist_ok=True)
        shutil.copy2(src, dst)
        made.append(dst)
    if made:
        # only our own copies are removed, by the exact name pattern
        copies = [p for p in history.iterdir() if COPY_NAME.match(p.name)]
        copies.sort(key=lambda p: p.stat().st_mtime, reverse=True)
        for old in copies[keep:]:
            old.unlink()
    return made


def about_to_run(app_path):
    try:
        logs = logs_dir(app_path)
        if logs and logs.is_dir():
            for path in keep_logs(logs):
                print(f"zch_log_keeper: {path}")
    except Exception as err:
        print(f"zch_log_keeper: {err}", file=sys.stderr)
    return True


try:
    import mobase
except ImportError:  # tests run without MO2
    mobase = None

if mobase:

    class ZchLogKeeper(mobase.IPlugin):
        def __init__(self):
            super().__init__()

        def init(self, organizer):
            organizer.onAboutToRun(lambda path: about_to_run(path))
            return True

        def name(self):
            return "Zachistka Log Keeper"

        def author(self):
            return "zch"

        def description(self):
            return "Keeps the previous X-Ray engine logs in appdata/logs/xray_history"

        def version(self):
            return mobase.VersionInfo(1, 0, 0)

        def settings(self):
            return []

    def createPlugin():
        return ZchLogKeeper()
