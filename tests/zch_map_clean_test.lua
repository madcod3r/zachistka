-- Тест zch_map_clean: лишние метки карты в режиме не ставятся и снимаются. Запуск: lua5.1 tests/zch_map_clean_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local spots, active, callbacks = {}, true, {}
local function put(id, t, h) spots[id .. ":" .. t] = { id = id, spot_type = t, hint = h } end
level = {
	map_add_object_spot = put, map_add_object_spot_ser = put,
	map_has_object_spot = function(id, t) return spots[id .. ":" .. t] and 1 or 0 end,
	map_remove_object_spot = function(id, t) spots[id .. ":" .. t] = nil end,
	map_get_all_object_spots = function() local r = {}; for _, s in pairs(spots) do r[#r + 1] = s end; return r end,
}
zch_main = { is_active = function() return active end, log = function() end }
zch_workbench = { SPOT = "ui_pda2_mechanic_location", SECTION = "placeable_workshop" }
local sections = { [1] = "placeable_workshop", [2] = "awr_bench" }
alife_object = function(id) return sections[id] and { section_name = function() return sections[id] end } end
RegisterScriptCallback = function(n, f) callbacks[n] = f end
local M = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_map_clean.script")), M)()

-- из сейва: лишние снимаются, нужные остаются
put(10, "ui_pda2_actor_sleep_location"); put(10, "zch_enc_2_location"); put(11, "level_changer_up"); put(20, "warfare_freedom_spot")
put(1, "ui_pda2_mechanic_location"); put(2, "ui_pda2_mechanic_location"); put(5, "ui_pda2_trader_location")
M.on_game_start(); M.on_game_start()
callbacks.actor_on_first_update()
assert(not spots["10:ui_pda2_actor_sleep_location"] and not spots["11:level_changer_up"] and not spots["2:ui_pda2_mechanic_location"])
assert(spots["10:zch_enc_2_location"] and spots["1:ui_pda2_mechanic_location"] and spots["5:ui_pda2_trader_location"])

assert(not spots["20:warfare_freedom_spot"])
level.map_add_object_spot(5, "warfare_stalker_spot", "x")   -- золотая звезда Барыги; его собственный значок остаётся
assert(not spots["5:warfare_stalker_spot"] and spots["5:ui_pda2_trader_location"])
level.map_add_object_spot(21, "warfare_monolith_spot", "x"); level.map_add_object_spot(22, "squadmate_freedom_spot", "x")
assert(not spots["21:warfare_monolith_spot"] and not spots["22:squadmate_freedom_spot"])

-- новые: домик не ставится, но GAMMA думает, что он есть; снятие забывает его
assert(level.map_has_object_spot(10, "fast_travel") == 0)
level.map_add_object_spot(10, "fast_travel", "x")
assert(not spots["10:fast_travel"] and level.map_has_object_spot(10, "fast_travel") == 1)
level.map_remove_object_spot(10, "fast_travel")
assert(level.map_has_object_spot(10, "fast_travel") == 0)
level.map_add_object_spot_ser(12, "treasure", "x"); assert(spots["12:treasure"])
level.map_add_object_spot_ser(13, "campfire_lit"); assert(not spots["13:campfire_lit"])

-- вне режима всё как в GAMMA
active = false
level.map_add_object_spot(10, "fast_travel", "x")
assert(spots["10:fast_travel"] and level.map_has_object_spot(10, "fast_travel") == 1)
assert(M.sweep() == 0)
print("zch_map_clean: ALL OK")
