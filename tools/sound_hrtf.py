#!/usr/bin/env python3
"""Объёмный звук в наушниках (HRTF): слышно, что шаги сверху или снизу, а не только слева и справа.

Звук игры считает OpenAL Soft, его настройки — ANOMALY/bin/alsoft.ini. В GAMMA там hrtf = false: звук раскладывается только
по сторонам, высота теряется. Нужны наушники; на колонках звук станет хуже — тогда off.

  python tools/sound_hrtf.py        состояние
  python tools/sound_hrtf.py on     включить (первая копия файла — рядом, alsoft.ini.before_hrtf)
  python tools/sound_hrtf.py off    вернуть, как было в GAMMA

Папка игры — ANOMALY_DIR или ../../ANOMALY. После обновления GAMMA проверить: файл может вернуться. Действует с нового запуска игры.
"""
import os
import re
import shutil
import sys

HRTF = re.compile(rb"^hrtf[ \t]*=[ \t]*(\w+)", re.M)
ENCODING = re.compile(rb"^(#?)stereo-encoding[ \t]*=[ \t]*(\w+)", re.M)


def state(data):
    m, e = HRTF.search(data), ENCODING.search(data)
    if not m or not e:
        raise SystemExit("alsoft.ini не такой, как ожидалось: нет строк hrtf и stereo-encoding, не трогаю")
    return m.group(1) == b"true" and e.group(1) == b"" and e.group(2) == b"hrtf"


def switch(data, on):
    data = HRTF.sub(b"hrtf = " + (b"true" if on else b"false"), data, count=1)
    return ENCODING.sub(b"stereo-encoding = hrtf" if on else b"#stereo-encoding = panpot", data, count=1)


def main(args):
    root = os.environ.get("ANOMALY_DIR") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "ANOMALY")
    path = os.path.join(root, "bin", "alsoft.ini")
    with open(path, "rb") as f:
        data = f.read()
    now = state(data)
    if not args:
        print("HRTF", "включён" if now else "выключен")
        return
    if args[0] not in ("on", "off"):
        raise SystemExit(__doc__)
    want = args[0] == "on"
    if want != now:
        copy = path + ".before_hrtf"
        if not os.path.exists(copy):
            shutil.copy2(path, copy)
        with open(path, "wb") as f:
            f.write(switch(data, want))
    print("HRTF", "включён" if want else "выключен")


if __name__ == "__main__":
    main(sys.argv[1:])
