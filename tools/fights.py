#!/usr/bin/env python3
"""Сводка боёв из appdata/logs/zch_fights.csv (пишет zch_report.script).

python3 tools/fights.py            — по боям: средние и подсказки
python3 tools/fights.py mil_road   — все записи одного боя
"""
import csv
import os
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOG = Path(os.environ.get("ANOMALY_DIR", ROOT.parent / "ANOMALY")) / "appdata/logs/zch_fights.csv"


def num(row, key):
    return float(row[key]) if row[key] not in ("-", "") else 0.0


def hints(rows):
    """Грубые признаки, на что смотреть; решает автор."""
    won = [r for r in rows if r["result"] == "cleared"]
    out = []
    if len(won) < len(rows):
        out.append(f"смертей {len(rows) - len(won)}")
    if not won:
        return out
    killed = sum(num(r, "killed") for r in won) or 1
    if won[0]["kind"] != "lair" and sum(num(r, "unfired") for r in won) / killed > 0.35:
        out.append("многие гибнут, не выстрелив")
    # до 2026-12-31 попадания не считались: лечился, а попаданий 0 — числа нет
    known = [r for r in won if num(r, "hits") or not num(r, "meds")]
    if known and len(won) == len(rows) and sum(num(r, "hits") for r in known) / (sum(num(r, "killed") for r in known) or 1) < 0.3:
        out.append("похоже, легко")
    if won[0]["kind"] == "assault" and sum(num(r, "kills_60") for r in won) / killed > 0.6:
        out.append("почти все убиты за первую минуту")
    if sum(num(r, "spot_pct") for r in won) / len(won) > 60:
        out.append("игрок стоит на одном месте")
    return out


def main():
    if not LOG.exists():
        sys.exit(f"Нет {LOG}: файл появится после первого боя.")
    with LOG.open(encoding="utf-8", newline="") as f:
        rows = list(csv.DictReader(f, delimiter=";"))
    if len(sys.argv) > 1:
        for r in (r for r in rows if r["fight"] == sys.argv[1]):
            print("  ".join(f"{k}={v}" for k, v in r.items()))
        return
    groups = defaultdict(list)
    for r in rows:
        groups[r["fight"], r["difficulty"]].append(r)
    print(f"{'бой':24}{'сложн.':8}{'раз':>4}{'сек':>6}{'врагов':>8}{'молча':>7}{'дист':>6}{'попад.':>8}{'лечений':>9}{'гранат':>8}")
    for (fight, diff), rs in groups.items():
        def avg(key):
            return sum(num(r, key) for r in rs) / len(rs)
        print(f"{fight:24}{diff:8}{len(rs):4}{avg('sec'):6.0f}{avg('men'):8.1f}{avg('unfired'):7.1f}{avg('dist'):6.0f}"
              f"{avg('hits'):8.1f}{avg('meds'):9.1f}{avg('grenades'):8.1f}  {', '.join(hints(rs))}")


if __name__ == "__main__":
    main()
