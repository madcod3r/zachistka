-- Тест zch_map (этап 3): метки энкаунтеров на карте КПК и меню правого клика.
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
	map_get_object_spot_static = function() return nil end,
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
	{ group = "lost", difficulty = 3, smart = "s_none" }, { group = "dogs", difficulty = 2, smart = "s_dogs", lair = true } }
local ids = { s_atp = 101, s_farm = 102, s_dogs = 103 }
zch_encounters = {
	STATUS_CLEARED = "cleared", STATUS_NOT_CLEARED = "not_cleared",
	list = function() return encs end,
	smart_id = function(e) return ids[e.smart] end,
	status = function(g) return statuses[g] or "not_cleared" end,
	title = function(e) return "T_" .. e.group end,
	is_lair = function(e) return e.lair == true end,
	is_defense = function(e) return e ~= nil and e.defense == true end,
	next_zone = function() return "garbage" end,
	is_free = function(e) return e ~= nil and e.group == "dogs" end,
	is_done = function(g) return statuses[g] == "cleared" and g ~= "dogs" end,
	update_marks = function() return {} end, drop_mark = function() end,
	foreign_smarts = function() return { "s_old", "s_missing" } end,
}
-- смарт прошлой зоны (s_old): его метка убирается при refresh
SIMBOARD = { smarts_by_names = { s_old = { id = 777 } } }
spots[777] = { zch_enc_2_location = "old zone" }
-- этап 7: цена запуска — звёзды x 200, бесплатный (dogs) — 0
zch_services = { launch_price = function(e) return e.group == "dogs" and 0 or e.difficulty * 200 end }
local L_ATP, L_FARM = "st_zch_map_land - 400 RU", "st_zch_map_land - 200 RU"
local task, fight = nil, nil
zch_task = { current = function() return task end }
zch_relocate = { is_exit = function(id) return id == 900 end, start = function() relocate_started = true end, zone_title = function(z) return "Z:" .. tostring(z) end }
zch_fight = { current = function() return fight end }
zch_challenges = {
	config = function() return { list = { "headshots", "knife" } } end,
	label = function(id, enc) return id .. " +" .. enc.difficulty end,
	desc = function(id) return "st_zch_ch_" .. id .. "_desc" end,
}
local callbacks = {}
RegisterScriptCallback = function(n, f) callbacks[n] = f end
-- pda.script: движок зовёт property_box_add_properties, она запоминает id и рассылает колбэк модам
local remembered
pda = { property_box_add_properties = function(ui, id, lvl, h)
	remembered = id
	ui:AddItem("Fast travel"); ui:AddWhatever(1)
end }
local pda_shown = false
ActorMenu = { get_pda_menu = function() return { IsShown = function() return pda_shown end } end }
db = { actor = { active_slot = function() return 2 end } }
local M = load("zch_map")
M.on_game_start(); M.on_game_start()

-- 1. метки: форма по типу (ромб / круг логова), цвет по состоянию; подсказка — только название
callbacks.actor_on_first_update()
assert(M.spot_type(2, "cleared", "squad") == "zch_enc_cleared_2_location"
	and M.spot_type(9, "not_cleared", "squad") == "zch_enc_5_location"
	and M.spot_type(nil, "active", "lair") == "zch_enc_lair_active_1_location")
assert(spots[101]["zch_enc_cleared_2_location"] == "T_atp", "cleared, 2 stars, hint without stars")
assert(spots[102]["zch_enc_1_location"] == "T_farm")
assert(spots[103]["zch_enc_lair_2_location"] == "T_dogs st_zch_map_free_tag", "lair - own spot, free tag")
statuses.farm = "cleared"; assert(M.refresh() == 3)
assert(spots[102]["zch_enc_cleared_1_location"] and not spots[102]["zch_enc_1_location"], "recolored, old removed")
statuses.dogs = "active"; M.refresh()
assert(spots[103]["zch_enc_lair_active_2_location"] and not spots[103]["zch_enc_lair_2_location"])
-- портал открыт (задание) — уже оранжевый; зачищенный остаётся зелёным
statuses.farm, statuses.dogs = nil, nil
task = { group = "farm", stage = "portal" }; M.refresh()
assert(spots[102]["zch_enc_active_1_location"], "portal open - orange")
task = { group = "atp", stage = "portal" }; M.refresh()
assert(spots[101]["zch_enc_cleared_2_location"] and spots[102]["zch_enc_1_location"], "cleared stays green, other red")
task = nil
-- КПК открыт: метки не трогаются, обновление после закрытия (вылет движка при удалении метки под меню)
pda_shown = true
task = { group = "farm", stage = "portal" }
assert(M.refresh() == 0 and M.pending and spots[102]["zch_enc_1_location"], "deferred while pda open")
callbacks.actor_on_update(); assert(M.pending, "still open")
pda_shown = false; now = now + 1000
callbacks.actor_on_update()
assert(not M.pending and spots[102]["zch_enc_active_1_location"], "applied after close")
task = nil; M.refresh()
active = false; assert(M.refresh() == 0, "mode off: no spots")

-- 2. меню правого клика: только у меток энкаунтеров и только в режиме
statuses.atp = nil
local items = {}
local box = { AddItem = function(_, t) items[#items + 1] = t end, AddWhatever = function() end,
	RemoveAll = function() items = {} end }
-- как CUIMapWnd::ActivatePropertiesBox: заголовок метки, вызов скрипта; ровно одна строка после вызова —
-- движок удаляет свой заголовок (стёрт RemoveAll — вылет 2026-12-19); в конце — _G.COnRightClickMap
local function spot_menu(id)
	local before = #items
	local header = "header " .. id
	items[#items + 1] = header
	pda.property_box_add_properties(box, id, "l01_escape", "")
	if #items == before + 1 then
		assert(items[#items] == header, "engine removes a freed header - crash")
		table.remove(items)
	end
end
local function menu(...)
	items = {}
	for _, id in ipairs({ ... }) do spot_menu(id) end
	if _G.COnRightClickMap then _G.COnRightClickMap(box, {}) end
end
active = false
pda.property_box_add_properties(box, 101, "l01_escape", "")
assert(#items == 1 and items[1] == "Fast travel", "mode off: other mods' items as before")
active = true
now = 1000
menu(999)
assert(#items == 0 and remembered == 999, "mode: other spot - no items, empty header dropped, id remembered")
menu(101)
assert(#items == 1 and items[1] == L_ATP, "one item, no header")
for _, t in ipairs(items) do assert(not t:find("%c[", 1, true), "no colour codes: " .. t) end
menu(101, 998)
assert(#items == 1 and items[1] == L_ATP and remembered == 998, "campfire under the cursor - ours only")
-- состояния: зачищен / идёт бой / портал открыт — один пункт
statuses.farm = "cleared"; now = 2000
menu(102)
assert(#items == 1 and items[1] == "st_zch_enc_done", items[1])
statuses.farm = nil; fight = { group = "farm" }; now = 2500
menu(102)
assert(#items == 1 and items[1] == "st_zch_map_in_fight")
fight = nil; task = { group = "farm", stage = "portal" }; now = 2800
menu(102)
assert(#items == 1 and items[1] == "st_zch_map_cancel", "portal open - cancel")
task = { group = "farm", stage = "fight" }; now = 2900
menu(102)
assert(items[1] == L_FARM, "task not at portal stage - start")
task = nil
-- бесплатный (этап 7): после зачистки снова «Начать — бесплатно», значок зелёный (автор 2026-12-20), в подсказке — пометка
statuses.dogs = "cleared"; now = 2950
menu(103)
assert(#items == 1 and items[1] == "st_zch_map_land - st_zch_map_land_free", tostring(items[1]))
assert(M.display_state(encs[4]) == "cleared" and M.display_state(encs[1]) ~= "cleared")
-- значок бесплатного отряда — свой (перечёркнутая монета), логово остаётся логовом
local real_free = zch_encounters.is_free
zch_encounters.is_free = function(e) return e.group == "farm" or e.group == "dogs" end
assert(M.kind_of(encs[2]) == "free" and M.kind_of(encs[4]) == "lair" and M.kind_of(encs[1]) == "squad")
assert(M.spot_type(1, "cleared", "free") == "zch_enc_free_cleared_1_location")
zch_encounters.is_free = real_free
assert(M.hint(encs[4]) == "T_dogs st_zch_map_free_tag" and M.hint(encs[1]) == "T_atp")
statuses.dogs = nil
-- campfire processed first, then ours: ours still alone; the click replay (no COnRightClickMap) leaves nothing
menu(998, 101)
assert(#items == 1 and items[1] == L_ATP, "campfire before ours")
pda.property_box_add_properties(box, 101, "l01_escape", ""); now = now + 1
menu(998)
assert(#items == 0, "stale items of a replay do not leak into the next menu")
now = 3000; pda.property_box_add_properties(box, 101, "l01_escape", "")   -- меню снова над АТП

-- 3. клик: портал на первую точку (энкаунтер меню, хотя последний id — костёр), КПК закрыт
local chosen, closed, msg, cancelled
zch_ui = { try_choose = function(g, i) chosen = g .. ":" .. i; return nil end, close_pda = function() closed = true end,
	try_cancel = function(g) cancelled = g; return nil end }
actor_menu = { set_msg = function(_, t) msg = t end }
callbacks.map_spot_menu_property_clicked(box, 998, "l01_escape", "fast travel")
assert(chosen == nil)
callbacks.map_spot_menu_property_clicked(box, 998, "l01_escape", L_ATP)
assert(chosen == "atp:1" and closed and msg == "st_zch_ui_opened")
-- отмена: zch_ui.try_cancel, сообщение
callbacks.map_spot_menu_property_clicked(box, 101, "l01_escape", "st_zch_map_cancel")
assert(cancelled == "atp" and msg == "st_zch_map_cancelled")
zch_ui.try_cancel = function() return "st_zch_key_fight" end
callbacks.map_spot_menu_property_clicked(box, 101, "l01_escape", "st_zch_map_cancel")
assert(msg == "st_zch_key_fight" and logged[#logged]:find("cancel"))
closed = nil
now = 5000
pda.property_box_add_properties(box, 102, "l01_escape", "")
zch_ui.try_choose = function() return "st_zch_key_fight" end
callbacks.map_spot_menu_property_clicked(box, 102, "l01_escape", L_FARM)
assert(not closed and msg == "st_zch_key_fight" and logged[#logged]:find("st_zch_key_fight"))
now = 9000
menu(998)
assert(#items == 0, "new menu over a campfire only - nothing")

-- 6. метка выхода из зоны (zch_relocate, шаг 4.2): «Переехать» + пояснение, клик — переезд
now = 20000; closed = false
menu(900)
assert(#items == 1 and items[1] == "st_zch_relocate_go", "exit menu")
menu(900, 998)
assert(#items == 1 and items[1] == "st_zch_relocate_go", "campfire next to the stash - exit menu stays")
callbacks.map_spot_menu_property_clicked(box, 900, "l01_escape", items[1])
assert(relocate_started and closed, "click - relocation starts, the PDA closes")
relocate_started = false; now = 40000; items = {}
pda.property_box_add_properties(box, 101, "l01_escape", "")
callbacks.map_spot_menu_property_clicked(box, 101, "l01_escape", "st_zch_relocate_go")
assert(not relocate_started, "encounter menu - no relocation")
assert(next(spots[777]) == nil, "spots of other zones are removed")
-- подсказка: кто ждёт на энкаунтере, с множителем MCM (настоящие scaled_*); зачищенный — только название
local tr = { st_zch_map_people = "%s, %d:", st_zch_map_wave = "W%d: %s", st_zch_map_strong = "(strong)",
	st_zch_foe_assault = "Assault", st_zch_foe_commander = "Boss", st_zch_foe_chimera = "Chimera", st_zch_foe_dog = "Dog" }
game.translate_string = function(id) return tr[id] or id end
local mult = 1
zch_mcm = { get = function() return mult end }
load("zch_diag")
zch_fight.scaled_npcs = (function()
	local env = setmetatable({}, { __index = _G })
	setfenv(assert(loadfile(SCRIPTS .. "/zch_fight.script")), env)(); return env.scaled_npcs
end)()
zch_lair = (function()
	local env = setmetatable({}, { __index = _G })
	setfenv(assert(loadfile(SCRIPTS .. "/zch_lair.script")), env)(); return env
end)()
statuses = {}
local squad = { group = "farm", faction = "bandit", npcs = { { role = "assault" }, { role = "assault" }, { role = "commander" } } }
assert(M.hint(squad) == "T_farm\\nbandit, 3:\\nAssault x2\\nBoss", M.hint(squad))
mult = 2; assert(M.hint(squad):find("bandit, 5:\\nAssault x4", 1, true), M.hint(squad))
squad.garrison = true; assert(M.hint(squad):find("st_zch_map_garrison", 1, true))
mult = 1
local lair = { group = "lair", lair = true, waves = { { { section = "chimera_normal", count = 1 } },
	{ { section = "chimera_normal", count = 1 }, { section = "chimera_strong", count = 2 }, { section = "dog_weak", count = 1 } } } }
assert(M.hint(lair) == "T_lair\\nW1: Chimera\\nW2: Chimera, Chimera (strong) x2, Dog", M.hint(lair))
statuses.farm = "cleared"; assert(M.hint(squad) == "T_farm")
-- прицел у метки под курсором; из нескольких — у ближайшей к курсору; закрытый КПК — прячется
statuses, encs = {}, { encs[1], encs[2] }
assert(M.refresh() == 2)
local statics, cursor, created = {}, { x = 0, y = 0 }, 0
function GetCursorPosition() return cursor end
function Frect()
	return { is_frect = true, set = function(s, x1, y1, x2, y2) s.x1, s.y1, s.x2, s.y2 = x1, y1, x2, y2; return s end }
end
function CScriptXmlInit()
	return { ParseFile = function(_, f) assert(f == "zch_map_aim.xml") end, InitStatic = function(_, node, parent)
		assert(node == "aim"); created = created + 1
		parent.child = { shown = true, SetWindowName = function(s, n) s.name = n end, Enable = function(s, e) s.enabled = e end,
			SetWndRect = function(s, r) s.rect = r end, SetTextureRect = function(s, r) s.tex = r end,
			Show = function(s, v) s.shown = v end, cast_Static = function(s) return s end }
		return parent.child
	end }
end
level.map_get_object_spot_static = function(id, spot)
	assert(spots[id][spot], "static of a live spot")
	statics[id] = statics[id] or { over = false, x = id, IsCursorOverWindow = function(s) return s.over end,
		GetWidth = function() return 48 end, GetHeight = function() return 48 end,
		FindChild = function(s, n) return s.child and s.child.name == n and s.child or nil end,
		-- как в движке: пишет в переданный Frect, без него — ошибка
		GetAbsoluteRect = function(s, r) assert(r and r.is_frect, "GetAbsoluteRect needs a Frect"); r.x1, r.x2, r.y1, r.y2 = s.x, s.x + 2, 0, 2 end }
	return statics[id]
end
local function tick(ms) now = now + ms; callbacks.actor_on_update() end
tick(10); assert(not statics[101], "PDA closed - nothing to do")
pda_shown = true
tick(10); assert(created == 0)
statics[101].over = true
tick(10)
local aim = statics[101].child
assert(created == 1 and aim.shown and aim.enabled == false and aim.tex.x1 == 0 and aim.tex.y1 == 0, "first frame, red")
assert(aim.rect.x1 == -24 and aim.rect.y1 == -28 and aim.rect.x2 == 72 and aim.rect.y2 == 68)
tick(100); assert(aim.tex.x1 == 5 * 128, aim.tex.x1)
tick(400); assert(aim.tex.x1 >= 8 * 128 or aim.tex.y1 == 128, "breathing")
for ms = 0, 5000, 7 do local f = M.aim_frame(ms); assert(f >= 0 and f < M.AIM_ENTRY + M.AIM_LOOP) end
statics[102].over, cursor.x = true, 103
tick(10); assert(statics[102].child.shown and created == 2, "the nearest one")
tick(1000); assert(not aim.shown, "the other one is gone")
pda_shown = false
tick(10); tick(1000); assert(not statics[102].child.shown, "PDA closed - hidden")
-- загрузка с КПК в руках: у меток из сейва прицел есть сразу, без пересоздания
M = load("zch_map")
pda_shown = true; statics = {}
assert(M.refresh() == 0 and M.pending)
M.update_hover(); statics[101].over = true; M.update_hover()
assert(statics[101].child.shown, "spots of the save are watched")
pda_shown = false
-- текстура прицела описана
local f = assert(io.open((SCRIPTS:gsub("scripts$", "configs/ui/textures_descr/ui_zch.xml")))); local xml = f:read("*a"); f:close()
assert(xml:find('id="ui_zch_aim" x="0" y="0" width="128" height="128"', 1, true) and not xml:find("_hover", 1, true))
for _, l in ipairs(logged) do assert(not l:find("hover is off"), l) end
-- оборона: свой значок и слова меню, в подсказке волны
encs[#encs + 1] = { group = "post", difficulty = 4, smart = "s_post", defense = true, faction = "army", wave_total = 2 }; ids.s_post = 104
zch_mcm = { get = function() return 1 end }; zch_diag = { foe_name = function(r) return r.role end }
zch_defense = { wave_npcs = function(_, k) return k == 1 and { { role = "a" }, { role = "a" } } or { { role = "c" } } end }
task, fight, statuses, active, pda_shown = nil, nil, {}, true, false; M.refresh()
local h = spots[104]["zch_enc_defense_4_location"]
assert(h and h:find("st_zch_map_defense", 1, true) and M.KINDS[4] == "defense", tostring(h))
now = now + 5000; menu(104); assert(items[1] == "st_zch_map_def_land - 800 RU", items[1])
task = { group = "post", stage = "portal" }; now = now + 500; menu(104); assert(items[1] == "st_zch_map_def_cancel")
fight = { group = "post" }; now = now + 500; menu(104); assert(items[1] == "st_zch_map_def_in_fight")
print("ALL OK")
