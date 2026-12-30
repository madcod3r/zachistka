#!/usr/bin/env python3
"""Точки, поставленные автором в F8, — из zch_spots.txt прямо в конфиг (автор 2026-12-31: точки жили отдельно).

python3 tools/points.py          — показать, что изменится
python3 tools/points.py apply    — записать в mod/gamedata/configs/zch/encounters_*.ltx

Сама игра конфиг не пишет: движок запоминает размеры файлов при старте, правка на ходу — риск прочесть обрезок. До
перезапуска точка работает из zch_spots.txt, а steam_run.sh переносит её при выходе из игры и ещё раз перед запуском.
Перенесённые строки (и строки боёв, которых больше нет) уходят в zch_spots_done.txt, чтобы старая точка не перебила
новый конфиг. Строки без метки f8 (разметка) не трогаются."""
import datetime
import math
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIGS = Path(os.environ.get("ZCH_CONFIGS") or ROOT / "mod/gamedata/configs/zch")
LOGS = Path(os.environ.get("ZCH_LOGS") or Path(os.environ.get("ANOMALY_DIR") or ROOT.parent / "ANOMALY") / "appdata/logs")
LINE = re.compile(r"^([a-z0-9_]+)\.([a-z0-9_]+)\.\d+\s*=\s*([^;]+?)\s*;\s*f8\s*$")
HIDEOUT = {"portal": "portal", "trader": "trader_point", "workbench": "workbench_point"}
STALE = 80   # м: дальше от центра убежища — точка прежнего места (как в zch_encounters.near_hideout)


def read(path):
    with open(path, encoding="utf-8", newline="") as f:
        return f.read()


def write(path, text):
    """Через временный файл: оборванная запись не испортит конфиг."""
    tmp = Path(str(path) + ".tmp")
    with open(tmp, "w", encoding="utf-8", newline="") as f:
        f.write(text)
    os.replace(tmp, path)


class Config:
    def __init__(self, path):
        self.path, text = path, read(path)
        self.nl = "\r\n" if "\r\n" in text else "\n"
        self.lines, self.changed = text.split(self.nl), False

    def section(self, name):
        """Номера строк секции [начало, конец) или None."""
        start = next((i for i, l in enumerate(self.lines) if re.match(r"\[%s\]" % re.escape(name), l)), None)
        if start is None:
            return None
        end = next((i for i in range(start + 1, len(self.lines)) if self.lines[i].startswith("[")), len(self.lines))
        return start + 1, end

    def find(self, sec, key):
        a, b = self.section(sec)
        return next((i for i in range(a, b) if re.match(r"\s*%s\s*=" % re.escape(key), self.lines[i])), None)

    def get(self, sec, key):
        i = self.find(sec, key)
        return None if i is None else self.lines[i].split("=", 1)[1].split(";")[0].strip()

    def set(self, sec, key, value, note):
        i = self.find(sec, key)
        line = "%s = %s%s" % (key.ljust(10), value, " ; " + note if note else "")
        if i is None:
            a, i = self.section(sec)
            while i > a and (not self.lines[i - 1].strip() or self.lines[i - 1].startswith(";")):
                i -= 1   # комментарий перед следующей секцией — её, а не наш
            self.lines.insert(i, line)
        else:
            self.lines[i] = line
        self.changed = True

    def drop(self, sec, key):
        i = self.find(sec, key)
        if i is not None:
            del self.lines[i]
            self.changed = True


def parse(value):
    p = [v.strip() for v in value.split(",")]
    return [float(v) for v in p[:4]] + [int(p[4]), int(p[5]), p[6]] if len(p) == 7 else None


def same(old, new):
    try:
        a, b = parse(old or ""), parse(new)
    except ValueError:
        return False
    turn = abs(math.remainder(a[3] - b[3], 2 * math.pi)) if a and b else 1
    return bool(a and b) and a[4:] == b[4:] and max(abs(x - y) for x, y in zip(a[:3], b[:3])) < 0.02 and turn < 0.01


def put(cfg, sec, key, value, note, report):
    if not same(cfg.get(sec, key), value):
        report.append("%s: [%s] %s = %s" % (cfg.path.name, sec, key, value))
        cfg.set(sec, key, value, note)


def transfer(configs, points, today):
    """points: {(группа, вид): значение}. -> строки отчёта"""
    report, note = [], "author's point from F8, " + today
    zones = {c.get("zone", "name"): c for c in configs if c.section("zone")}
    for (group, kind), value in points.items():
        zone = group[:-8] if group.endswith("_hideout") else None
        if zone:
            cfg = zones.get(zone)
            if not cfg or kind not in HIDEOUT:
                report.append("пропущено: %s.%s — нет такого убежища" % (group, kind))
                continue
            center = re.match(r"\s*([-\d.]+)\s*,\s*[-\d.]+\s*,\s*([-\d.]+)", cfg.get("hideout", "center") or "")
            p = parse(value)
            if center and math.hypot(p[0] - float(center[1]), p[2] - float(center[2])) > STALE:
                report.append("пропущено: %s.%s — точка прежнего убежища" % (group, kind))
                continue
            put(cfg, "hideout", HIDEOUT[kind], value, note, report)
            continue
        cfg = next((c for c in configs if c.section(group)), None)
        if not cfg:
            report.append("пропущено: %s.%s — такого боя больше нет" % (group, kind))
        elif kind in ("entry", "back"):
            put(cfg, group, "entry_1" if kind == "entry" else "back", value, note, report)
            if kind == "entry":   # точка автора одна: остальные и автоподбор не нужны
                for key in ["entries"] + ["entry_%d" % k for k in range(2, 10)]:
                    if cfg.find(group, key) is not None:
                        report.append("%s: [%s] %s убрано" % (cfg.path.name, group, key))
                        cfg.drop(group, key)
            if cfg.get(group, "exact") != "true":
                report.append("%s: [%s] exact = true" % (cfg.path.name, group))
                cfg.set(group, "exact", "true", "")
        elif re.fullmatch(r"post_\d+", kind) and cfg.get(group, kind):
            p, side = parse(value), cfg.get(group, kind).split(",")[0].strip()
            place = "%s, %d, %d" % (side, p[4], math.floor(math.degrees(p[3]) + 0.5))
            if cfg.get(group, kind) != place:
                report.append("%s: [%s] %s = %s" % (cfg.path.name, group, kind, place))
                cfg.set(group, kind, place, note)
                cfg.drop(group, "alt_" + kind[5:])   # запасное место было рядом с прежним
        else:
            report.append("пропущено: %s.%s" % (group, kind))
    return report


def main(argv):
    spots = LOGS / "zch_spots.txt"
    if not spots.exists():
        return print("точек нет")
    text = read(spots)
    keep, done, points = [], [], {}
    for line in text.splitlines():
        m = LINE.match(line)
        if m and parse(m[3]):
            points.pop((m[1], m[2]), None)
            points[(m[1], m[2])] = m[3]   # последняя строка важнее
            done.append(line)
        else:
            keep.append(line)
    if not points:
        return print("новых точек F8 нет")
    today = datetime.date.today().isoformat()
    configs = [Config(p) for p in sorted(CONFIGS.glob("encounters_*.ltx"))]
    for line in transfer(configs, points, today) or ["в конфиге всё уже так"]:
        print(line)
    if argv[1:] != ["apply"]:
        return print("это просмотр; записать: python3 tools/points.py apply")
    for cfg in configs:
        if cfg.changed:
            write(cfg.path, cfg.nl.join(cfg.lines))
    if read(spots) != text:   # игра дописала точку, пока мы работали: перенесём в следующий раз
        return print("zch_spots.txt изменился, оставляю его как есть")
    with open(LOGS / "zch_spots_done.txt", "a", encoding="utf-8", newline="") as f:
        f.write("; %s\n%s\n" % (today, "\n".join(done)))
    write(spots, "".join(l + "\n" for l in keep))
    print("перенесено строк: %d, копия — zch_spots_done.txt" % len(done))


if __name__ == "__main__":
    main(sys.argv)
