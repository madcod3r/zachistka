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
local now = 0
function time_global() return now end
local logged = {}
zch_main = { is_active = function() return active end, dbg = function() end,
	log = function(f, ...) logged[#logged + 1] = string.format(f, ...) end }
local encs = { { group = "atp", difficulty = 2, smart = "s_atp" }, { group = "farm", difficulty = 1, smart = "s_farm" },
	{ group = "lost", difficulty = 3, smart = "s_none" } }
local ids = { s_atp = 101, s_farm = 102 }
zch_encounters = {
	STATUS_CLEARED = "cleared", STATUS_NOT_CLEARED = "not_cleared",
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
local picked = {}
zch_challenges = {
	config = function() return { list = { "headshots", "knife" } } end,
	label = function(id, enc) return (picked[id] and "[x] " or "[ ] ") .. id .. " +" .. enc.difficulty end,
	toggle = function(id) picked[id] = not picked[id] or nil; return nil end,
}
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

-- 1. метки: красная / зелёная, подсказка — только подпись; энкаунтер без смарта пропущен
callbacks.actor_on_first_update()
assert(M.spot_type(2, "cleared") == "zch_enc_cleared_2_location" and M.spot_type(9, "not_cleared") == "zch_enc_5_location"
	and M.spot_type(nil, "active") == "zch_enc_active_1_location")
assert(M.spot_texture(3, "active", true) == "ui_zch_enc_active_3_hover" and M.spot_texture(1, "not_cleared") == "ui_zch_enc_1")
assert(spots[101]["zch_enc_cleared_2_location"] == "T_atp ** st_zch_ui_cleared", "cleared, 2 stars")
assert(spots[102]["zch_enc_1_location"] == "T_farm *", "not cleared, 1 star, hint = label")
statuses.farm = "cleared"; assert(M.refresh() == 2)
assert(spots[102]["zch_enc_cleared_1_location"] and not spots[102]["zch_enc_1_location"], "recolored, old removed")
statuses.farm = "active"; M.refresh()
assert(spots[102]["zch_enc_active_1_location"] and not spots[102]["zch_enc_cleared_1_location"], "active - orange")
-- портал открыт (задание) — уже оранжевый; зачищенный остаётся зелёным
statuses.farm = nil
zch_task = { current = function() return { group = "farm" } end }
M.refresh()
assert(spots[102]["zch_enc_active_1_location"], "portal open - orange")
zch_task = { current = function() return { group = "atp" } end }
M.refresh()
assert(spots[101]["zch_enc_cleared_2_location"] and spots[102]["zch_enc_1_location"], "cleared stays green, other red")
zch_task = nil
statuses.farm = "active"; M.refresh()

-- подсветка под курсором: только при открытом КПК, текстура меняется один раз на смену состояния
local statics, over, inits, pda_shown = {}, {}, {}, false
level.map_get_spot_static = function(id, t)
	statics[id] = statics[id] or { IsCursorOverWindow = function() return over[id] or false end,
		InitTexture = function(_, tex) inits[#inits + 1] = id .. ":" .. tex end }
	return statics[id]
end
ActorMenu = { get_pda_menu = function() return { IsShown = function() return pda_shown end } end }
db = { actor = { active_slot = function() return 2 end } }
over[102] = true
assert(M.update_hover() == 0, "pda closed - nothing")
pda_shown = true
assert(M.update_hover() == 1 and inits[1] == "102:ui_zch_enc_active_1_hover")
assert(M.update_hover() == 0, "no change - no re-init")
over[102] = false
assert(M.update_hover() == 1 and inits[2] == "102:ui_zch_enc_active_1")
callbacks.actor_on_update()
pda_shown = false
active = false; assert(M.refresh() == 0, "mode off: no spots")

-- 2. правый клик: пункт только у меток энкаунтеров и только в режиме
statuses.atp = nil
local items = {}
local box = { AddItem = function(_, t) items[#items + 1] = t end, AddWhatever = function() end,
	RemoveAll = function() items = {} end }
pda.property_box_add_properties(box, 101, "l01_escape", "")
assert(#items == 1 and items[1] == "Fast travel", "mode off: other mods' items as before")
active = true; items = { "engine header" }
now = 1000
pda.property_box_add_properties(box, 999, "l01_escape", "")
assert(#items == 0 and remembered == 999, "mode: other spot - header and items removed, id remembered")
pda.property_box_add_properties(box, 101, "l01_escape", "")
local C, H = M.CHALLENGE_COLOR, M.HEADER_COLOR
assert(#items == 4 and items[1] == "st_zch_map_land" and items[2] == H .. "st_zch_ui_challenges"
	and items[3] == C .. "[ ] headshots +2" and items[4] == C .. "[ ] knife +2", "start + challenges in colour")
items[#items + 1] = "campfire header"
pda.property_box_add_properties(box, 998, "l01_escape", "")
assert(#items == 4 and items[1] == "st_zch_map_land" and remembered == 998, "ours kept after a campfire")
-- зачищенный: только серое «Уже зачищен», ни старта, ни челленджей (проходится один раз)
statuses.farm = "cleared"; now = 2000
pda.property_box_add_properties(box, 102, "l01_escape", "")
assert(#items == 1 and items[1] == H .. "st_zch_enc_done", items[1])
statuses.farm = "active"
now = 3000; pda.property_box_add_properties(box, 101, "l01_escape", "")   -- меню снова над АТП

-- 3. клик: портал на первую точку (энкаунтер меню, хотя последний id — костёр), КПК закрыт
local chosen, closed, msg
zch_ui = { try_choose = function(g, i) chosen = g .. ":" .. i; return nil end, close_pda = function() closed = true end }
actor_menu = { set_msg = function(_, t) msg = t end }
callbacks.map_spot_menu_property_clicked(box, 998, "l01_escape", "fast travel")
assert(chosen == nil)
-- клик по челленджу: отметка, описание в сообщении, портал не открыт; заголовок — ничего
callbacks.map_spot_menu_property_clicked(box, 998, "l01_escape", M.CHALLENGE_COLOR .. "[ ] headshots +2")
assert(picked.headshots and msg == "st_zch_ch_headshots_desc" and chosen == nil)
callbacks.map_spot_menu_property_clicked(box, 998, "l01_escape", M.HEADER_COLOR .. "st_zch_ui_challenges")
assert(chosen == nil)
callbacks.map_spot_menu_property_clicked(box, 998, "l01_escape", M.CHALLENGE_COLOR .. "[x] headshots +2")
assert(not picked.headshots, "toggled off")
callbacks.map_spot_menu_property_clicked(box, 998, "l01_escape", "st_zch_map_land")
assert(chosen == "atp:1" and closed and msg == "st_zch_ui_opened")
closed = nil
now = 5000
pda.property_box_add_properties(box, 102, "l01_escape", "")
zch_ui.try_choose = function() return "st_zch_key_fight" end
callbacks.map_spot_menu_property_clicked(box, 102, "l01_escape", "st_zch_map_land")
assert(not closed and msg == "st_zch_key_fight" and logged[#logged]:find("st_zch_key_fight"))
now = 9000; items = {}
pda.property_box_add_properties(box, 998, "l01_escape", "")
assert(#items == 0, "new menu over a campfire only - nothing")
print("ALL OK")
