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
local state = { run_id = 7 }
zch_main = { state = function() return state end, is_active = function() return true end,
	log = function(f, ...) logged[#logged + 1] = string.format(f, ...) end }
zch_mcm = { get = function(k) return k == "enemy_mult" and 1 or nil end }
game = { translate_string = function(id) return id end }
actor_menu = { set_msg = function(_, t) msgs[#msgs + 1] = t end }
local ltx = {
	lair = { wave_next_at = "1", wave_spawn_radius = "80" },
	reward = { money_per_star = "1500", items = "medkit:2, toolkit_p", gun_chance = "100", gun_classes = "rifle" },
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
	{ pos = vec(-30, 0, 0), lvid = 3, radius = 30 } } end }
local next_id, objects, spawned = 100, {}, {}
local squad = { add_squad_member = function(_, sec, pos, lvid, gvid)
	next_id = next_id + 1; objects[next_id] = { id = next_id }
	spawned[#spawned + 1] = { sec = sec, lvid = lvid }
	return next_id
end }
objects[1] = squad
function alife_object(id) return objects[id] end
local box_items = {}
function alife_create_item(sec, se, t) box_items[#box_items + 1] = sec; return {} end
local enc = { group = "lair_dogs", smart = "lair_smart", difficulty = 2, type = "monsters",
	waves = { { { section = "dog_weak", count = 2 } }, { { section = "dog_normal", count = 2 } },
		{ { section = "pseudodog_weak", count = 1 } } } }
zch_encounters = { get = function() return enc end, is_lair = function(e) return e.type == "monsters" end,
	zone_tier = function() return 1 end, roll = function() return 0 end }
zch_tiers = { weapons = function(n, class) return n == 2 and class == "rifle" and { "wpn_ak74u" } or {} end }
zch_loot = load("zch_loot")
local cleared_fn
local fight_now
zch_fight = { on_cleared = function(fn) cleared_fn = fn end, current = function() return fight_now end }
function time_global() return 0 end
local registered = {}
function RegisterScriptCallback(n, fn) registered[n] = fn end
local created_box
zch_stash = { create_box = function(p, sec) created_box = { p = p, sec = sec }; objects[500] = { id = 500 }; return 500 end }
level = { vertex_position = function() return vec(0, 0, 0) end }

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
assert(spawned[3].sec == "dog_normal" and spawned[3].lvid == 2, "far side from the actor (x=100)")
assert(msgs[#msgs] == "st_zch_lair_wave")
-- волна не создалась (отряда нет) — повтор, бой не зачищается
f.npcs[ids[2]].alive = false
for id, rec in pairs(f.npcs) do if rec.wave == 2 then rec.alive = false end end
assert(L.after_death(f) == true and f.wave_due)
objects[1] = nil
assert(L.spawn_due() == false and f.wave_due and f.wave == 2, "spawn failed - still due")
objects[1] = squad
registered.actor_on_update()
assert(f.wave == 3 and not f.wave_due, "retry from update")
assert(L.after_death(f) == false, "last wave - clear allowed")

-- 3. рюкзак: предметы, ствол тира+1 (шанс 100), деньги при первом открытии
local plan = L.stash_plan(enc)
assert(plan.money == 3000 and plan.gun == "wpn_ak74u" and #plan.items == 2)
cleared_fn("lair_dogs")
assert(created_box.sec == "zch_lair_stash" and created_box.p.lvid == 10)
assert(table.concat(box_items, ",") == "medkit,medkit,toolkit_p,wpn_ak74u", table.concat(box_items, ","))
assert(state.lair_stash.id == 500 and news[#news] == "st_zch_lair_stash")
registered.physic_object_on_use_callback({ id = function() return 999 end })
assert(money == 0, "other box - nothing")
registered.physic_object_on_use_callback({ id = function() return 500 end })
assert(money == 3000 and news[#news] == "st_zch_lair_money")
registered.actor_on_item_take_from_box({ id = function() return 500 end })
assert(money == 3000, "paid once")
-- не логово — рюкзака нет
enc.type = "squad"; created_box = nil
cleared_fn("atp")
assert(created_box == nil)
print("ALL OK")
