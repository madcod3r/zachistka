#!/usr/bin/env bash
# Вернуть правки MO2 после `stalker-gamma update apply` (обновление перезаписывает оба файла):
#   - строка "+Zachistka Gamemode (dev)" в modlist.txt профиля (вверху = наивысший приоритет);
#   - ярлык "Anomaly (DX11-AVX) dbg" (ключ -dbg) в ModOrganizer.ini;
#   - плагин MO2 zch_log_keeper: прошлый лог движка -> appdata/logs/xray_history (10 последних).
# Повторный запуск ничего не дублирует. Перед изменением делает копии *.bak-zch-<дата>.
set -euo pipefail

GAMMA="${GAMMA_DIR:-$HOME/Games/STALKER/GAMMA}"
MOD_NAME="Zachistka Gamemode (dev)"
MOD_SRC="$(cd "$(dirname "$0")/.." && pwd)/mod"
STAMP="$(date +%Y-%m-%d)"

if pgrep -f ModOrganizer.exe >/dev/null; then
	echo "Закройте MO2: он перезапишет файлы при выходе." >&2
	exit 1
fi

link="$GAMMA/mods/$MOD_NAME"
if [ ! -L "$link" ]; then
	ln -s "$MOD_SRC" "$link"
	echo "симлинк создан: $link -> $MOD_SRC"
fi

install -m 644 "$(dirname "$0")/mo2/zch_log_keeper.py" "$GAMMA/plugins/zch_log_keeper.py"
echo "плагин MO2: zch_log_keeper"

for f in "$GAMMA/profiles/G.A.M.M.A/modlist.txt" "$GAMMA/ModOrganizer.ini"; do
	[ -f "$f.bak-zch-$STAMP" ] || cp "$f" "$f.bak-zch-$STAMP"
done

python3 - "$GAMMA" "$MOD_NAME" <<'EOF'
import re, sys
gamma, mod = sys.argv[1], sys.argv[2]

def load(p):
    raw = open(p, 'rb').read()
    nl = '\r\n' if b'\r\n' in raw else '\n'
    return raw.decode('utf-8').split(nl), nl

p = f'{gamma}/profiles/G.A.M.M.A/modlist.txt'
lines, nl = load(p)
if f'+{mod}' in lines:
    print('modlist: уже есть')
else:
    lines = [l for l in lines if l != f'-{mod}']
    pos = 1 if lines and lines[0].startswith('#') else 0
    lines.insert(pos, f'+{mod}')
    open(p, 'wb').write(nl.join(lines).encode('utf-8'))
    print('modlist: мод включён')

p = f'{gamma}/ModOrganizer.ini'
lines, nl = load(p)
title = 'Anomaly (DX11-AVX) dbg'
if any(l.endswith(f'\\title={title}') for l in lines):
    print('ModOrganizer.ini: ярлык dbg уже есть')
    sys.exit(0)
start = lines.index('[customExecutables]')
end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith('[')), len(lines))
sec = lines[start + 1:end]
size = int(next(l for l in sec if l.startswith('size=')).split('=', 1)[1])
base = next(m.group(1) for l in sec if (m := re.match(r'^(\d+)\\title=Anomaly \(DX11-AVX\)$', l)))
n = size + 1
new = []
for l in sec:
    if l.startswith(f'{base}\\'):
        k, v = l.split('=', 1)
        k = f'{n}\\' + k.split('\\', 1)[1]
        if k.endswith('\\arguments'):
            v = '-dbg'
        if k.endswith('\\title'):
            v = title
        new.append(f'{k}={v}')
sec = [f'size={n}' if l.startswith('size=') else l for l in sec]
while sec and sec[-1] == '':
    sec.pop()
lines = lines[:start + 1] + sec + new + [''] + lines[end:]
open(p, 'wb').write(nl.join(lines).encode('utf-8'))
print(f'ModOrganizer.ini: ярлык dbg добавлен (#{n})')
EOF
