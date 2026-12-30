-- Тест zch_voice: кто, когда и что говорит. Запуск: lua5.1 tests/zch_voice_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local clock, f, logged, cb, objs, played = 1000, nil, {}, {}, {}, {}
function ini_file() return { r_string_ex = function() return nil end } end
function time_global() return clock end
function RegisterScriptCallback(n, fn) cb[n] = fn end
math.random = function() return 0 end   -- отвечают всегда, через 1,5 с
local down = {}
function IsWounded(n) return down[n:id()] == true end
zch_main = { is_active = function() return true end, dbg = function() end, log = function(m, ...) logged[#logged + 1] = string.format(m, ...) end }
zch_fight = { current = function() return f end }
local awake = {}
local wrote = {}
zch_chat = { add = function(who, what, sec) assert(sec == 5); wrote[#wrote + 1] = who .. ":" .. what end }
game = { translate_string = function(s) return (s:gsub("^st_zch_", "")) end }
zch_garrison = { is_awake = function(id) return awake[id] == true end }
stalker_ids = setmetatable({}, { __index = function(_, k) return k end })
local function at(x) return { x = x, distance_to = function(s, o) return math.abs(s.x - o.x) end } end
db = { storage = {}, actor = { position = function() return at(0) end } }
level = { object_by_id = function(id) return objs[id] end }
local function npc(id, x)
	local o = { x = x, busy = 0 }
	o.id = function() return id end; o.alive = function() return f.npcs[id].alive end; o.position = function() return at(o.x) end
	o.critically_wounded = function() return false end; o.see = function() return o.sees == true end
	o.active_sound_count = function(_, only) assert(only == true); return o.busy end
	o.play_sound = function(_, snd) played[#played + 1] = id .. ":" .. snd end
	objs[id], db.storage[id], f.npcs[id] = o, {}, { alive = true }
end
local V = setmetatable({}, { __index = _G }); zch_voice = V
setfenv(assert(loadfile(ROOT .. "/mod/gamedata/scripts/zch_voice.script")), V)(); V.on_game_start()
local function start()
	f = { group = "atp", garrison = true, contact = true, npcs = {} }; played, awake, down = {}, {}, {}
	npc(1, 20); npc(2, 25); npc(3, 45); npc(4, 90); clock = clock + 100000; cb.on_game_load()
end
local function run(sec) for _ = 1, sec * 2 do clock = clock + 500; cb.actor_on_update() end end
local function got() return table.concat(played, " ") end

-- обход: говорит один, ближайший отвечает «прикрываю»
start(); assert(V.say(objs[1], "flank")); run(3); assert(got() == "1:sound_detour 2:sound_need_backup", got())
-- до начала боя, после него и в обычном бою — молчат
start(); f.contact = false; assert(not V.say(objs[1], "flank")); f.contact, f.cleared = true, true; assert(not V.say(objs[1], "flank"))
f.cleared, f.garrison = nil, nil; assert(not V.say(objs[1], "flank")); f = nil; run(1); assert(#played == 0)
-- далеко, лежачий, уже говорит, убит — молчат
start(); assert(not V.say(objs[4], "search")); down[1] = true; assert(not V.say(objs[1], "search")); down[1] = nil
objs[1].busy = 1; assert(not V.say(objs[1], "search")); objs[1].busy = 0; f.npcs[1].alive = false; assert(not V.say(objs[1], "search"))
-- паузы: обычная реплика ждёт 3 с, важная — 1 с; тот же вид — 8 с
start(); assert(V.say(objs[1], "suppress")); clock = clock + 1500; assert(not V.say(objs[2], "search")); assert(V.say(objs[2], "fall"))
clock = clock + 3500; assert(not V.say(objs[3], "suppress"), "the same kind"); assert(not V.say(objs[1], "search"), "the same man")
assert(V.say(objs[3], "search"))
-- погиб товарищ — говорит ближайший живой; отвечающего убили — ответа нет
start(); f.npcs[3].alive = false; assert(V.nearest_says(at(44), "mate") and got() == "2:sound_wounded", got())
f.npcs[1].alive = false; run(3); assert(#played == 1, got())
-- тишина: голос подаёт только идущий на игрока и не видящий его
start(); run(20); assert(#played == 0, "men in their posts keep silent"); awake[3] = true; objs[3].sees = true; run(20); assert(#played == 0)
objs[3].sees = false; run(1); assert(got() == "3:sound_search1_with_allies", got()); run(10); assert(#played == 1); run(6); assert(#played == 2)
-- все виды звучат именами из lua_help движка; сбой звука не роняет бой
local ids = { sound_need_backup = 1, sound_detour = 1, sound_backup = 1, sound_panic_human = 1, sound_wounded = 1,
	sound_enemy_lost_with_allies = 1, sound_search1_with_allies = 1, sound_attack_allies_single_enemy = 1 }
for _, k in ipairs({ "suppress", "flank", "attack", "cover", "fall", "panic", "mate", "lost", "search", "spotted",
	"order_left", "order_right", "order_pin", "grenade", "boss_dead", "move", "edge" }) do
	start(); wrote = {}; assert(V.say(objs[1], k), k); assert(wrote[1] == "foe_assault:say_" .. k)
	for _, lang in ipairs({ "rus", "eng" }) do   -- текст есть в обоих языках
		local xml = assert(io.open(ROOT .. "/mod/gamedata/configs/text/" .. lang .. "/st_zch.xml")):read("*a")
		assert(xml:find('id="st_zch_say_' .. k .. '"', 1, true), lang .. " " .. k)
	end assert(ids[played[1]:match(":(.*)")], played[1])
end
assert(#logged == 0, logged[1])
start(); objs[1].play_sound = function() error("no sound") end; assert(V.say(objs[1], "search") == false and #logged == 1)
-- приказ командира: отвечает тот, кому приказано, а не ближайший
start(); f.npcs[1].role = "commander"; wrote = {}; assert(V.say(objs[1], "order_left", 3)); run(3)
assert(got() == "1:sound_detour 3:sound_detour" and wrote[1] == "foe_commander:say_order_left" and wrote[2] == "foe_assault:say_flank", got())
print("ALL OK")
