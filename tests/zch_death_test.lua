-- Тест zch_death (шаг 1.9: откат после контакта = смерть). Запуск: lua5.1 tests/zch_death_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
-- челленджи (этап 3) — в zch_challenges_test; здесь заглушка
zch_challenges = { on_enemy_death = function() end, drop = function() end, begin = function() end }
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local calls = {}
local function rec(name) return function(...) calls[#calls + 1] = name; calls[name] = { ... }; return true end end
local active = true
zch_modifiers = { normalize = rec("normalize") }
local on_done
local mstate = {}
zch_main = { is_active = function() return active end, log = function() end, state = function() return mstate end }
zch_saves = { clear_contact = rec("clear_contact"), autosave = rec("autosave") }
local fight = { group = "atp" }
zch_fight = { current = function() return fight end, stop = rec("fight_stop") }
local stats_deaths = {}
zch_encounters = { current_zone = function() return "cordon" end, get = function(g) return { group = g, lair = g == "lair" } end,
	is_lair = function(e) return e ~= nil and e.lair == true end }
local stored, store_ok = nil, true
zch_buyback = { store = function(keep, done) stored = { keep = keep, done = done }; return store_ok end }
zch_stats = { on_death = function(z) stats_deaths[#stats_deaths + 1] = z end }
zch_task = { finish = rec("task_finish") }
local home = { x = 1, y = 2, z = 3 }
zch_loot_trips = { drop = rec("trips_drop") }
local enter_fns = {}
zch_portal = { close = rec("portal_close"), hideout_point = function() return home end,
	on_enter = function(fn) enter_fns[#enter_fns + 1] = fn end }
zch_start = { read_config = function() return { keep = { "device_pda" }, kit = { { section = "wpn_pm", count = 1 } } } end,
	with_inventory = function(ids) return ids end }
zch_test = { clear_inventory = function(keep) calls.keep = keep; return 7 end,
	give_kit = function() return { 101, 102 } end, equip = rec("equip") }
local travel_ok = true
zch_travel = { travel = function(p, cb) calls.travel = p; on_done = cb; return travel_ok end }
local timers = {}
function CreateTimeEvent(_, name, _, fn) timers[name] = fn end
actor_menu = { set_msg = function(_, t) calls.msg = t end }
game = { translate_string = function(s) return s end }

-- инвентарь игрока: ПМ (сек. оружие), куртка, КПК (служебное), 3 мелочи
local inv = { { "wpn_pm", "w" }, { "novice_outfit", "o" }, { "device_pda", "x" }, { "bandage", "x" }, { "medkit", "x" }, { "bread", "x" } }
local now = 1000
function time_global() return now end
bind_stalker_ext = {}
function IsWeapon(it) return it.kind == "w" end
function IsOutfit(it) return it.kind == "o" end
function IsHeadgear(it) return it.kind == "h" end
ui_item = { get_sec_name = function(s) return "N:" .. s end }
db = { actor = { iterate_inventory = function(self, fn)
		for _, e in ipairs(inv) do fn(self, { section = function() return e[1] end, kind = e[2] }) end
	end, set_health_ex = function(self, v) self.health = v end } }
local callbacks = {}
function RegisterScriptCallback(name, fn) callbacks[name] = fn end
game.translate_string = function(s) return s == "st_zch_death_lost_more" and "+%d" or s end

local env = setmetatable({}, { __index = _G }); zch_death = env
setfenv(assert(loadfile(SCRIPTS .. "/zch_death.script")), env)()
zch_death.on_game_start()

-- режим выключен — ничего
active = false
assert(zch_death.apply("x") == false and #calls == 0)
active = true

-- откат: метка снята, бой сброшен, задание провалено, портал закрыт, инвентарь -> комплект, в Убежище
zch_death.on_rollback({ encounter = "atp" })
assert(calls.clear_contact and calls.fight_stop and calls.task_finish[1] == "fail" and calls.portal_close)
assert(calls.trips_drop[1] == "death")
assert(calls.fight_stop[1] == "death" and calls.fight_stop[2] == true, "cleared but not extracted: not counted")
assert(calls.keep[1] == "device_pda" and calls.msg == "st_zch_death" and calls.travel == home)
assert(calls.autosave == nil, "autosave after the move")
assert(mstate.death_pending == true)
assert(calls.normalize[1] == "death", "weather and time of the fight are gone")
on_done()
assert(calls.autosave[1] == "death" and mstate.death_pending == nil)
timers.equip(); assert(calls.equip[1][1] == 101)

-- без боя: stop не зовётся; без точки Убежища — автосейв на месте
calls = {}; fight = nil
zch_portal.hideout_point = function() return nil, "far" end
zch_death.apply("killed")
assert(not calls.fight_stop and calls.autosave[1] == "death" and calls.travel == nil)
-- переключатель F8: вещи остаются, комплекта нет, бой сброшен, игрок в Убежище; логово — без ящика выкупа
calls = {}; fight = { group = "lair" }; stored = nil
assert(not zch_death.is_safe() and zch_death.toggle_safe() and zch_death.is_safe())
zch_death.apply("killed")
assert(calls.fight_stop and not calls.keep and not stored and calls.autosave[1] == "death" and calls.msg == "st_zch_death_safe")
assert(not zch_death.toggle_safe() and mstate.dev_safe_death == nil)
-- логово: сначала вещи прячутся для выкупа, инвентарь чистится только после этого; людской бой — без выкупа
assert(stored == nil, "squad fights: no buyback")
calls = {}; fight = { group = "lair" }
zch_death.apply("killed")
assert(stored.keep[1] == "device_pda" and calls.fight_stop and not calls.keep and not calls.autosave, "waits for the box")
local mid = { ret_value = true }; timers.apply = nil
callbacks.actor_on_before_death(1, mid)
assert(mid.ret_value == false and timers.apply == nil, "no second death while the gear is being stored")
stored.done(); assert(calls.keep and calls.autosave[1] == "death")
-- откат: бой берётся из метки; ящик не создался — обычная потеря
calls = {}; fight = nil; stored = nil; store_ok = false
zch_death.on_rollback({ encounter = "lair" })
assert(stored and calls.keep and calls.autosave)
-- «Вы потеряли»: названия оружия/брони, остальное числом; служебное (keep) не считается
local names, others = zch_death.lost_items({ "device_pda" })
assert(#names == 2 and names[1] == "N:wpn_pm" and others == 3)
assert(zch_death.lost_text(names, others) == "st_zch_death_lost N:wpn_pm, N:novice_outfit, +3")
assert(zch_death.lost_text({}, 0) == nil)
assert(zch_death.lost_text({ "a", "b", "c", "d", "e", "f" }, 0) == "st_zch_death_lost a, b, c, d, +2")

-- настоящая смерть: отменена, здоровье 1, неуязвимость, последствия — таймером, один раз
calls = {}; fight = { group = "farm" }
zch_portal.hideout_point = function() return home end
local flags = { ret_value = true }
callbacks.actor_on_before_death(123, flags)
assert(flags.ret_value == false and db.actor.health == 1 and bind_stalker_ext.invulnerable_time == now + 15000)
assert(calls.fight_stop == nil and timers.apply, "consequences out of the engine callback")
local flags2 = { ret_value = true }
local apply_timer = timers.apply; timers.apply = nil
callbacks.actor_on_before_death(123, flags2)
assert(flags2.ret_value == false and timers.apply == nil, "second death hit while dying: only cancelled")
apply_timer()
assert(calls.fight_stop and calls.task_finish[1] == "fail" and calls.travel == home)
timers.lost_msg(); assert(calls.msg:find("st_zch_death_lost N:wpn_pm"))
-- режим выключен — смерть не трогаем
active = false
local flags3 = { ret_value = true }
callbacks.actor_on_before_death(1, flags3); assert(flags3.ret_value == true)
-- перенос занят: повтор через таймер, после 3 попыток — автосейв на месте
active = true; calls = {}; fight = nil; travel_ok = false
zch_portal.hideout_point = function() return home end
zch_death.apply("killed")
assert(calls.autosave == nil and timers.go_home)
timers.go_home(); timers.go_home()
assert(calls.autosave[1] == "death" and mstate.death_pending == nil)
travel_ok = true
-- переход через загрузку: автосейв после загрузки
calls = {}; mstate.death_pending = true
callbacks.on_game_load(); timers.autosave_after_load()
assert(calls.autosave[1] == "death" and mstate.death_pending == nil)
-- этап 7: возврат в хайдаут больше не лечит; heal_full (лечение у торговца) — полное, части тела GAMMA тоже
local saved = {}
utils_obj = { save_var = function(_, k, v) saved[k] = v end }
zzz_player_injuries = { maxhp = { head = 11, torso = 11, leftarm = 5, rightarm = 5, leftleg = 5, rightleg = 5 },
	health = { head = 3, torso = 11, leftarm = 1, rightarm = 5, leftleg = 0, rightleg = 5 }, timedhp = { leftleg = 2 } }
active = true
db.actor.health = 0.3
for _, fn in ipairs(enter_fns) do fn({ kind = "out" }) end
for _, fn in ipairs(enter_fns) do fn({ kind = "back" }) end
assert(zzz_player_injuries.health.head == 3 and db.actor.health == 0.3, "portals: no heal")
assert(zch_death.limbs_hurt() == true)
assert(zch_death.heal_full() == true)
assert(zzz_player_injuries.health.head == 11 and zzz_player_injuries.health.leftleg == 5)
assert(zch_death.limbs_hurt() == false)
-- аптечка: здоровье полное, но часть временная — ещё ранен
zzz_player_injuries.timedhp.leftarm = 2; assert(zch_death.limbs_hurt() == true)
zch_death.heal_limbs(); assert(zch_death.limbs_hurt() == false)
assert(zzz_player_injuries.timedhp.leftleg == 0 and saved["health.leftarm"] == 5 and saved["timedhp.head"] == 0)
assert(db.actor.health == 1)
zzz_player_injuries = nil
assert(zch_death.heal_limbs() == false, "no BHS - skipped")
assert(#stats_deaths >= 1 and stats_deaths[1] == "cordon", "stats: death counted in the zone")
assert(zch_main.state().trade_restock_pending, "the trader is restocked after death")
print("ALL OK")
