#!/usr/bin/env bash
# Запуск игры из Steam (Linux) с записью вылетов. Параметры запуска в Steam:
#   PROTON_ENABLE_WAYLAND=1 <репозиторий>/tools/steam_run.sh %command% "moshortcut://:Anomaly (DX11-AVX) dbg"
# Под Proton движок падает ещё раз, пока собирает стек, и дампа не оставляет (вылеты 2026-12-28 и 2026-12-29). Адрес
# вылета пишет Proton: appdata/logs/proton/steam-*.log. При новом запуске он свой лог стирает, поэтому старые
# переименовываем и храним KEEP штук. Разбор — tools/crash_where.sh. ZCH_NO_PROTON_LOG=1 — запуск без записи.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dir="${ANOMALY_DIR:-$here/../../ANOMALY}/appdata/logs/proton"
KEEP=5
if [[ -z "${ZCH_NO_PROTON_LOG:-}" ]] && mkdir -p "$dir"; then
	dir="$(cd "$dir" && pwd)"
	for f in "$dir"/steam-*.log; do
		[[ -s "$f" ]] && mv -f "$f" "$dir/old_$(date -r "$f" +%Y-%m-%d_%H-%M-%S).log"
	done
	ls -t "$dir"/old_*.log 2>/dev/null | tail -n +$((KEEP + 1)) | while IFS= read -r f; do rm -f -- "$f"; done
	export PROTON_LOG=1 PROTON_LOG_DIR="$dir"
	# Без +unwind: Lua-ошибки модов идут через исключения, и стек каждой раздул бы лог.
	export WINEDEBUG="${WINEDEBUG:-+timestamp,+pid,+tid,+seh,+loaddll,+threadname}"
fi
exec "$@"
