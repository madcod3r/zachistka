-- Тест zch_relocate (этап 4, шаги 4.2-4.3): открытие зоны, проверки, переезд, прибытие. Запуск: lua5.1 tests/zch_relocate_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local state = { hideout = {} }
local logged, news, saves = {}, {}, {}
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end
zch_main = { is_active = function() return true end, state = function() return state end,
	log = function(f, ...) logged[#logged + 1] = string.format(f, ...) end }
game = { translate_string = function(id) return id end }
local cleared, zone, fight, busy, task, ready = false, "cordon", nil, false, nil, false
local level_now, changed, travelled = "l01_escape", nil, nil
zch_encounters = {
	current_zone = function() return zone end,
	next_zone = function() return zone == "cordon" and "garbage" or nil end,
	all_cleared = function() return cleared end,
	is_closed_zone = function() return closed end,
	hideout_of = function(z) return z == "garbage" and { smart = "gar_smart_terrain_3_5" } or nil end,
	set_zone = function(z) zone = z; state.hideout = nil end,
	undo_zone = function(z) zone = z; undone = z; return true end,
	hideout = function() return { trader = "zch_hideout_trader" } end,
}
function get_story_object_id(sid) return sid == "zch_hideout_trader" and 500 or nil end
zch_fight = { current = function() return fight end }
zch_task = { current = function() return task end }
zch_travel = { is_busy = function() return busy end,
	smart_point = function(n) return n == "gar_smart_terrain_3_5" and { x = 1, y = 2, z = 3, lvid = 4, gvid = 5, level = "l02_garbage" } end,
	change_level = function(t) changed = t; return true end,
	travel = function(p, done) travelled = p; done() end }
zch_hideout = { is_ready = function() return ready end }
local portal_spot = { x = 9, level = "l02_garbage" }   -- портал хайдаута; nil - нет -> к торговцу
zch_portal = { hideout_point = function() return portal_spot end }
local spawn_spot = { x = 5, level = "l02_garbage" }
zch_start = { spawn_point = function() return spawn_spot end }
zch_saves = { autosave = function(r) saves[#saves + 1] = r end }
local trips_dropped
zch_loot_trips = { drop = function(r) trips_dropped = r end }
local spots = {}
level = { name = function() return level_now end,
	map_has_object_spot = function(id, t) return spots[id .. t] and 1 or 0 end,
	map_add_object_spot_ser = function(id, t, hint) spots[id .. t] = hint end,
	map_remove_object_spot = function(id, t) spots[id .. t] = nil end }
db = { actor = { give_game_news = function(_, title, t) news[#news + 1] = t end } }
local callbacks = {}
function RegisterScriptCallback(n, f) callbacks[n] = f end
local now = 0
function time_global() return now end
local function tick() now = now + 1001; callbacks.actor_on_update() end

local env = setmetatable({}, { __index = _G }); zch_relocate = env
setfenv(assert(loadfile(ROOT .. "/mod/gamedata/scripts/zch_relocate.script")), env)(); env.on_game_start()
local R = zch_relocate

-- 1. зона не зачищена: метки нет, переезд закрыт (кроме отладки)
tick(); assert(spots["500" .. R.SPOT] == nil and #news == 0)
assert(R.start() == "st_zch_relocate_locked")
-- 2. всё зачищено: метка на торговце хайдаута и новость — один раз
cleared = true
tick(); assert(spots["500" .. R.SPOT] and #news == 1 and news[1] == "st_zch_relocate_opened")
assert(R.is_exit(500) and not R.is_exit(501))
tick(); assert(#news == 1, "news once per zone")
-- зону сбросили: метка пропадает (не под открытым КПК), зачистили снова — вернулась
local pda_shown = true; zch_map = { pda_open = function() return pda_shown end }
cleared = false; tick(); assert(spots["500" .. R.SPOT], "not under the open PDA")
pda_shown = false; tick(); assert(not spots["500" .. R.SPOT] and not R.is_exit(500))
cleared = true; tick(); assert(R.is_exit(500) and #news == 1)
-- 3. бой / портал / перенос — нельзя
fight = {}; assert(R.start() == "st_zch_key_fight"); fight = nil
task = { stage = "portal" }; assert(R.start() == "st_zch_relocate_portal"); task = { stage = "back" }
busy = true; assert(R.start() == "st_zch_pda_busy"); busy = false
-- 4. переезд: зона сменилась до перехода, метка снята, переход к смарту хайдаута Свалки
assert(R.start() == nil and zone == "garbage" and changed.level == "l02_garbage")
assert(state.relocating.to == "garbage" and spots["500" .. R.SPOT] == nil and log_has("relocate: cordon -> garbage"))
assert(R.start() == "st_zch_relocate_last", "garbage is the last zone")
-- 5. после перехода: ждём хайдаут, затем к порталу, новость и автосейв
level_now = "l02_garbage"
tick(); assert(state.relocating and not travelled, "hideout not ready - wait")
ready = true
tick(); assert(travelled.x == 9 and state.relocating == nil and saves[1] == "relocate", "arrive at the hideout portal")
assert(news[#news] == "st_zch_relocate_done" and log_has("relocate: arrived in garbage"))
-- 6. отладка: start(true) без «всё зачищено»
zone, cleared, state.hideout = "cordon", false, { boxes = { 600 } }
changed = nil
assert(R.start(true) == nil and changed and log_has("forced"))
-- 7. переход не случился (игрок так и остался на Кордоне): через STUCK_SEC проверок — откат, без залипания
level_now = "l01_escape"
for _ = 1, 24 do tick() end
assert(state.relocating, "still waiting")
tick(); assert(state.relocating == nil and undone == "cordon" and news[#news] == "st_zch_relocate_failed")
-- 8. change_level отказал сразу — откат тут же
zch_travel.change_level = function() return false end
undone = nil
assert(R.start(true) == "st_zch_relocate_failed" and state.relocating == nil and undone == "cordon")
-- 9. места портала нет — прибытие к торговцу
zch_travel.change_level = function(t) changed = t; return true end
zone, state.hideout, portal_spot, travelled = "cordon", { boxes = { 700 } }, nil, nil
assert(R.start(true) == nil)
level_now = "l02_garbage"
tick(); assert(travelled and travelled.x == 5 and state.relocating == nil, "fallback to the trader")
assert(trips_dropped == "relocate")
-- 10. диалог: торговец называет зону; окно закрывается до переезда, ждём, пока закроется
zone, cleared, changed = "cordon", true, nil
local texts = { st_zch_dlg_relocate_1 = "next: %s?", st_zch_zone_garbage = "Garbage" }
game.translate_string = function(id) return texts[id] or id end
assert(R.ask_text() == "next: Garbage?")
local talking, stopped, event = true, 0, nil
db.actor.is_talking = function() return talking end
db.actor.stop_talk = function() stopped = stopped + 1 end
local npc = { stop_talk = function() stopped = stopped + 1 end }
function CreateTimeEvent(_, _, _, f) event = f end
function ResetTimeEvent() end
R.dialog_go(db.actor, npc)
assert(stopped == 2 and changed == nil, "dialog closed at once")
assert(event() == false and changed == nil, "still open - wait")
talking = false
assert(event() == true and changed, "closed - go")
-- 11. забег в зоне, убранной из режима: через несколько секунд переезжает сам, но не из боя; сорвалось — не долбит
zone, cleared, changed, closed, level_now = "cordon", false, nil, true, "l01_escape"
callbacks.on_game_load(); fight = {}
for _ = 1, 10 do tick() end
assert(changed == nil, "not during a fight"); fight = nil
zch_travel.change_level = function() tries = (tries or 0) + 1; return false end
for _ = 1, 30 do tick() end
assert(tries == 1 and log_has("not in the mode any more"), "one try, then a pause")
zch_travel.change_level = function(t) changed = t; return true end
callbacks.on_game_load(); for _ = 1, 5 do tick() end
assert(changed == nil); tick(); assert(changed and zone == "garbage" and state.relocating)
print("ALL OK")
