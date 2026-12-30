#!/usr/bin/env bash
# Проверка синтаксиса всех скриптов мода (Lua 5.1, как в X-Ray/LuaJIT).
set -uo pipefail
cd "$(dirname "$0")/../mod/gamedata/scripts" || exit 1
# Под Windows (Git Bash) Lua и Python называются по-разному.
pick() { for c in "$@"; do "$c" -v >/dev/null 2>&1 && { echo "$c"; return; }; done; echo "нет программы: $*" >&2; exit 1; }
LUA="$(pick lua5.1 lua51 lua)" && LUAC="$(pick luac5.1 luac51 luac)" || exit 1
PY=python3; python3 -c "" 2>/dev/null || PY=python
"$LUA" -e 'assert(_VERSION == "Lua 5.1")' || { echo "нужна Lua 5.1" >&2; exit 1; }
export PYTHONUTF8=1
fail=0
for f in *.script; do
	if ! out=$("$LUAC" -p - < "$f" 2>&1); then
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
	"$LUA" "$t" >/dev/null || { echo "FAIL ${t#../../../}"; fail=1; }
done
"$PY" ../../../tests/log_keeper_test.py >/dev/null || { echo "FAIL tests/log_keeper_test.py"; fail=1; }
"$PY" ../../../tests/points_test.py >/dev/null || { echo "FAIL tests/points_test.py"; fail=1; }
# Широкоэкранные _16 XML собираются из обычных (tools/ui16.py): не забыть пересобрать после правки.
"$PY" ../../../tools/ui16.py --check || fail=1
(( fail )) || echo "OK: $(ls *.script | wc -l) скриптов"
exit $fail
