#!/usr/bin/env python3
"""Подключить мод к MO2 на Linux и Windows; после обновления GAMMA вернуть правки (оно их стирает).

    python tools/mo2_setup.py [папка GAMMA]     (или переменная GAMMA_DIR; по умолчанию — ../GAMMA)

  - ссылка GAMMA/mods/"Zachistka Gamemode (dev)" -> mod/ (Linux — симлинк, Windows — junction, права не нужны);
  - строка "+Zachistka Gamemode (dev)" в modlist.txt (вверху = наивысший приоритет);
  - ярлык "Anomaly (DX11-AVX) dbg" (ключи -dbg и -nosplashwindow: без окна заставки, автор 2027-01-01) в ModOrganizer.ini;
  - lock_gui=false в ModOrganizer.ini: без окна «Mod Organizer is waiting on an application to close» (MO2 всё равно
    ждёт игру, но молча; 2.5.2, ProcessRunner::postRun);
  - плагин MO2 zch_log_keeper: прошлый лог движка -> appdata/logs/xray_history (10 последних).
Повторный запуск ничего не дублирует. Перед изменением делает копии *.bak-zch-<дата>.
"""
import os, re, shutil, subprocess, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MOD = "Zachistka Gamemode (dev)"
WINDOWS = os.name == "nt"


ARGS = '-dbg -nosplashwindow'

def mo2_running():
    cmd = ["tasklist", "/FI", "IMAGENAME eq ModOrganizer.exe"] if WINDOWS else ["pgrep", "-f", "ModOrganizer.exe"]
    return b"ModOrganizer.exe" in subprocess.run(cmd, capture_output=True).stdout if WINDOWS \
        else subprocess.run(cmd, capture_output=True).returncode == 0


def link_mod(gamma):
    link, src = gamma / "mods" / MOD, ROOT / "mod"
    if os.path.lexists(link):
        if link.resolve() != src.resolve():
            sys.exit(f"уже есть, но ведёт не в этот репозиторий: {link} (убери или переименуй)")
        return
    if WINDOWS:
        subprocess.run(["cmd", "/c", "mklink", "/J", str(link), str(src)], check=True, stdout=subprocess.DEVNULL)
    else:
        link.symlink_to(src)
    print(f"ссылка создана: {link} -> {src}")


def save(p, data):
    copy = f"{p}.bak-zch-{time.strftime('%Y-%m-%d')}"
    if not os.path.exists(copy):
        shutil.copy2(p, copy)
    with open(p, "wb") as f:
        f.write(data)


def load(p):
    raw = open(p, 'rb').read()
    nl = '\r\n' if b'\r\n' in raw else '\n'
    return raw.decode('utf-8').split(nl), nl


def hide_wait_window(gamma):
    p = f'{gamma}/ModOrganizer.ini'
    lines, nl = load(p)
    if 'lock_gui=false' in lines:
        print('ModOrganizer.ini: окно ожидания уже выключено')
        return
    lines = [l for l in lines if not l.startswith('lock_gui=')]
    if '[Settings]' not in lines:
        lines += ['[Settings]']
    lines.insert(lines.index('[Settings]') + 1, 'lock_gui=false')
    save(p, nl.join(lines).encode('utf-8'))
    print('ModOrganizer.ini: окно ожидания выключено')


def setup(gamma, mod=MOD):
    p = f'{gamma}/profiles/G.A.M.M.A/modlist.txt'
    lines, nl = load(p)
    if f'+{mod}' in lines:
        print('modlist: уже есть')
    else:
        lines = [l for l in lines if l != f'-{mod}']
        pos = 1 if lines and lines[0].startswith('#') else 0
        lines.insert(pos, f'+{mod}')
        save(p, nl.join(lines).encode('utf-8'))
        print('modlist: мод включён')

    p = f'{gamma}/ModOrganizer.ini'
    lines, nl = load(p)
    title = 'Anomaly (DX11-AVX) dbg'
    done = next((m.group(1) for l in lines if (m := re.match(r'^(\d+)\\title=' + re.escape(title) + '$', l))), None)
    if done:
        old = next((i for i, l in enumerate(lines) if l.startswith(f'{done}\\arguments=')), None)
        if old is not None and lines[old] == f'{done}\\arguments=-dbg':   # прежний ярлык, ещё с заставкой
            lines[old] = f'{done}\\arguments={ARGS}'
            save(p, nl.join(lines).encode('utf-8'))
            print('ModOrganizer.ini: в ярлыке dbg убрана заставка')
        else:
            print('ModOrganizer.ini: ярлык dbg уже есть')
        return
    start = lines.index('[customExecutables]')
    end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith('[')), len(lines))
    sec = lines[start + 1:end]
    size = int(next(l for l in sec if l.startswith('size=')).split('=', 1)[1])
    base = next((m.group(1) for l in sec if (m := re.match(r'^(\d+)\\title=Anomaly \(DX11-AVX\)$', l))), None)
    if base is None:
        print('ModOrganizer.ini: нет ярлыка "Anomaly (DX11-AVX)", ярлык dbg не добавлен')
        return
    n = size + 1
    new = []
    for l in sec:
        if l.startswith(f'{base}\\'):
            k, v = l.split('=', 1)
            k = f'{n}\\' + k.split('\\', 1)[1]
            if k.endswith('\\arguments'):
                v = ARGS
            if k.endswith('\\title'):
                v = title
            new.append(f'{k}={v}')
    sec = [f'size={n}' if l.startswith('size=') else l for l in sec]
    while sec and sec[-1] == '':
        sec.pop()
    lines = lines[:start + 1] + sec + new + [''] + lines[end:]
    save(p, nl.join(lines).encode('utf-8'))
    print(f'ModOrganizer.ini: ярлык dbg добавлен (#{n})')


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8"); sys.stderr.reconfigure(encoding="utf-8")
    gamma = Path(sys.argv[1] if len(sys.argv) > 1 else os.environ.get("GAMMA_DIR") or ROOT.parent / "GAMMA").resolve()
    for need in ("ModOrganizer.ini", "profiles/G.A.M.M.A/modlist.txt", "mods"):
        if not (gamma / need).exists():
            sys.exit(f"это не папка GAMMA (нет {need}): {gamma}\nукажи её: python tools/mo2_setup.py <папка GAMMA>")
    if mo2_running():
        sys.exit("Закрой MO2: он перезапишет файлы при выходе.")
    link_mod(gamma)
    (gamma / "plugins").mkdir(exist_ok=True)
    shutil.copyfile(ROOT / "tools/mo2/zch_log_keeper.py", gamma / "plugins/zch_log_keeper.py")
    print("плагин MO2: zch_log_keeper")
    hide_wait_window(gamma.as_posix())
    setup(gamma.as_posix())
