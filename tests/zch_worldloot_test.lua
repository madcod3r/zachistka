-- zch_worldloot: лут по миру убирается один раз за забег. Запуск: lua5.1 tests/zch_worldloot_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local CLS = { item = 1, art = 2, box = 3, npc = 4, phys = 5 }
function IsArtefact(_, c) return c == CLS.art end
function IsInvbox(_, c) return c == CLS.box end
ini_sys = { line_exist = function(_, sec, k)
	if sec == "placeable_workshop" then return k == "inv_weight" or k == "item_section" end
	return k == "inv_weight" and (sec == "medkit" or sec == "af_medusa" or sec == "wpn_ak74")
end }
local objects = {}
local function obj(id, sec, cls, parent) objects[id] = { id = id, sec = sec, cls = cls, parent_id = parent or 65535,
	section_name = function(self) return self.sec end, clsid = function(self) return self.cls end } end
obj(1, "medkit", CLS.item)                 -- на земле — убрать
obj(2, "wpn_ak74", CLS.item, 900)          -- у NPC — оставить
obj(3, "af_medusa", CLS.art)               -- артефакт — оставить
obj(4, "inventory_box", CLS.box)           -- тайник GAMMA — убрать
obj(5, "inventory_box", CLS.box)           -- скрытое хранилище мода (не тайник) — оставить
obj(6, "inventory_box", CLS.box)           -- хранилище верстака — оставить
obj(7, "inventory_box", CLS.box)           -- ящик режима — оставить
obj(8, "stalker", CLS.npc)
obj(9, "box_wood_01", CLS.phys)
obj(10, "placeable_workshop", CLS.item)    -- верстак HF хайдаута — оставить (прогон 2026-12-19)
function alife() return { object = function(_, id) return objects[id] end } end
local released, tm_released = {}, {}
function alife_release(se) released[se.id] = true; objects[se.id] = nil end
local tm_calls = {}
treasure_manager = { caches = { [4] = false, [6] = false, [7] = false }, release_stash_by_id = function(id) tm_released[id] = true end,
	create_random_stash = function() tm_calls[#tm_calls + 1] = "create"; return "id" end,
	set_random_stash = function() tm_calls[#tm_calls + 1] = "set"; return true end,
	try_spawn_treasure = function() tm_calls[#tm_calls + 1] = "spawn" end }
alife_storage_manager = { get_state = function() return { workshop_stashes = { [100] = 6 } } end }
local active, state = true, {}
zch_main = { is_active = function() return active end, state = function() return state end, log = function() end }
zch_stash = { tracked_ids = function() return { [7] = {} } end }
local cb = {}
local clock = 0
function time_global() return clock end
local function tick() clock = clock + 5000; cb.actor_on_update() end
function RegisterScriptCallback(n, f) cb[n] = f end
local orig_mgr = { spawn_items = function() return "loot" end }
xr_box = { get_box_manager = function() return orig_mgr end }
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_worldloot.script")), env)(); env.on_game_start()

active = false; cb.actor_on_first_update(); tick(); assert(not released[1], "mode off - nothing")
active = true; tick()
assert(released[1] and released[4] and tm_released[4], "ground item and GAMMA stash removed")
assert(treasure_manager.caches[4] == nil and treasure_manager.caches[6] == false, "released stash id forgotten by GAMMA")
for _, id in ipairs({ 2, 3, 5, 6, 7, 8, 9, 10 }) do assert(not released[id], "kept " .. id) end
assert(state.world_cleaned, "once per run")
obj(10, "medkit", CLS.item); tick(); cb.actor_on_first_update(); tick(); assert(not released[10], "later items are kept")
-- разбиваемые ящики: в режиме без лута, вне режима — как в GAMMA
assert(xr_box.get_box_manager():spawn_items() == nil)
active = false; assert(xr_box.get_box_manager():spawn_items() == "loot")
assert(env.patch_boxes() == false, "patched once")
-- тайники GAMMA (тайник с трупа, лут тайника в нашем ящике): в режиме ничего, вне режима — как было
active = true
assert(treasure_manager.create_random_stash() == nil and treasure_manager.set_random_stash() == nil)
treasure_manager.try_spawn_treasure({})
assert(#tm_calls == 0, "no GAMMA stashes in the mode")
active = false
assert(treasure_manager.create_random_stash() == "id" and treasure_manager.set_random_stash() == true)
treasure_manager.try_spawn_treasure({})
assert(table.concat(tm_calls, ",") == "create,set,spawn", table.concat(tm_calls, ","))
assert(env.patch_treasure() == false, "treasure patched once")
print("ALL OK")
