-- zch_keys: приближение на Shift при прицеливании, осмотр оружия. Запуск: lua5.1 tests/zch_keys_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local cbs, active, opts, zoomed, state, free, moved = {}, true, { shift_zoom = true, inspect_key = 45 }, false, 0, true, nil
zch_main = { is_active = function() return active end, log = function(m, ...) error(string.format(m, ...)) end }
zch_mcm = { get = function(k) return opts[k] end }
RegisterScriptCallback = function(n, fn) cbs[n] = fn end
key_bindings = { kSPRINT_TOGGLE = 7 }
IsWeapon = function(o) return o.gun end
local gun = { gun = true, cast_Weapon = function() return { IsZoomed = function() return zoomed end } end,
	get_state = function() return state end, switch_state = function(_, s) moved = s end }
local item = gun
db = { actor = { alive = function() return true end, active_item = function() return item end } }
actor_menu = { is_hud_free = function() return free end }; game = { hud_motion_allowed = function() return true end }
local scoped, reloading, Z = false, false, nil
Z = { KEY_TOGGLE_ZOOM = 341, freezooming = false, freezoom_toggleable = false }
Z.on_key_press = function(k) assert(k == 341); if not (scoped or reloading) then Z.freezooming = true end end
Z.on_key_release = function(k) assert(k == 341); if not reloading then Z.freezooming = false end end
Free_ZoomV2_mcm = Z
local K = setmetatable({}, { __index = _G }); setfenv(assert(loadfile(SCRIPTS .. "/zch_keys.script")), K)(); K.on_game_start()
local function key(n, bind) local fl = { ret_value = true }; cbs[n](42, bind or 7, false, fl); return fl.ret_value end
-- не целится — бег
assert(key("on_before_key_press") and key("on_before_key_hold") and not Z.freezooming)
-- целится — приближение вместо бега, пока зажат
zoomed = true; assert(key("on_before_key_press", 8) and not key("on_before_key_press") and Z.freezooming and not key("on_before_key_hold"))
cbs.actor_on_update(); assert(Z.freezooming)
assert(key("on_before_key_release")); cbs.actor_on_update(); assert(not Z.freezooming and key("on_before_key_hold"))
-- перестал целиться с зажатым Shift — приближение снято, бег снова доступен
key("on_before_key_press"); zoomed = false; cbs.actor_on_update(); assert(not Z.freezooming and key("on_before_key_hold"))
-- отпустил во время перезарядки — снимется, когда мод позволит
zoomed = true; key("on_before_key_press"); reloading = true; key("on_before_key_release"); cbs.actor_on_update(); assert(Z.freezooming)
reloading = false; cbs.actor_on_update(); assert(not Z.freezooming)
-- оптика, боковая кнопка уже зажата, выключено, вне режима, нет мода — Shift уходит игре
scoped = true; assert(key("on_before_key_press")); scoped = false
Z.freezooming = true; assert(key("on_before_key_press")); Z.freezooming = false
opts.shift_zoom = false; assert(key("on_before_key_press")); opts.shift_zoom = true
active = false; assert(key("on_before_key_press")); active = true
Free_ZoomV2_mcm = nil; assert(key("on_before_key_press")); Free_ZoomV2_mcm = Z
-- осмотр
zoomed = false; cbs.on_key_press(44); assert(moved == nil); cbs.on_key_press(45); assert(moved == 4)
moved = nil; state = 5; cbs.on_key_press(45); state = 0; zoomed = true; cbs.on_key_press(45); zoomed = false
free = false; cbs.on_key_press(45); free = true; item = { gun = false }; cbs.on_key_press(45); item = nil; cbs.on_key_press(45); assert(moved == nil)
print("ALL OK")
