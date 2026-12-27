#!/usr/bin/env python3
"""Выгрузка арсенала GAMMA (оружие и броня) из итоговых конфигов — помощник для zch_tiers.ltx.

Собирает system.ltx так же, как игра: слои base -> ANOMALY/gamedata -> моды MO2 по порядку
(modlist.txt, последний побеждает), #include (в т.ч. маски), DLTX (mod_<имя>_*.ltx рядом с файлом,
![секция] — правка, !ключ — удаление), наследование [секция]:родитель1,родитель2.

Использование:
  tools/arsenal.py weapons  > docs/arsenal_weapons.tsv
  tools/arsenal.py outfits  > docs/arsenal_outfits.tsv
  tools/arsenal.py loadouts > docs/arsenal_loadouts.tsv  -- оружие по рангам фракций (мод 437 GAMMA)
  tools/arsenal.py tiers    -- черновик zch_tiers.ltx T1-T5 (дальше таблица правится руками)
  tools/arsenal.py check    -- все секции в mod/gamedata/configs/zch/*.ltx (тиры, составы) есть в сборке
  tools/arsenal.py section wpn_ak74     -- все ключи секции после наследования
"""
import fnmatch
import os
import re
import sys

STALKER = os.environ.get("STALKER_DIR") or os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LAYERS_FIXED = [os.path.join(STALKER, "anomaly-unpacked/base"), os.path.join(os.environ.get("ANOMALY_DIR") or os.path.join(STALKER, "ANOMALY"), "gamedata")]
GAMMA = os.environ.get("GAMMA_DIR") or os.path.join(STALKER, "GAMMA")
MODS = os.path.join(GAMMA, "mods")
MODLIST = os.path.join(GAMMA, "profiles/G.A.M.M.A/modlist.txt")


def layers():
    out = [p for p in LAYERS_FIXED if os.path.isdir(p)]
    with open(MODLIST, encoding="utf-8", errors="replace") as f:
        mods = [l.strip()[1:] for l in f if l.startswith("+")]
    for mod in reversed(mods):  # modlist: сверху — высший приоритет
        root = os.path.join(MODS, mod, "gamedata")
        if os.path.isdir(root):
            out.append(root)
    return out


class VFS:
    """Виртуальная файловая система gamedata: путь в нижнем регистре -> реальный файл (последний слой)."""

    def __init__(self):
        self.files = {}
        for root in layers():
            cfg = os.path.join(root, "configs")
            for dirpath, _, names in os.walk(cfg):
                for n in names:
                    full = os.path.join(dirpath, n)
                    rel = os.path.relpath(full, cfg).replace(os.sep, "/").lower()
                    self.files[rel] = full

    def read(self, rel):
        real = self.files.get(rel.lower())
        if not real:
            return None
        with open(real, encoding="cp1251", errors="replace") as f:
            return f.read()

    def glob(self, pattern):
        pattern = pattern.lower()
        return sorted(p for p in self.files if fnmatch.fnmatch(p, pattern))


SECTION_RE = re.compile(r"^\s*(!{0,2}|@)\[([^\]]+)\]\s*(?::\s*([^;]*))?")


class Ini:
    def __init__(self, vfs):
        self.vfs = vfs
        self.sections = {}   # имя -> {"parents": [...], "keys": {}}
        self.seen = set()

    def load(self, rel):
        rel = rel.replace("\\", "/").lower()
        if rel in self.seen:
            return
        self.seen.add(rel)
        text = self.vfs.read(rel)
        if text is None:
            return
        self.parse(text, os.path.dirname(rel))
        # DLTX: mod_<имя>_*.ltx в той же папке
        d, base = os.path.dirname(rel), os.path.basename(rel)
        stem = base[:-4] if base.endswith(".ltx") else base
        for p in self.vfs.glob((d + "/" if d else "") + "mod_" + stem + "_*.ltx"):
            if p not in self.seen:
                self.seen.add(p)
                self.parse(self.vfs.read(p), d)

    def parse(self, text, cur_dir):
        cur = None
        for raw in text.splitlines():
            line = raw.split(";", 1)[0].strip()
            if not line:
                continue
            if line.startswith("#include"):
                m = re.search(r'"([^"]+)"', line)
                if m:
                    inc = (cur_dir + "/" if cur_dir else "") + m.group(1).replace("\\", "/")
                    inc = os.path.normpath(inc).replace(os.sep, "/")
                    if "*" in inc:
                        for p in self.vfs.glob(inc):
                            self.load(p)
                    else:
                        self.load(inc)
                continue
            m = SECTION_RE.match(line)
            if m:
                mark, name = m.group(1), m.group(2).strip()
                parents = [p.strip() for p in (m.group(3) or "").split(",") if p.strip()]
                if mark == "!" or mark == "!!":
                    sec = self.sections.setdefault(name, {"parents": [], "keys": {}})
                    if parents:
                        sec["parents"] = parents
                elif mark == "@" and name in self.sections:
                    sec = self.sections[name]
                else:
                    sec = {"parents": parents, "keys": {}}
                    self.sections[name] = sec
                cur = sec
                continue
            if cur is None:
                continue
            if line.startswith("!"):
                cur["keys"].pop(line[1:].split("=", 1)[0].strip(), None)
                continue
            k, _, v = line.partition("=")
            cur["keys"][k.strip()] = v.strip().strip('"')

    def get_all(self, name, depth=0):
        sec = self.sections.get(name)
        if not sec or depth > 20:
            return {}
        out = {}
        for p in sec["parents"]:
            out.update(self.get_all(p, depth + 1))
        out.update(sec["keys"])
        return out


def load_system():
    ini = Ini(VFS())
    ini.load("system.ltx")
    return ini


WEAPON_KINDS = ("w_pistol", "w_smg", "w_rifle", "w_shotgun", "w_sniper", "w_mg", "w_explosive")


def num(v):
    try:
        return float(str(v).split(",")[0])
    except ValueError:
        return None


def weapons(ini):
    rows = []
    for name in sorted(ini.sections):
        k = ini.get_all(name)
        if k.get("kind") not in WEAPON_KINDS or not k.get("inv_name") or "_hud" in name:
            continue
        if k.get("parent_section") and k.get("parent_section") != name:
            continue   # вариант с обвесом
        if name.endswith(("_mp", "_up", "_up2")) or name.startswith("mp_"):
            continue
        ammo = (k.get("ammo_class") or "").split(",")[0].strip()
        rows.append((name, k.get("kind"), ammo, k.get("cost", ""), k.get("weight", ""),
                     k.get("rpm", ""), (k.get("hit_power") or "").split(",")[0], k.get("inv_name", "")))
    print("section\tkind\tammo\tcost\tweight\trpm\thit\tinv_name")
    for r in rows:
        print("\t".join(str(x) for x in r))


OUTFIT_CLASSES = ("E_STLK", "EQU_STLK", "E_HLMET")


def outfits(ini):
    print("section\tclass\tkind\tcost\tweight\tfire_wound\tinv_name")
    for name in sorted(ini.sections):
        k = ini.get_all(name)
        if k.get("class") not in OUTFIT_CLASSES or not k.get("inv_name") or name.endswith("_mp"):
            continue
        if name.startswith("mp_") or not k.get("cost"):
            continue
        print("\t".join([name, k.get("class", ""), k.get("kind", ""), k.get("cost", ""), k.get("weight", ""),
                         k.get("fire_wound_protection", ""), k.get("inv_name", "")]))


RANKS = ("novice", "trainee", "experienced", "professional", "veteran", "expert", "master", "legend")
FACTIONS = ("stalker", "csky", "bandit", "army", "dolg", "freedom", "ecolog", "killer", "monolith",
            "renegade", "greh", "isg")


def loadouts(system):
    """Оружие из случайных лоадаутов GAMMA: для каждой секции — минимальный ранг и фракции, где оно бывает."""
    lo = Ini(system.vfs)
    lo.load("items/settings/npc_loadouts/npc_loadouts.ltx")
    seen = {}   # wpn -> {"rank": min index, "slots": set, "factions": set, "weight": sum}
    for fac in FACTIONS:
        for ri, rank in enumerate(RANKS):
            keys = lo.get_all(f"{fac}_{rank}")
            for slot in ("primary", "secondary"):
                list_sec = keys.get(slot)
                if not list_sec:
                    continue
                for entry in lo.get_all(list_sec):
                    parts = entry.split(":")
                    wpn = parts[0].strip()
                    if not wpn.startswith("wpn_"):
                        continue
                    w = parts[3] if len(parts) > 3 and parts[3] not in ("", "d") else "10"
                    rec = seen.setdefault(wpn, {"rank": ri, "slots": set(), "factions": set(), "weight": 0.0})
                    rec["rank"] = min(rec["rank"], ri)
                    rec["slots"].add(slot)
                    rec["factions"].add(fac)
                    rec["weight"] += num(w) or 0
    print("section\tmin_rank\tkind\tammo\tcost\tslots\tfactions")
    for wpn, rec in sorted(seen.items(), key=lambda kv: (kv[1]["rank"], kv[0])):
        k = system.get_all(wpn)
        ammo = (k.get("ammo_class") or "").split(",")[0].strip()
        print("\t".join([wpn, RANKS[rec["rank"]], k.get("kind", "?"), ammo, k.get("cost", "?"),
                         ",".join(sorted(rec["slots"])), ",".join(sorted(rec["factions"]))]))


# ---- черновик тиров -------------------------------------------------------------------------------
MG_PREFIXES = ("wpn_rpk", "wpn_rpd", "wpn_m249", "wpn_pkm", "wpn_pkp", "wpn_hk21", "wpn_m60")

# Потолок цены (cost) по классу оружия для T1..T5; None — класса в тире нет; T5 — всё, что дороже T4.
TOP = float("inf")
WEAPON_BANDS = {
    "pistol":  (12000, 21000, 30000, 60000, TOP),
    "smg":     (21000, 40000, 60000, 80000, TOP),
    "shotgun": (15000, 31000, 50000, 100000, TOP),
    "rifle":   (None, 31000, 50000, 80000, TOP),
    "mg":      (None, 36000, 60000, 70000, TOP),
    "sniper":  (22000, 34000, 60000, 100000, TOP),
}
TIER_COUNT = 5
TOP_ONLY = ("wpn_gauss",)                # только T5, как бы ни стоил
# Винтовки и пулемёты T2 — только советские калибры (§3.2: западные AR и 9x39 — с T3):
# дешёвые западные и 9x39 уходят в T3.
EARLY_RIFLE_AMMO = ("ammo_5.45x39", "ammo_7.62x39")
EARLY_RIFLE_TIER = 2
# Уникальные и наградные варианты не раздаются врагам.
EXCLUDE_MARKS = ("_nimble", "_custom", "_actor", "_isg", "_admin")
OUTFIT_BANDS = (15000, 62000, 100000, 140000, TOP)   # o_light (T1) / o_light+o_medium (T2-T5)
HEAVY_TIER, HEAVY_CAP = 4, 140000        # o_heavy и o_sci — с T4, до этой цены; дороже — T5
EXO_MARKS = ("exo", "nosorog")           # экзоскелеты (и лёгкие «light_*» в o_heavy) — T5
HELMET_BANDS = (8000, 20000, 30000, 40000, TOP)
HELMET_SKIP = ("helm_exo",)              # шлем экзоскелета — с экзоскелетами, T5
TOP_TIER = 5

OUTFIT_FACTIONS = (("bandit", "bandit"), ("banditmerc", "bandit"), ("army", "army"), ("military", "army"),
                   ("specops", "army"), ("dolg", "dolg"), ("svoboda", "freedom"), ("trenchcoat_freedom", "freedom"),
                   ("trenchcoat_dolg", "dolg"), ("cs_", "csky"), ("merc", "killer"), ("nbc_merc", "killer"), ("nbc_freedom", "freedom"),
                   ("specops_bandit", "bandit"), ("specops_merc", "killer"),
                   ("military_merc", "killer"), ("military_monolit", "monolith"), ("military_freedom", "freedom"),
                   ("military_bandit", "bandit"), ("military_sky", "csky"),
                   ("nbc_dolg", "dolg"), ("isg", "isg"), ("greh", "greh"), ("renegade", "renegade"),
                   ("monolith", "monolith"), ("ecolog", "ecolog"))


def weapon_role(name, kind):
    if name.startswith(MG_PREFIXES):
        return "mg"
    return {"w_pistol": "pistol", "w_smg": "smg", "w_shotgun": "shotgun", "w_rifle": "rifle",
            "w_sniper": "sniper"}.get(kind)


def outfit_faction(name):
    best = ("any", 0)
    for prefix, fac in OUTFIT_FACTIONS:
        if name.startswith(prefix) and len(prefix) > best[1]:
            best = (fac, len(prefix))
    return best[0]


def outfit_tier(name, kind, cost):
    if kind in ("o_heavy", "o_sci"):
        if any(m in name for m in EXO_MARKS) or (kind == "o_heavy" and name.startswith("light_")):
            return TOP_TIER
        return HEAVY_TIER if cost <= HEAVY_CAP else TOP_TIER
    if kind == "o_light" or (kind == "o_medium" and cost > OUTFIT_BANDS[0]):
        return tier_of(cost, OUTFIT_BANDS)
    return None


def tier_of(cost, bands):
    for i, cap in enumerate(bands):
        if cap is not None and cost <= cap:
            return i + 1
    return None


def loadout_pool(system):
    lo = Ini(system.vfs)
    lo.load("items/settings/npc_loadouts/npc_loadouts.ltx")
    pool = set()
    for fac in FACTIONS:
        for rank in RANKS:
            keys = lo.get_all(f"{fac}_{rank}")
            for slot in ("primary", "secondary"):
                for entry in lo.get_all(keys.get(slot, "")):
                    wpn = entry.split(":")[0].strip()
                    if wpn.startswith("wpn_") and system.sections.get(wpn):
                        pool.add(wpn)
    return pool


def tiers(system):
    t = {n: {} for n in range(1, TIER_COUNT + 1)}
    for wpn in sorted(loadout_pool(system)):
        k = system.get_all(wpn)
        role = weapon_role(wpn, k.get("kind"))
        cost = num(k.get("cost"))
        if not role or cost is None or any(m in wpn for m in EXCLUDE_MARKS):
            continue
        ammo = (k.get("ammo_class") or "").split(",")[0].strip()
        tier = TOP_TIER if wpn in TOP_ONLY else tier_of(cost, WEAPON_BANDS[role])
        if tier and role in ("rifle", "mg") and not ammo.startswith(EARLY_RIFLE_AMMO):
            tier = max(tier, EARLY_RIFLE_TIER + 1)
            if tier > TIER_COUNT:
                tier = None
        if tier:
            t[tier].setdefault(role, []).append((cost, wpn))
    for name in sorted(system.sections):
        k = system.get_all(name)
        if k.get("class") not in OUTFIT_CLASSES or name.startswith("mp_") or name.endswith("_mp"):
            continue
        cost = num(k.get("cost"))
        kind = k.get("kind")
        if cost is None:
            continue
        if kind == "o_helmet":
            tier = TOP_TIER if name.startswith(HELMET_SKIP) else tier_of(cost, HELMET_BANDS)
            if tier:
                t[tier].setdefault("helmet", []).append((cost, name))
        else:
            tier = outfit_tier(name, kind, cost)
            if tier:
                t[tier].setdefault("outfit_" + outfit_faction(name), []).append((cost, name))
    for tier in range(1, TIER_COUNT + 1):
        print(f"[tier_{tier}]")
        for key in sorted(t[tier]):
            items = ", ".join(n for _, n in sorted(t[tier][key]))
            print(f"{key:<16} = {items}")
        print()


MOD_CONFIGS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mod/gamedata/configs/zch")
ITEM_RE = re.compile(r"\b((?:wpn|ammo|helm|grenade)_[\w.]+|[\w]+_outfit)\b")


def check(system):
    """Каждое упоминание секции предмета в конфигах режима должно существовать в итоговом system.ltx."""
    bad = 0
    for name in sorted(os.listdir(MOD_CONFIGS)):
        if not name.endswith(".ltx"):
            continue
        with open(os.path.join(MOD_CONFIGS, name), encoding="cp1251", errors="replace") as f:
            for no, raw in enumerate(f, 1):
                line = raw.split(";", 1)[0]
                if "=" not in line:
                    continue
                for sec in ITEM_RE.findall(line.split("=", 1)[1]):
                    if sec not in system.sections:
                        bad += 1
                        print(f"{name}:{no}: no section {sec}")
    print("OK" if bad == 0 else f"{bad} missing")
    return 0 if bad == 0 else 1


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    ini = load_system()
    cmd = sys.argv[1]
    if cmd == "weapons":
        weapons(ini)
    elif cmd == "outfits":
        outfits(ini)
    elif cmd == "loadouts":
        loadouts(ini)
    elif cmd == "tiers":
        tiers(ini)
    elif cmd == "check":
        return check(ini)
    elif cmd == "section" and len(sys.argv) > 2:
        sec = ini.sections.get(sys.argv[2])
        print("parents:", sec and sec["parents"])
        for k, v in sorted(ini.get_all(sys.argv[2]).items()):
            print(f"{k} = {v}")
    else:
        print(__doc__)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
