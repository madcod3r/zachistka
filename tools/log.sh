#!/usr/bin/env bash
# Следить за логом игры. По умолчанию только строки режима [zch] и ошибки.
# Использование: tools/log.sh [all]
LOG="$HOME/Games/STALKER/ANOMALY/appdata/logs/xray_steamuser.log"
if [[ ! -f "$LOG" ]]; then
	echo "Лог не найден: $LOG (игра ещё не запускалась?)" >&2
	exit 1
fi
if [[ "${1:-}" == "all" ]]; then
	tail -n 50 -F "$LOG"
else
	tail -n 200 -F "$LOG" | grep --line-buffered -E '\[zch\]|SCRIPT ERROR|FATAL|stack trace|! '
fi
