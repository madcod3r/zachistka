-- zch_workbench: переносной верстак HF в хайдауте. Запуск: lua5.1 tests/zch_workbench_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local V = {}; V.__index = V
function vector() return setmetatable({ x = 0, y = 0, z = 0 }, V) end
function V:set(x, y, z) self.x, self.y, self.z = x, y, z; return self end
local logs = {}
local mstate = {}
zch_main = { log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, state = function() return mstate end }
zch_travel = { format_point = function(p) return p.x .. "," .. p.z end }
ini_sys = { r_string_ex = function(_, s, k) return s == "placeable_workshop" and k == "item_section" and "workshop_item" or nil end }
local carried
db = { actor = { object = function(_, sec) return carried == sec and {} or nil end } }
local gs = {}
alife_storage_manager = { get_state = function() return gs end }
-- сервер: объекты с уровнем по game vertex (1 — Свалка, 2 — Кордон)
local objects, teleported = {}, {}
local function obj(id, sec, gv, parent) objects[id] = { id = id, sec = sec, m_game_vertex_id = gv, parent_id = parent or 65535,
	section_name = function(self) return self.sec end,
	can_switch_online = function() return true end, can_switch_offline = function() return true end,
	switch_offline = function(self) self.online = false end } end
local switch = {}
function alife() return {
	object = function(_, id) return objects[id] end,
	level_name = function(_, lid) return lid == 1 and "l02_garbage" or "l01_escape" end,
	teleport_object = function(_, id, gvid, lvid, pos) teleported[id] = pos end,
	set_switch_online = function(_, id, v) switch[id] = switch[id] or {}; switch[id].on = v end,
	set_switch_offline = function(_, id, v) switch[id] = switch[id] or {}; switch[id].off = v end,
} end
function game_graph() return { vertex = function(_, gv) return { level_id = function() return gv end } end } end
function alife_object(id) return objects[id] end
level = { name = function() return "l02_garbage" end }
local created = {}
placeable_furniture = { create_object = function(sec, pos, rot, lvid, gvid) created[#created + 1] = { sec = sec, pos = pos, yaw = rot.y }; return 900 end }

local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_workbench.script")), env)()
local W = env
local P = { x = 10, y = 1, z = 20, yaw = 1.5, lvid = 5, gvid = 1 }

-- нигде нет — новый в точке
assert(W.ensure(P) == "created" and #created == 1 and created[1].sec == "placeable_workshop" and created[1].pos.x == 10 and created[1].yaw == 1.5)
-- игрок несёт с собой — ничего
carried = "workshop_item"; assert(W.ensure(P) == "carried" and #created == 1); carried = nil
-- уже стоит на этом уровне — ничего
obj(10, "placeable_workshop", 1); assert(W.ensure(P) == "here" and next(teleported) == nil)
objects[10] = nil
-- в инвентаре NPC/ящика (есть родитель) — не считается поставленным
obj(11, "placeable_workshop", 2, 77); assert(W.ensure(P) == "created" and #created == 2); objects[11] = nil
-- стоит на прошлом уровне — переносится вместе со скрытым ящиком (на 50 м ниже)
obj(12, "placeable_workshop", 2); obj(13, "workshop_stash", 2)
gs.workshop_stashes = { [12] = 13 }
local released = {}
function alife_release(se) released[se.id] = true; objects[se.id] = nil end
hf_obj_manager = { delete_data = function(id) released["hf" .. id] = true end }
-- мебель HF переносом не двигается (кости модели в мировых координатах): старый удаляется, новый
-- ставится в точку, хранилище переходит к новому и переносится под него
assert(W.ensure(P) == "moved" and released[12] and released.hf12 and #created == 3 and created[3].pos.x == 10)
assert(teleported[12] == nil and teleported[13].y == 1 - 50, "stash moved under the new workbench")
assert(gs.workshop_stashes[900] == 13 and gs.workshop_stashes[12] == nil, "stash belongs to the new workbench")
-- F8 «Верстак сюда», а старый ещё в прошлой зоне: переезжает он, с вещами, пустой новый не создаётся
objects[13].m_game_vertex_id = 1
obj(14, "placeable_workshop", 2); gs.workshop_stashes = { [14] = 13 }
assert(W.place_at(P) == 900 and released[14] and gs.workshop_stashes[900] == 13)
-- верстак стоит и здесь, и в прошлой зоне (сейв Бара 2026-12-29): вещи старого — здешнему, если тот пуст
local function both(mine)
	obj(20, "placeable_workshop", 1); objects[20].position = vector():set(3, 1, 4); objects[20].m_level_vertex_id = 7
	obj(21, "placeable_workshop", 2); obj(22, "workshop_stash", 2); obj(23, "wpn_pm", 2, 22)
	gs.workshop_stashes = { [21] = 22, [20] = mine }; released = {}
end
both(nil); local made = #created
assert(W.ensure(P) == "here" and released[21] and not released[20] and #created == made)
assert(gs.workshop_stashes[20] == 22 and gs.workshop_stashes[21] == nil and teleported[22].x == 3)
-- здешний открывали, но он пуст: его пустое хранилище убирается
both(24); obj(24, "workshop_stash", 1)
W.ensure(P); assert(released[24] and not released[22] and gs.workshop_stashes[20] == 22)
-- вещи в обоих: старый встаёт рядом, ничего не пропадает
both(24); obj(24, "workshop_stash", 1); obj(25, "wpn_pm", 1, 24)
W.ensure(P); assert(#created == made + 1 and created[#created].pos.x == 4 and not released[24] and not released[22])
assert(gs.workshop_stashes[20] == 24 and gs.workshop_stashes[900] == 22)
for id = 20, 25 do objects[id] = nil end
gs.workshop_stashes = {}
-- без точки — ничего не ломается
assert(W.ensure(nil) == nil)
-- без Hideout Furniture — без вылета
placeable_furniture = nil; assert(W.ensure(P) == nil)
-- место, куда поставил игрок, пишется в лог в формате точки
placeable_furniture = { create_object = function() return 901 end }
db.actor.level_vertex_id = function() return 11 end
db.actor.game_vertex_id = function() return 12 end
assert(W.watch_placement() and not W.watch_placement(), "patched once")
placeable_furniture.create_object("placeable_workshop", vector():set(1.5, 2, 3), vector():set(0, 0.5, 0))
assert(logs[#logs]:find("placed by the player at 1.50, 2.00, 3.00, 0.500, 11, 12, l02_garbage", 1, true), logs[#logs])
local n = #logs; placeable_furniture.create_object("placeable_chair", vector():set(1, 1, 1)); assert(#logs == n, "other furniture is not logged")
-- крафт скрыт, наборы инструментов вместо него открывают улучшения; вне режима — как в GAMMA
local shown, tab = true, nil
local win = { btn_tab_craft = { Show = function(_, v) shown = v end }, OnButton_upgrade = function() tab = "upgrade" end, OnButton_craft = function() tab = "craft" end }
ui_workshop = { get_workshop_ui = function() return win end }
local was = zch_main.is_active; local on = false; zch_main.is_active = function() return on end
assert(W.hide_craft() and not W.hide_craft()); ui_workshop.get_workshop_ui(); win:OnButton_craft(); assert(shown and tab == "craft")
on = true; assert(ui_workshop.get_workshop_ui() == win); win:OnButton_craft(); assert(not shown and tab == "upgrade"); zch_main.is_active = was
print("ALL OK")
