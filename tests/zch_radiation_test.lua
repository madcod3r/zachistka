-- Тест zch_radiation: поля радиации выключаются в режиме. Запуск: lua5.1 tests/zch_radiation_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logged = {}
local classes = { zone_radioactive_weak = "ZS_RADIO", zone_field_radioactive = "ZS_RADIO",
	zone_mine_gravitational = "ZS_MBALD", esc_smart_terrain_5_9 = "SMRTTRRN" }
local class_reads = 0
ini_sys = { r_string_ex = function(_, sec, key) assert(key == "class"); class_reads = class_reads + 1; return classes[sec] end }
local active, mcm = true, { no_radiation = true }
zch_main = { is_active = function() return active end, dbg = function() end,
	log = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end }
zch_mcm = { get = function(k) return mcm[k] end }
local callbacks = {}
function RegisterScriptCallback(name, fn) callbacks[name] = fn end
local now = 0
function time_global() return now end

local function zone(sec)
	local z = { sec = sec, off = 0 }
	function z:section() return self.sec end
	function z:disable_anomaly() self.off = self.off + 1 end
	return z
end
local rad1, rad2, grav, smart = zone("zone_radioactive_weak"), zone("zone_field_radioactive"),
	zone("zone_mine_gravitational"), zone("esc_smart_terrain_5_9")
db = { zone_by_name = { r1 = rad1, r2 = rad2, g = grav, s = smart } }

local env = setmetatable({}, { __index = _G }); zch_radiation = env
setfenv(assert(loadfile(SCRIPTS .. "/zch_radiation.script")), env)()
env.on_game_start()
local R = env

-- 1. только ZS_RADIO, кеш класса по секции
assert(R.sweep(db.zone_by_name) == 2)
assert(rad1.off == 1 and rad2.off == 1 and grav.off == 0 and smart.off == 0)
local reads = class_reads
-- 2. повторная проверка не трогает уже выключенные
assert(R.sweep(db.zone_by_name) == 0 and rad1.off == 1 and class_reads == reads)
-- 3. зона снова вышла в онлайн (новый объект с тем же именем) — выключается снова
local rad1b = zone("zone_radioactive_weak"); db.zone_by_name.r1 = rad1b
assert(R.sweep(db.zone_by_name) == 1 and rad1b.off == 1)
-- 4. ушла в офлайн и вернулась тем же объектом — тоже снова
db.zone_by_name.r2 = nil; R.sweep(db.zone_by_name); db.zone_by_name.r2 = rad2
assert(R.sweep(db.zone_by_name) == 1 and rad2.off == 2)

-- 5. колбэк: период, режим, MCM; после загрузки — заново
local rad3 = zone("zone_radioactive_weak"); db.zone_by_name.r3 = rad3
active = false; callbacks.actor_on_update()
assert(rad3.off == 0, "mode off -> nothing")
active = true; mcm.no_radiation = false; now = 5000; callbacks.actor_on_update()
assert(rad3.off == 0, "MCM off -> nothing")
mcm.no_radiation = true; now = 6000; callbacks.actor_on_update()
assert(rad3.off == 0, "period not passed")
now = 7000; callbacks.actor_on_update()
assert(rad3.off == 1 and logged[#logged] == "radiation: 1 field(s) off")
callbacks.on_game_load(); now = 7001; callbacks.actor_on_update()
assert(rad3.off == 2 and rad1b.off == 2, "after load all fields again")

print("ALL OK")
