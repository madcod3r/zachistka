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
alife = function() return { object = function(_, id) return world[id] end } end
alife_release = function(o) released[o.id] = true end
zch_fight.current = function() return nil end
state.lair_bodies = { [24] = "snork_normal", [23] = "old" }
state.commander_bodies[20] = true; spots["20" .. SKUL], spots["20deadbody_location"] = "x", "x"
assert(B.clean_old() == 2 and released[20] and released[24] and not released[21] and not released[22] and not released[25])
assert(not spots["20" .. SKUL] and not spots["20deadbody_location"] and not state.commander_bodies[20] and not state.lair_bodies)
print("ALL OK")
