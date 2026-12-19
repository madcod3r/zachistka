-- zch_dev: подписи кнопок меню тестов (F8). Запуск: lua5.1 tests/zch_dev_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
ini_file = function() return { r_string_ex = function(_, sec, key) return sec == "dev" and key == "money_step" and "5000" or nil end } end
local TR = { st_zch_dev_money = "+%d RU", st_zch_dev_jump = "Jump: %s" }
game = { translate_string = function(id) return TR[id] or id end }
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_dev.script")), env)()
-- у денег в подписи сумма шага, а не «%d»
assert(env.label("money") == "+5000 RU", env.label("money"))
assert(env.label("clear_zone") == "st_zch_dev_clear_zone", "other labels as is")
-- кнопки: прыжок в каждую зону из zones.ltx, затем остальные действия
env.zch_encounters = { zones = function() return { { name = "cordon" }, { name = "agroprom" } } end }
env.zch_relocate = { zone_title = function(z) return z == "agroprom" and "Agroprom" or z end }
local acts = env.actions()
assert(acts[1] == "zone:cordon" and acts[2] == "zone:agroprom" and acts[3] == "relocate_test", table.concat(acts, ","))
assert(acts[#acts] == "money" and #acts == 2 + #env.TAIL_ACTIONS)
assert(env.label("zone:agroprom") == "Jump: Agroprom", env.label("zone:agroprom"))
-- комплект «Прыжка» надевается после переезда, один раз
local state, events, equipped = { dev_equip = { 11, 12 } }, {}, nil
env.zch_main = { state = function() return state end, log = function() end }
env.zch_test = { equip = function(ids) equipped = ids end }
env.CreateTimeEvent = function(_, _, _, fn) events[#events + 1] = fn end
env.equip_pending()
assert(state.dev_equip == nil and #events == 1, "equip scheduled, pending cleared")
events[1]()
assert(equipped and equipped[2] == 12, "kit equipped")
env.equip_pending(); assert(#events == 1, "nothing pending - nothing scheduled")
print("ALL OK")
