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
grep -anE 'code=(c0000005|c000001d|c0000094|c00000fd|c0000374|c0000409)' "$log" | tail -20 | while IFS= read -r line; do
	echo; echo "${line:0:220}"
	addr="$(grep -oE 'addr=(0x)?[0-9A-Fa-f]+' <<<"$line" | head -1 | sed -E 's/addr=(0x)?0*//')"
	# движок грузится по 0x140000000; адреса вне него — wine, драйвер или код Lua
	if [[ "$addr" =~ ^14[0-9A-Fa-f]{7}$ ]]; then
		llvm-symbolizer --obj="$game/bin/$exe" "0x$addr" | sed '/^$/d; s/^/    /'
	else
		echo "    0x$addr — не движок (wine, видеодрайвер или Lua)"
	fi
done
