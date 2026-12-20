-- Тест zch_stats (этап 6): статистика забега и конец забега. Запуск: lua5.1 tests/zch_stats_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"

local state, logged, console = {}, {}, {}
local active = true
zch_main = { state = function() return state end, is_active = function() return active end,
	log = function(f, ...) logged[#logged + 1] = string.format(f, ...) end }
local next_zone, all_cleared, cur_zone = "garbage", false, "cordon"
local ENCS = { atp = { group = "atp" }, lair = { group = "lair", type = "monsters" } }
zch_encounters = { next_zone = function() return next_zone end, all_cleared = function() return all_cleared end,
	current_zone = function() return cur_zone end, get = function(g) return ENCS[g] end,
	is_lair = function(e) return e ~= nil and e.type == "monsters" end,
	zones = function() return { { name = "cordon" }, { name = "garbage" }, { name = "pripyat" } } end }
zch_challenges = { is_head_bone = function(b) return b == 15 end }
local cleared_fn, arrive_fn
zch_fight = { on_cleared = function(fn) cleared_fn = fn end }
zch_portal = { on_arrive = function(fn) arrive_fn = fn end }
local callbacks, events = {}, {}
function RegisterScriptCallback(name, fn) callbacks[name] = fn end
function CreateTimeEvent(a, b, sec, fn) events[#events + 1] = fn end
local opened = 0
zch_stats_ui = { open = function() opened = opened + 1 end }
local cfg = {}
axr_main = { config = { w_value = function(_, sec, k, v) cfg[sec .. "." .. k] = v end, save = function() end } }
function exec_console_cmd(c) console[#console + 1] = c end
local now, money = 0, 0
function time_global() return now end
db = { actor = { money = function() return money end, id = function() return 0 end } }

local S = setmetatable({}, { __index = _G }); zch_stats = S
setfenv(assert(loadfile(SCRIPTS .. "/zch_stats.script")), S)()
S.on_game_start()

-- 1. время: шаги апдейтов, большие шаги (загрузка, пауза) не считаются; по зонам
callbacks.on_game_load()
now = 0; callbacks.actor_on_update()
now = 500; callbacks.actor_on_update()
now = 1400; callbacks.actor_on_update()
now = 60000; callbacks.actor_on_update()   -- пауза 58 с — не в счёт
cur_zone = "garbage"
now = 60200; callbacks.actor_on_update()
local s = S.get()
assert(s.play_ms == 1600, "play time " .. s.play_ms)
assert(s.zones.cordon.ms == 1400 and s.zones.garbage.ms == 200)
active = false; now = 60900; callbacks.actor_on_update(); active = true
assert(s.play_ms == 1600, "mode off -> not counted")
assert(S.format_time(3723000) == "1:02:03" and S.format_time(0) == "0:00:00")

-- 2. смерти по зонам
S.on_death("cordon"); S.on_death("garbage"); S.on_death("garbage")
assert(s.deaths == 3 and s.zones.cordon.deaths == 1 and s.zones.garbage.deaths == 2)

-- 3. убийства и хедшоты: последнее попадание игрока решает; убил не игрок — не в счёт
local function npc(id) return { id = function() return id end } end
local actor_hit = { draftsman = db.actor }
callbacks.npc_on_before_hit(npc(1), actor_hit, 15)                 -- в голову
callbacks.npc_on_before_hit(npc(2), actor_hit, 15)
callbacks.npc_on_before_hit(npc(2), actor_hit, 3)                  -- потом в корпус
callbacks.monster_on_before_hit(npc(3), actor_hit, 15)
callbacks.npc_on_before_hit(npc(4), { draftsman = npc(99) }, 15)   -- попал не игрок
S.on_enemy_death(1, true); S.on_enemy_death(2, true); S.on_enemy_death(3, false); S.on_enemy_death(4, true)
assert(s.kills == 3 and s.headshots == 1, "kills " .. s.kills .. " heads " .. s.headshots)
S.on_enemy_death(1, true)   -- та же жертва снова: попадание уже забыто — убийство без хедшота
assert(s.kills == 4 and s.headshots == 1, "hit memory cleared on death")

-- 4. челленджи, энкаунтеры и логова
S.on_challenges(2, 3); S.on_challenges(0, 1)
assert(s.ch_done == 2 and s.ch_total == 4)
cleared_fn("atp"); cleared_fn("lair")
assert(s.encounters == 2 and s.lairs == 1)

-- 5. деньги: рост — заработок, трата — нет, выдача F8/старта (resync) — нет
callbacks.on_game_load()
money = 1000; now = 100000; callbacks.actor_on_update()
money = 1500; now = 101000; callbacks.actor_on_update()
money = 700; now = 102000; callbacks.actor_on_update()
money = 900; now = 103000; callbacks.actor_on_update()
money = 50900; S.resync_money()
money = 51000; now = 104000; callbacks.actor_on_update()
assert(s.money == 800, "money " .. s.money)

-- 6. строки окна
local rows = S.rows()
assert(rows[1][1] == "st_zch_stats_time" and rows[4][2] == "1 (25%)" and rows[5][2] == "2 / 4"
	and rows[6][2] == "2 (1)" and rows[7][2] == "800 RU")
local zr = S.zone_rows()
assert(#zr == 2 and zr[1][1] == "cordon" and zr[2][1] == "garbage" and zr[2][3] == 2, "zones in run order")
assert(S.summary():find("kills 4", 1, true))

-- 7. конец забега: только возврат в последней зоне, где всё зачищено
arrive_fn({ kind = "back" })
assert(#events == 0 and not s.finish_pending, "not the last zone")
next_zone = nil
arrive_fn({ kind = "back" })
assert(#events == 0, "last zone, not all cleared")
all_cleared = true
arrive_fn({ kind = "out" })
assert(#events == 0, "portal out does not finish")
arrive_fn({ kind = "back" })
assert(s.finish_pending and #events == 1 and logged[#logged]:find("RUN COMPLETE", 1, true))
events[1](); assert(opened == 1)
-- после загрузки окно снова (автосейв сохранил флаг)
callbacks.on_game_load(); assert(#events == 2)
-- «Остаться» — больше само не появляется
S.stay()
assert(s.finished and not s.finish_pending)
arrive_fn({ kind = "back" }); callbacks.on_game_load()
assert(#events == 2, "finished -> no window")
-- «Новый забег»: флаг галочки и главное меню
S.new_run()
assert(cfg["character_creation.zch_new_run"] == true and console[#console] == "main_menu on")

print("ALL OK")
