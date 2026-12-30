#!/usr/bin/env python3
"""Заплатка движка Modded Exes от вылета при загрузке с зажатой клавишей.

В конце загрузки уровня рабочий поток видит зажатую клавишу и лезет в Lua, пока там главный поток
(CLevel::IR_OnActivate -> IR_OnKeyboardPress). Заплатка: пока игрока на уровне нет (g_actor == NULL),
CLevel::IR_OnKeyboardPress сразу выходит. Меняются 17 байт: 14 свободных перед функцией и её первая команда.

  python tools/engine_patch.py            состояние
  python tools/engine_patch.py apply      поставить (копия — рядом, *.exe.unpatched)
  python tools/engine_patch.py remove     убрать (байты возвращаются на место)

Папка игры — ANOMALY_DIR или ../../ANOMALY. Адреса известных сборок — в KNOWN; для новой их берёт из .pdb рядом с exe
(нужен llvm-pdbutil). Если байты вокруг не те, что ожидаются, файл не трогается.
"""
import hashlib
import os
import re
import shutil
import struct
import subprocess
import sys

EXES = ("AnomalyDX11AVX.exe", "AnomalyDX11.exe")
FUNC, ACTOR = "?IR_OnKeyboardPress@CLevel@@UEAAXH@Z", "?g_actor@@3PEAVCActor@@EA"
# sha256 нетронутого exe -> (RVA функции, RVA g_actor)
KNOWN = {
    "2d7d921240d129a7a7446a07095f98ca06b0fe44eea2087a8df68ca47e618bd9": (0x1b9830, 0x1ffe3d8),   # 2026.12.26 DX11 AVX
    "f3458ac5e85dba0a7443003ec934a79ea84243aaebfe01e38cac1526b3fb65fa": (0x1bb450, 0x200f418),   # 2026.12.26 DX11
}
CAVE = 14
RET, PAD = b"\xc3", b"\xcc" * CAVE
ENTRY = bytes.fromhex("488bc4 895010")       # mov rax,rsp; mov [rax+10h],edx


class Refuse(Exception):
    pass


def sections(data):
    """[(RVA, размер в памяти, смещение в файле, размер в файле)]"""
    if data[:2] != b"MZ":
        raise Refuse("это не exe")
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    count, opt = struct.unpack_from("<H", data, pe + 6)[0], struct.unpack_from("<H", data, pe + 20)[0]
    out = []
    for i in range(count):
        vsize, rva, rsize, raw = struct.unpack_from("<4I", data, pe + 24 + opt + 40 * i + 8)
        out.append((rva, vsize, raw, rsize))
    return out


def offset(secs, rva):
    for start, _, raw, rsize in secs:
        if start <= rva < start + rsize:
            return raw + rva - start
    raise Refuse("адрес %#x вне файла" % rva)


def patch_bytes(func, actor):
    """Код на месте func-14 .. func+2: нет игрока — на ret предыдущей функции, иначе первая команда и дальше."""
    cave = func - CAVE
    code = b"\x83\x3d" + struct.pack("<i", actor - (cave + 7)) + b"\x00"    # cmp dword [g_actor],0
    code += b"\x74" + struct.pack("<b", (cave - 1) - (cave + 9))             # je ret
    code += ENTRY[:3] + b"\xeb\x03"                                          # mov rax,rsp; jmp func+3
    assert len(code) == CAVE
    return code + b"\xeb" + struct.pack("<b", cave - (func + 2)) + b"\x90"   # func: jmp cave; nop


def from_pdb(exe, secs):
    pdb = exe[:-4] + ".pdb"
    tool = shutil.which("llvm-pdbutil")
    if not (tool and os.path.exists(pdb)):
        raise Refuse("сборка незнакомая, а .pdb или llvm-pdbutil нет")
    text = subprocess.run([tool, "dump", "-publics", pdb], capture_output=True, text=True, errors="replace").stdout
    out = []
    for name in (FUNC, ACTOR):
        m = re.search(r"`" + re.escape(name) + r"`\s+flags = [^\n]*addr = (\d+):(\d+)", text)
        if not m:
            raise Refuse("в .pdb нет " + name)
        out.append(secs[int(m.group(1)) - 1][0] + int(m.group(2)))
    return tuple(out)


def find(exe, data):
    """-> (смещение начала заплатки, байты заплатки, стоит ли она)"""
    secs = sections(data)
    backup = exe + ".unpatched"
    known = KNOWN.get(hashlib.sha256(data).hexdigest())
    if not known and os.path.exists(backup):
        known = KNOWN.get(hashlib.sha256(open(backup, "rb").read()).hexdigest())
        if known and data[offset(secs, known[0]) + 3:][:3] != ENTRY[3:]:
            known = None        # копия от другой сборки
    func, actor = known or from_pdb(exe, secs)
    at, new = offset(secs, func) - CAVE, patch_bytes(func, actor)
    if not any(s <= actor < s + v for s, v, _, _ in secs):
        raise Refuse("g_actor вне файла")
    now = data[at:at + len(new)]
    if data[at - 1:at] != RET or data[at + len(new):][:3] != ENTRY[3:]:
        raise Refuse("код функции не тот, что ожидается")
    if now == new:
        return at, new, True
    if now == PAD + ENTRY[:3]:
        return at, new, False
    raise Refuse("код перед функцией не тот, что ожидается")


def write(exe, data):
    tmp = exe + ".tmp"
    with open(tmp, "wb") as f:
        f.write(data)
    shutil.copymode(exe, tmp)
    os.replace(tmp, exe)


def run(exe, action):
    data = open(exe, "rb").read()
    at, new, on = find(exe, data)
    if action == "apply" and not on:
        shutil.copy2(exe, exe + ".unpatched")
        write(exe, data[:at] + new + data[at + len(new):])
        on = True
    elif action == "remove" and on:
        write(exe, data[:at] + PAD + ENTRY[:3] + data[at + len(new):])
        on = False
    if action != "status":
        if find(exe, open(exe, "rb").read())[2] != on:
            raise Refuse("после записи байты не те")
    return on


def main(argv):
    action = argv[1] if len(argv) > 1 else "status"
    if action not in ("status", "apply", "remove"):
        print(__doc__)
        return 2
    here = os.path.dirname(os.path.abspath(__file__))
    folder = os.path.join(os.environ.get("ANOMALY_DIR") or os.path.join(here, "..", "..", "ANOMALY"), "bin")
    bad = 0
    for name in EXES:
        exe = os.path.join(folder, name)
        try:
            print("%s: заплатка %s" % (name, "стоит" if run(exe, action) else "не стоит"))
        except (Refuse, OSError) as e:
            bad = 1
            print("%s: не тронут: %s" % (name, e))
    return bad


if __name__ == "__main__":
    sys.exit(main(sys.argv))
