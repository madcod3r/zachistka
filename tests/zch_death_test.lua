-- Тест zch_death (шаг 1.9: откат после контакта = смерть). Запуск: lua5.1 tests/zch_death_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local calls = {}
local function rec(name) return function(...) calls[#calls + 1] = name; calls[name] = { ... }; return true end end
local active = true
local on_done
zch_main = { is_active = function() return active end, log = function() end }
zch_saves = { clear_contact = rec("clear_contact"), autosave = rec("autosave") }
local fight = { group = "atp" }
zch_fight = { current = function() return fight end, stop = rec("fight_stop") }
zch_task = { finish = rec("task_finish") }
local home = { x = 1, y = 2, z = 3 }
zch_portal = { close = rec("portal_close"), hideout_point = function() return home end }
zch_start = { read_config = function() return { keep = { "device_pda" }, kit = { { section = "wpn_pm", count = 1 } } } end,
	with_inventory = function(ids) return ids end }
zch_test = { clear_inventory = function(keep) calls.keep = keep; return 7 end,
	give_kit = function() return { 101, 102 } end, equip = rec("equip") }
zch_travel = { travel = function(p, cb) calls.travel = p; on_done = cb; return true end }
local timers = {}
function CreateTimeEvent(_, name, _, fn) timers[name] = fn end
actor_menu = { set_msg = function(_, t) calls.msg = t end }
game = { translate_string = function(s) return s end }

local env = setmetatable({}, { __index = _G }); zch_death = env
setfenv(assert(loadfile(SCRIPTS .. "/zch_death.script")), env)()

-- режим выключен — ничего
active = false
assert(zch_death.apply("x") == false and #calls == 0)
active = true

-- откат: метка снята, бой сброшен, задание провалено, портал закрыт, инвентарь -> комплект, в Убежище
zch_death.on_rollback({ encounter = "atp" })
assert(calls.clear_contact and calls.fight_stop and calls.task_finish[1] == "fail" and calls.portal_close)
assert(calls.keep[1] == "device_pda" and calls.msg == "st_zch_death" and calls.travel == home)
assert(calls.autosave == nil, "autosave after the move")
on_done()
assert(calls.autosave[1] == "death")
timers.equip(); assert(calls.equip[1][1] == 101)

-- без боя: stop не зовётся; без точки Убежища — автосейв на месте
calls = {}; fight = nil
zch_portal.hideout_point = function() return nil, "far" end
zch_death.apply("killed")
assert(not calls.fight_stop and calls.autosave[1] == "death" and calls.travel == nil)
print("ALL OK")
