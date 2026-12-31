-- Тест zch_task: сейв с порталом на убранный бой. Запуск: lua5.1 tests/zch_task_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local state, callbacks, closed, dropped, failed = {}, {}, nil, 0, 0
zch_main = { state = function() return state end, is_active = function() return true end, log = function() end }
zch_encounters = { get = function(g) return g == "ros_tunnel" and { group = g } or nil end }
zch_portal = { close = function(why) closed = why end, on_enter = function() end }
zch_challenges = { drop = function() dropped = dropped + 1 end }
zch_modifiers = { drop = function() dropped = dropped + 1 end }
task_functor = {}
task_manager = { get_task_manager = function() return { task_info = { zch_clear_task = {} },
	set_task_failed = function() failed = failed + 1 end } end }
function RegisterScriptCallback(n, f) callbacks[n] = f end
local env = setmetatable({}, { __index = _G }); zch_task = env
setfenv(assert(loadfile(SCRIPTS .. "/zch_task.script")), env)(); env.on_game_start()
local load_save = callbacks.actor_on_first_update
load_save(); assert(closed == nil, "no task")
state.task = { group = "ros_tunnel", stage = "portal" }; load_save(); assert(closed == nil and state.task, "known encounter stays")
state.task = { group = "ros_pass", stage = "portal" }; load_save()
assert(closed and state.task == nil and failed == 1 and dropped == 2, "gone encounter is dropped")
-- ходки за лутом убраны: портал к трупам из старого сейва закрыт, портал от трупов домой — нет
local open = { kind = "loot" }; zch_portal.current = function() return open end
closed = nil; state.loot_trip = { group = "atp" }; load_save(); assert(closed and not state.loot_trip)
closed, open = nil, { kind = "loot_back" }; state.loot_trip = { group = "atp" }; load_save(); assert(not closed and not state.loot_trip)
-- последний враг убит: сообщение и звук КПК; без задания — тишина
local news, sound = 0, nil
AC_ID, xr_sound, game = 0, { set_sound_play = function(_, s) sound = s end }, { translate_string = function(s) return s end }
db = { actor = { give_game_news = function(_, c, x) news = news + 1; assert(c == "st_zch_done_caption" and x == "st_zch_done_text") end } }
local info = { get_icon_name = function() return "i" end }
task_manager.get_task_manager = function() return { task_info = { zch_clear_task = info } } end
state.task = nil; assert(not env.announce_cleared() and news == 0)
state.task = { group = "ros_tunnel", stage = "back" }; assert(env.announce_cleared() and news == 1 and sound == "pda_task")
print("ALL OK")
