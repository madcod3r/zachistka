-- zch_keys: приближение на Shift при прицеливании, осмотр оружия. Запуск: lua5.1 tests/zch_keys_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logged, later = {}, {}
CreateTimeEvent = function(_, id, _, fn) later[id] = fn end
get_console_cmd = function(_, n) return n == "fov" and 70 or 0.58 end
local scoped = false
local cbs, active, opts, zoomed, state, free, moved = {}, true, { shift_zoom = true, inspect_key = 45 }, false, 0, true, nil
zch_main = { is_active = function() return active end, log = function(m, ...) logged[#logged + 1] = string.format(m, ...); assert(m:sub(1, 1) ~= "!", logged[#logged]) end }
zch_mcm = { get = function(k) return opts[k] end }
RegisterScriptCallback = function(n, fn) cbs[n] = fn end
key_bindings = { kSPRINT_TOGGLE = 7 }
IsWeapon = function(o) return o.gun end
local gun = { gun = true, cast_Weapon = function() return { IsZoomed = function() return zoomed end, IsScopeAttached = function() return scoped end, GetZoomType = function() return 0 end } end,
	get_state = function() return state end, section = function() return "wpn_ak" end, switch_state = function(_, s) moved = s end }
local item = gun
db = { actor = { alive = function() return true end, active_item = function() return item end } }
actor_menu = { is_hud_free = function() return free end }; game = { hud_motion_allowed = function() return true end }
-- мод приближения: своё состояние, слышит только события (как в игре: видимая по имени копия — не та, что работает)
local Z = { zoom = false }
Free_ZoomV2_mcm = {}
ui_mcm = { get = function(k) return Z[k] end }
SendScriptCallback = function(n, k)
	assert(k == 341)
	if state == 7 then return end
	if n == "on_key_press" then Z.zoom = true elseif n == "on_key_release" then Z.zoom = false end
end
local K = setmetatable({}, { __index = _G }); setfenv(assert(loadfile(SCRIPTS .. "/zch_keys.script")), K)(); K.on_game_start()
local function key(n, bind) local fl = { ret_value = true }; cbs[n](42, bind or 7, false, fl); return fl.ret_value end
local function up() cbs.actor_on_update() end
-- не целится — бег
assert(key("on_before_key_press") and key("on_before_key_hold") and not Z.zoom)
-- целится — приближение вместо бега, пока зажат
zoomed = true; assert(key("on_before_key_press", 8) and not key("on_before_key_press") and Z.zoom and not key("on_before_key_hold"))
up(); assert(Z.zoom and later.zoom_pressed() and logged[#logged] == "zoom Shift pressed: fov=70.0 hud_fov=0.580", logged[#logged])
assert(key("on_before_key_release")); up(); assert(not Z.zoom and key("on_before_key_hold") and later.zoom_released)
-- перестал целиться с зажатым Shift — приближение снято, бег снова доступен
key("on_before_key_press"); zoomed = false; up(); assert(not Z.zoom and key("on_before_key_hold"))
-- перезарядка: отпустил во время неё — снимется сразу после; нажатие во время неё уходит игре
zoomed = true; key("on_before_key_press"); state = 7; key("on_before_key_release"); up(); up(); assert(Z.zoom)
state = 0; up(); assert(not Z.zoom); state = 7; assert(key("on_before_key_press") and not Z.zoom); state = 0
-- перезарядка сбила прицеливание, Shift ещё зажат
key("on_before_key_press"); state = 7; zoomed = false; up(); state = 0; up(); assert(not Z.zoom); zoomed = true
-- оптика, выключено, переключатель, вне режима, нет мода — Shift уходит игре
scoped = true; assert(key("on_before_key_press")); scoped = false
opts.shift_zoom = false; assert(key("on_before_key_press")); opts.shift_zoom = true
Z["free_zoom/freezoom_toggleable"] = true; assert(key("on_before_key_press")); Z["free_zoom/freezoom_toggleable"] = nil
active = false; assert(key("on_before_key_press")); active = true
local mod = Free_ZoomV2_mcm; Free_ZoomV2_mcm = nil; assert(key("on_before_key_press")); Free_ZoomV2_mcm = mod
-- боковая кнопка зажата — Shift ей не мешает
cbs.on_before_key_press(341, nil, false, {}); Z.zoom = true
assert(key("on_before_key_press")); key("on_before_key_release"); up(); assert(Z.zoom)
cbs.on_before_key_release(341, nil); Z.zoom = false; assert(not key("on_before_key_press")); key("on_before_key_release"); up()
-- осмотр
zoomed = false; cbs.on_key_press(44); assert(moved == nil); cbs.on_key_press(45); assert(moved == 4)
moved = nil; state = 5; cbs.on_key_press(45); state = 0; zoomed = true; cbs.on_key_press(45); zoomed = false
free = false; cbs.on_key_press(45); free = true; item = { gun = false }; cbs.on_key_press(45); item = nil; cbs.on_key_press(45); assert(moved == nil)
print("ALL OK")
