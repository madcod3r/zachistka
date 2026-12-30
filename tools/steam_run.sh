#!/usr/bin/env bash
# Запуск игры из Steam (Linux) с записью вылетов. Параметры запуска в Steam:
#   PROTON_ENABLE_WAYLAND=1 <репозиторий>/tools/steam_run.sh %command% "moshortcut://:Anomaly (DX11-AVX) dbg"
# Под Proton движок падает ещё раз, пока собирает стек, и дампа не оставляет (вылеты 2026-12-28 и 2026-12-29). Адрес
# вылета пишет Proton: appdata/logs/proton/steam-*.log. При новом запуске он свой лог стирает, поэтому старые
# переименовываем и храним KEEP штук. LuaJIT в игре бросает ~1000 безобидных исключений в секунду (обычная работа, не
# ошибки модов), это ~1 МБ/с, поэтому фоновый сторож раз в 20 с освобождает на диске всё, кроме последних TAIL_MB. Разбор — tools/crash_where.sh. ZCH_NO_PROTON_LOG=1 — запуск без записи.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dir="${ANOMALY_DIR:-$here/../../ANOMALY}/appdata/logs/proton"
KEEP=5
# Точки автора из F8 — в конфиг: перед запуском и после выхода (автор 2026-12-31). Steam подсовывает свои библиотеки, без них.
points() { env -u LD_LIBRARY_PATH -u LD_PRELOAD timeout 10 python3 "$here/points.py" apply > "${dir%/proton}/zch_points_move.log" 2>&1 || true; }
points
TAIL_MB=64
if [[ -z "${ZCH_NO_PROTON_LOG:-}" ]] && mkdir -p "$dir"; then
	dir="$(cd "$dir" && pwd)"
	for f in "$dir"/steam-*.log; do
		[[ -s "$f" ]] || continue
		old="$dir/old_$(date -r "$f" +%Y-%m-%d_%H-%M-%S).log"
		tail -c "${TAIL_MB}M" "$f" > "$old" && touch -r "$f" "$old" && rm -f -- "$f"
	done
	ls -t "$dir"/old_*.log 2>/dev/null | tail -n +$((KEEP + 1)) | while IFS= read -r f; do rm -f -- "$f"; done
	export PROTON_LOG=1 PROTON_LOG_DIR="$dir"
	# warn+seh: код исключения и стек с адресами; +seh (trace) добавлял регистры и был втрое больше.
	export WINEDEBUG="${WINEDEBUG:-+timestamp,+pid,+tid,warn+seh,+loaddll,fixme-all}"
	# $$ после exec — это reaper из Steam: он ждёт всех своих потомков, и сторожа тоже (2026-12-29: игра закрыта, а в Steam
	# «Running»). Поэтому сторож уходит, как только у reaper не осталось других потомков.
	game=$$
	(
		me=$BASHPID seen=0 n=0 every="${ZCH_TRIM_SEC:-20}"
		while sleep 2 && kill -0 "$game" 2>/dev/null; do
			if pgrep -P "$game" | grep -qvx "$me"; then seen=1; elif (( seen || n >= 10 )); then break; fi
			(( n += 2, n % every )) && continue
			for f in "$dir"/steam-*.log; do
				[[ -f "$f" ]] || continue
				cut=$(( $(stat -c %s "$f") - TAIL_MB * 1048576 ))
				(( cut > 0 )) && fallocate --punch-hole --offset 0 --length "$cut" "$f" 2>/dev/null
			done
		done
		points
	) </dev/null >/dev/null 2>&1 &
fi
exec "$@"
