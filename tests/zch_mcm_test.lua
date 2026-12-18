-- Тест zch_mcm: клавиша окна «Энкаунтеры». Запуск: lua5.1 tests/zch_mcm_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
DIK_keys = { DIK_F7 = 65 }
local env = setmetatable({}, { __index = _G }); zch_mcm = env
setfenv(assert(loadfile(SCRIPTS .. "/zch_mcm.script")), env)()
local M = env
assert(M.defaults.key_encounters == 65 and M.get("key_encounters") == 65, "default F7 without MCM")

local registered, opened, msgs = {}, 0, {}
function RegisterScriptCallback(name, fn) registered[name] = fn end
local present, active, alive, mode, fight, busy = true, true, true, 0, nil, false
level = { present = function() return present end }
db = { actor = { alive = function() return alive end } }
actor_menu = { get_last_mode = function() return mode end, set_msg = function(_, t) msgs[#msgs + 1] = t end }
game = { translate_string = function(s) return s end }
zch_main = { is_active = function() return active end, set_debug = function() end }
zch_fight = { current = function() return fight end }
zch_travel = { is_busy = function() return busy end }
zch_ui = { open = function() opened = opened + 1 end }
M.on_game_start()
local press = registered.on_key_press

press(64); assert(opened == 0, "other key")
press(65); assert(opened == 1, "opens")
mode = 1; press(65); assert(opened == 1 and #msgs == 0, "menu open -> silent"); mode = 0
fight = { group = "x" }; press(65); assert(opened == 1 and msgs[1] == "st_zch_key_fight", "fight -> message"); fight = nil
busy = true; press(65); assert(opened == 1 and #msgs == 1, "travel -> silent"); busy = false
active = false; press(65); assert(opened == 1, "mode off"); active = true
present = false; press(65); assert(opened == 1, "no level"); present = true
press(65); assert(opened == 2)
print("ALL OK")
