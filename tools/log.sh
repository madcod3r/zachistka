#!/usr/bin/env bash
# Следить за логом игры. По умолчанию только строки режима [zch] и ошибки.
# Лог движка в cp1251 — перекодируем в UTF-8, чтобы читалась кириллица (названия смартов и т.п.).
# Использование: tools/log.sh [all]
LOG="$HOME/Games/STALKER/ANOMALY/appdata/logs/xray_steamuser.log"
if [[ ! -f "$LOG" ]]; then
	echo "Лог не найден: $LOG (игра ещё не запускалась?)" >&2
	exit 1
fi
to_utf8() {
	perl -MEncode -pe 'BEGIN { $| = 1 } $_ = encode("UTF-8", decode("cp1251", $_))'
}
if [[ "${1:-}" == "all" ]]; then
	tail -n 50 -F "$LOG" | to_utf8
else
	tail -n 200 -F "$LOG" | to_utf8 | grep --line-buffered -E '\[zch\]|SCRIPT ERROR|FATAL|stack trace|! '
fi
