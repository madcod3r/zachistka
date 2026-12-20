#!/usr/bin/env bash
# Собрать архив релиза для MO2: dist/Zachistka-<версия>.zip (gamedata/ + README.md в корне).
#   tools/package.sh            -- версия из git describe (тег vX.Y или хеш коммита)
#   tools/package.sh 1.0-beta   -- своя версия
# Перед сборкой — tools/check.sh (синтаксис, тесты, _16 XML): красная проверка — архива нет.
# В архиве configs/zch/build.ltx: release = true — меню тестов F8 и кнопки отладки MCM по умолчанию
# выключены (включаются в MCM). В репозитории (симлинк для разработки) build.ltx остаётся dev.
# Незакоммиченные правки попадают в архив — скрипт предупреждает о них.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="${1:-$(git describe --tags --always --dirty 2>/dev/null || echo dev)}"
VERSION="${VERSION#v}"
NAME="Zachistka-$VERSION"
DIST="$ROOT/dist"
STAGE="$DIST/$NAME"
ZIP="$DIST/$NAME.zip"

if ! tools/check.sh; then
	echo "check.sh не прошёл — архив не собран" >&2
	exit 1
fi
if [[ -n "$(git status --porcelain -- mod README.md)" ]]; then
	echo "ВНИМАНИЕ: в mod/ или README.md есть незакоммиченные правки — они попадут в архив" >&2
fi

rm -rf "$STAGE" "$ZIP"
mkdir -p "$STAGE"
# Только gamedata: meta.ini MO2 и прочее вне gamedata не нужно.
cp -r "$ROOT/mod/gamedata" "$STAGE/gamedata"
cp "$ROOT/README.md" "$STAGE/README.md"
if find "$STAGE" -type l | grep -q .; then
	echo "в gamedata есть симлинки — архив не собран" >&2
	exit 1
fi

cat > "$STAGE/gamedata/configs/zch/build.ltx" <<LTX
; Zachistka (zch): build flavour, written by tools/package.sh. Release: the F8 test menu is off by default
; (MCM: Zachistka - "Test menu (F8)").
[build]
release = true
version = $VERSION
LTX

(cd "$STAGE" && zip -qr -X "$ZIP" gamedata README.md)
rm -rf "$STAGE"
echo "Готово: $ZIP ($(du -h "$ZIP" | cut -f1), $(unzip -l "$ZIP" | tail -1 | awk '{print $2}') файлов)"
