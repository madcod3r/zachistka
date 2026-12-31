-- Тест zch_modifiers: случайные погодные/временные модификаторы, применение, бонус. Запуск: lua5.1 tests/zch_modifiers_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
first = {}; function RegisterScriptCallback(n, fn) first[n] = fn end
commands, god = {}, false   -- g_god на время скачка часов
function get_console_cmd(_, name) assert(name == "g_god"); return god end
function exec_console_cmd(c) commands[#commands + 1] = c end
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local CONFIGS = ROOT .. "/mod/gamedata/configs"

function ini_file(path)
	local secs, cur = {}, nil
	for line in io.lines(CONFIGS .. "/" .. path:gsub("\\", "/")) do
		line = line:gsub(";.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local s = line:match("^%[([^%]]+)%]")
		if s then cur = s; secs[s] = {}
		elseif cur and line ~= "" then local k, v = line:match("^([^=]-)%s*=%s*(.*)$"); if v and not v:find('"') then v = v:gsub("%s", "") end -- пробелы выкидывает и движок
			; if k then secs[cur][k] = v end end
	end
	return { r_string_ex = function(_, s, k) local v = secs[s] and secs[s][k]; if v ~= "" then return v end end }
end
game = { translate_string = function(id) return id end }
local state, logged = {}, {}
zch_main = { state = function() return state end, is_active = function() return true end,
	log = function(f, ...) logged[#logged + 1] = string.format(f, ...) end, dbg = function() end }
local chance = 15
zch_mcm = { get = function(k) if k == "modifier_chance" then return chance end end }
local cleared_fn, enter_fn, arrive_fn
zch_fight = { on_cleared = function(fn) cleared_fn = fn end }
zch_portal = { on_enter = function(fn) enter_fn = fn end, on_arrive = function(fn) arrive_fn = fn end }
local money, news, msg = 0, {}, nil
db = { actor = { give_money = function(_, n) money = money + n end,
	give_game_news = function(_, title, text) news[#news + 1] = text end } }
actor_menu = { set_msg = function(_, t) msg = t end }
local hh, mm, moved = 14, 30, nil
level = { get_time_hours = function() return hh end, get_time_minutes = function() return mm end,
	change_game_time = function(d, h, m) moved = { d, h, m } end }
local wm = { presets = { clear = { w_clear1 = true }, foggy = { w_foggy1 = true }, storm = { w_storm1 = true }, rain = { w_rain1 = true } },
	weatherType = "atmosfear", reset_change_date = function(self, c) self.reset = c end,
	select_weather = function(self, now) self.selected = now end }
level_weathers = { get_weather_manager = function() return wm end }
function random_key_table(t) for k in pairs(t) do return k end end
local events = {}
function CreateTimeEvent(ev, id, sec, fn) events[ev .. ":" .. id] = { sec = sec, fn = fn } end

local M = setmetatable({}, { __index = _G }); zch_modifiers = M
setfenv(assert(loadfile(SCRIPTS .. "/zch_modifiers.script")), M)()
M.on_game_start()

-- 1. конфиг: только погода и время; ночь+туман — только 5 звёзд
local ids = {}
for _, m in ipairs(M.config().list) do ids[#ids + 1] = m.id end
assert(table.concat(ids, ",") == "night,fog,storm,rain,night_fog", table.concat(ids, ","))
assert(#M.eligible(4, 2) == 4 and #M.eligible(5, 2) == 5, "night_fog at 5 stars only")
-- «Ночь» не на Кордоне (T1): нет налобного фонаря (автор 2026-12-20)
local function has(list, id) for _, m in ipairs(list) do if m.id == id then return true end end end
assert(not has(M.eligible(5, 1), "night") and not has(M.eligible(5, 1), "night_fog") and #M.eligible(5, 1) == 3)
assert(not has(M.eligible(3), "night"), "no tier - T1")
zch_encounters = { zone_tier = function() return 1 end }
for i = 1, 3 do assert(M.roll("x", 5, function(n) return i end) ~= "night") end
zch_encounters.zone_tier = function() return 2 end
assert(M.roll("x", 5, function(n) return 1 end) == "night", "T2 - night allowed")
state.modifier = nil
-- ночь вдвое реже прочих: на 4 звёздах — 1 из 7, на 5 вместе с туманной — 1 из 4
local function share(stars) local n, first = 0; for k = 1, 100 do local c = 0; local id = M.roll("x", stars, function() c = c + 1; return c == 1 and 1 or k end); if id:find("night") then n = n + 1 end end return n end
assert(share(4) == 14 and share(5) == 25, share(4) .. " " .. share(5)); state.modifier = nil
assert(M.chance(1) == 15 and M.chance(5) == 75 and M.chance(9) == 100, "chance grows with stars, capped")

-- 2. бросок: выше шанса — нет; ниже — модификатор из пула
assert(M.roll("atp", 2, function(n) return 31 end) == nil and M.current() == nil, "31 > 30")
assert(M.roll("atp", 2, function(n) return 30 end) == "fog" and M.current().stars == 2)
chance = 0
assert(M.roll("atp", 5, function(n) return 1 end) == nil, "chance 0 - none")
chance = 15
-- прежнее значение MCM (15) меняется один раз; своё — не трогаем
local saved, set = {}, nil
axr_main = { config = { r_value = function(_, _, k) return saved[k] end, w_value = function(_, _, k, v) saved[k] = v end, save = function() end } }
ui_mcm = { set = function(k, v) set = k .. "=" .. v end }; zch_mcm.defaults = { modifier_chance = 8 }
assert(M.lower_chance() and set == "zch/modifier_chance=8"); set = nil; assert(not M.lower_chance() and not set)
saved = {}; chance = 30; assert(M.lower_chance() and not set); chance = 15

-- 3. минуты до часа (по кругу через полночь)
assert(M.minutes_until(23, 14, 30) == 8 * 60 + 30)
assert(M.minutes_until(23, 23, 0) == 0 and M.minutes_until(2, 23, 30) == 2 * 60 + 30)

-- 4. вход в портал: ночь — часы до 23:00; погода — цикл менеджера и сброс периода
state.modifier = { group = "atp", id = "night_fog", stars = 5 }
enter_fn({ kind = "out" })
assert(moved[1] == 0 and moved[2] == 8 and moved[3] == 30, "clock +8:30")
assert(wm.cycle == "foggy" and wm.preset == "w_foggy1" and wm.reset == true and wm.selected == true)
local function count(pat) local n = 0; for _, l in ipairs(logged) do if l:find(pat, 1, true) then n = n + 1 end end; return n end
enter_fn({ kind = "out" }); assert(count("night_fog applied") == 1, "applied once")
-- прибытие: сообщение по центру и в новостях, один раз
arrive_fn({ kind = "out" })
assert(msg == "st_zch_mod_active" and #news == 1 and news[1]:find("st_zch_mod_night_fog_desc", 1, true))
arrive_fn({ kind = "out" }); assert(#news == 1, "announced once")

-- 5. погоды нет на уровне (подземка) — лог, без падения
moved = nil
state.modifier = { group = "x", id = "rain", stars = 1 }
wm.presets.rain = nil
enter_fn({ kind = "out" })
assert(moved == nil and logged[#logged]:find("weather false", 1, true), logged[#logged])
wm.presets.rain = { w_rain1 = true }

-- 5б. менеджер GAMMA (Atmospherics): нет reset_change_date, план дня заменяется одним сегментом
local gwm = { presets = { clear = { w_clear2 = true }, storm = { w_storm2 = true } }, day_plan = { { minute = 1, cycle = "clear" } }, day_plan_index = 3,
	abs_schedule_minute = function() return 1000 end, select_weather = function(self, now) self.selected = now end }
level_weathers.get_weather_manager = function() return gwm end
state.modifier = { group = "x", id = "storm", stars = 1 }
enter_fn({ kind = "out" })
assert(gwm.cycle == "storm" and gwm.preset == "w_storm2" and gwm.selected == true)
assert(#gwm.day_plan == 1 and gwm.day_plan[1].minute == 1000 + M.HOLD_MINUTES and gwm.day_plan[1].cycle == "storm"
	and gwm.day_plan_index == 1)
-- менеджер падает — лог, вход в портал не падает
gwm.select_weather = function() error("boom") end
state.modifier = { group = "x", id = "storm", stars = 1 }
enter_fn({ kind = "out" })
assert(logged[#logged - 1]:find("! modifier: weather", 1, true), logged[#logged - 1])
level_weathers.get_weather_manager = function() return wm end

-- 6. бонус: только за зачистку своего боя, при возврате; money x звёзды
state.modifier = { group = "atp", id = "night", stars = 3, applied = true }
cleared_fn("farm"); enter_fn({ kind = "back" })
assert(money == 0 and M.current() ~= nil, "other fight cleared - no bonus")
cleared_fn("atp"); enter_fn({ kind = "back" })
assert(money == 300 * 3 and M.current() == nil and news[#news] == "st_zch_mod_paid")
-- 6б. обычные условия (проверка автора: после «Ночи» ночь везде, «Гроза» ложилась на ночь)
-- возврат в хайдаут ночью: часы до 10:00, ясно
hh, mm, moved = 23, 30, nil; wm.cycle = "storm"
enter_fn({ kind = "back" })
assert(moved and moved[2] == 10 and moved[3] == 30 and wm.cycle == "clear", "hideout: morning and clear")
-- днём часы не трогаются, погода — ясно
hh, mm, moved = 14, 0, nil; wm.cycle = "rain"
enter_fn({ kind = "back" }); assert(moved == nil and wm.cycle == "clear")
-- высадка без модификатора ночью — утро и ясно
state.modifier = nil; hh, mm, moved = 2, 0, nil; wm.cycle = "storm"
enter_fn({ kind = "out" })
assert(moved and moved[2] == 8 and moved[3] == 0 and wm.cycle == "clear", "no modifier: morning and clear")
-- «Гроза» ночью — гроза днём, а не ночь + гроза
state.modifier = { group = "atp", id = "storm", stars = 1 }; hh, mm, moved = 23, 0, nil
enter_fn({ kind = "out" })
assert(moved and moved[2] == 11 and wm.cycle == "storm", "storm in daytime")
-- «Ночь» в грозу — ночь без грозы
state.modifier = { group = "atp", id = "night", stars = 1 }; hh, mm, moved = 14, 0, nil; wm.cycle = "storm"
enter_fn({ kind = "out" })
assert(moved and moved[2] == 9 and wm.cycle == "clear", "night without storm")
assert(M.is_day(7) and M.is_day(19) and not M.is_day(20) and not M.is_day(3))
state.modifier = nil; hh, mm = 14, 30

-- сброс (смерть/отмена) — без бонуса
state.modifier = { group = "atp", id = "fog", stars = 1 }
M.drop("death"); cleared_fn("atp"); assert(M.pay() == 0 and money == 900)

-- 7. шанс 0 — модификаторов нет
chance = 0
assert(M.roll("atp", 1, function() return 100 end) == nil)

-- 8. перемотка часов: состояние персонажа после скачка возвращается (хуже — вернуть, лучше — оставить)
local function actor_with(v)
	local a = {}
	for k, x in pairs(v) do a[k] = x end
	for _, k in ipairs({ "health", "satiety", "power", "psy_health", "radiation", "bleeding" }) do
		a["change_" .. k] = function(self, d) self[k] = self[k] + d end
	end
	return a
end
local a = actor_with({ health = 0.9, satiety = 0.8, power = 1, psy_health = 1, radiation = 0, bleeding = 0 })
local snap = M.condition_snapshot(a)
a.health, a.satiety, a.radiation, a.bleeding, a.power = 0.45, 0.1, 0.2, 0.5, 1
assert(M.condition_restore(a, snap) == 4)
assert(math.abs(a.health - 0.9) < 1e-9 and math.abs(a.satiety - 0.8) < 1e-9 and a.radiation == 0 and a.bleeding == 0)
a.health = 1
assert(M.condition_restore(a, snap) == 0 and a.health == 1, "better than before - untouched")
-- через apply: снимок до change_game_time, восстановление событием
local old_actor = db.actor; commands = {}
db.actor = actor_with({ health = 1, satiety = 0.7, power = 1, psy_health = 1, radiation = 0, bleeding = 0,
	give_money = old_actor.give_money, give_game_news = old_actor.give_game_news })
level.change_game_time = function(d, h, m) moved = { d, h, m }; db.actor.health = 0.5; db.actor.satiety = 0.05 end
events = {}; hh, mm = 14, 0
state.modifier = { group = "atp", id = "night", stars = 1 }
assert(M.apply() and events["zch_modifiers:restore"], "restore scheduled")
assert(table.concat(commands, ",") == "g_god on", "no pain while the clock jumps")
assert(events["zch_modifiers:restore"].fn() == true)
assert(db.actor.health == 1 and math.abs(db.actor.satiety - 0.7) < 1e-9, "health and satiety back")
assert(table.concat(commands, ",") == "g_god on,g_god off")
god, commands, hh = true, {}, 14; state.modifier = { group = "atp", id = "night", stars = 1 }; M.apply(); events["zch_modifiers:restore"].fn(); assert(#commands == 0, "his own god mode is left alone")
db.actor = old_actor
-- уровень сменился раньше возврата: неуязвимость снимается при загрузке, а чужая не трогается
god, commands = false, {}; state.clock_shield = true; first.actor_on_first_update(); assert(commands[1] == "g_god off" and not state.clock_shield)
first.actor_on_first_update(); assert(#commands == 1)
print("ALL OK")
