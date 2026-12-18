-- Тест zch_mcm: значения по умолчанию без MCM, клавиши окна нет (энкаунтеры — в КПК).
-- Запуск: lua5.1 tests/zch_mcm_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local env = setmetatable({}, { __index = _G }); zch_mcm = env
setfenv(assert(loadfile(SCRIPTS .. "/zch_mcm.script")), env)()
local M = env
assert(M.get("challenge_min_hp") == 50 and M.get("charged_chance") == 15 and M.get("enemy_mult") == 1.0)
assert(M.defaults.key_encounters == nil and M.get("key_encounters") == nil, "no F8 key")
local registered = {}
function RegisterScriptCallback(name, fn) registered[name] = fn end
zch_main = { set_debug = function() end }
M.on_game_start()
assert(registered.on_key_press == nil, "no key handler")
for _, opt in ipairs(M.on_mcm_load().gr) do assert(opt.id ~= "key_encounters") end
print("ALL OK")
