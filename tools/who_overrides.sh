#!/usr/bin/env bash
# Показать все слои, где лежит файл gamedata, в порядке загрузки (последний побеждает).
# Использование: tools/who_overrides.sh scripts/xr_logic.script
#                tools/who_overrides.sh -g 'scripts/*surge*'   (поиск по маске)
set -euo pipefail
# Папки: STALKER_DIR (по умолчанию — над репозиторием), отдельно ANOMALY_DIR и GAMMA_DIR.
STALKER="${STALKER_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}"
GAMMA="${GAMMA_DIR:-$STALKER/GAMMA}"
BASE="$STALKER/anomaly-unpacked/base"
EXES="${ANOMALY_DIR:-$STALKER/ANOMALY}/gamedata"
MODS="$GAMMA/mods"
MODLIST="$GAMMA/profiles/G.A.M.M.A/modlist.txt"

if [[ $# -lt 1 ]]; then
	echo "Использование: $0 [-g] <путь внутри gamedata>" >&2
	exit 1
fi
glob=0
[[ "$1" == "-g" ]] && { glob=1; shift; }
rel="$1"

check_layer() { # <метка> <корень gamedata>
	local label="$1" root="$2"
	[[ -d "$root" ]] || return 0
	if (( glob )); then
		( cd "$root" && compgen -G "$rel" || true ) | sed "s|^|$label: |"
	elif [[ -e "$root/$rel" ]]; then
		echo "$label"
	fi
}

check_layer "[base db]" "$BASE"
check_layer "[ANOMALY/gamedata]" "$EXES"
# modlist.txt: сверху — высший приоритет; включённые моды начинаются с '+'.
tr -d '\r' < "$MODLIST" | grep '^+' | sed 's/^+//' | tac | while IFS= read -r mod; do
	check_layer "$mod" "$MODS/$mod/gamedata"
done
