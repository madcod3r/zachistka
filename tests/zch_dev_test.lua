-- zch_dev: подписи кнопок меню тестов (F8). Запуск: lua5.1 tests/zch_dev_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
ini_file = function() return { r_string_ex = function(_, sec, key) return sec == "dev" and key == "money_step" and "5000" or nil end } end
game = { translate_string = function(id) return id == "st_zch_dev_money" and "+%d RU" or id end }
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_dev.script")), env)()
-- у денег в подписи сумма шага, а не «%d»
assert(env.label("money") == "+5000 RU", env.label("money"))
assert(env.label("clear_zone") == "st_zch_dev_clear_zone", "other labels as is")
-- комплект «Теста Свалки» надевается после переезда, один раз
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
