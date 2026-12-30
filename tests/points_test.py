"""tools/points.py: точки F8 переходят в конфиг, старые строки не возвращаются. python3 tests/points_test.py"""
import os, subprocess, sys, tempfile
from pathlib import Path

tool = Path(__file__).resolve().parent.parent / "tools" / "points.py"
CFG = """[zone]
name = cordon

[hideout]
center = 0, 0, 0
portal = 1.00, 0.00, 1.00, 0.000, 5, 6, l01

; first fight
[atp]
post_2     = yard, 11, 90
alt_2      = 12, 80
entry_1    = 1.00, 0.00, 1.00, 0.000, 5, 6, l01
entry_2    = 2.00, 0.00, 1.00, 0.000, 5, 6, l01

; second fight
[lair]
entries = auto

[same]
entry_1    = 7.00, 0.00, 7.00, 6.283, 70, 6, l01 ; by hand
back       = 7.00, 0.00, 7.00, 6.283, 70, 6, l01
exact      = true
"""
SPOTS = """atp.entry.1 = 8.00, 0.00, 8.00, 1.000, 80, 6, l01 ; auto_r90
atp.entry.2 = 3.00, 0.00, 3.00, 1.000, 30, 6, l01 ; f8
atp.entry.3 = 4.00, 0.00, 4.00, 1.000, 40, 6, l01 ; f8
atp.back.1 = 4.00, 0.00, 4.00, 1.000, 40, 6, l01 ; f8
atp.post_2.1 = 9.00, 0.00, 9.00, -1.571, 99, 6, l01 ; f8
lair.entry.1 = 6.00, 0.00, 6.00, 1.000, 60, 6, l01 ; f8
same.entry.1 = 7.00, 0.00, 7.00, 0.000, 70, 6, l01 ; f8
gone.entry.1 = 6.00, 0.00, 6.00, 1.000, 60, 6, l01 ; f8
cordon_hideout.portal.1 = 200.00, 0.00, 2.00, 1.000, 20, 6, l01 ; f8
cordon_hideout.trader.1 = 2.00, 0.00, 2.00, 1.000, 20, 6, l01 ; f8
"""
with tempfile.TemporaryDirectory() as tmp:
    tmp = Path(tmp)
    cfg, spots = tmp / "encounters_x.ltx", tmp / "zch_spots.txt"
    env = dict(os.environ, ZCH_CONFIGS=str(tmp), ZCH_LOGS=str(tmp), PYTHONUTF8="1")

    def run(*args):
        return subprocess.run([sys.executable, str(tool), *args], env=env, capture_output=True, text=True, check=True, encoding="utf-8").stdout

    cfg.write_bytes(CFG.replace("\n", "\r\n").encode())
    spots.write_bytes(SPOTS.encode())
    run()
    assert spots.read_bytes() == SPOTS.encode() and cfg.read_bytes() == CFG.replace("\n", "\r\n").encode(), "preview writes nothing"
    out = run("apply")
    raw = cfg.read_bytes().decode()
    assert raw.count("\n") == raw.count("\r\n"), "line ends kept"
    text = raw.replace("\r\n", "\n")
    atp, lair, same = text.split("[atp]")[1].split("; second fight")[0], text.split("[lair]")[1].split("[same]")[0], text.split("[same]")[1]
    assert "entry_1    = 4.00," in atp and "back       = 4.00," in atp and "exact      = true" in atp, atp
    assert "entry_2" not in atp and "post_2     = yard, 99, -90" in atp and "alt_2" not in atp, atp
    assert "entries" not in lair and "entry_1    = 6.00," in lair and "exact" in lair, lair
    assert same == CFG.split("[same]")[1], "the same point is not rewritten"
    assert "portal = 1.00" in text and "trader_point = 2.00," in text, "a point of the old hideout place is skipped"
    assert "gone.entry" in out
    assert spots.read_text() == SPOTS.splitlines(True)[0], "only markup lines are left"
    assert "atp.entry.3" in (tmp / "zch_spots_done.txt").read_text()
    assert run("apply").strip() == "новых точек F8 нет" and cfg.read_bytes().decode() == raw
print("points: ok")
