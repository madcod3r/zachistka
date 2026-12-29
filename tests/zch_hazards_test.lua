-- Тест zch_hazards: поля радиации и аномалии у точек высадки. Запуск: lua5.1 tests/zch_hazards_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logged = {}
local classes = { zone_radioactive_weak = "ZS_RADIO", zone_field_radioactive = "ZS_RADIO",
	zone_mine_gravitational = "ZS_MBALD", esc_smart_terrain_5_9 = "SMRTTRRN", campfire = "Z_CPFIRE" }
local class_reads = 0
ini_sys = { r_string_ex = function(_, sec, key) assert(key == "class"); class_reads = class_reads + 1; return classes[sec] end }
clsid = { zone_campfire = "campfire_cls" }
function IsAnomaly(o) return o.anomaly end
local active, mcm = true, { no_radiation = true, anomaly_radius = 15 }
zch_main = { is_active = function() return active end, dbg = function() end,
	log = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end }
local bench
zch_workbench = { position = function() return bench end }
zch_mcm = { get = function(k) return mcm[k] end }
local infos = {}
function has_alife_info(i) return infos[i] == true end
function give_info(i) infos[i] = true end
local callbacks = {}
level = { name = function() return "l01_escape" end }
function RegisterScriptCallback(name, fn) callbacks[name] = fn end
local now = 0
function time_global() return now end

-- как в движке: сравнение двух game_object через == — ошибка
local game_object = { __eq = function() error("No such operator [__eq] defined in class [game_object]") end }
local function zone(sec, pos, anomaly, cls)
	local z = { sec = sec, off = 0, pos = pos or { x = 0, y = 0, z = 0 }, anomaly = anomaly, cls = cls or "zone" }
	function z:section() return self.sec end
	function z:position() return self.pos end
	function z:clsid() return self.cls end
	function z:id() return self.zid end
	function z:binded_object() return self.binder end
	function z:disable_anomaly() self.off = self.off + 1 end
	return setmetatable(z, game_object)
end
local function load_hazards()
	local env = setmetatable({}, { __index = _G }); zch_hazards = env
	setfenv(assert(loadfile(SCRIPTS .. "/zch_hazards.script")), env)()
	env.on_game_start()
	return env
end
local H = load_hazards()
local rules = { radiation = true, radius = 0, points = {} }

-- 1. радиация: только ZS_RADIO, кеш класса по секции, повтор не трогает выключенные
local rad1, rad2, grav, smart = zone("zone_radioactive_weak"), zone("zone_field_radioactive"),
	zone("zone_mine_gravitational", nil, true), zone("esc_smart_terrain_5_9")
local zones = { r1 = rad1, r2 = rad2, g = grav, s = smart }
local n = H.sweep(zones, rules)
assert(n.radiation == 2 and n.anomaly == 0 and rad1.off == 1 and grav.off == 0 and smart.off == 0)
local reads = class_reads
assert(H.sweep(zones, rules).radiation == 0 and rad1.off == 1 and class_reads == reads)
-- зона снова вышла в онлайн (новый объект) / ушла и вернулась тем же — выключается снова
local rad1b = zone("zone_radioactive_weak"); zones.r1 = rad1b
assert(H.sweep(zones, rules).radiation == 1 and rad1b.off == 1)
zones.r2 = nil; H.sweep(zones, rules); zones.r2 = rad2
assert(H.sweep(zones, rules).radiation == 1 and rad2.off == 2)
-- галочка снята — радиацию не трогаем
H = load_hazards()
local rad3 = zone("zone_radioactive_weak")
assert(H.sweep({ r = rad3 }, { radiation = false, radius = 0, points = {} }).radiation == 0 and rad3.off == 0)

-- 2. аномалии: только у точек, в радиусе; костры не трогаем
H = load_hazards()
local near = zone("zone_mine_gravitational", { x = 10, y = 0, z = 0 }, true)
local far = zone("zone_mine_gravitational", { x = 40, y = 0, z = 0 }, true)
local fire = zone("campfire", { x = 1, y = 0, z = 0 }, true, "campfire_cls")
local arules = { radiation = true, radius = 15, points = { { x = 0, y = 0, z = 0 } } }
n = H.sweep({ a = near, b = far, c = fire }, arules)
assert(n.anomaly == 1 and near.off == 1 and far.off == 0 and fire.off == 0)
-- Dynamic Anomalies включает аномалию обратно — гасим каждую проверку, его очередь и скриптовое действие тоже
local props = { [7] = { active = true, time_cooldown = 3000 } }
drx_da_main = { updated_anomaly_levels = { l01_escape = { anomalies_properties = props } } }
near.zid, near.binder, far.zid = 7, { radius_sqr = 81 }, 8
n = H.sweep({ a = near, b = far, c = fire }, arules)
assert(n.anomaly == 0 and near.off == 2 and far.off == 0 and fire.off == 0)
assert(props[7].active == false and props[7].time_cooldown > 1e8 and near.binder.radius_sqr == 0)
arules.radius = 0
local near2 = zone("zone_mine_gravitational", { x = 1, y = 0, z = 0 }, true)
assert(H.sweep({ d = near2 }, arules).anomaly == 0 and near2.off == 0, "radius 0 -> keep anomalies")

-- 3. точки: входы энкаунтеров, цель портала, высадка и посты боя; чужой уровень — нет
level = { name = function() return "l01_escape" end,
	vertex_position = function(lvid) return { x = lvid, y = 1, z = 2 } end }
local home = {}
zch_main.state = function() return home end
local hideout = {}
zch_encounters = { hideout = function() return hideout end, list = function() return { { entries = { { x = 1, y = 2, z = 3 }, { x = 4, y = 5, z = 6, level = "l02_garbage" } } } } end }
zch_portal = { current = function() return { target = { x = 7, y = 8, z = 9, level = "l01_escape" } } end }
zch_fight = { current = function() return { landing = { x = 10, y = 11, z = 12 }, posts = { 500 }, flank = { 600 } } end }
local pts = H.protected_points()
assert(#pts == 5, #pts)
assert(pts[1].x == 1 and pts[2].x == 7 and pts[3].x == 10 and pts[4].x == 500 and pts[5].x == 600)
zch_portal.current = function() return nil end
zch_fight.current = function() return nil end
assert(#H.protected_points() == 1)
-- хайдаут: портал, центр, Барыга, верстак; "auto" пропускаем; другой уровень — нет
hideout = { portal = { x = 1, y = 1, z = 1, level = "l01_escape" }, center = { x = 2, y = 2, z = 2 }, trader_point = "auto",
	workbench_point = { x = 3, y = 3, z = 3, level = "l01_escape" } }
assert(#H.protected_points() == 4)
hideout.trader_point = { x = 4, y = 4, z = 4, level = "l01_escape" }; assert(#H.protected_points() == 5)
hideout.portal.level = "l02_garbage"; assert(#H.protected_points() == 1)
hideout.portal = nil; home.hideout_portal = { x = 5, y = 5, z = 5, level = "l01_escape" }; assert(#H.protected_points() == 5)

-- выбранное автоматически место торговца и верстак, где он стоит
home.hideout = { trader_point = { x = 6, y = 6, z = 6, level = "l01_escape" } }; bench = { x = 8, y = 8, z = 8, level = "l01_escape" }
assert(#H.protected_points() == 7); home.hideout, bench = nil, nil
-- электра DAO без биндера: в db.zone_by_name её нет, берём из списка DAO
local electra = zone("zone_mine_electra", { x = 2, y = 0, z = 0 }, true)
electra.zid = 77; function electra:name() return "zone_mine_electra77" end
drx_da_main = { updated_anomaly_levels = { l01_escape = { anomalies_properties = { [77] = { active = true }, [78] = {} } } } }
local wrappers = 0
level.object_by_id = function(id)   -- каждый раз новая обёртка того же объекта
	if id ~= 77 then return nil end
	wrappers = wrappers + 1
	return setmetatable({ disable_anomaly = function() electra.off = electra.off + 1 end }, { __index = electra, __eq = game_object.__eq })
end
db = { zone_by_name = { r = zone("zone_radioactive_weak") } }
local online = H.online_zones()
assert(online.r and online.zone_mine_electra77 and db.zone_by_name.zone_mine_electra77 == nil)
assert(H.sweep(online, { radius = 15, points = { { x = 0, y = 0, z = 0 } } }).anomaly == 1 and electra.off == 1)
assert(H.sweep(H.online_zones(), { radius = 15, points = { { x = 0, y = 0, z = 0 } } }).anomaly == 0 and electra.off == 2 and wrappers == 2)
drx_da_main = nil

-- 4. колбэк: период, режим; после загрузки — заново
H = load_hazards()
local rad4 = zone("zone_radioactive_weak")
db = { zone_by_name = { r4 = rad4 } }
active = false; now = 5000; callbacks.actor_on_update()
assert(rad4.off == 0, "mode off -> nothing")
assert(not infos.bar_deactivate_radar_done, "mode off -> Brain Scorcher untouched")
active = true; now = 6000; callbacks.actor_on_update()
assert(rad4.off == 1 and logged[#logged]:find("off 1 radiation field", 1, true))
now = 6500; callbacks.actor_on_update()
assert(rad4.off == 1, "period not passed / already off")
callbacks.on_game_load(); now = 6501; callbacks.actor_on_update()
assert(rad4.off == 2, "after load all again")

-- 5. «Выжигатель мозгов» выключен в режиме: инфопоршень выдан один раз
assert(infos.bar_deactivate_radar_done, "Brain Scorcher off in the mode")
local scorched = 0
for _, l in ipairs(logged) do if l:find("Brain Scorcher off", 1, true) then scorched = scorched + 1 end end
assert(scorched == 1, "given once, got " .. scorched)
assert(H.psi_off() == 0, "already off -> nothing to give")

print("ALL OK")
