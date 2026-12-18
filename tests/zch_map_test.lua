-- Тест zch_map (этап 3): метки энкаунтеров на карте КПК и «Высадиться» по правому клику.
-- Запуск: lua5.1 tests/zch_map_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local function load(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)()
	return env
end

local spots, active, statuses = {}, true, { atp = "cleared" }
level = {
	present = function() return true end,
	map_has_object_spot = function(id, t) return spots[id] and spots[id][t] and 1 or 0 end,
	map_remove_object_spot = function(id, t) spots[id][t] = nil end,
	map_add_object_spot_ser = function(id, t, h) spots[id] = spots[id] or {}; spots[id][t] = h end,
}
game = { translate_string = function(id) return id end }
local logged = {}
zch_main = { is_active = function() return active end, dbg = function() end,
	log = function(f, ...) logged[#logged + 1] = string.format(f, ...) end }
local encs = { { group = "atp", difficulty = 2, smart = "s_atp" }, { group = "farm", difficulty = 1, smart = "s_farm" },
	{ group = "lost", difficulty = 3, smart = "s_none" } }
local ids = { s_atp = 101, s_farm = 102 }
zch_encounters = {
	STATUS_CLEARED = "cleared",
	list = function() return encs end,
	smart_id = function(e) return ids[e.smart] end,
	status = function(g) return statuses[g] or "not_cleared" end,
	title = function(e) return "T_" .. e.group end,
}
-- label из настоящего zch_encounters (её же показывает окно)
do
	local env = setmetatable({}, { __index = _G })
	setfenv(assert(loadfile(SCRIPTS .. "/zch_encounters.script")), env)()
	zch_encounters.label = function(e)
		env.title = zch_encounters.title; env.status = zch_encounters.status
		return env.label(e)
	end
end
local callbacks = {}
RegisterScriptCallback = function(n, f) callbacks[n] = f end
-- pda.script: движок зовёт property_box_add_properties, она запоминает id и рассылает колбэк модам
local remembered
pda = { property_box_add_properties = function(ui, id, lvl, h)
	remembered = id
	ui:AddItem("Fast travel"); ui:AddWhatever(1)
end }
local M = load("zch_map")
M.on_game_start(); M.on_game_start()

-- 1. метки: красная / зелёная, подсказка — подпись + правый клик; энкаунтер без смарта пропущен
callbacks.actor_on_first_update()
assert(spots[101][M.SPOT_CLEARED] and not spots[101][M.SPOT], "cleared -> green")
assert(spots[102][M.SPOT] and not spots[102][M.SPOT_CLEARED], "not cleared -> red")
assert(spots[101][M.SPOT_CLEARED] == "T_atp ** st_zch_ui_cleared\nst_zch_map_hint", spots[101][M.SPOT_CLEARED])
assert(spots[102][M.SPOT] == "T_farm *\nst_zch_map_hint")
statuses.farm = "cleared"; assert(M.refresh() == 2)
assert(spots[102][M.SPOT_CLEARED] and not spots[102][M.SPOT], "status change -> recolored, old spot removed")
active = false; assert(M.refresh() == 0, "mode off: no spots")

-- 2. правый клик: пункт только у меток энкаунтеров и только в режиме
local items = {}
local box = { AddItem = function(_, t) items[#items + 1] = t end, AddWhatever = function() end }
pda.property_box_add_properties(box, 101, "l01_escape", "")
assert(#items == 1 and items[1] == "Fast travel", "mode off: other mods' items as before")
active = true; items = {}
pda.property_box_add_properties(box, 999, "l01_escape", "")
assert(#items == 0 and remembered == 999, "mode: other spots - no items, id still remembered")
pda.property_box_add_properties(box, 101, "l01_escape", "")
assert(#items == 1 and items[1] == "st_zch_map_land T_atp" and remembered == 101, "mode: only ours")

-- 3. клик: портал на первую точку, КПК закрыт; ошибка — сообщение; чужой пункт — ничего
local chosen, closed, msg
zch_ui = { try_choose = function(g, i) chosen = g .. ":" .. i; return nil end, close_pda = function() closed = true end }
actor_menu = { set_msg = function(_, t) msg = t end }
callbacks.map_spot_menu_property_clicked(box, 101, "l01_escape", "fast travel")
assert(chosen == nil)
callbacks.map_spot_menu_property_clicked(box, 101, "l01_escape", "st_zch_map_land T_atp")
assert(chosen == "atp:1" and closed and msg == "st_zch_ui_opened")
closed = nil
zch_ui.try_choose = function() return "st_zch_key_fight" end
callbacks.map_spot_menu_property_clicked(box, 102, "l01_escape", "st_zch_map_land T_farm")
assert(not closed and msg == "st_zch_key_fight" and logged[#logged]:find("st_zch_key_fight"))
print("ALL OK")
