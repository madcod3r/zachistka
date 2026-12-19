-- zch_dev: подписи кнопок меню тестов (F8). Запуск: lua5.1 tests/zch_dev_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
ini_file = function() return { r_string_ex = function(_, sec, key) return sec == "dev" and key == "money_step" and "5000" or nil end } end
game = { translate_string = function(id) return id == "st_zch_dev_money" and "+%d RU" or id end }
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_dev.script")), env)()
-- у денег в подписи сумма шага, а не «%d»
assert(env.label("money") == "+5000 RU", env.label("money"))
assert(env.label("clear_zone") == "st_zch_dev_clear_zone", "other labels as is")
print("ALL OK")
