-- Тест zch_garrison: группы держат места и вступают в бой по очереди. Запуск: lua5.1 tests/zch_garrison_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local ltx = { wake_dist = "6", final_count = "2", reveal_sec = "15", stall_sec = "30",
	hold_chance = "novice:0, experienced:0.5", panic_chance = "novice:0.5", flank_chance = "novice:0.3" }
function ini_file() return { r_string_ex = function(_, s, k) return s == "garrison" and ltx[k] or nil end } end
local clock, f = 0, nil
function time_global() return clock end
function IsWounded() return false end
zch_main = { dbg = function() end, is_active = function() return true end, log = function(m, e) if m:sub(1, 1) == "!" then error(m .. tostring(e)) end end }
zch_fight = { current = function() return f end }
local wall = true; local free = 99; zch_spots = { sees = function() return false end, covered = function() return wall end, free_dist = function() return free end }
local cb = {}
local said = {}; zch_voice = { say = function(n, k) said[k] = (said[k] or 0) + 1 end, nearest_says = function(_, k) said[k] = (said[k] or 0) + 1 end }
function RegisterScriptCallback(n, fn) cb[n] = fn end
danger_object = { grenade = 9 }
local orig_calls = 0
xr_combat = { set_combat_type = function(npc, _, t) orig_calls = orig_calls + 1
	t.script_combat_type = nil; db.storage[npc:id()].script_combat_type = nil end }
local actor_pos = { x = 100, y = 0, z = 0 }
db = { storage = {}, actor = { id = function() return 0 end, position = function() return actor_pos end, level_vertex_id = function() return 77 end, health = 1, bleeding = 0 } }
local objs = {}
local sent, state, posted, look_inits, look_at = {}, {}, {}, 0, {}
game_object = { level_path = 1 }; move = { line = 1 }
utils_obj = { send_to_nearest_accessible_vertex = function(n, l) sent[n:id()] = l; return l end }
state_mgr = { set_state = function(n, st, _, _, e) state[n:id()] = st; look_at[n:id()] = e and e.look_position end }
function vector() return { set = function(s, x, y, z) s.x, s.y, s.z = x, y, z; return s end } end
local stood = {}
zch_ai = { stand_up = function(n) stood[n:id()] = true end, move_post = function(id, l, look) posted[id] = { l, look } end }
local base_runs = 0
local function camper_class() return { initialize = function() look_inits = look_inits + 1 end, execute = function() base_runs = base_runs + 1 end } end
xr_combat_camper = { action_shoot = camper_class(), action_look_around = camper_class() }
level = { object_by_id = function(id) return objs[id] end,
	vertex_position = function(l) return { x = l, y = l == 31 and 8 or 0, z = 0 } end }
local function npc(id) local o = { told = 0, sees = false, danger = nil }
	o.id = function() return id end; o.alive = function() return f.npcs[id].alive end
	o.see = function() return o.sees end; o.best_danger = function() return o.danger end
	o.make_object_visible_somewhen = function() o.told = o.told + 1 end
	o.pos = { x = id * 10, y = 0, z = 0 }; o.position = function() return o.pos end; o.level_vertex_id = function() return 5 end
	o.health = 1; o.critically_wounded = function() return o.down == true end; o.object = function() return o.grenade end
	for _, m in ipairs({ "set_path_type", "set_detail_path_type", "set_desired_direction", "set_desired_position" }) do o[m] = function() end end
	objs[id] = o; db.storage[id] = { combat = {} }; return o end
local registered, setups = {}, {}
smart_terrain = { se_smart_terrain = { register_npc = function(_, o) registered[o.id] = true end },
	setup_gulag_and_logic_on_spawn = function(_, _, se) setups[se.id] = se.m_smart_terrain_id end }
zch_hands = { draw = function(n) return n.drawing == true end, quick_aim = function(n, ms) n.aim = ms end, trigger = function(n) return n.turning == true end }
zch_tactics = setmetatable({}, { __index = _G })   -- роли выключены (on = 0), они — в zch_tactics_test
setfenv(assert(loadfile(SCRIPTS .. "/zch_tactics.script")), zch_tactics)()
local G = setmetatable({}, { __index = _G }); zch_garrison = G
setfenv(assert(loadfile(SCRIPTS .. "/zch_garrison.script")), G)()
G.on_game_start()
local function start()
	f = { group = "atp", garrison = true, awake = {}, npcs = {} }
	for id, g in pairs({ [1] = "north", [2] = "north", [3] = "east", [4] = "east", [5] = "hunt", [6] = "south" }) do
		f.npcs[id] = { alive = true, group = g, lvid = id * 10, role = "assault" }; npc(id)
	end
	f.npcs[7] = { alive = true, group = "hunt", role = "assault" }; npc(7)   -- лишний, без места
	actor_pos = { x = 100, y = 0, z = 0 }
	cb.on_game_load()
end
local function tick(n) for _ = 1, n or 1 do clock = clock + 1000; cb.actor_on_update() end end
local function kill(id) f.npcs[id].alive = false; cb.npc_on_death_callback(objs[id]) end

-- до контакта все держат места, даже если игрок рядом; умное поведение GAMMA выключено
start(); actor_pos.x = 11; tick(2)
assert(G.is_held(1) and G.is_held(5) and not G.is_held(7) and next(f.awake) == nil)
assert(db.storage[1].script_combat_type == "camper" and db.storage[1].combat.script_combat_type == "camper")
assert(db.storage[1].__wounded_execution_lockout > clock)

-- контакт: только охотники; боевая схема у них обычная, им сказано, где игрок
actor_pos.x = 100; f.contact = true; tick()
assert(f.awake.hunt and G.is_awake(5) and G.is_awake(7) and G.is_held(1) and G.is_held(3) and G.is_held(6))
assert(objs[5].told >= 1 and objs[1].told == 0 and db.storage[5].script_combat_type == nil)
local told = objs[5].told; tick(15); assert(objs[5].told == told + 1, "reminded every reveal_sec")

-- шум и трупы место не меняют, граната — да
local flags = { ret_value = true }; objs[1].danger = { type = function() return 4 end }
cb.npc_on_eval_danger(objs[1], flags); assert(flags.ret_value == false)
flags.ret_value = true; objs[1].danger = { type = function() return 9 end }
cb.npc_on_eval_danger(objs[1], flags); assert(flags.ret_value == true, "runs from a grenade")
flags.ret_value = true; objs[5].danger = objs[6].danger; cb.npc_on_eval_danger(objs[5], flags); assert(flags.ret_value == true)

-- игрок вошёл к восточным — проснулись только они; этажом выше/ниже — не рядом
actor_pos.x = 33; tick(); assert(f.awake.east and G.is_held(1) and G.is_held(6))
start(); f.npcs[3].lvid = 31; f.npcs[4].alive = false; f.contact = true; actor_pos.x = 31; tick(); assert(not f.awake.east, "another floor")

-- ранение и смерть будят свою группу; чужой выстрел и тихое убийство — нет
start(); cb.npc_on_hit_callback(objs[1], 0.2, nil, objs[3]); assert(not f.awake.north)
kill(6); assert(not f.awake.south, "quiet kill")
cb.npc_on_hit_callback(objs[1], 0.2, nil, db.actor); assert(f.awake.north and G.is_awake(2) and G.is_held(3))
f.contact = true; kill(3); assert(f.awake.east)

-- последние final_count — все к игроку
start(); f.contact = true; kill(5); kill(7); f.awake.hunt = true
for _, id in ipairs({ 1, 2, 3 }) do f.npcs[id].alive = false end
tick(); assert(f.awake.east and f.awake.south, "last two")

-- тишина: охотники мертвы, никто не видит — ближайшая группа; видит — ждём
start(); f.contact = true; f.awake.hunt = true; f.npcs[5].alive = false; f.npcs[7].alive = false
objs[1].sees = true; tick(40); assert(not f.awake.south)
objs[1].sees = false; tick(29); assert(not f.awake.south); tick(); assert(f.awake.south and G.is_held(1), "the nearest one")

-- обычный бой и зачищенный — модуль молчит
f.garrison = nil; assert(not G.is_held(1) and not G.is_awake(6)); tick()
f.garrison = true; f.cleared = true; assert(not G.is_held(1))

-- отход: погиб боец — остальные один раз на места отхода, группа снова держит оборону
start(); f.contact = true; tick(); f.npcs[2].fall = { lvid = 50, look = 90 }
G.wake("north", "test"); assert(G.is_awake(2)); f.flank = {}
kill(1); assert(G.is_held(2) and G.goal(2) == 50 and f.npcs[2].lvid == 50 and posted[2][1] == 50 and posted[2][2] == 90)
assert(db.storage[2].script_combat_type == "camper" and not f.awake.north)
cb.npc_on_hit_callback(objs[2], 0.2, nil, db.actor); assert(G.goal(2) == 50 and not f.awake.north, "a hit does not stop it")
-- camper ведёт к месту, а не стреляет стоя; дошёл — обычная оборона
local act = { object = objs[2] }
xr_combat_camper.action_shoot.initialize(act); local inits = look_inits
xr_combat_camper.action_shoot.execute(act); assert(sent[2] == 50 and state[2] == "raid" and base_runs == 0, "starts at a walk")
objs[2].pos = { x = 50, y = 0, z = 0 }; tick(); assert(G.goal(2) == nil and G.is_held(2))
xr_combat_camper.action_shoot.execute(act); assert(base_runs == 1 and look_inits == inits + 1, "holds again")
cb.npc_on_hit_callback(objs[2], 0.2, nil, db.actor); assert(f.awake.north, "hit in the new place - attacks")
-- второй раз не отходит; без мест отхода — атака, как раньше
assert(not G.fall_back(f, "north", "again")); kill(3); assert(f.awake.east and G.goal(4) == nil)
-- тяжело ранен — отход; игрок у нового места — атака; не успел — держит, где стоит
start(); f.contact = true; tick(); f.flank = {}; f.npcs[2].fall = { lvid = 50, look = 0 }; objs[1].health = 0.2
cb.npc_on_hit_callback(objs[1], 0.5, nil, db.actor); assert(G.goal(2) == 50 and not f.awake.north)
tick(21); assert(G.goal(2) == nil and f.npcs[2].lvid == 5 and posted[2][1] == 5 and G.is_held(2))
start(); f.contact = true; tick(); f.flank = {}; f.npcs[2].fall = { lvid = 50, look = 0 }; actor_pos.x = 53; kill(1); assert(f.awake.north and not G.goal(2))
-- обход: ближний прямо, дальний — через точку с другой стороны; увидел игрока — бой
level.vertex_position = function(l) return ({ [200] = { x = 120, y = 0, z = 0 }, [201] = { x = 85, y = 0, z = 0 },
	[202] = { x = 100, y = 0, z = 25 } })[l] or { x = l, y = 0, z = 0 } end
start(); f.flank = { 200, 201, 202 }; objs[5].pos = { x = 80, y = 0, z = 0 }; objs[7].pos = { x = 70, y = 0, z = 5 }
f.contact = true; tick(); assert(G.goal(5) == nil and G.goal(7) == 202, "200 is behind the player's back, 201 is no way round")
assert(db.storage[7].script_combat_type == "camper" and db.storage[5].script_combat_type == nil)
local told7 = objs[7].told; objs[7].sees = true; tick(); assert(G.goal(7) == nil and G.is_awake(7) and db.storage[7].script_combat_type == nil)
assert(objs[7].told > told7); objs[7].sees = false; tick(3); assert(G.goal(7) == nil, "only once")
-- без точек обхода — как раньше
start(); f.contact = true; tick(3); assert(G.goal(5) == nil and G.goal(7) == nil and G.is_awake(7))
f.npcs[7].order = { kind = "flank", lvid = 202, till = 1e9 }; cb.on_game_load(); assert(G.goal(7) == nil)
assert(math.abs(G.path_dist({ x = 0, z = 0 }, { x = 10, z = 0 }, { x = 5, z = 3 }) - 3) < 1e-6)

-- смена места: держит, видит игрока move_sec — на запасное, потом обратно; без строки flank — стоит
start(); f.contact = true; f.flank = {}; f.npcs[1].alt = { lvid = 14, look = 30 }; f.npcs[1].look = 60; objs[1].sees = true
tick(7); assert(G.goal(1) == nil); tick(); assert(G.goal(1) == 14 and G.is_held(1) and posted[1][1] == 14 and posted[1][2] == 30)
objs[1].pos.x = 14; tick(); assert(G.goal(1) == nil and f.npcs[1].alt.lvid == 10 and f.npcs[1].alt.look == 60)
tick(8); assert(G.goal(1) == 10, "and back")
start(); f.contact = true; f.npcs[1].alt = { lvid = 14, look = 30 }; objs[1].sees = true; tick(20); assert(G.goal(1) == nil)
-- характер: опытный после первой раны меняет место, вторая поднимает группу; новичок бежит один
local rnd = 0.4; local real_random = math.random; math.random = function() return rnd end
start(); f.contact = true; f.flank = {}; tick(); f.npcs[1].alt = { lvid = 14, look = 30 }; f.npcs[1].rank = "experienced"
cb.npc_on_hit_callback(objs[1], 0.1, nil, db.actor); assert(G.goal(1) == 14 and not f.awake.north)
objs[1].pos.x = 14; tick(); cb.npc_on_hit_callback(objs[1], 0.1, nil, db.actor); assert(f.awake.north and not G.goal(1))
start(); f.contact = true; f.flank = {}; tick(); f.npcs[1].fall = { lvid = 40, look = 0 }; f.npcs[1].rank = "novice"
cb.npc_on_hit_callback(objs[1], 0.1, nil, db.actor); assert(G.goal(1) == 40 and not f.awake.north and G.goal(2) == nil)
start(); f.contact = true; f.flank = {}; tick(); f.npcs[1].fall = { lvid = 40, look = 0 }; f.npcs[1].rank = "novice"; rnd = 0.9
cb.npc_on_hit_callback(objs[1], 0.1, nil, db.actor); assert(f.awake.north, "no panic - attacks")
-- новичок в обход не пошёл
start(); f.flank = { 202 }; objs[5].pos.x = 80; objs[7].pos = { x = 70, y = 0, z = 5 }; f.npcs[7].rank = "novice"
f.contact = true; tick(2); assert(G.goal(7) == nil and f.npcs[7].flanked)
math.random = real_random
-- граната: только если игрок сидит на месте grenade_camp, с паузой; чужие NPC и обычные бои — не трогаем
start(); f.flank = {}; f.contact = true; local function may(n) local fl = { ret_value = true }; cb.npc_on_should_throw(n or objs[5], fl); return fl.ret_value end
tick(); assert(not may()); tick(19); assert(not may()); tick(1); assert(may() and may()); tick(3); assert(not may(), "pause")
tick(23); assert(may()); actor_pos.x = 110; tick(4); assert(not may(), "the player has moved")
f.flank = nil; assert(may(), "no tactics - the engine decides"); assert(may({ id = function() return 99 end }))
local given = {}; function alife_create_item(sec, se) given[#given + 1] = sec; return {} end
G.give_grenade({ id = 1 }, 1); G.give_grenade({ id = 2 }, nil); assert(#given == 1 and given[1] == "grenade_rgd5")

-- передышка: игрок тяжело ранен — атакующие ждут в укрытии, спящие и отходящие не тронуты
local function hurt(h, b) db.actor.health, db.actor.bleeding = h, b or 0 end
local function ready() hurt(1); start(); f.flank = {}; f.contact = true; tick(2); hurt(0.3) end
ready(); objs[5].best_cover = function() return { level_vertex_id = function() return 47 end } end
f.npcs[6].order = { kind = "fall", lvid = 90, look = 0, till = clock + 60000 }
local t5 = objs[5].told; tick()
assert(G.goal(5) == 47 and G.goal(7) == 5 and G.goal(1) == nil and G.goal(6) == 90)
assert(db.storage[5].script_combat_type == "camper" and G.is_awake(5))
local a5 = { object = objs[5] }; base_runs = 0
xr_combat_camper.action_look_around.execute(a5); assert(sent[5] == 47 and base_runs == 0, "goes to the cover")
objs[5].sees = true; xr_combat_camper.action_shoot.execute(a5); assert(base_runs == 1, "sees the player - shoots"); objs[5].sees = false
objs[5].pos.x = 47; tick(); xr_combat_camper.action_look_around.execute(a5); assert(base_runs == 2 and G.goal(5) == 47, "waits there")
assert(not may(), "no grenades meanwhile")
G.wake("north", "test"); tick(); assert(G.goal(1) == 5 and G.goal(2) == 5, "the ones who woke up wait too")
cb.npc_on_hit_callback(objs[7], 0.1, nil, db.actor); tick(); assert(G.goal(7) == nil and G.goal(5) == 47, "whom he shoots, attacks")
tick(8); assert(G.goal(5) == 47 and objs[5].told == t5); tick(); assert(G.goal(5) == nil and objs[5].told > t5)
assert(db.storage[5].script_combat_type == nil)
tick(58); assert(G.goal(5) == nil, "the gap"); tick(3); assert(G.goal(5) ~= nil, "again after the gap")
-- кровотечение считается только вместе с потерей здоровья; здоров, нет атакующих, нет строки flank — нет передышки
ready(); hurt(0.5, 0.2); tick(); assert(not G.goal(5)); hurt(0.9, 0.8); tick(); assert(not G.goal(5)); hurt(0.5, 0.8); tick(); assert(G.goal(5))
start(); f.contact = true; tick(2); hurt(0.1); tick(3); assert(not G.goal(5), "only with the tactics")
-- обход сорван передышкой — потом снова
ready(); f.npcs[7].flanked = true; f.npcs[7].order = { kind = "flank", lvid = 202, till = clock + 60000 }; tick()
assert(f.npcs[7].order.kind == "wait" and not f.npcs[7].flanked); hurt(1)

-- напор: идут двое (охотники первыми), не больше трёх; выбыл — через паузу следующий, ближайший
G.config().attackers = 2
local function active() local t = {}; for id = 1, 7 do if G.is_awake(id) then t[#t + 1] = id end end; return table.concat(t, ",") end
start(); f.flank = {}; tick(3); assert(active() == "", "no contact yet"); f.contact = true; tick()
assert(active() == "5,7" and next(f.awake) == nil and G.is_held(6))
-- не видит — идёт к игроку, издалека бегом, вблизи шагом; увидел — бой; потерял на lost_sec — снова идёт
assert(G.goal(5) == 77 and G.goal(7) == 77 and db.storage[5].script_combat_type == "camper")
local w = { object = objs[5] }; local function go(n) clock = clock + 1000; xr_combat_camper.action_look_around.execute(n or w) end
go(); assert(sent[5] == 77 and state[5] == "raid", "starts at a walk")
objs[5].pos.x = 52; go(); assert(state[5] == "assault", "then runs")
objs[5].pos.x = 90; tick(); clock = clock + 1000; xr_combat_camper.action_look_around.execute(w); assert(state[5] == "raid")
base_runs = 0; objs[5].sees = true; xr_combat_camper.action_shoot.execute(w); assert(base_runs == 1, "shoots at once")
tick(); assert(G.goal(5) == nil and db.storage[5].script_combat_type == nil)
objs[5].sees = false; tick(3); assert(G.goal(5) == nil); tick(); assert(G.goal(5) == 77, "comes again")
-- убит — пауза, потом ближайший из комнат; группа не отходит
f.npcs[6].fall = { lvid = 50, look = 0 }; f.npcs[5].alive = false; cb.npc_on_death_callback(objs[5])
tick(4); assert(active() == "7"); tick(1); assert(active() == "6,7" and G.is_held(4) and f.npcs[6].lvid == 60)
-- ранил держащего — выходит третий, четвёртый уже нет
cb.npc_on_hit_callback(objs[1], 0.1, nil, db.actor); assert(active() == "1,6,7" and G.is_held(2))
cb.npc_on_hit_callback(objs[2], 0.1, nil, db.actor); tick(); assert(active() == "1,6,7")
-- лежачий раненый место не занимает; игрок в комнате — её боец атакует сразу
objs[1].down = true; objs[7].down = true; actor_pos.x = 31; tick(); assert(active() == "1,3,6,7", active())
-- граната: игрок засел — боец с гранатой ждёт дольше
start(); f.flank = {}; f.contact = true; objs[5].sees = true; objs[5].grenade = {}; tick(22); objs[5].sees = false
tick(6); assert(G.goal(5) == nil, "time to throw"); tick(6); assert(G.goal(5) == 77)
-- передышка останавливает напор и новых не посылает
start(); f.flank = {}; f.contact = true; tick(2); hurt(0.3); tick(); assert(f.npcs[5].order.kind == "wait")
f.npcs[7].alive = false; cb.npc_on_death_callback(objs[7]); tick(8); assert(active() == "5"); hurt(1); tick(4); assert(active() == "5,6")
-- застрял в пути — бросает обход и идёт прямо; стоит в напоре — отпускаем движку и снова посылаем
start(); f.flank = {}; f.contact = true; tick(); f.npcs[7].order = { kind = "flank", lvid = 202, till = clock + 60000 }
tick(5); assert(f.npcs[7].order.kind == "flank"); tick(); assert(f.npcs[7].order == nil or f.npcs[7].order.kind == "push")
tick(5); assert(G.goal(7) == 77)
-- замер на бегу — в ту же секунду снова идёт, но до конца боя шагом; замер на шаге — пауза, как раньше
start(); f.flank = {}; f.contact = true; tick(); w = { object = objs[5] }; go(); objs[5].pos.x = 52; go()
assert(state[5] == "assault"); tick(5); assert(not f.npcs[5].slow); tick(2)
assert(f.npcs[5].slow and G.goal(5) == 77 and f.npcs[5].order.slow)
go(); objs[5].pos.x = 54; go(); assert(state[5] == "raid", "walks all the way")
tick(8); assert(G.goal(5) == nil, "stuck at a walk - the engine takes over for lost_sec"); tick(5); assert(G.goal(5) == 77)
-- на бегу оглядывается: игрок рядом и не за стеной, выстрелы, попадание — встаёт и целится; не увидел — идёт дальше
local function flanker(x) start(); f.flank = {}; f.contact = true; tick(); objs[7].pos = { x = x, y = 0, z = 0 }
	f.npcs[7].order = { kind = "flank", lvid = 202, till = clock + 60000, px = 100, pz = 0 } end
flanker(88); tick(); assert(f.npcs[7].order.kind == "flank", "behind a wall"); wall = false; tick()
assert(G.is_facing(7) and G.goal(7) == nil and db.storage[7].script_combat_type == "camper")
w = { object = objs[7], zch_goal = 202 }; xr_combat_camper.action_look_around.execute(w); assert(state[7] == "threat" and not w.zch_goal)
tick(4); assert(f.npcs[7].order.kind == "push" and not G.is_facing(7)); tick(); assert(not G.is_facing(7), "a pause first"); tick(2); assert(G.is_facing(7))
-- ближе stop_dist встаёт и во время паузы, но не через стену
f.npcs[7].order = { kind = "push", lvid = 77 }; f.npcs[7].face_next = clock + 60000; tick(); assert(not G.is_facing(7), "a pause")
objs[7].pos.x = 98; wall = true; tick(); assert(not G.is_facing(7), "behind a wall"); wall = false; tick(); assert(G.is_facing(7), "too close")
objs[7].sees = true; tick(); assert(f.npcs[7].order == nil, "sees him - fights"); wall = true
flanker(75); cb.npc_on_hear_callback(objs[7], 0, "WPN_shoot", 1600); assert(not G.is_facing(7), "40 m")
cb.npc_on_hear_callback(objs[7], 0, "WPN_shoot", 625); assert(G.is_facing(7))
f.npcs[7].order = { kind = "push", lvid = 77 }; cb.npc_on_hit_callback(objs[7], 0.1, nil, db.actor); assert(G.is_facing(7), "a hit - at once")
-- обход бросает: игрок рядом (на том же этаже) или ушёл с прежнего места
flanker(93); objs[7].pos.y = 5; tick(); assert(f.npcs[7].order.kind == "flank"); objs[7].pos.y = 0; tick(); assert(f.npcs[7].order.kind == "push")
flanker(70); actor_pos = { x = 100, y = 0, z = 14 }; tick(); assert(f.npcs[7].order.kind == "flank"); actor_pos.z = 16; tick(); assert(f.npcs[7].order.kind == "push")
-- снайпер и пулемётчик выходят последними
start(); f.flank = {}; f.contact = true; f.npcs[5].alive = false; f.npcs[7].alive = false; f.npcs[6].role = "sniper"; f.npcs[4].role = "mg"
tick(); assert(active() == "2,3", active())
-- бой без тактики — группами, как раньше
start(); f.contact = true; tick(); assert(f.awake.hunt)
assert(stood[5], "leaves the ambush animation before walking")
-- слух: шаги, выстрел, гибель соседа — поворачивается, но места не бросает; крадущегося не слышно
start(); actor_pos = { x = 40, y = 0, z = 0 }; tick(); assert(not G.heard(3), "stands still")
actor_pos.x = 41; tick(); assert(not G.heard(3), "sneaks"); actor_pos.x = 36; tick(); assert(G.heard(3).x == 36 and not G.heard(1), "14 m")
assert(objs[3].told == 0, "calm: only turns"); assert(G.is_held(3)); tick(6); assert(not G.heard(3), "forgets")
f.contact = true; actor_pos.x = 38; tick(); assert(G.heard(3) and G.heard(4) and objs[3].told > 0 and not G.heard(6), "walks: 8 m")
objs[4].pos.y = 5; tick(6); actor_pos.x = 40; tick(); assert(not G.heard(4), "another floor")
start(); f.flank = {}; f.contact = true; tick(); cb.npc_on_hear_callback(objs[1], 0, "WPN_shoot", 900); assert(G.heard(1).x == 100 and G.is_held(1))
cb.npc_on_hear_callback(objs[2], 0, "WPN_shoot", 6400); cb.npc_on_hear_callback(objs[2], 9, "WPN_shoot", 9); assert(not G.heard(2))
kill(3); assert(G.heard(4) and G.heard(2) and G.is_held(4), "the neighbours turn")
local w4 = { object = objs[4] }; base_runs = 0; xr_combat_camper.action_look_around.execute(w4)
assert(base_runs == 0 and state[4] == "hide" and look_at[4].x == 100); tick(6); xr_combat_camper.action_look_around.execute(w4); assert(base_runs == 1)
-- смарт не забирает бойцов с местами и не переставляет их; остальные NPC — как было
start(); f.pending = { [1] = {} }; db.spawned_vertex_by_id = { [1] = 555, [99] = 556 }; zch_fight.current = function() return f end
local cls, gone = smart_terrain.se_smart_terrain, {}
function alife_object(id) return id == 70 and { unregister_npc = function(_, se) gone[se.id] = true; se.m_smart_terrain_id = 65535 end } end
for _, id in ipairs({ 1, 2, 7, 99 }) do cls.register_npc({}, { id = id })
	smart_terrain.setup_gulag_and_logic_on_spawn(nil, {}, { id = id, m_smart_terrain_id = 70 }, 0, false) end
assert(not registered[1] and not registered[2] and registered[7] and registered[99])
assert(gone[1] and gone[2] and not gone[7] and not gone[99] and setups[1] == 65535 and setups[99] == 70)
assert(db.spawned_vertex_by_id[1] == 10 and db.spawned_vertex_by_id[2] == nil and db.spawned_vertex_by_id[99] == 556)
-- огонь на подавление: потерял из виду — очереди в последнее место, потом дальше в бой
ltx.suppress_max, ltx.suppress_gap, ltx.suppress_dist = "2", "8", "120"
G = setmetatable({}, { __index = _G }); zch_garrison = G; xr_combat.zch_wrapped, smart_terrain.zch_wrapped = nil, nil
local fin = 0
for _, n in ipairs({ "action_shoot", "action_look_around" }) do xr_combat_camper[n] = camper_class(); xr_combat_camper[n].finalize = function() fin = fin + 1 end end
setfenv(assert(loadfile(SCRIPTS .. "/zch_garrison.script")), G)(); G.on_game_start()
local look = xr_combat_camper.action_look_around
local function qt(n) for _ = 1, n or 1 do clock = clock + 250; cb.actor_on_update() end end
local function lose(id) objs[id].sees = true; qt(); objs[id].sees = false; qt() end
local function kind(id) return f.npcs[id].order and f.npcs[id].order.kind end
local function calm() start(); f.flank = {}; f.contact = true; for id = 1, 7 do objs[id].pos = { x = id * 10, y = 0, z = id * 10 } end
	f.awake = {}; actor_pos = { x = 100, y = 0, z = 0 }; free = 99 end
calm(); lose(1); assert(kind(1) == "suppress", tostring(kind(1)))
local a1 = { object = objs[1] }; look.initialize(a1); actor_pos = { x = 100, y = 0, z = 30 }
look.execute(a1); assert(state[1] == "hide" and look_at[1].x == 100 and look_at[1].z == 0, "aims at the old place first")
clock = f.npcs[1].order.start; look.execute(a1); assert(state[1] == "hide_fire" and look_at[1].z == 0)
clock = clock + 1400; look.execute(a1); assert(math.abs(look_at[1].z) <= 0.5 and math.abs(look_at[1].x - 100) <= 0.5, "does not follow the player")
qt(12); assert(kind(1) ~= "suppress", "a hard limit"); f.npcs[1].order = nil
look_inits = 0; base_runs = 0; look.execute(a1); assert(look_inits == 1 and base_runs == 1, "stops firing: the action starts anew")
look.execute(a1); assert(look_inits == 1)
f.npcs[1].order = nil; lose(1); assert(kind(1) ~= "suppress", "a pause of the same man")
-- сцена сменилась посреди огня — не остаётся в стрельбе
calm(); lose(2); local a2 = { object = objs[2] }; clock = f.npcs[2].order.start; look.execute(a2); assert(state[2] == "hide_fire")
look.finalize(a2); assert(state[2] == "threat" and fin == 1 and not a2.zch_suppress)
-- увидел игрока — очередь не бросает, переносит на него; время вышло — обычная стрельба
objs[2].sees = true; qt(); assert(kind(2) == "suppress"); local shoot = { object = objs[2] }
xr_combat_camper.action_shoot.execute(shoot); assert(state[2] == "hide_fire" and f.npcs[2].order.fired)
clock = f.npcs[2].order.till; tick(); assert(kind(2) == nil); objs[2].sees = false
-- снайпер, дробовик, стена у носа, свой на линии, слишком близко, лежачий — нет; не больше двоих
local function no(why, fn) calm(); fn(); lose(1); assert(kind(1) ~= "suppress", why) end
no("sniper", function() f.npcs[1].role = "sniper" end); no("shotgun", function() f.npcs[1].role = "shotgun" end)
no("wall", function() free = 1.5 end); no("mate", function() objs[4].pos = { x = 50, y = 0, z = 5.5 } end)
no("close", function() actor_pos = { x = 12, y = 0, z = 10 } end); no("down", function() objs[1].down = true end)
calm(); for id = 1, 3 do objs[id].sees = true end; qt(); for id = 1, 3 do objs[id].sees = false end; qt()
local n = 0; for id = 1, 7 do n = n + (kind(id) == "suppress" and 1 or 0) end; assert(n == 2, "two at a time, got " .. n)
-- свой вышел на линию — прекращает
calm(); lose(1); objs[4].pos = { x = 50, y = 0, z = 5.5 }; qt(); assert(kind(1) ~= "suppress")
-- ранен из-за угла: стреляет туда; идущий на игрока встаёт и стреляет стоя, потом снова идёт
calm(); cb.npc_on_hit_callback(objs[1], 0.1, nil, db.actor); assert(kind(1) == "suppress")
G.config().attackers, G.config().attackers_max = 1, 3
calm(); f.npcs[7].active = true; f.npcs[7].order = { kind = "push", lvid = 77 }; objs[7].pos = { x = 70, y = 0, z = 0 }
cb.npc_on_hit_callback(objs[7], 0.1, nil, db.actor); assert(kind(7) == "suppress")
local a7 = { object = objs[7], zch_goal = 77 }; clock = f.npcs[7].order.start; sent[7] = nil; look.execute(a7)
assert(state[7] == "threat_fire" and sent[7] == 5 and not a7.zch_goal, "stops and fires")
tick(5); assert(kind(7) == "push", "goes on")
no("far", function() actor_pos = { x = 140, y = 0, z = 0 } end)
-- не в приказах отхода и смены места
calm(); f.npcs[1].order = { kind = "fall", lvid = 50, till = clock + 20000 }; lose(1); assert(kind(1) == "fall")
-- оборона: новый бежит в укрытие и под взглядом игрока; застрял — держит, где стоит; storm — сразу атакует
calm(); f.npcs[1].lvid = 50; assert(G.come(1) and kind(1) == "come" and not G.come(1)); objs[1].sees = true
local a9 = { object = objs[1] }; look.initialize(a9); sent[1] = nil; look.execute(a9); assert(sent[1] == 50, "does not stop to shoot")
objs[1].sees = false; tick(); assert(kind(1) == "come"); tick(6); assert(kind(1) == nil and f.npcs[1].lvid == 5, "stuck - holds here")
G.config().attackers, G.config().attackers_max = 0, 0
calm(); f.pending = {}; assert(G.storm(1, "t") and f.npcs[1].active and not G.storm(1, "t")); f.pending[2] = {}; assert(not G.storm(2, "t"))
-- свои числа атакующих у обороны, а при общем штурме — все
G.config().attackers, G.config().attackers_max = 1, 1
local function active() local k = 0 for _, r in pairs(f.npcs) do k = k + (r.active and 1 or 0) end return k end
calm(); f.pending = {}; f.attackers, f.attackers_max = 3, 4; tick(); assert(active() == 3, active())
calm(); f.pending = {}; f.rush = true; tick(); assert(active() == 7, active())
for _, k in ipairs({ "suppress", "flank", "fall", "panic", "attack", "search", "mate", "spotted", "lost" }) do assert(said[k], "nobody says " .. k) end
-- ствол за спиной: приказ идти ждёт, пока не достанет; помнит, где игрок, — смотрит туда, а не по сторонам
calm(); f.npcs[7].order = { kind = "push", lvid = 77 }; objs[7].drawing = true; sent[7], state[7] = nil, nil
local a8 = { object = objs[7] }; look.execute(a8); assert(state[7] == nil and sent[7] == nil)
objs[7].drawing = nil; clock = clock + 250; look.execute(a8); assert(sent[7] == 77 and state[7])
calm(); local place = { x = 1, y = 2, z = 3 }; objs[1].memory_time = function() return clock - 1000 end; objs[1].memory_position = function() return place end
look.execute({ object = objs[1] }); assert(state[1] == "hide" and look_at[1] == place)
clock = clock + 1; objs[1].memory_time = function() return clock - 9000 end; assert(G.known_place(objs[1]) == nil and G.known_place(objs[2]) == nil)
-- бой по комнатам: шаги слышно дальше, на них целятся стоя и иногда бьют; на упавшего товарища — нет; этажом выше — нет
math.random = function() return 0 end
local function room() calm(); G.config().attackers = 0; f.rooms = true; for id = 1, 7 do objs[id].pos = { x = id * 10, y = 0, z = 60 } end
	objs[1].pos = { x = 87, y = 0, z = 0 }; tick(); actor_pos = { x = 97, y = 0, z = 0 } end
room(); f.rooms = nil; tick(); assert(kind(1) == nil and not G.heard(1), "10 m is too far in other fights")
room(); tick(); assert(G.heard(1) and kind(1) == "suppress", tostring(kind(1))); f.npcs[1].order = nil
look.execute({ object = objs[1] }); assert(state[1] == "threat" and look_at[1].x == 97)
room(); objs[1].pos.y = 4; tick(); assert(kind(1) == nil)
room(); math.random = function() return 0.8 end; tick(); assert(G.heard(1) and kind(1) == "suppress", "holds his room: covers")
room(); f.npcs[1].active = true; math.random = function() return 0.7 end; tick(); assert(G.heard(1) and kind(1) ~= "suppress", "on his way: only sometimes")
-- идущий в здании бьёт в угол, за которым игрок; за толстой стеной, дальше rooms_corner и в других боях — нет
local real_free = zch_spots.free_dist; zch_smoke = { is_running = function() return false end }
local function corner(free, x) room(); actor_pos = { x = x or 97, y = 0, z = 0 }; f.npcs[1].active = true; f.npcs[1].order = { kind = "push", lvid = 77 }
	G.config().rooms_blind = 0; zch_spots.free_dist = function() return free end; G.heard = function() return false end; tick(); return kind(1) end
assert(corner(9) == "suppress", tostring(kind(1))); assert(corner(5) ~= "suppress", "the wall is too thick"); assert(corner(40, 120) ~= "suppress", "too far")
zch_spots.free_dist = real_free; G.config().rooms_blind = 0.4; f.npcs[1].active = nil; G.heard = nil; zch_smoke = nil
-- в здании, в бою и близко замечает игрока сразу; в других боях, издали и до вступления — как в GAMMA
room(); assert(G.sees_at_once(objs[1], db.actor) and not G.sees_at_once(objs[1], objs[2]))
actor_pos = { x = 130, y = 0, z = 0 }; assert(not G.sees_at_once(objs[1], db.actor)); actor_pos = { x = 97, y = 0, z = 0 }
f.squads = {}; assert(not G.sees_at_once(objs[1], db.actor)); f.squads = nil; f.rooms = nil; assert(not G.sees_at_once(objs[1], db.actor)); f.rooms = true
math.random = real_random
-- дым раскрылся, а никто не идёт: выходят ближайшие
room(); f.pending = {}; assert(#G.call_out(f, 2, "t") == 2 and f.npcs[1].active)
print("ALL OK")
