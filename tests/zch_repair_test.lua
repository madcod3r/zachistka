-- Тест zch_repair (шаг 2.6): ремонт за деньги на верстаке, доступ к мастерской GAMMA по тиру.
-- Запуск: lua5.1 tests/zch_repair_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logged = {}
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end

local repair_ltx = { factor = "0.5", min_price = "100", upgrades_from_tier = "2" }
function ini_file(path)
	assert(path == "zch\\economy.ltx")
	return { r_string_ex = function(_, s, k) assert(s == "repair"); return repair_ltx[k] end }
end
local active, tier = true, 1
zch_main = { log = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end,
	is_active = function() return active end, state = function() return { hideout = { workbench_id = 500 } } end }
zch_encounters = { zone_tier = function() return tier end,
	hideout = function() return { workbench_mechanic = "mech" } end }
local price_mult = 1
zch_economy = { gear_kind = function(o) return o.gear end, mcm_factor = function() return price_mult end }

local env = setmetatable({}, { __index = _G }); zch_repair = env
setfenv(assert(loadfile(SCRIPTS .. "/zch_repair.script")), env)()
local R = env

-- 1. цена: стоимость × износ × factor × MCM, не меньше min_price; целое; целое — 0
local cfg = R.config()
assert(cfg.factor == 0.5 and cfg.min_price == 100 and cfg.upgrades_from_tier == 2)
assert(R.repair_cost(10000, 0.6, cfg, 1) == 2000)
assert(R.repair_cost(10000, 0.6, cfg, 1.5) == 3000, "MCM multiplier")
assert(R.repair_cost(1000, 0.95, cfg, 1) == 100, "at least min_price")
assert(R.repair_cost(10000, 1, cfg, 1) == 0 and R.repair_cost(10000, 0.9995, cfg, 1) == 0, "nothing to repair")
assert(R.repair_cost(10000, -0.2, cfg, 1) == 5000, "negative condition clamped")

-- 2. кандидаты: без целых, хуже состояние — выше
local list = R.candidates({
	{ id = 3, section = "a", name = "A", cond = 0.8, cost = 1000 },
	{ id = 1, section = "b", name = "B", cond = 1, cost = 1000 },
	{ id = 2, section = "c", name = "C", cond = 0.5, cost = 4000 },
	{ id = 4, section = "d", name = "D", cond = 0.8, cost = 2000 },
}, 1)
assert(#list == 3 and list[1].id == 2 and list[2].id == 3 and list[3].id == 4)
assert(list[1].price == 1000 and list[2].price == 100)

-- 3. тир: T1 — ремонт за деньги, T2 — мастерская GAMMA
assert(R.repair_mode(1) and not R.repair_mode(2))

-- 4. ремонт: деньги, состояние, детали GAMMA сброшены; не хватает денег; предмет пропал
local money, cleared = 5000, {}
local gun = { cond = 0.5, set_condition = function(self, c) self.cond = c end }
db = { actor = { money = function() return money end, give_money = function(_, d) money = money + d end } }
level = { object_by_id = function(id) return id == 7 and gun or nil end }
item_parts = { clear_parts_con = function(id) cleared[#cleared + 1] = id end }
assert(R.repair({ id = 7, section = "wpn_ak74", cond = 0.5, price = 1200 }) == nil)
assert(money == 3800 and gun.cond == 1 and cleared[1] == 7 and log_has("repair: wpn_ak74 (50%) for 1200"))
gun.cond = 0.3
assert(R.repair({ id = 7, section = "wpn_ak74", cond = 0.3, price = 9000 }) == "st_zch_repair_no_money")
assert(money == 3800 and gun.cond == 0.3, "no money -> nothing changes")
assert(R.repair({ id = 8, section = "x", cond = 0.3, price = 1 }) == "st_zch_repair_gone")

-- 5. снаряжение игрока: только стволы/броня, цена с множителем MCM
local inv = {
	{ id = 7, sec = "wpn_ak74", gear = "weapon", cond = 0.5, cost = 4000 },
	{ id = 9, sec = "bread", cond = 0.5, cost = 50 },
	{ id = 10, sec = "helm", gear = "armor", cond = 1, cost = 3000 },
}
db.actor.iterate_inventory = function(self, fn, obj)
	for _, it in ipairs(inv) do
		fn(obj, { gear = it.gear, id = function() return it.id end, section = function() return it.sec end,
			condition = function() return it.cond end, cost = function() return it.cost end })
	end
end
price_mult = 2
local items = R.actor_items()
assert(#items == 1 and items[1].id == 7 and items[1].price == 2000 and items[1].name == "wpn_ak74")

-- 6. доступ к мастерской GAMMA по тиру: снять на T1, выдать на T2
local infos = { awr_mech_access = true }
db.actor.has_info = function(_, i) return infos[i] end
db.actor.give_info_portion = function(_, i) infos[i] = true end
db.actor.disable_info_portion = function(_, i) infos[i] = nil end
R.sync_access()
assert(not infos.awr_mech_access and log_has("GAMMA workshop closed"))
tier = 2
R.sync_access({ workbench_mechanic = "mech" })
assert(infos.awr_mech_access and log_has("GAMMA workshop opened"))
R.sync_access({})   -- без механика ничего

-- 7. колбэки: окно только у верстака хайдаута, в режиме, на тире ремонта и рядом
local registered, opened = {}, 0
function RegisterScriptCallback(name, fn) registered[name] = fn end
local awr_calls = 0
bind_awr = { access = function() awr_calls = awr_calls + 1; return true end }
R.on_game_start(); R.on_game_start()   -- обёртка один раз
R.open = function() opened = opened + 1 end
db.actor.position = function() return "actor" end
local function bench(id, d)
	return { id = function() return id end,
		position = function() return { distance_to = function(_, p) assert(p == "actor"); return d end } end }
end
tier = 1
registered.physic_object_on_use_callback(bench(500, 1))
assert(opened == 1)
registered.physic_object_on_use_callback(bench(501, 1))
registered.physic_object_on_use_callback(bench(500, 5))
assert(opened == 1, "other object / too far")
tier = 2
registered.physic_object_on_use_callback(bench(500, 1))
assert(opened == 1, "T2: GAMMA workshop")
tier, active = 1, false
registered.physic_object_on_use_callback(bench(500, 1))
assert(opened == 1, "mode off")
infos.awr_mech_access = true
registered.actor_on_first_update()
assert(infos.awr_mech_access, "mode off: access untouched")
active = true
registered.actor_on_first_update()
assert(not infos.awr_mech_access, "load in mode: access synced")

-- 8. мастерская GAMMA: верстак хайдаута на T1 закрыт (Vices are free открывает всё), иначе как было
local function obj(id) return { id = function() return id end } end
tier, active = 1, true
assert(bind_awr.access(obj(500)) == nil and awr_calls == 0, "hideout workbench T1 -> closed")
assert(bind_awr.access(obj(501)) == true and awr_calls == 1, "other workbench")
tier = 2
assert(bind_awr.access(obj(500)) == true and awr_calls == 2, "T2 -> GAMMA workshop")
tier, active = 1, false
assert(bind_awr.access(obj(500)) == true and awr_calls == 3, "mode off")

print("ALL OK")
