#!/usr/bin/env bash
# Подключить мод к MO2 (и вернуть правки после обновления GAMMA). Всё делает tools/mo2_setup.py.
exec python3 "$(dirname "$0")/mo2_setup.py" "$@"
