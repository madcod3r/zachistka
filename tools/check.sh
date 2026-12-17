#!/usr/bin/env bash
# Проверка синтаксиса всех скриптов мода (Lua 5.1, как в X-Ray/LuaJIT).
set -uo pipefail
cd "$(dirname "$0")/../mod/gamedata/scripts" || exit 1
fail=0
for f in *.script; do
	if ! out=$(luac5.1 -p - < "$f" 2>&1); then
		echo "FAIL $f: ${out/stdin/$f}"
		fail=1
	fi
done
lua5.1 ../../../tests/zch_main_test.lua >/dev/null || { echo "FAIL tests/zch_main_test.lua"; fail=1; }
(( fail )) || echo "OK: $(ls *.script | wc -l) скриптов"
exit $fail
