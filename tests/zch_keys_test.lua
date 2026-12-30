-- zch_keys: осмотр оружия. Запуск: lua5.1 tests/zch_keys_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local cbs, active, zoomed, state, free, moved = {}, true, false, 0, true, nil
zch_main = { is_active = function() return active end, log = function(m, ...) error(string.format(m, ...)) end }
zch_mcm = { get = function(k) return k == "inspect_key" and 45 or nil end }
RegisterScriptCallback = function(n, fn) cbs[n] = fn end
IsWeapon = function(o) return o.gun end
local gun = { gun = true, cast_Weapon = function() return { IsZoomed = function() return zoomed end } end,
	get_state = function() return state end, switch_state = function(_, s) moved = s end }
local item = gun
db = { actor = { alive = function() return true end, active_item = function() return item end } }
actor_menu = { is_hud_free = function() return free end }; game = { hud_motion_allowed = function() return true end }
local K = setmetatable({}, { __index = _G }); setfenv(assert(loadfile(SCRIPTS .. "/zch_keys.script")), K)(); K.on_game_start()
assert(cbs.on_before_key_press == nil, "Shift is left to the game")
cbs.on_key_press(44); assert(moved == nil); cbs.on_key_press(45); assert(moved == 4); moved = nil
active = false; cbs.on_key_press(45); active = true
state = 5; cbs.on_key_press(45); state = 0; zoomed = true; cbs.on_key_press(45); zoomed = false
free = false; cbs.on_key_press(45); free = true; item = { gun = false }; cbs.on_key_press(45); item = nil; cbs.on_key_press(45); assert(moved == nil)
print("ALL OK")
