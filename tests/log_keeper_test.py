"""tools/mo2/zch_log_keeper.py: прошлый лог движка сохраняется перед запуском. python3 tests/log_keeper_test.py"""
import os, sys, tempfile, types
from pathlib import Path

sys.dont_write_bytecode = True
hooks = []
stub = types.ModuleType("mobase")
stub.IPlugin = object
stub.VersionInfo = lambda *a: a
sys.modules["mobase"] = stub
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools" / "mo2"))
import zch_log_keeper as K

plugin = K.createPlugin()
assert plugin.init(types.SimpleNamespace(onAboutToRun=hooks.append)) is True and len(hooks) == 1
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp) / "ANOMALY"
    logs = root / "appdata" / "logs"
    logs.mkdir(parents=True)
    log, history = logs / "xray_steamuser.log", logs / "xray_history"
    exe = f"{root}//bin/AnomalyDX11AVX.exe"
    log.write_text("crash trace"); os.utime(log, (1000, 1000))
    (logs / "zch.log").write_text("mod log")
    assert hooks[0]("C:/tools/xEdit.exe") is True and not history.exists(), "not the game"
    assert hooks[0](exe) is True
    assert [p.read_text() for p in history.iterdir()] == ["crash trace"], "only the engine log"
    hooks[0](exe); assert len(list(history.iterdir())) == 1, "same log - one copy"
    (history / "my_note.log").write_text("keep me")
    for i in range(15):
        log.write_text(f"run {i}"); os.utime(log, (2000 + i * 60,) * 2)
        hooks[0](f"{root}/AnomalyLauncher.exe".replace("/", "\\"))
    kept = {p.read_text() for p in history.iterdir()}
    assert kept == {f"run {i}" for i in range(5, 15)} | {"keep me"}, kept
    K.keep_logs = lambda _: 1 / 0
    assert hooks[0](exe) is True, "an error must not stop the game"
print("ALL OK")
