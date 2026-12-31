-- zch_keys: приближение на Shift при прицеливании, осмотр оружия. Запуск: lua5.1 tests/zch_keys_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logged, now = {}, 0
time_global = function() return now end
local con = { fov = 70, hud_fov = 0.58, mouse_sens = 0.2 }
get_console_cmd = function(_, n) return con[n] end
exec_console_cmd = function(c) local n, v = c:match("^(%S+) (%S+)$"); con[n] = tonumber(v) end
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
local mcm, saved = { ["free_zoom/key_bind_toggle"] = 341, ["free_zoom/free_zoom_mult"] = 0.5 }, {}
ui_mcm = { get = function(k) return mcm[k] end, set = function(k, v) mcm[k] = v end }
axr_main = { config = { r_value = function(_, _, k) return saved[k] end, w_value = function(_, _, k, v) saved[k] = v end, save = function() end } }
local K = setmetatable({}, { __index = _G }); setfenv(assert(loadfile(SCRIPTS .. "/zch_keys.script")), K)(); K.on_game_start()
local function key(n, bind) local fl = { ret_value = true }; cbs[n](42, bind or 7, false, fl); return fl.ret_value end
local function up() cbs.actor_on_update() end
local function near() return con.fov == 35 and con.hud_fov == 0.29 and con.mouse_sens == 0.1 end
local function rest() return con.fov == 70 and con.hud_fov == 0.58 and con.mouse_sens == 0.2 end
-- не целится — бег
assert(key("on_before_key_press") and key("on_before_key_hold") and rest())
-- целится — приближение вместо бега, пока зажат
zoomed = true; assert(key("on_before_key_press", 8) and not key("on_before_key_press") and near() and not key("on_before_key_hold"))
assert(not key("on_before_key_press")); up(); assert(near() and logged[#logged] == "zoom on: fov=35.0 hud_fov=0.290", logged[#logged])
assert(key("on_before_key_release") and rest() and key("on_before_key_hold"))
-- перестал целиться с зажатым Shift — приближение снято, бег снова доступен; чужой размер ствола не трогаем
key("on_before_key_press"); zoomed = false; con.hud_fov = 0.6; up(); assert(con.fov == 70 and con.hud_fov == 0.6 and key("on_before_key_hold"))
con.hud_fov = 0.58; now = 4000; up(); con.fov = 35; up(); assert(con.fov == 35, "not watching any more"); con.fov = 70
-- перезарядка снимает сразу; вернул кто-то другой, пока она идёт и чуть позже, — снимаем снова; нажатие во время неё уходит игре
zoomed = true; key("on_before_key_press"); state = 7; up(); assert(rest() and key("on_before_key_press"))
now = 20000; con.fov, con.hud_fov = 35, 0.29; up(); assert(rest() and logged[#logged]:find("came back, removed (reload)", 1, true))
state = 0; now = 21000; con.hud_fov = 0.29; up(); assert(rest())
-- нажал, пока прошлое приближение ещё не снялось: дважды не приближаем
con.fov = 35; key("on_before_key_press"); assert(near()); key("on_before_key_release"); assert(rest())
-- смерть и выход
key("on_before_key_press"); cbs.actor_on_before_death(); assert(rest()); key("on_before_key_press"); cbs.actor_on_net_destroy(); assert(rest())
-- оптика, выключено, вне режима — Shift уходит игре
scoped = true; assert(key("on_before_key_press")); scoped = false
opts.shift_zoom = false; assert(key("on_before_key_press")); opts.shift_zoom = true
active = false; assert(key("on_before_key_press")); active = true; assert(rest())
-- боковая кнопка: снята один раз, в этот запуск нажатие ещё и не пускаем; назначил игрок сам — не трогаем
local function side() local fl = { ret_value = true }; cbs.on_before_key_press(341, nil, false, fl); return fl.ret_value end
assert(side()); cbs.on_game_load(); assert(mcm["free_zoom/key_bind_toggle"] == -1 and not side())
mcm["free_zoom/key_bind_toggle"] = 341; cbs.on_game_load(); assert(mcm["free_zoom/key_bind_toggle"] == 341)
-- осмотр
zoomed = false; cbs.on_key_press(44); assert(moved == nil); cbs.on_key_press(45); assert(moved == 4)
moved = nil; state = 5; cbs.on_key_press(45); state = 0; zoomed = true; cbs.on_key_press(45); zoomed = false
free = false; cbs.on_key_press(45); free = true; item = { gun = false }; cbs.on_key_press(45); item = nil; cbs.on_key_press(45); assert(moved == nil)
print("ALL OK")
