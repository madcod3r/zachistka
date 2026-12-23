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
# Вызов zch_x.f(...) из другого модуля — f должна быть объявлена в zch_x.script (2026-12-19: при чистке
# удалили zch_hideout.find_id_by_name, тест портала его заглушал — вылет при переезде).
while IFS=. read -r m f; do
	if [[ -f "$m.script" ]] && ! grep -qE "^(function $f\b|$f\s*=)" "$m.script"; then
		echo "FAIL: $m.$f вызывается, но не объявлена в $m.script"
		fail=1
	fi
done < <(grep -ohE '\bzch_[a-z_]+\.[a-z_]+\(' *.script | sort -u | sed 's/($//')
for t in ../../../tests/*_test.lua; do
	lua5.1 "$t" >/dev/null || { echo "FAIL ${t#../../../}"; fail=1; }
done
python3 ../../../tests/log_keeper_test.py >/dev/null || { echo "FAIL tests/log_keeper_test.py"; fail=1; }
# Широкоэкранные _16 XML собираются из обычных (tools/ui16.py): не забыть пересобрать после правки.
python3 ../../../tools/ui16.py --check || fail=1
(( fail )) || echo "OK: $(ls *.script | wc -l) скриптов"
exit $fail
