-- Тест zch_garrison: группы держат места и вступают в бой по очереди. Запуск: lua5.1 tests/zch_garrison_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local ltx = { wake_dist = "6", final_count = "2", reveal_sec = "15", stall_sec = "30" }
function ini_file() return { r_string_ex = function(_, s, k) return s == "garrison" and ltx[k] or nil end } end
local clock, f = 0, nil
function time_global() return clock end
zch_main = { is_active = function() return true end, log = function() end }
zch_fight = { current = function() return f end }
local cb = {}
function RegisterScriptCallback(n, fn) cb[n] = fn end
danger_object = { grenade = 9 }
local orig_calls = 0
xr_combat = { set_combat_type = function(npc, _, t) orig_calls = orig_calls + 1
	t.script_combat_type = nil; db.storage[npc:id()].script_combat_type = nil end }
local actor_pos = { x = 100, y = 0, z = 0 }
db = { storage = {}, actor = { id = function() return 0 end, position = function() return actor_pos end } }
local objs = {}
level = { object_by_id = function(id) return objs[id] end,
	vertex_position = function(l) return { x = l, y = l == 31 and 8 or 0, z = 0 } end }
local function npc(id) local o = { told = 0, sees = false, danger = nil }
	o.id = function() return id end; o.alive = function() return f.npcs[id].alive end
	o.see = function() return o.sees end; o.best_danger = function() return o.danger end
	o.make_object_visible_somewhen = function() o.told = o.told + 1 end
	objs[id] = o; db.storage[id] = { combat = {} }; return o end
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
print("ALL OK")
