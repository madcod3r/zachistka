-- Тест zch_lair (этап 3): волны логова мутантов, рюкзак после зачистки, деньги при открытии.
-- Запуск: lua5.1 tests/zch_lair_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local function load(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)()
	return env
end

-- окружение
local logged, msgs, news, money = {}, {}, {}, 0
zch_services = { pay_stars = function(n) return n end }
local state = { run_id = 7 }
zch_main = { state = function() return state end, is_active = function() return true end,
	log = function(f, ...) logged[#logged + 1] = string.format(f, ...) end }
zch_mcm = { get = function(k) return k == "enemy_mult" and 1 or nil end }
game = { translate_string = function(id) return id end }
actor_menu = { set_msg = function(_, t) msgs[#msgs + 1] = t end }
local ltx = {
	lair = { wave_next_at = "1", wave_spawn_radius = "80" },
	reward = { money_per_star = "1500", items_t1 = "medkit:2, toolkit_p", items_t5 = "medkit_scientic:2", prizes = "0, 0, 1, 2, 3",
		prizes_t5 = "toolkit_r7, sewing_kit_h, batteries_exo, af_plates_up", gun_upgraded = "5", gun_chance = "35, 100", gun_classes = "rifle" },
}
function ini_file() return { r_string_ex = function(_, s, k) return ltx[s] and ltx[s][k] end } end
local function vec(x, y, z)
	return { x = x, y = y, z = z, distance_to = function(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end }
end
local smart = { position = vec(0, 0, 0), m_level_vertex_id = 10, m_game_vertex_id = 20 }
SIMBOARD = { smarts_by_names = { lair_smart = smart }, setup_squad_and_group = function() end }
db = { actor = { position = function() return vec(100, 0, 0) end, give_money = function(_, n) money = money + n end,
	give_game_news = function(_, t, text) news[#news + 1] = text end } }
zch_spots = { candidates = function() return {
	{ pos = vec(80, 0, 0), lvid = 1, radius = 80 }, { pos = vec(-80, 0, 0), lvid = 2, radius = 80 },
	{ pos = vec(-30, 0, 0), lvid = 3, radius = 30 }, { pos = vec(55, 0, 0), lvid = 4, radius = 55 } } end }
local next_id, objects, spawned = 100, {}, {}
local squad = { add_squad_member = function(_, sec, pos, lvid, gvid)
	next_id = next_id + 1; objects[next_id] = { id = next_id }
	spawned[#spawned + 1] = { sec = sec, lvid = lvid }
	return next_id
end }
objects[1] = squad
function alife_object(id) return objects[id] end
local box_items, owners = {}, {}
function alife_create_item(sec, se, t) box_items[#box_items + 1] = sec; owners[#owners + 1] = se; return {} end
local enc = { group = "lair_dogs", smart = "lair_smart", difficulty = 2, type = "monsters",
	waves = { { { section = "dog_weak", count = 2 } }, { { section = "dog_normal", count = 2 } },
		{ { section = "pseudodog_weak", count = 1 } } } }
zch_encounters = { get = function() return enc end, is_lair = function(e) return e.type == "monsters" end,
	zone_tier = function() return zone_tier or 1 end, roll = function() return 0 end }
zch_tiers = { weapons = function(n, class) return n == 2 and class == "rifle" and { "wpn_ak74u" } or {} end }
zch_loot = load("zch_loot")
local cleared_fn
local fight_now
local escaped = {}
zch_fight = { on_cleared = function(fn) cleared_fn = fn end, current = function() return fight_now end,
	mark_escaped = function(id) escaped[#escaped + 1] = id; fight_now.npcs[id].alive = false end }
local clock = 0
function time_global() return clock end
local registered = {}
function RegisterScriptCallback(n, fn) registered[n] = fn end
local squad_fails = false
zch_squad = { spawn = function(sec, smart_name)
	if squad_fails then return nil, "create_squad failed" end
	objects[2] = squad; squad.id = 2; return squad
end }
local created_box
zch_stash = { create_box = function(p, sec) created_box = { p = p, sec = sec }; objects[500] = { id = 500 }; return 500 end }
local online = {}
local map_spots = {}
level = { vertex_position = function() return vec(0, 0, 0) end, object_by_id = function(id) return online[id] end,
	map_add_object_spot_ser = function(id, t) map_spots[id .. ":" .. t] = true end,
	map_has_object_spot = function(id, t) return map_spots[id .. ":" .. t] and 1 or 0 end,
	map_remove_object_spot = function(id, t) map_spots[id .. ":" .. t] = nil end }
local released, saved_vars = {}, {}
function alife_release(se) released[#released + 1] = se.id end
function se_save_var(id, name, key, v) saved_vars[id] = key .. "=" .. tostring(v) end

local L = load("zch_lair")
L.on_game_start()

-- 1. множитель: round, не меньше 1
local sw = L.scaled_waves(enc.waves, 1.5)
assert(sw[1][1].count == 3 and sw[3][1].count == 2)
assert(L.scaled_waves(enc.waves, 0.1)[1][1].count == 1)
assert(L.parse_items("medkit:2, toolkit_p")[2].count == 1)

-- 2. первая волна в логове, следующая — когда живых в волне <= 1, с дальней от игрока стороны
local f = { group = "lair_dogs", squad_id = 1, npcs = {} }
assert(L.start_fight(f, enc) == 2 and f.wave == 1 and spawned[1].lvid == 10, "wave 1 at the smart")
local ids = {}
for id, rec in pairs(f.npcs) do ids[#ids + 1] = id; assert(rec.role == "monster" and rec.wave == 1) end
table.sort(ids)
fight_now = f
assert(L.after_death(f) == true and not f.wave_due, "2 alive - waves left, none due")
f.npcs[ids[1]].alive = false
assert(L.after_death(f) == true and f.wave_due and f.wave == 1, "1 alive - wave 2 due, not spawned yet")
assert(L.spawn_due() == true and f.wave == 2 and not f.wave_due)
assert(spawned[3].sec == "dog_normal" and spawned[3].lvid == 4, "~40 m from the actor (x=100), not closer than 30")
-- волна не создалась (отряда нет) — повтор, бой не зачищается
f.npcs[ids[2]].alive = false
for id, rec in pairs(f.npcs) do if rec.wave == 2 then rec.alive = false end end
assert(L.after_death(f) == true and f.wave_due)
-- отряд опустел и удалён A-Life (прогон 2026-12-19) — новый отряд на логове, волна в нём
objects[1] = nil
squad_fails = true
assert(L.spawn_due() == false and f.wave_due and f.wave == 2, "spawn failed - still due")
squad_fails = false
registered.actor_on_update()
assert(f.wave == 3 and not f.wave_due and f.squad_id == 2, "retry from update, new squad")
assert(L.after_death(f) == false, "last wave - clear allowed")
-- «убить остаток боя»: невыпущенные волны пропускаются
local g = { lair = true, waves = { {}, {}, {} }, wave = 1, wave_due = true }
assert(L.skip_waves(g) == true and g.wave == 3 and not g.wave_due and L.skip_waves(g) == false)

-- передышка в тяжёлых логовах: волна ждёт wave_pause с, остаток хранится в бою
L.config().wave_pause = 3
assert(L.pause_for(enc) == nil and L.pause_for({ difficulty = 5 }) == 3 and L.pause_for(nil) == nil)
enc.difficulty = 5
local h = { group = "lair_dogs", squad_id = 2, npcs = {} }
L.start_fight(h, enc); fight_now = h
for _, rec in pairs(h.npcs) do rec.alive = false end
assert(L.after_death(h) == true and h.wave_due and h.wave_wait == 3 and L.spawn_due() == false and h.wave == 1)
for i = 1, 3 do
	assert(h.wave == 1, "still waiting"); clock = clock + 1000; registered.actor_on_update()
end
assert(h.wave == 2 and not h.wave_due and not h.wave_wait, "wave 2 after the pause")
for _, rec in pairs(h.npcs) do rec.alive = false end
L.after_death(h); assert(h.wave_wait == 3 and L.skip_waves(h) and not h.wave_wait)
-- отсчёт обороны ведёт zch_defense: логово его не трогает (2026-12-30: паузы шли вдвое быстрее)
fight_now = { defense = true, npcs = {}, wave_due = true, wave_wait = 7 }
clock = clock + 1000; registered.actor_on_update()
assert(fight_now.wave_wait == 7, "the defense pause is not ours")
enc.difficulty = 2; fight_now = f

-- 3. рюкзак: предметы, ствол тира+1 (шанс 100), деньги при первом открытии
local plan = L.stash_plan(enc)
assert(plan.money == 3000 and plan.gun == "wpn_ak74u" and #plan.items == 2)
-- последняя зона, 5 звёзд: три разных приза, ствол лучшего тира с улучшениями
zone_tier, enc.difficulty = 5, 5
local real_weapons, real_up = zch_tiers.weapons, zch_loot.upgrade_plan
zch_tiers.weapons = function(t) assert(t == 5, "no tier above the best"); return { "wpn_top" } end
zch_loot.upgrade_plan = function(_, w) assert(w == "wpn_top"); return { "up_a" } end
local top, seen = L.stash_plan(enc), {}
assert(#top.items == 4 and top.items[1].section == "medkit_scientic" and top.gun == "wpn_top" and top.upgrades[1] == "up_a")
for _, i in ipairs(top.items) do assert(not seen[i.section], "prizes differ"); seen[i.section] = true end
assert(#L.stash_plan(enc).items == 4, "the config is not spoiled")
zch_tiers.weapons, zch_loot.upgrade_plan, zone_tier, enc.difficulty = real_weapons, real_up, nil, 2
assert(plan.upgrades == nil)
ini_sys = { r_string_ex = function(_, s) return "name_" .. s end }
db.actor.alive = function() return false end
cleared_fn("lair_dogs"); assert(money == 0 and #box_items == 0, "dead actor - no reward")
db.actor.alive = function() return true end
cleared_fn("lair_dogs")
assert(created_box == nil and money == 3000, "no backpack, money at once")
assert(table.concat(box_items, ",") == "medkit,medkit,toolkit_p,wpn_ak74u", table.concat(box_items, ","))
for _, o in ipairs(owners) do assert(o == db.actor, "items go to the player") end
assert(news[#news] == "st_zch_lair_reward, name_medkit x2, name_toolkit_p, name_wpn_ak74u", news[#news])
-- рюкзак прежней версии, оставшийся в сейве: деньги при первом открытии
money = 0
state.lair_stash = { id = 500, money = 3000, group = "lair_dogs" }
map_spots["500:zch_lair_stash_location"] = true
registered.physic_object_on_use_callback({ id = function() return 999 end })
assert(money == 0, "other box - nothing")
registered.physic_object_on_use_callback({ id = function() return 500 end })
assert(money == 3000 and news[#news] == "st_zch_lair_money")
assert(not map_spots["500:zch_lair_stash_location"], "mark removed when opened")
registered.actor_on_item_take_from_box({ id = function() return 500 end })
assert(money == 3000, "paid once")
-- не логово — награды нет
enc.type = "squad"
cleared_fn("atp")
assert(money == 3000)
enc.type = "monsters"

-- 4. охота: до контакта в первой волне — нет; после контакта или со второй волны — цель «игрок»
local sq = { id = 2 }; objects[2] = sq
local h = { group = "lair_dogs", lair = true, squad_id = 2, wave = 1, npcs = {} }
assert(L.hunt(h) == false and sq.scripted_target == nil)
h.contact = true
assert(L.hunt(h) == true and sq.scripted_target == "actor")
h.contact, sq.scripted_target, h.wave = nil, nil, 2
assert(L.hunt(h) == true and sq.scripted_target == "actor", "wave 2 hunts without contact")
-- игрок подошёл к логову ближе aggro_dist (80) — стая атакует сразу, и дальше тоже
h.wave, sq.scripted_target = 1, nil
local real_pos = db.actor.position
db.actor.position = function() return vec(50, 0, 0) end
assert(L.hunt(h) == true and h.aggro and sq.scripted_target == "actor", "close actor - the pack attacks")
db.actor.position = real_pos
assert(L.hunt(h) == true, "aggro is remembered")
h.aggro, h.wave = nil, 2
-- мутантов в сети не держит логово; «показать игрока» им нельзя — движок ругается на каждый вызов
local freed = 0
h.npcs = { [41] = { alive = true }, [42] = { alive = true }, [43] = { alive = false } }
online[41] = { alive = function() return true end, remove_home = function() freed = freed + 1 end,
	make_object_visible_somewhen = function() error("stalkers only") end }
online[43] = online[41]
assert(L.release_pack(h) == 1 and freed == 1, "only alive online members")
L.hunt(h); assert(freed == 2, "hunt releases the pack")
online[41], online[43] = nil, nil

-- 4а. стая в сети в любое время суток: force_online; офлайн-отряд вплотную к игроку сначала отодвигается
local busy, checked, tele_squad = true, 0, nil
zch_travel = { is_busy = function() return busy end }
function TeleportSquad(s, p, lvid, gvid) tele_squad = { lvid = lvid, gvid = gvid } end
local function offline_squad(x) return { id = 2, online = false, position = vec(x, 0, 0),
	check_online_status = function(self) assert(self.force_online); checked = checked + 1 end } end
objects[2] = offline_squad(99)
assert(L.keep_online(h) == false and checked == 0, "not while the actor is being moved")
busy = false
assert(L.keep_online(h) == true and checked == 1 and tele_squad.lvid == 4 and tele_squad.gvid == 20, "moved away, then online")
assert(L.keep_online(h) == false and checked == 1, "once")
objects[2], tele_squad = offline_squad(0), nil
assert(L.keep_online(h) == true and not tele_squad, "far enough - stays where it is")
assert(L.keep_online(nil) == false and L.keep_online({ squad_id = 2 }) == false, "lairs only")
objects[2] = sq

-- 5. сбежавшие: далеко от логова (>150) и от игрока (>60) 30 с подряд -> удалён и засчитан
ltx.lair.escape_dist, ltx.lair.escape_actor_dist, ltx.lair.escape_sec = "150", "60", "30"
local e = { group = "lair_dogs", lair = true, contact = true, npcs = {
	[201] = { alive = true, wave = 3 }, [202] = { alive = true, wave = 3 }, [203] = { alive = true, wave = 3 } } }
fight_now = e
online[201] = { position = function() return vec(400, 0, 0) end }      -- сбежал
online[202] = { position = function() return vec(130, 0, 0) end }      -- у игрока (x=100): гонится
objects[203] = { id = 203, position = vec(10, 0, 0) }                  -- офлайн, в логове
objects[201] = { id = 201 }
assert(L.check_escaped(e, 1000) == 0, "first seen far - timer starts")
assert(L.check_escaped(e, 20000) == 0, "not yet")
assert(L.check_escaped(e, 31000) == 1 and escaped[1] == 201 and released[#released] == 201)
assert(not e.npcs[201].alive and e.npcs[202].alive and e.npcs[203].alive)
online[202] = { position = function() return vec(-300, 0, 0) end }     -- убежал от игрока и от логова
assert(L.check_escaped(e, 40000) == 0)
online[202] = { position = function() return vec(20, 0, 0) end }       -- вернулся: таймер сброшен
assert(L.check_escaped(e, 80000) == 0)
online[202] = { position = function() return vec(-300, 0, 0) end }
assert(L.check_escaped(e, 90000) == 0 and L.check_escaped(e, 110000) == 0, "timer restarted after return")
e.contact = nil
assert(L.check_escaped(e, 999999) == 0, "before contact - nobody escapes")

-- 5а. отставший: 25 с дальше 35 м и не видит игрока -> на точку волны (55,0: 45 м от игрока)
local moved_to, sees = nil, false
local far_pos = vec(0, 0, 0)
online[401] = { position = function() return far_pos end, see = function() return sees end,
	set_npc_position = function(_, p) moved_to = p end }
local s = { group = "lair_dogs", lair = true, wave = 2, npcs = { [401] = { alive = true, wave = 2 } } }
assert(L.pull_strays(s, 1000) == 0 and L.pull_strays(s, 20000) == 0 and not moved_to, "not yet")
assert(L.pull_strays(s, 26000) == 1 and moved_to.x == 55, "moved to the wave point")
moved_to, sees = nil, true
assert(L.pull_strays(s, 60000) == 0 and not moved_to, "sees the actor - left alone")
sees = false
assert(L.pull_strays(s, 61000) == 0, "timer restarted")
far_pos = vec(80, 0, 0)
assert(L.pull_strays(s, 99000) == 0 and not moved_to, "close - left alone")
online[401] = nil
objects[401] = { id = 401, position = vec(-50, 0, 0) }
local tele
function TeleportObject(id, p, lvid, gvid) tele = { id = id, lvid = lvid, gvid = gvid } end
assert(L.pull_strays(s, 100000) == 0 and L.pull_strays(s, 126000) == 1)
assert(tele.id == 401 and tele.lvid == 4 and tele.gvid == 20, "offline - alife teleport")

-- 5б. след игрока: отставший переносится туда, где игрок сам прошёл, ближайшая точка не ближе 30 м
local verts = { [71] = vec(100, 0, 68), [72] = vec(100, 0, 33), [73] = vec(100, 0, 10) }
local real_vp = level.vertex_position
level.vertex_position = function(v) return verts[v] end
for _, v in ipairs({ 71, 72, 73 }) do
	db.actor.level_vertex_id = function() return v end
	assert(L.record_trail() == true and L.record_trail() == false, "a point once")
end
assert(L.pull_strays(s, 152000) == 1 and tele.lvid == 72, "trail point, got " .. tostring(tele.lvid))
level.vertex_position, db.actor.level_vertex_id = real_vp, nil

-- 5в. игрок не видел мутанта 40 с — метка; убит — метка снята
level.map_add_object_spot = level.map_add_object_spot_ser
local visible = true
db.actor.see = function() return visible end
online[401] = {}
assert(L.mark_lost(s, 200000) == 0 and L.mark_lost(s, 239000) == 0 and L.mark_lost(s, 260000) == 0, "seen")
visible = false
assert(L.mark_lost(s, 299000) == 0 and L.mark_lost(s, 300000) == 1 and map_spots["401:red_location"])
s.npcs[401].alive = false
assert(L.mark_lost(s, 301000) == 0 and not map_spots["401:red_location"], "dead - unmarked")
online[401] = nil

-- 6. разделка ножом выключена: мёртвый мутант помечен looted
objects[300] = { id = 300, name = function() return "dog300" end }
objects[301] = { id = 301, name = function() return "boar301" end }
registered.monster_on_death_callback({ id = function() return 300 end })
registered.monster_on_death_callback({ id = function() return 301 end })   -- любой мутант, не только логова
L.forbid_butcher(9999)
assert(saved_vars[300] == "looted=true" and saved_vars[301] == "looted=true" and saved_vars[9999] == nil)

-- 7. напор: снорк на охоте дальше 15 м бежит на игрока, ближе — решает движок; чужих и других мутантов не трогаем
AC_ID = 0
local actor_obj = { id = function() return AC_ID end }
local function mob(id, sec) return { id = function() return id end, section = function() return sec end,
	alive = function() return true end, get_enemy = function(self) return self.enemy end,
	get_script = function() return true end } end
fight_now = { group = "lair_dogs", lair = true, squad_id = 2, npcs = { [61] = { alive = true }, [62] = { alive = true } } }
objects[2] = { id = 2 }
local snork, burer = mob(61, "snork_normal"), mob(62, "burer_normal")
assert(L.combat_state(snork, actor_obj, 30) == nil, "not hunting yet")
objects[2].scripted_target = "actor"
assert(L.combat_state(snork, actor_obj, 30) == 262145 and L.combat_state(snork, actor_obj, 10) == nil)
assert(L.combat_state(burer, actor_obj, 30) == nil and L.combat_state(mob(99, "snork_normal"), actor_obj, 30) == nil)
assert(L.combat_state(snork, mob(5, "x"), 30) == nil, "another enemy")
assert(CMonsterCombatAction(snork, actor_obj, 30, 1, true) == 262145 and CMonsterCombatAction(burer, actor_obj, 30) == -1)
local order
xr_logic = { mob_capture = function() order = nil end }
move = setmetatable({ run_with_leader = 7 }, { __call = function(_, how, pos) return { how = how, pos = pos } end })
cond = setmetatable({ move_end = 1 }, { __call = function() return {} end })
function action(obj, m) order = { id = obj:id(), how = m.how } end
assert(L.run_to_actor(burer) == true and order.id == 62 and order.how == 7, "the pack runs")
burer.enemy = actor_obj; order = nil
assert(L.run_to_actor(burer) == false and L.run_to_actor(mob(99, "dog")) == false and not order)
print("ALL OK")
