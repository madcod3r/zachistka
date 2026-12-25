-- Тест zch_economy (шаг 2.5): ассортимент торговца по тиру, пополнение. Запуск: lua5.1 tests/zch_economy_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logged = {}
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end

-- economy.ltx заглушкой: секция -> { {ключ, значение} } по порядку
local ltx = {
	stock_t1 = { { "bandage", "8" }, { "medkit", "4" }, { "grenade_f1", "2" }, { "no_such_item", "1" }, { "medkit_bad", "x" } },
	stock_t2 = { { "medkit", "5" }, { "medkit_army", "2" }, { "bandage", "0" } },
	ammo = { { "main", "5" }, { "other", "2" }, { "skip", "_bad, _verybad" } },
	prices = { { "weapon", "0.5" }, { "armor", "0.25" }, { "resale", "1" } },
	addons = { { "count", "1" }, { "dot", "6000, 8000" }, { "optic", "0, 12000" }, { "silencer", "999999" },
		{ "launcher", "0, 999999" } },
}
-- [zch_sell] торговца: открытые для продажи обвесы
local sell = { kobra = "1, 1", pso1 = "1, 1", ["wpn_sil_tgp-a"] = "1, 1", wpn_addon_gl = "1, 1", wpn_sil_svd = "1, 1",
	eot_big = "1, 1", wpn_sil_9mm = "1, 1" }
-- цены и кратность обвесов: kobra и eot_big — коллиматоры (3500 / 7000), pso1 — оптика 4x (11000)
local addon_cost = { kobra = 3500, eot_big = 7000, pso1 = 11000, ["wpn_sil_tgp-a"] = 4000, wpn_addon_gl = 6000,
	wpn_sil_svd = 5000, wpn_sil_9mm = 2500 }
function ini_file(path)
	if path == "items\\trade\\trade_zch_hideout.ltx" then
		return { r_string_ex = function(_, sec, k) return sec == "zch_sell" and sell[k] or nil end }
	end
	assert(path == "zch\\economy.ltx")
	return {
		section_exist = function(_, s) return ltx[s] ~= nil end,
		line_count = function(_, s) return #ltx[s] end,
		r_line_ex = function(_, s, i) local l = ltx[s][i + 1]; return true, l[1], l[2] end,
		r_string_ex = function(_, s, k) for _, l in ipairs(ltx[s] or {}) do if l[1] == k then return l[2] end end end,
	}
end
local ammo_class = {
	wpn_pm = "ammo_9x18_fmj, ammo_9x18_fmj_bad, ammo_9x18_pmm, ammo_9x18_ap_verybad",
	wpn_toz = "ammo_12x70_buck, ammo_12x76_zhekan",
	wpn_ak74 = "ammo_5.45x39_fmj, ammo_5.45x39_ap, ammo_missing",
	wpn_kiparis = "ammo_9x18_pmm, ammo_9x18_fmj",   -- другой порядок: основной у ПМ всё равно 5
}
-- обвесы: у АК прицелы (один не продаётся), глушитель, подствольник; у ПМ прицел встроен
local wpn_keys = {
	wpn_ak74 = { scopes = "kobra, pso1, ots2_upgr_kit", silencer_name = "wpn_sil_tgp-a", grenade_launcher_name = "wpn_addon_gl" },
	wpn_pm = { scopes = "kobra" },
	wpn_kiparis = { scopes = "kobra, eot_big, pso1", silencer_name = "wpn_sil_9mm" },
	wpn_svd = { silencer_name = "wpn_sil_svd" },
}
local wpn_status = {
	wpn_ak74 = { scope_status = 0, silencer_status = 2, grenade_launcher_status = 2 },
	wpn_pm = { scope_status = 1, silencer_status = 0 },
	wpn_kiparis = { scope_status = 2, silencer_status = 2 },
	wpn_svd = { silencer_status = 2 },
}
ini_sys = {
	section_exist = function(_, s) return s ~= "no_such_item" and s ~= "ammo_missing" end,
	r_string_ex = function(_, s, k)
		if k == "ammo_class" then return ammo_class[s] end
		return (wpn_keys[s] or {})[k]
	end,
	r_float_ex = function(_, s, k)
		if k == "cost" then return addon_cost[s] end
		return (wpn_status[s] or {})[k]
	end,
	line_exist = function(_, s, k) return s == "pso1" and k == "magnifications" end,
}
local weapons = { [1] = { pistol = { "wpn_pm" }, shotgun = { "wpn_toz" }, smg = { "wpn_kiparis" } }, [2] = { rifle = { "wpn_ak74" } },
	[3] = { sniper = { "wpn_svd" } } }
zch_lair = { config = function() return { gun_classes = { "rifle" } } end }
zch_tiers = { WEAPON_CLASSES = { pistol = true, smg = true, shotgun = true, rifle = true, mg = true, sniper = true },
	weapons = function(n, class) return (weapons[n] or {})[class] or {} end }
local mstate = {}
zch_main = { log = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end, is_active = function() return true end,
	state = function() return mstate end }

local env = setmetatable({}, { __index = _G }); zch_economy = env
setfenv(assert(loadfile(SCRIPTS .. "/zch_economy.script")), env)()
local E = env

-- 1. T1: расходники + патроны T1, испорченные не продаются, ошибки конфига в лог
local s1 = E.stock(1)
assert(s1.bandage == 8 and s1.medkit == 4 and s1.grenade_f1 == 2)
assert(s1.ammo_9x18_fmj == 5 and s1.ammo_9x18_pmm == 5, "main ammo (first type of some weapon) -> 5")
assert(s1.ammo_12x70_buck == 5 and s1.ammo_12x76_zhekan == 2)
assert(not s1.ammo_9x18_fmj_bad and not s1.ammo_9x18_ap_verybad, "damaged ammo skipped")
assert(not s1["ammo_5.45x39_fmj"] and not s1.medkit_army, "nothing from T2")
assert(not s1.no_such_item and log_has("[stock_t1] no item no_such_item") and log_has("medkit_bad: bad count x"))
assert(#E.errors() == 2)

-- 2. T2: тиры складываются, ключ выше перекрывает, 0 убирает, патроны тира 1 остаются
local s2 = E.stock(2)
assert(s2.medkit == 5 and s2.medkit_army == 2 and s2.grenade_f1 == 2 and s2.bandage == nil)
assert(s2["ammo_5.45x39_fmj"] == 5 and s2["ammo_5.45x39_ap"] == 2 and s2.ammo_9x18_fmj == 5)
assert(not s2.ammo_missing, "ammo absent in the game skipped")

-- 2b. патроны к стволам следующего тира (командиры, рюкзак логова; автор 2026-12-19: нашёл АШ-12 в Тёмной
-- долине — патронов нет): только основной тип, [ammo] next коробок; без ключа — нет.
ltx.ammo[#ltx.ammo + 1] = { "next", "3" }; E.reload()
local s1n = E.stock(1)
assert(s1n["ammo_5.45x39_fmj"] == 3 and not s1n["ammo_5.45x39_ap"], "next tier: basic ammo only")
assert(s1n.ammo_9x18_fmj == 5, "own tier keeps its count")
local s2n = E.stock(2)
assert(s2n["ammo_5.45x39_fmj"] == 5 and s2n["ammo_5.45x39_ap"] == 2, "no T3 in the test: T2 unchanged")
table.remove(ltx.ammo); E.reload()
assert(not E.stock(1)["ammo_5.45x39_fmj"])

-- 2a. обвесы к стволам тиров 1..тир зоны (решения автора 2026-12-19); стволы следующего тира (командир,
-- рюкзак логова) обвесов не дают; встроенный прицел не продаётся, неоткрытое для продажи — тоже.
-- Порог цены по виду и тиру: T1 — коллиматоры до 6000 и глушители, без оптики и подствольников.
assert(#E.weapon_addons("wpn_pm") == 0, "PM scope is built in")
assert(E.scope_kind("pso1") == "optic" and E.scope_kind("kobra") == "dot")
assert(s1.kobra == 1 and s1.wpn_sil_9mm == 1, "T1: cheap collimator and silencer")
assert(not s1.eot_big and not s1.pso1, "T1: no collimator over 6000, no optics")
assert(not s1["wpn_sil_tgp-a"] and not s1.wpn_addon_gl, "T1: no attachments of the T2 lair gun (AK)")
assert(s2.kobra == 1 and s2.eot_big == 1 and s2.pso1 == 1, "T2: collimators up to 8000, optics up to 12000")
assert(s2["wpn_sil_tgp-a"] == 1 and s2.wpn_addon_gl == 1, "T2: AK silencer and launcher")
assert(not s2.ots2_upgr_kit, "not an attachment")
assert(not s2.wpn_sil_svd, "T3 sniper - only from T3")
assert(E.stock(3).wpn_sil_svd == 1 and E.addon_limit("optic", 5) == 12000, "past the list - the last number")

-- 3. план пополнения: довести до нормы, лишнее и чужое убрать, снаряжение торговца не трогать
local want = { bandage = 3, medkit = 1 }
local items = {
	{ id = 1, section = "bandage" }, { id = 2, section = "medkit" }, { id = 3, section = "medkit" },
	{ id = 4, section = "wpn_ak74" }, { id = 5, section = "wpn_pm" }, { id = 6, section = "stalker_outfit" },
	{ id = 7, section = "detector_simple" },
}
local plan = E.restock_plan(want, items, { [5] = true, [6] = true })
assert(plan.spawn.bandage == 2 and plan.spawn.medkit == nil)
table.sort(plan.release)
assert(table.concat(plan.release, ",") == "3,4,7", table.concat(plan.release, ","))
-- полный запас: ничего не делать
local full = E.restock_plan({ bandage = 1 }, { { id = 1, section = "bandage" } }, {})
assert(next(full.spawn) == nil and #full.release == 0)

-- 4. колбэк: только наш торговец в режиме, с задержкой; без trader_autoinject — запись в лог
local events, registered = {}, {}
local cleared_fns = {}
zch_fight = { on_cleared = function(fn) cleared_fns[#cleared_fns + 1] = fn end }
function RegisterScriptCallback(name, fn) registered[name] = fn end
function CreateTimeEvent(a, b, delay, fn) events[#events + 1] = { delay = delay, fn = fn } end
E.on_game_start()
assert(not registered.trader_on_restock and log_has("no trader_autoinject"))
trader_autoinject = { timed_update = function() end }
E.on_game_start()
assert(registered.trader_on_restock)
zch_encounters = { hideout = function() return { trader = "zch_hideout_trader" } end, zone_tier = function() return 1 end }
function get_story_object_id(sid) return sid == "zch_hideout_trader" and 100 or nil end
local released, created = {}, {}
function alife_release_id(id) released[#released + 1] = id end
function alife_create_item(sec, npc) created[#created + 1] = sec end
local function npc(id, inv, slots)
	return { id = function() return id end, name = function() return "npc" .. id end, alive = function() return true end,
		iterate_inventory = function(self, fn, obj) for _, it in ipairs(inv) do
			fn(obj, { id = function() return it.id end, section = function() return it.section end }) end end,
		item_in_slot = function(_, slot) local sid = slots[slot]; return sid and { id = function() return sid end } end,
		active_item = function() return nil end }
end
local trader = npc(100, { { id = 11, section = "wpn_ak74" }, { id = 12, section = "bandage" }, { id = 13, section = "wpn_pm" } }, { [2] = 13 })
level = { object_by_id = function(id) return id == 100 and trader or nil end }
registered.trader_on_restock(npc(200, {}, {}))
assert(#events == 0, "other trader ignored")
registered.trader_on_restock(trader)
assert(#events == 1 and events[1].delay > 0, "delayed after injectors")
assert(events[1].fn() == true)
assert(#released == 1 and released[1] == 11, "injected weapon removed, own pistol (slot) kept")
local nb = 0; for _, s in ipairs(created) do if s == "bandage" then nb = nb + 1 end end
assert(nb == 7, "bandage topped up to 8")
assert(log_has("trade: restock npc100 (T1)"))
assert(mstate.trade_stock_sig == E.stock_signature(E.stock(1)), "restock remembers the stock signature")
zch_main.is_active = function() return false end
registered.trader_on_restock(trader)
assert(#events == 1, "mode off -> nothing")

-- 5. продажа снаряжения в режиме: обёртка поверх запрета GAMMA, у любого торговца
local function item(sec, kind, cond, cost)
	return { kind = kind, section = function() return sec end, condition = function() return cond end,
		cost = function() return cost end }
end
function IsOutfit(o) return o.kind == "outfit" end
function IsHeadgear(o) return o.kind == "helmet" end
function IsWeapon(o) return o.kind == "gun" or o.kind == "knife" end
function IsMelee(o) return o.kind == "knife" end
function IsItem() return false end
local params = { quest_gun = { quest_item = true } }
function SYS_GetParam(_, sec, key) return (params[sec] or {})[key] end
local prev_status, prev_cost = 0, 0
utils_item = {
	get_item_trade_status = function() prev_status = prev_status + 1; return 1 end,   -- GAMMA: нельзя
	get_item_cost = function() prev_cost = prev_cost + 1; return 111 end,
}
-- окно торговли GAMMA спрашивает мод 495: его функции модуля тоже оборачиваются
zzz_cxv_wpn_armor_selling = { process_trade_status = function() return 1 end, get_new_cost = function() return 222 end }
zch_main.is_active = function() return true end
E.on_game_start(); E.on_game_start()
assert(utils_item.zch_trade_patched)

local sell = { mode = 1, cond_factor = 0.3, cond_exponent = 2, discount = 1 }
local gun, vest, knife = item("wpn_mp5", "gun", 0.5, 1000), item("novice_outfit", "outfit", 1, 400), item("wpn_knife", "knife", 1, 50)
assert(utils_item.get_item_trade_status(gun, sell) == 4 and utils_item.get_item_trade_status(vest, sell) == 4)
local cxv = zzz_cxv_wpn_armor_selling
assert(cxv.process_trade_status(gun, sell) == 4 and math.abs(cxv.get_new_cost(gun, sell) - 151.25) < 1e-6,
	"trade window (mod 495) sees the mode's rules")
assert(cxv.process_trade_status(knife, sell) == 1 and cxv.get_new_cost(knife, sell) == 222, "not gear -> mod 495 x resale")
assert(utils_item.get_item_cost(knife, sell) == 111 and cxv.get_new_cost(knife, { mode = 2 }) == 222, "resale: only the player's side")
-- экономика GAMMA: лёгкая (скупка 1.25, продажа 0.75) -> 0.75 / 1.25 = 0.6: игрок получает 1.25 * 0.6 = 0.75,
-- ровно цену торговца; тяжёлая (0.5 / 2) -> 4: 0.5 * 4 = 2, тоже цена торговца
local eco = { buy = 1.25, sell = 0.75 }
game_difficulties = { get_eco_factor = function(k) return eco[k] end }
assert(math.abs(E.resale_factor() - 0.6) < 1e-9 and math.abs(cxv.get_new_cost(knife, sell) - 133.2) < 1e-6, "easy economy")
eco = { buy = 0.5, sell = 2 }
assert(E.resale_factor() == 4, "hard economy: sell back at the trader's price too")
game_difficulties = nil
assert(utils_item.get_item_trade_status(item("helm", "helmet", 0.2, 10), sell) == 2, "too damaged")
assert(utils_item.get_item_trade_status(item("quest_gun", "gun", 1, 10), sell) == 1, "quest item")
assert(prev_status == 0, "gear doesn't reach GAMMA's ban")
assert(utils_item.get_item_trade_status(knife, sell) == 1 and prev_status == 1, "not gear -> previous")
-- цена: 1000 * (0.5*0.9+0.1)^2 * 0.5 = 151.25; броня 400 * 1 * 0.25 = 100
assert(math.abs(utils_item.get_item_cost(gun, sell) - 151.25) < 1e-6)
assert(math.abs(utils_item.get_item_cost(vest, sell) - 100) < 1e-6)
-- торговец продаёт (mode 2) и вне режима — как было
assert(utils_item.get_item_trade_status(gun, { mode = 2 }) == 1 and utils_item.get_item_cost(gun, { mode = 2 }) == 111)
zch_main.is_active = function() return false end
assert(utils_item.get_item_trade_status(gun, sell) == 1 and utils_item.get_item_cost(gun, sell) == 111)
assert(cxv.process_trade_status(gun, sell) == 1 and cxv.get_new_cost(gun, sell) == 222, "mode off -> mod 495 as is")

-- 6. множители цен из MCM (шаг 2.6): снаряжение, скидки торговца хайдаута
zch_main.is_active = function() return true end
local mcm = {}
zch_mcm = { get = function(k) return mcm[k] end }
assert(E.mcm_factor("price_gear") == 1, "no value -> 1")
mcm.price_gear = 2
assert(math.abs(utils_item.get_item_cost(vest, sell) - 200) < 1e-6, "gear price x MCM")
mcm.price_gear = -1
assert(E.mcm_factor("price_gear") == 1, "bad value -> 1")
trade_manager = { get_buy_discount = function() return 0.5 end, get_sell_discount = function() return 2 end }
E.on_game_start(); E.on_game_start()
mcm.price_buy, mcm.price_sell = 1.5, 0.5
assert(trade_manager.get_buy_discount(100) == 0.75 and trade_manager.get_sell_discount(100) == 1, "hideout trader")
assert(trade_manager.get_buy_discount(200) == 0.5 and trade_manager.get_sell_discount(200) == 2, "other trader")
zch_main.is_active = function() return false end
assert(trade_manager.get_buy_discount(100) == 0.5, "mode off")

-- 7. испорченные патроны; пополнение при загрузке, если ассортимент в конфиге изменился
assert(E.is_damaged_ammo("ammo_9x18_fmj_bad") and not E.is_damaged_ammo("ammo_9x18_fmj"))
assert(E.stock_signature({ b = 2, a = 1 }) == "a=1,b=2")
local now = 0
function time_global() return now end
zch_main.is_active = function() return true end
local restocks = #events
registered.actor_on_update()
assert(not log_has("stock config changed"), "same signature -> nothing")
mstate.trade_stock_sig = "old"
registered.actor_on_update()
assert(not log_has("stock config changed"), "checked once per load")
registered.on_game_load()
released = {}
registered.actor_on_update()
assert(log_has("stock config changed") and mstate.trade_stock_sig == E.stock_signature(E.stock(1)))

-- зачистка энкаунтера -> пополнение, когда торговец в сети (решение автора 2026-12-19)
local sig = E.stock_signature(E.stock(1))
assert(E.restock_reason({ trade_stock_sig = sig }, sig) == nil)
assert(E.restock_reason({ trade_stock_sig = sig, trade_restock_pending = true }, sig) == "encounter cleared, death or new trader")
cleared_fns[#cleared_fns]("atp")
assert(mstate.trade_restock_pending == true)
released = {}
now = (now or 0) + 10000
registered.actor_on_update()
assert(log_has("encounter cleared, death or new trader, restock now") and mstate.trade_restock_pending == nil)

print("ALL OK")
