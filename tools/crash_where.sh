#!/usr/bin/env bash
# Где упал движок: адреса вылетов (c0000005 и другие) из лога Proton -> функция и строка кода по .pdb движка.
# tools/crash_where.sh [лог]   — без аргумента берёт самый свежий из appdata/logs/proton
# Нужен llvm-symbolizer (пакет llvm). Последний блок — вылет; обычно важен первый адрес перед концом лога.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
game="${ANOMALY_DIR:-$here/../../ANOMALY}"
log="${1:-$(ls -t "$game"/appdata/logs/proton/*.log 2>/dev/null | head -1)}"
[[ -f "$log" ]] || { echo "лога Proton нет: игра запускалась через tools/steam_run.sh?" >&2; exit 1; }
exe="$(grep -aoiE 'Anomaly(DX[0-9]+(AVX)?)\.exe' "$log" | tail -1)"
exe="$(ls "$game/bin" | grep -ixF "${exe:-AnomalyDX11AVX.exe}" | head -1)"
echo "лог: $log"; echo "движок: $exe"
# Лог бывает «дырявым» (steam_run.sh освобождает начало), поэтому читаем только хвост.
tail -c 64M "$log" | python3 -c '
import re, subprocess, sys
exe = sys.argv[1]
CODES = ("c0000005", "c000001d", "c0000094", "c00000fd", "c0000374", "c0000409")
blocks, open_ = [], {}
for raw in sys.stdin.buffer:
    line = raw.decode("utf-8", "replace").rstrip()
    m = re.match(r"([\d.]+):([0-9a-f]+:[0-9a-f]+):", line)
    if not m:
        continue
    tid = m.group(2)
    if "--- Exception" in line:
        code = re.search(r"Exception 0x([0-9a-f]+)", line)
        open_.pop(tid, None)
        if code and code.group(1) in CODES:
            open_[tid] = [line[:200], []]
            blocks.append(open_[tid])
    elif tid in open_:
        a = re.search(r"backtrace: 0*([0-9A-Fa-f]+): (?:L\"([^\"]+)\")?", line)
        if a:
            open_[tid][1].append((a.group(1), a.group(2) or "?"))
if not blocks:
    print("вылетов в логе нет")
for head, stack in blocks[-6:]:
    print("\n" + head)
    for addr, module in stack[:25]:
        where = module
        if module.lower().startswith("anomaly"):
            out = subprocess.run(["llvm-symbolizer", "--obj=" + exe, "0x" + addr], capture_output=True, text=True).stdout.split("\n")
            where = "  ".join(x.split("\\")[-1] for x in out[:2])
        print("    0x%s  %s" % (addr, where))
' "$game/bin/$exe"
