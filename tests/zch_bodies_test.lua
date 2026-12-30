-- zch_bodies: череп на трупе командира, когда КПК показывает убитых. Запуск: lua5.1 tests/zch_bodies_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local state, spots, logs = {}, {}, {}
local records = { [10] = { role = "commander" }, [11] = { role = "assault" } }
local shows = false
zch_main = { state = function() return state end, log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	is_active = function() return true end }
zch_fight = { npc_record = function(id) return records[id] end }
item_milpda = { actor_can_see_killspots = function() return shows end }
game = { translate_string = function(id) return id end }
level = {
	map_has_object_spot = function(id, s) return spots[id .. s] and 1 or 0 end,
	map_add_object_spot_ser = function(id, s, hint) spots[id .. s] = hint end,
	map_remove_object_spot = function(id, s) spots[id .. s] = nil end }
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_bodies.script")), env)()
local B, SKUL = env, env.SPOT
-- КПК 1.0 (убитых не показывает) — без метки
assert(B.on_npc_death(10) == false and not spots["10" .. SKUL], "no PDA 2.0 - no skull")
shows = true
-- не командир — без черепа (крест ставит сам Kill Tracker)
assert(B.on_npc_death(11) == false and not spots["11" .. SKUL])
-- командир — череп с подписью; обыскан — снят
assert(B.on_npc_death(10) == true and spots["10" .. SKUL] == "st_zch_commander_body")
assert(B.on_body_used(10) == true and not spots["10" .. SKUL] and not state.commander_bodies[10])
assert(B.on_body_used(10) == false, "already removed")
-- чужой (не из боя) — ничего
assert(B.on_npc_death(99) == false)
-- без Milspec PDA (мод выключен) — без метки, без ошибок
item_milpda = nil; assert(B.pda_shows_kills() == false)
-- перед новым боем: трупы людей режима и мутантов логова убраны с метками; живые, чужие и вещи — нет
local function se(id, sec, alive) return { id = id, section_name = function() return sec end, alive = alive ~= nil and function() return alive end or nil } end
local world = { [20] = se(20, "zch_enc_army_1", false), [21] = se(21, "zch_enc_army_1", true), [22] = se(22, "sim_default_army_1", false),
	[23] = se(23, "wpn_ak74"), [24] = se(24, "snork_normal", false), [25] = se(25, "snork_normal", false) }
local released = {}
-- 24 — мутант из живого отряда, остальные без отряда: alife_release GAMMA их пропускает, удаляем сами
local direct, records_off = {}, 0
local function release(_, o, now) assert(now == true); released[o.id], direct[o.id] = true, true end
alife_record = function(_, on) assert(on == false); records_off = records_off + 1 end
alife = function() return { object = function(_, id) return world[id] end, release = release } end
alife_release = function(o) if o.id == 24 then released[24] = true; return true end return false end
zch_fight.current = function() return nil end
state.lair_bodies = { [24] = "snork_normal", [23] = "old" }
state.commander_bodies[20] = true; spots["20" .. SKUL], spots["20deadbody_location"] = "x", "x"
assert(B.clean_old() == 2 and released[20] and released[24] and direct[20] and not direct[24] and records_off == 1 and not released[21] and not released[22] and not released[25])
assert(not spots["20" .. SKUL] and not spots["20deadbody_location"] and not state.commander_bodies[20] and not state.lair_bodies)
-- рядом с местом боя — любые мёртвые, кроме сюжетных; метки Kill Tracker забыты, даже если трупа уже нет
local function far(id, x) local o = se(id, "sim_default_merc_1", false); o.position, o.m_game_vertex_id, o.clsid = { x = x, z = 0 }, 1, function() return "s" end; world[id] = o end
far(30, 10); far(31, 400); far(32, 10); world[20], world[24] = nil, nil
IsStalker = function(_, c) return c == "s" end; IsMonster = function() return false end
get_object_story_id = function(id) return id == 32 and "hero" or nil end
level.name = function() return "l1" end; game_graph = function() return { vertex = function() return { level_id = function() return 1 end } end } end
alife = function() return { object = function(_, id) return world[id] end, level_name = function() return "l1" end, release = release } end
local dots = {}; ish_kill_tracker = { tracked_bodies = { [20] = {}, [30] = {}, [31] = {} }, remove_dot = function(id) dots[id] = true end }
world[22], world[25], released = nil, nil, {}
assert(B.clean_old({ x = 0, z = 0 }) == 1 and released[30] and not released[31] and not released[32])
assert(dots[20] and dots[30] and not dots[31] and ish_kill_tracker.tracked_bodies[31] and not ish_kill_tracker.tracked_bodies[20])
-- выброшенное игроком: лежащее на земле убрано; подобранное, ушедшее в ящик, сюжетное, чужое под тем же id — нет
local things = {}
local function thing(id, sec, parent) things[id] = { id = id, parent_id = parent, section_name = function() return sec end } end
local function drop(id, sec) B.on_drop({ id = function() return id end, section = function() return sec end }) end
ini_sys = { r_bool_ex = function(_, s, k) return s == "quest_thing" and k == "quest_item" end }
alife_object = function(id) return things[id] end
for id, t in pairs({ [40] = { "bread", 65535 }, [41] = { "bread", 0 }, [42] = { "wpn_ak74", 77 }, [43] = { "quest_thing", 65535 }, [44] = { "vodka", 65535 } }) do
	drop(id, id == 44 and "bread" or t[1]); thing(id, t[1], t[2])
end
drop(45, "bread"); released = {}; alife_release = function(o) released[o.id] = true return true end
assert(B.clean_dropped() == 1 and released[40] and not (released[41] or released[42] or released[43] or released[44]) and not state.dropped)
assert(B.clean_dropped() == 0)
print("ALL OK")
