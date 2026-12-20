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
-- меню F8: без build.ltx — разработка (вкл.); release = true — выкл., пока не включат в MCM
assert(M.build_info().release == false and M.dev_menu() == true, "dev build: F8 on")
env.build = nil
local release_ini = { r_string_ex = function(_, s, k) if k == "release" then return "true" end if k == "version" then return "1.0" end end }
local B = setmetatable({ ini_file = function() return release_ini end }, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_mcm.script")), B)()
assert(B.build_info().release == true and B.build_info().version == "1.0" and B.dev_menu() == false, "release: F8 off")
B.ui_mcm = { get = function(k) if k == "zch/dev_menu" then return true end end }
assert(B.dev_menu() == true, "release: F8 on from MCM")
local found
for _, opt in ipairs(B.on_mcm_load().gr) do if opt.id == "dev_menu" then found = opt end end
assert(found and found.def == false, "MCM default off in release")
print("ALL OK")
