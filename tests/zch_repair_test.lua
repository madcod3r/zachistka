-- Тест zch_repair (шаг 2.6): ремонт за деньги во вкладке ремонта мастерской GAMMA у верстака хайдаута.
-- Запуск: lua5.1 tests/zch_repair_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logged = {}
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end

local repair_ltx = { factor = "0.5", min_price = "100", upgrades_from_tier = "2" }
function ini_file(path)
	assert(path == "zch\\economy.ltx")
	return { r_string_ex = function(_, s, k) assert(s == "repair"); return repair_ltx[k] end }
end
ini_sys = { r_string_ex = function() return nil end }
local active, tier = true, 1
zch_main = { log = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end,
	is_active = function() return active end, state = function() return { hideout = { workbench_id = 500 } } end }
zch_encounters = { zone_tier = function() return tier end,
	hideout = function() return { workbench_mechanic = "mech" } end }
local price_mult = 1
zch_economy = { gear_kind = function(o) return o.gear end, mcm_factor = function() return price_mult end }
game = { translate_string = function(s) return s end }

local env = setmetatable({}, { __index = _G }); zch_repair = env
setfenv(assert(loadfile(SCRIPTS .. "/zch_repair.script")), env)()
local R = env

-- 1. цена: стоимость × износ × factor × MCM, не меньше min_price; целое — 0
local cfg = R.config()
assert(cfg.factor == 0.5 and cfg.min_price == 100 and cfg.upgrades_from_tier == 2)
assert(R.repair_cost(10000, 0.6, cfg, 1) == 2000)
assert(R.repair_cost(10000, 0.6, cfg, 1.5) == 3000, "MCM multiplier")
assert(R.repair_cost(1000, 0.95, cfg, 1) == 100, "at least min_price")
assert(R.repair_cost(10000, 1, cfg, 1) == 0 and R.repair_cost(10000, 0.9995, cfg, 1) == 0, "nothing to repair")
assert(R.repair_cost(10000, -0.2, cfg, 1) == 5000, "negative condition clamped")

-- 2. состояние для цены: худшее из предмета и среднего по деталям
assert(math.abs(R.effective_condition(0.83, { 8, 3, 5, 18, 37 }) - 0.142) < 1e-9)
assert(R.effective_condition(0.6, { 90, 100 }) == 0.6)
assert(R.effective_condition(0.7, {}) == 0.7 and R.effective_condition(0.7, nil) == 0.7)
assert(R.effective_condition(0.9, { -1, 50 }) == 0.5, "unknown part ignored")

-- 3. кандидаты (zch repair): без целых, хуже состояние — выше
local list = R.candidates({
	{ id = 3, section = "a", name = "A", cond = 0.8, cost = 1000 },
	{ id = 1, section = "b", name = "B", cond = 1, cost = 1000 },
	{ id = 2, section = "c", name = "C", cond = 0.5, cost = 4000 },
}, 1)
assert(#list == 2 and list[1].id == 2 and list[2].id == 3 and list[1].price == 1000)
assert(R.repair_mode(1) and not R.repair_mode(2))

-- 4. оплата: деньги, состояние, детали до 100; нет денег; нет предмета
local money, parts_saved = 5000, nil
db = { actor = { money = function() return money end, give_money = function(_, d) money = money + d end,
	position = function() return "actor" end } }
item_parts = { set_parts_con = function(id, t) parts_saved = { id = id, t = t } end }
local function item(id, sec, cond, cost)
	return { cond = cond, id = function() return id end, section = function() return sec end,
		condition = function(self) return self.cond end, cost = function() return cost end,
		set_condition = function(self, c) self.cond = c end }
end
local gun = item(7, "wpn_bizon", 0.83, 10000)
assert(R.repair_paid(gun, 1200, { "barrel", "bolt" }) == nil)
assert(money == 3800 and gun.cond == 1 and parts_saved.id == 7)
assert(parts_saved.t.wpn_bizon == 100 and parts_saved.t.barrel == 100 and parts_saved.t.bolt == 100)
assert(log_has("repair: wpn_bizon for 1200"))
gun.cond = 0.3
assert(R.repair_paid(gun, 9000, {}) == "st_zch_repair_no_money" and money == 3800 and gun.cond == 0.3)
assert(R.repair_paid(nil, 1, {}) == "st_zch_repair_gone")

-- 5. у верстака ли игрок: режим, тир, расстояние
local bench_d = 1
level = { object_by_id = function(id)
	return id == 500 and { position = function() return { distance_to = function(_, p) assert(p == "actor"); return bench_d end } end } or nil
end }
assert(R.money_repair_here())
bench_d = 10; assert(not R.money_repair_here(), "too far"); bench_d = 1
tier = 2; assert(not R.money_repair_here(), "T2 -> GAMMA workshop"); tier = 1
active = false; assert(not R.money_repair_here(), "mode off"); active = true

-- 6. обёртка мастерской GAMMA: ставится при использовании верстака, один раз
local calls = {}
local function btn() return { shown = true, enabled = true, Show = function(self, v) self.shown = v end,
	Enable = function(self, v) self.enabled = v end } end
ui_workshop = {
	UIWorkshop = {
		Reset = function(self) calls[#calls + 1] = "reset" end,
		OnButton_repair = function(self) calls[#calls + 1] = "tab_repair" end,
	},
	UIWorkshopRepair = {
		ListPartScheme = function(self) calls[#calls + 1] = "parts" end,
		ListSpareParts = function(self) calls[#calls + 1] = "spare" end,
		Repair = function(self) calls[#calls + 1] = "gamma_repair" end,
		Reset = function(self) calls[#calls + 1] = "tab_reset" end,
	},
}
local registered = {}
function RegisterScriptCallback(name, fn) registered[name] = fn end
R.on_game_start()
local function used(name) return { name = function() return name end } end
registered.physic_object_on_use_callback(used("esc_box"))
assert(not ui_workshop.zch_patched, "not a workbench")
registered.physic_object_on_use_callback(used("esc_awr_tiski_01"))
registered.physic_object_on_use_callback(used("esc_awr_tiski_01"))
assert(ui_workshop.zch_patched and log_has("GAMMA workshop patched"))

-- окно у верстака хайдаута на T1: вкладки крафта и апгрейдов скрыты, сразу ремонт
local W, RT = ui_workshop.UIWorkshop, ui_workshop.UIWorkshopRepair
local win = setmetatable({ btn_tab_craft = btn(), btn_tab_upgrade = btn() }, { __index = W })
win:Reset()
assert(win.zch_money and not win.btn_tab_craft.shown and not win.btn_tab_upgrade.shown)
assert(calls[#calls] == "tab_repair")

-- выбор предмета: цена по деталям, замена деталей выключена
local text = ""
gun.cond = 0.83
local tab = setmetatable({ owner = win, btn_repair = btn(), itm_btn = { btn(), btn(), btn() },
	info_text = { SetText = function(_, t) text = t end },
	parts = { { sec = "barrel", con = 20 }, { sec = "bolt", con = 40 }, { sec = "na" } },
	CC = { inventory = { GetCell_Selected = function() return gun end } } }, { __index = RT })
tab:ListPartScheme()
assert(tab.zch_price == 3500, tostring(tab.zch_price))   -- 10000 * (1 - 0.3) * 0.5
assert(tab.btn_repair.enabled and not tab.itm_btn[1].enabled and tab.itm_btn[3].enabled)
assert(text:find("st_zch_repair_price 3500 RU", 1, true))
local n = #calls; tab:ListSpareParts(); assert(#calls == n, "no spare parts in money mode")

-- ремонт: оплата, детали, перезагрузка вкладки
money = 10000
actor_effects = { play_item_fx = function() end }
tab:Repair()
assert(money == 6500 and gun.cond == 1 and parts_saved.t.barrel == 100 and parts_saved.t.na == nil)
assert(calls[#calls] == "tab_reset" and tab.zch_price == nil)
-- не хватает денег: сообщение, ничего не списано
gun.cond = 0.5; tab:ListPartScheme(); money = 10
tab:Repair()
assert(money == 10 and text == "st_zch_repair_no_money")
-- целый предмет
gun.cond = 1; tab.parts = { { sec = "barrel", con = 100 } }; tab:ListPartScheme()
assert(not tab.btn_repair.enabled and text == "st_zch_repair_full")

-- другой верстак или T2: всё как в GAMMA
bench_d = 10
win:Reset()
assert(not win.zch_money and win.btn_tab_craft.shown and win.btn_tab_upgrade.shown)
tab:Repair(); assert(calls[#calls] == "gamma_repair")
tab:ListSpareParts(); assert(calls[#calls] == "spare")

-- 7. доступ к мастерской выдаётся
local infos = {}
db.actor.has_info = function(_, i) return infos[i] end
db.actor.give_info_portion = function(_, i) infos[i] = true end
R.sync_access()
assert(infos.awr_mech_access and log_has("workbench access granted"))

print("ALL OK")
