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
# Движок показывает строки в cp1251: кириллица в коде (не в комментариях) даёт кракозябры.
# Тексты для игрока — только через XML-локализацию (game.translate_string).
if grep -nP '^(?!\s*--).*"[^"]*[А-Яа-яЁё][^"]*"' *.script; then
	echo "FAIL: кириллица в строках скриптов (см. выше)"
	fail=1
fi
for t in ../../../tests/*_test.lua; do
	lua5.1 "$t" >/dev/null || { echo "FAIL ${t#../../../}"; fail=1; }
done
(( fail )) || echo "OK: $(ls *.script | wc -l) скриптов"
exit $fail
