-- zch_diag: строки по живым врагам боя. Запуск: lua5.1 tests/zch_diag_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local now, lines, cb, debug_on, fight = 0, {}, nil, true, nil
function time_global() return now end
function RegisterScriptCallback(_, f) cb = f end
function IsWeapon() return true end
function IsStalker(o) return not o.mutant end
function load_var() return nil end
function cast_planner(a) return a end
state_mgr = { get_state = function() return "patrol" end }
stalker_ids = { action_combat_planner = 89 }
xr_combat_ignore = { fighting_with_actor_npcs = { [1] = true }, is_enemy = function() error("changes AI state") end }
zch_main = { is_debug = function() return debug_on end, is_active = function() return true end,
	dbg = function(f, ...) lines[#lines + 1] = string.format(f, ...) end }
zch_fight = { current = function() return fight end }
local actor = { id = function() return 0 end, position = function() return {} end }
db = { actor = actor, storage = { [1] = { active_scheme = "beh" } } }
local gun = { section = function() return "wpn_brn180" end, get_ammo_in_magazine = function() return 0 end,
	condition = function() return 0.82 end, get_state = function() return 7 end }
local function planner(id, sub) return { initialized = function() return true end, current_action_id = function() return id end,
	action = function() return sub end } end
local function npc(id) return { id = function() return id end, alive = function() return true end, health = 0.5,
	position = function() return { distance_to = function() return 1.6 end } end, see = function() return true end,
	memory_time = function() return now - 3000 end, best_enemy = function() return actor end, active_item = function() return gun end,
	best_weapon = function() return gun end, weapon_unstrapped = function() return false end, motivation_action_manager = function() return planner(89, planner(15)) end } end
local online = { [1] = npc(1), [4] = npc(4) }; online[4].mutant = true
level = { object_by_id = function(id) return online[id] end }
local D = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_diag.script")), D)(); D.on_game_start()

cb(); assert(#lines == 0, "no fight")
fight = { npcs = { [1] = { role = "commander", alive = true }, [2] = { role = "mg", alive = false },
	[3] = { role = "sniper", alive = true }, [4] = { role = "monster", alive = true } } }
now = 5000; cb(); assert(#lines == 0, "before contact")
fight.contact = true; now = 10000; cb()
assert(#lines == 2, "commander and the offline sniper, got " .. #lines)
assert(lines[1] == "diag: commander 1 2m hp=0.50 sees=yes open=? mem=3 enemy=actor fight=yes wpn=wpn_brn180(0/82%/st7) "
	.. "hands=hidden state=patrol best=wpn_brn180 act=combat combat=find_ammo scheme=beh facer=-", lines[1])
assert(lines[2] == "diag: sniper 3 offline", lines[2])
now = 12000; cb(); assert(#lines == 2, "throttled")
online[1].active_item = function() return nil end
online[1].best_enemy = function() error("engine") end
online[1].motivation_action_manager = function() return planner(18815) end
now = 15000; cb()
assert(lines[3]:find("enemy=? ", 1, true) and lines[3]:find("wpn=NONE ", 1, true)
	and lines[3]:find("act=facer_punch combat=- ", 1, true), lines[3])
debug_on = false; now = 20000; cb(); assert(#lines == 4, "debug log off")
debug_on, fight.cleared = true, true; now = 25000; cb(); assert(#lines == 4, "cleared")
-- логово: мутанты пишутся и до контакта; недоступное поле — «?»
function alife_object() return { scripted_target = "actor", current_action = 0 } end
online[4].section = function() return "chimera_normal" end
online[4].get_enemy = function() return nil end
online[4].get_monster_state = function() return 7 end
fight = { lair = true, squad_id = 9, npcs = { [4] = { role = "monster", alive = true } } }
now = 30000; cb()
assert(#lines == 5 and lines[5] == "diag: chimera_normal 4 2m hp=0.50 pos=? sees=yes enemy=none st=7 path=? home=? "
	.. "scheme=? squad=actor/0", lines[5])
-- список для F8: ближние первыми, сторона, занятие
game = { translate_string = function(id) return id == "st_zch_foe_dist" and "%.0f m" or (id:gsub("st_zch_foe_", "")) end }
local function at(x, z) return { x = x, z = z, distance_to = function(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end } end
actor.position = function() return at(0, 0) end
function device() return { cam_dir = { x = 0, y = 0, z = 1 } } end
online[4].position = function() return at(47, 0) end
online[1].position = function() return at(0, -10) end
online[1].best_enemy = function() return actor end
online[1].weapon_unstrapped = function() return false end
fight = { squad_id = 9, npcs = { [4] = { role = "monster", section = "chimera_normal", alive = true },
	[1] = { role = "sniper", alive = true }, [2] = { role = "mg", alive = false } } }
local foes, total = D.foes(10)
assert(total == 2 and foes[1] == "sniper: 10 m, behind - unarmed (50%)", foes[1])
assert(foes[2] == "chimera: 47 m, right - comes (50%)", foes[2])
foes, total = D.foes(1); assert(#foes == 1 and total == 2)
assert(D.foe_name({ role = "monster", section = "psy_dog" }) == "psy_dog" and D.side_of(at(0, 0), { x = 0, z = 1 }, at(-5, 0)) == "left")
-- не в сети: далеко — нормально, рядом — «не появился»
online[4] = nil
fight = { squad_id = 9, npcs = { [4] = { role = "monster", section = "chimera_normal", alive = true } } }
function alife_object() return { position = at(0, 300) } end
assert(D.foes()[1] == "chimera: 300 m, ahead - offline", D.foes()[1])
function alife_object() return { position = at(0, 1) } end
assert(D.foes()[1] == "chimera: 1 m, ahead - missing", D.foes()[1])
fight.cleared = true; assert(D.foes() == nil)
print("ALL OK")
