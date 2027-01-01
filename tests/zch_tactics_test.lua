-- Тест zch_tactics вместе с zch_garrison: роли, приказы командира, гранаты, угол. Запуск: lua5.1 tests/zch_tactics_test.lua
-- Мир плоский: вершина = 1000 + x * 200 + z (x, z от 0 до 199); игрок в (100, 100). hidden(p) — откуда игрока не видно.
function alife_release_id(id) end
zch_hands = { draw = function() return false end, quick_aim = function() end, trigger = function() return false end }
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local ltx, section = {}, nil
for line in io.lines(ROOT .. "/mod/gamedata/configs/zch/mode.ltx") do
	line = line:gsub(";.*", "")
	section = line:match("^%[(.-)%]") or section
	local k, v = line:match("^([%w_]+)%s*=%s*(.-)%s*$")
	if k then ltx[section .. "." .. k] = v:gsub("%s", "") end
end
function ini_file() return { r_string_ex = function(_, s, k) return ltx[s .. "." .. k] end } end
local clock, f, logs, cb, said, objs = 0, nil, {}, {}, {}, {}
function time_global() return clock end
function IsWounded() return false end
function RegisterScriptCallback(n, fn) cb[n] = cb[n] or {}; table.insert(cb[n], fn) end
local function fire(n, ...) for _, fn in ipairs(cb[n] or {}) do fn(...) end end
math.random = function(a) return a and 1 or 0.5 end
zch_main = { dbg = function(m, ...) logs[#logs + 1] = string.format(m, ...) end, is_active = function() return true end,
	log = function(m, ...) local s = string.format(m, ...); if s:sub(1, 1) == "!" then error(s) end; logs[#logs + 1] = s end }
local function logged(s) for _, l in ipairs(logs) do if l:find(s, 1, true) then return true end end return false end
zch_fight = { current = function() return f end }
zch_voice = { say = function(n, k, who) said[#said + 1] = n:id() .. ":" .. k .. (who and ">" .. who or "") end, nearest_says = function(_, k) said[#said + 1] = "?:" .. k end }
local function spoke(s) for _, l in ipairs(said) do if l:find(s, 1, true) then return true end end return false end
local hidden = function() return false end
local smoked = {}
local thrown, can_throw = {}, function() return true end
zch_grenade = { aim_ms = function() return 1800 end, plan = function(p) return can_throw(p) and {} or nil end, count = function() return 0 end,
	throw = function(n, _, item, _, fn, opts) if opts then smoked[#smoked + 1] = { id = n:id(), item = item, boom = opts.on_boom } else thrown[#thrown + 1] = n:id(); fn(n) end end }
zch_spots = { sees = function(a) return not hidden(a) end, covered = function() return true end,
	free_dist = function(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end }
danger_object = { grenade = 9 }; game_object = { level_path = 1 }; move = { line = 1 }
xr_combat = { set_combat_type = function() end }
local state = {}
state_mgr = { set_state = function(n, st) state[n:id()] = st end, get_state = function(n) return state[n:id()] end }
function IsWeapon() return true end
utils_obj = { send_to_nearest_accessible_vertex = function(_, l) return l end }
zch_ai = { stand_up = function() end, move_post = function() end }
xr_combat_camper = { action_shoot = { initialize = function() end, execute = function() end }, action_look_around = { initialize = function() end, execute = function() end } }
smart_terrain = { se_smart_terrain = { register_npc = function() end }, setup_gulag_and_logic_on_spawn = function() end }
local V = {}; V.__index = V
function vector() return setmetatable({}, V) end
function V:set(x, y, z) self.x, self.y, self.z = x, y, z; return self end
local function vert(x, z) return 1000 + math.floor(x + 0.5) * 200 + math.floor(z + 0.5) end
local me = vector():set(100, 0, 100)
level = { vertex_id = function(p) return vert(p.x, p.z) end, object_by_id = function(id) return objs[id] end,
	vertex_position = function(l) return vector():set(math.floor((l - 1000) / 200), 0, (l - 1000) % 200) end }
db = { storage = {}, actor = { id = function() return 0 end, position = function() return me end, level_vertex_id = function() return vert(me.x, me.z) end, health = 1, bleeding = 0 } }
local function load(name) local m = setmetatable({}, { __index = _G }); _G[name] = m; setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), m)(); m.on_game_start(); return m end
visual_memory_manager = { get_visible_value = function() return 5 end }
local S = load("zch_smoke")
local T, G = load("zch_tactics"), load("zch_garrison")
local function man(id, role, x, z)
	local o = { pos = vector():set(x, 0, z), sees = false, ammo = 1e6, foes = {}, items = role == "commander" and 4 or 0 }
	o.id = function() return id end; o.alive = function() return f.npcs[id].alive end; o.position = function() return o.pos end
	o.see = function() return o.sees end; o.critically_wounded = function() return false end; o.health = 1; o.best_danger = function() end
	o.make_object_visible_somewhen = function() end; o.level_vertex_id = function() return vert(o.pos.x, o.pos.z) end
	o.object = function(_, s) return s == "grenade_rgd5" and o.items > 0 and { id = function() return 900 end } or nil end; o.accessible = function() return true end
	for _, m in ipairs({ "set_path_type", "set_detail_path_type", "set_desired_direction", "set_desired_position" }) do o[m] = function() end end
	o.weapon_unstrapped = function() return not o.holstered end; o.force_set_goodwill = function(_, n, who) o.foes[who:id()] = n end
	-- стреляет — патроны убывают; jam — молчит
	local gun = { get_state = function() return 0 end, get_ammo_in_magazine = function() if not o.jam then o.ammo = o.ammo - 1 end return o.ammo end }
	o.active_item = function() return gun end
	objs[id], db.storage[id] = o, { combat = {} }
	f.npcs[id] = { alive = true, role = role, group = "g" .. id, lvid = vert(x, z), look = 0, rank = "expert" }
end
local function start(list)
	f = { group = "t", garrison = true, contact = true, awake = {}, npcs = {}, pending = {}, posts = {},
		flank = { vert(100, 130), vert(100, 70), vert(130, 100), vert(70, 100) } }
	objs, logs, said, hidden = {}, {}, {}, function() return false end
	smoked, thrown, can_throw = {}, {}, function() return true end
	me:set(100, 0, 100)
	for _, m in ipairs(list) do man(unpack(m)) end
	clock = clock + 100000; fire("on_game_load")
end
local function tick(n) for _ = 1, (n or 1) * 4 do clock = clock + 250; fire("actor_on_update") end end
local function kind(id) return f.npcs[id].order and f.npcs[id].order.kind end
local function kill(id) f.npcs[id].alive = false; fire("npc_on_death_callback", objs[id]) end
local function dist(id) return G.dist2d(level.vertex_position(f.npcs[id].lvid), me) end
local function attackers() local n = 0; for id, r in pairs(f.npcs) do if r.alive and G.is_awake(id) then n = n + 1 end end return n end
local squad = { { 1, "commander", 160, 100 }, { 2, "sniper", 100, 180 }, { 3, "mg", 40, 100 }, { 4, "assault", 100, 20 }, { 5, "assault", 105, 30 },
	{ 6, "assault", 95, 25 }, { 7, "assault", 80, 40 }, { 8, "shotgun", 120, 40 }, { 9, "assault", 60, 40 } }

-- идут трое обычных; снайпер, пулемётчик и командир — никогда, даже раненые и когда игрок рядом
start(squad); tick(2); assert(attackers() == 3, attackers())
for _ = 1, 40 do tick(); for id = 1, 3 do assert(not G.is_awake(id), id) end end
f.npcs[2].order, f.npcs[2].move_next = nil, nil
fire("npc_on_hit_callback", objs[2], 0.1, nil, db.actor); assert(not G.is_awake(2) and kind(2) == "spot" and f.npcs[2].order.force, "wounded: another place")
objs[4].sees = true; assert(attackers() == 3, "three at most")

-- командир: посылает в обход, пулемётчик прижимает; отвечает тот, кому приказано
start(squad); hidden = function() return true end; tick(30); assert(logged("men round") and logged("suppresses the last place (pins him down)"))
assert(spoke("1:order_left>") or spoke("1:order_right>"))
-- убит — приказов нет, атакующих на одного меньше, отряд это слышит
kill(1); assert(spoke("?:boss_dead") and T.headless(f)); logs = {}; kill(4); kill(5); tick(12)
assert(attackers() == 2 and not logged("commander"), attackers())

-- снайпер и пулемётчик ищут место, откуда игрока видно: вокруг стены, свободно только на востоке
start(squad); hidden = function(p) return p.x < 120 end; tick(6)
assert(f.npcs[2].lvid ~= vert(100, 180) and dist(2) >= 20 and dist(2) <= 60 and level.vertex_position(f.npcs[2].lvid).x >= 120)
local l2 = f.npcs[2].lvid; objs[2].pos = level.vertex_position(l2); tick(12); assert(f.npcs[2].lvid == l2 and kind(2) == nil, "a good place: stays")
-- по пути увидел игрока — встаёт и стреляет отсюда
start(squad); hidden = function(p) return p.x < 120 end; tick(5); assert(kind(2) == "spot"); objs[2].pos = vector():set(125, 0, 150); objs[2].sees = true; tick(4)
assert(kind(2) == nil and f.npcs[2].lvid == vert(125, 150))

-- командир прячется: игрок подошёл — отходит туда, откуда его не видно
start(squad); hidden = function(p) return p.z > 105 end; me:set(150, 0, 100); tick(4)
assert(kind(1) == "spot" and dist(1) >= 15 and level.vertex_position(f.npcs[1].lvid).z > 105, "keeps away")

-- граната: засел на 4 с в 5 м — командир кричит и бросает (zch_grenade); через grenade_gap — ещё
start(squad); objs[1].pos:set(125, 0, 100); f.npcs[1].lvid = vert(125, 100); hidden = function() return true end
tick(3); assert(#thrown == 0, "too early"); me:set(103, 0, 100); tick(3); assert(#thrown == 1 and thrown[1] == 1 and spoke("1:grenade"), "within 5 m counts")
tick(7); assert(#thrown == 1); tick(6); assert(#thrown == 2, "again after the pause")
objs[1].items = 0; tick(30); assert(#thrown == 2, "no grenades left")
-- стены мешают — ищет место, откуда докинет, и не болтает зря
start(squad); objs[1].pos:set(125, 0, 100); f.npcs[1].lvid = vert(125, 100); hidden = function() return true end; can_throw = function(p) return p.z > 115 end
tick(9); assert(#thrown == 0 and not spoke("1:grenade") and level.vertex_position(f.npcs[1].lvid).z > 115 and logged("looks where to throw from"))
f.npcs[1].order = nil; objs[1].pos = level.vertex_position(f.npcs[1].lvid); tick(4); assert(#thrown == 1)
-- свой рядом с игроком — не бросает
start(squad); objs[1].pos:set(125, 0, 100); f.npcs[1].lvid = vert(125, 100); hidden = function() return true end; objs[4].pos:set(100, 0, 96); tick(8); assert(#thrown == 0)
-- игрок ходит — гранат нет
start(squad); for k = 1, 20 do me:set(100 + (k % 2) * 8, 0, 100); tick(); assert(#thrown == 0) end

-- гранаты: есть командир — только у него, нет — по строке grenades
local enc = { flank = {}, npcs = { { role = "commander" }, { role = "assault", grenade = true } } }
assert(G.grenades_for(enc, enc.npcs[1]) == 4 and G.grenades_for(enc, enc.npcs[2]) == 0)
enc.type = "defense"; assert(G.grenades_for(enc, enc.npcs[1]) == 4 and G.grenades_for(enc, enc.npcs[2]) == 0, "the same in the defence")
enc = { flank = {}, npcs = { { role = "assault", grenade = true } } }; assert(G.grenades_for(enc, enc.npcs[1]) == 1)

-- угол: следующий шаг открывает бойца — встаёт; кто-то открыл огонь — выходит; один — ждёт не дольше edge_sec
start({ { 4, "assault", 100, 60 }, { 5, "assault", 160, 100 } }); hidden = function(p) return p.z < 70 end
tick(); assert(kind(4) == "push")
local function step(z) objs[4].pos = vector():set(100, 0, z); clock = clock + 250; fire("actor_on_update") end
step(66); step(67); assert(kind(4) == "push"); step(68.5); assert(kind(4) == "face" and f.npcs[4].order.back.kind == "push" and spoke("4:edge"), kind(4))
objs[5].sees = true; tick(2); assert(kind(4) ~= "face", "a mate has opened fire"); objs[5].sees = false
start({ { 4, "assault", 100, 60 } }); hidden = function(p) return p.z < 70 end; tick(); step(67); step(68.5); assert(kind(4) == "face")
tick(5); assert(kind(4) == "push", "does not wait for ever")
-- в здании ждёт догоняющего товарища и выходит с ним вдвоём; один — почти не ждёт
local function pair(x, z) start({ { 4, "assault", 100, 60 }, { 5, "assault", x, z } }); f.rooms = true; hidden = function(p) return p.z < 70 end; tick(); step(67); step(68.5)
	assert(kind(4) == "face" and kind(5) == "push", tostring(kind(5))); tick(); tick(); return kind(4) end
assert(pair(100, 130) == "push", "nobody is behind: " .. tostring(kind(4))); assert(pair(100, 55) == "face", "waits for the mate")
objs[5].pos:set(100, 0, 66); tick(); assert(kind(4) == "push", "they go out together")

-- видит игрока — стреляет, пока видит, а не уходит к движку; долго с одного места — шаг вбок и снова огонь
start({ { 4, "assault", 100, 60 } }); tick(); objs[4].sees = true; tick(1); assert(kind(4) == "suppress", kind(4))
for _ = 1, 3 do tick(); assert(kind(4) == "suppress", kind(4)) end
tick(2); assert(kind(4) == "side" and logged("steps aside (fires for long)"), kind(4)); assert(math.abs(level.vertex_position(f.npcs[4].order.lvid).x - 100) >= 3)
objs[4].pos = level.vertex_position(f.npcs[4].order.lvid); tick(1); assert(kind(4) == "suppress", "fires again")
-- ствол молчит — в лог и шаг вбок; держащий место — тоже
start({ { 4, "assault", 100, 60 }, { 2, "sniper", 100, 150 } }); objs[2].sees, objs[2].jam = true, true; tick(2); assert(kind(2) == nil); tick(2)
assert(logged("his gun is silent") and logged("(sniper) steps aside"))
-- свой на линии огня: вбок, а не молчит за его спиной
start({ { 4, "assault", 100, 60 }, { 5, "assault", 100, 66 } }); tick(); objs[4].sees = true; tick(1); assert(kind(4) == "side" and logged("a mate in the line"), kind(4))
-- доставал ствол — время огня не идёт
start({ { 4, "assault", 100, 60 } }); tick(); objs[4].holstered = true; fire("npc_on_hit_callback", objs[4], 0.1, nil, db.actor); tick(3); assert(kind(4) == "suppress")
objs[4].holstered = nil; tick(3); assert(kind(4) ~= "suppress")
-- труп товарища огню не мешает
start({ { 4, "assault", 100, 60 }, { 5, "assault", 160, 100 } }); kill(5); tick(); assert(objs[4].foes[5] == -3000 and not objs[5].foes[4])
-- разными полосами: издалека не все в одну точку; вблизи — прямо; за спиной товарища — пропускает
start(squad); hidden = function() return true end; tick(); local goals, many = {}, 0
for id = 4, 9 do if kind(id) == "push" and not goals[f.npcs[id].order.lvid] then goals[f.npcs[id].order.lvid] = true; many = many + 1 end end; assert(many >= 3, many)
start({ { 4, "assault", 100, 60 }, { 5, "assault", 100, 57 } }); hidden = function() return true end; tick(); assert(logged("5 lets a mate go ahead") and kind(5) == "face"); tick(3); assert(kind(5) == "push")
-- сидит без дела, а идущих уже трое — четвёртым не идёт
start(squad); hidden = function() return true end; tick(14); assert(attackers() == 3)
-- остальным мешает стена: идут туда, откуда игрока видно, но не ближе cover_min, и остаются там
start(squad); hidden = function(p) return p.x < 120 end; 
for _ = 1, 20 do tick(); for id = 4, 9 do if kind(id) == "spot" then objs[id].pos = level.vertex_position(f.npcs[id].order.lvid) end end end
assert(attackers() == 3 and logged("(covers the attackers)"))
local covering = 0
for id = 4, 9 do if not G.is_awake(id) and level.vertex_position(f.npcs[id].lvid).x >= 120 then
	covering = covering + 1; assert(dist(id) >= 14); objs[id].pos = level.vertex_position(f.npcs[id].lvid) end end
assert(covering >= 2, covering); logs = {}; tick(20); assert(attackers() == 3)

-- остались только снайпер и командир, давно тихо — идут и они
start({ { 1, "commander", 160, 100 }, { 2, "sniper", 100, 180 } }); hidden = function() return true end; tick(12); assert(attackers() == 0)
tick(8); assert(f.last_push and attackers() == 2)
-- оборона: роли те же; командир прошлой волны не в счёт; атакуют все (rush) — идут и командир с пулемётчиком
start(squad); hidden = function() return true end; f.defense, f.wave, f.attackers, f.attackers_max = true, 2, 3, 3
for id, r in pairs(f.npcs) do r.wave = 2 end
f.npcs[20] = { alive = false, role = "commander", wave = 1 }
tick(30); assert(attackers() == 3 and not T.headless(f) and logged("commander 1 sends") and not G.is_awake(3))
me:set(103, 0, 100); objs[1].pos:set(125, 0, 100); f.npcs[1].order, f.npcs[1].lvid = nil, vert(125, 100); hidden = function() return true end; tick(8); assert(spoke("1:grenade"), "grenades after 5 s too")
kill(1); assert(T.headless(f)); f.rush = true
assert(not T.is_support(f, f.npcs[3])); assert(G.storm(3, "rush")); tick(3); assert(G.is_awake(3))
-- ответный огонь: бегущий в укрытие увидел игрока или ранен — встаёт, стреляет и бежит дальше; роль любая
start({ { 8, "shotgun", 100, 40 }, { 5, "assault", 160, 100 } }); f.awake = {}; f.attackers, f.attackers_max, f.defense, f.wave = 0, 0, true, 1
f.npcs[8].lvid = vert(100, 70); assert(G.come(8) and kind(8) == "come")
objs[8].sees = true; clock = clock + 250; fire("actor_on_update"); assert(kind(8) == "suppress" and f.npcs[8].order.back.kind == "come", kind(8))
local a8 = { object = objs[8] }; clock = clock + 400; assert(G.fire_step(a8) and state[8] == "threat_fire", state[8])
tick(3); assert(kind(8) == "come", "goes on"); assert(not G.fire_step(a8) and not a8.zch_suppress)
objs[8].sees = false; tick(3); fire("npc_on_hit_callback", objs[8], 0.1, nil, db.actor); assert(kind(8) == "suppress" and logged("fires back (hit)"))
tick(3); assert(kind(8) == "come"); tick(3); fire("npc_on_hear_callback", objs[8], 0, "WPN_shoot", 900); assert(kind(8) == "suppress" and logged("fires back (shots)"))
-- без приказа, раненый в схеме beh: видит игрока — есть в кого стрелять
f.npcs[8].order = nil; objs[8].sees = true; assert(G.has_target(objs[8])); objs[8].sees = false; assert(not G.has_target(objs[8]))

-- обход: не через место, видное игроку, и не в первые секунды; в обороне — не за спиной
start(squad); tick(6); assert(not logged("goes round"), "too early")
start(squad); hidden = function(p) return p.z > 60 and p.z < 140 end; tick(30); assert(not logged("through " .. vert(100, 130)) or hidden({ z = 130 }))
start(squad); tick(30); assert(not logged("goes round"), "everything is in the open")
start(squad); f.front = { x = 0, z = -1 }; hidden = function() return true end; tick(30)
assert(logged("goes round") and not logged("through " .. vert(100, 130)), "not behind his back")
-- дым: игрок засел на 7 с — командир приказывает, бросает ближайший обычный боец, которого игрок не видит; первый дым — завеса
local near = { squad[1], squad[2], squad[3], { 4, "assault", 100, 70 }, { 5, "assault", 105, 68 }, { 6, "assault", 95, 65 }, { 7, "assault", 80, 40 } }
start(near); objs[1].items = 0; hidden = function(p) return G.dist2d(p, me) > 10 end
tick(6); assert(#smoked == 0, "too early"); tick(4)
assert(#smoked == 1 and smoked[1].item == "grenade_smoke" and logged("a screen"), #smoked)
local who = smoked[1].id; assert(who > 3, "an ordinary man throws"); assert(spoke(who .. ":smoke"))
-- раскрылся в 7 м от игрока: сквозь него не видно, вокруг и вплотную — видно; атакующие бегут, их не больше трёх
local at = vector():set(100, 0, 93); smoked[1].boom(at)
local function look(x, z) return visual_memory_manager.get_visible_value({ position = function() return vector():set(x, 0, z) end }, db.actor) end
assert(look(100, 60) == 5, "it still grows"); tick(3)
assert(look(100, 60) < 0 and look(140, 100) == 5 and look(100, 97) == 5, "hides only behind the cloud")
assert(logged("runs through the smoke") and attackers() <= 3, attackers())
local runner; for id, r in pairs(f.npcs) do if G.is_awake(id) and S.is_running(r, clock) then runner = id end end; assert(runner)
-- бежит сквозь дым: на звук выстрелов не встаёт
tick(14); assert(look(100, 60) == 5 and not S.is_running(f.npcs[runner], clock), "the smoke is gone")
-- второй — прямо к игроку, через gap; потом кончились
tick(12); assert(#smoked == 2 and logged("at the player"), #smoked); tick(80); assert(#smoked == 2, "two for one commander")
-- командир убит или игрок ходит — дыма нет
start(near); hidden = function() return true end; kill(1); tick(20); assert(#smoked == 0)
start(near); objs[1].items = 0; for k = 1, 20 do me:set(100 + (k % 2) * 8, 0, 100); tick(); assert(#smoked == 0) end
-- никто не докинет — дыма нет
start(near); objs[1].items = 0; can_throw = function() return false end; hidden = function() return true end; tick(20); assert(#smoked == 0)
print("ALL OK")

-- отряды: воюет тот, до кого дошло; командир ведёт своих; отряд выбит и тихо — подходит следующий
local function squads(list)
	start(list); f.squads = {}
	for id, r in pairs(f.npcs) do r.group = id < 10 and "near" or "far" end
end
local two = { { 1, "commander", 130, 100 }, { 2, "assault", 125, 110 }, { 3, "assault", 125, 90 }, { 4, "assault", 120, 80 },
	{ 11, "commander", 100, 150 }, { 12, "assault", 95, 145 }, { 13, "mg", 105, 145 }, { 14, "assault", 110, 145 } }
-- зачистка по комнатам: из отряда выходят двое, остальные у себя; следующий отряд ждёт дольше; последние трое идут сами
local house = { { 1, "commander", 130, 100 }, { 2, "assault", 125, 110 }, { 3, "assault", 125, 90 }, { 4, "assault", 120, 80 }, { 5, "assault", 130, 80 },
	{ 11, "commander", 100, 160 }, { 12, "assault", 95, 160 }, { 13, "assault", 105, 160 }, { 14, "assault", 110, 160 } }
local function rooms() squads(house); f.rooms = true; hidden = function() return true end; for _, r in pairs(f.npcs) do r.home = r.lvid end end
rooms(); objs[2].sees = true; tick(1); objs[2].sees = false; assert(f.squads.near); tick(5)
assert(attackers() == 2 and not f.squads.far, "two come, the rest hold their rooms: " .. attackers())
for id, r in pairs(f.npcs) do assert(G.dist2d(level.vertex_position(r.lvid), level.vertex_position(r.home)) <= 12 or G.is_awake(id), id .. " left his rooms") end
-- убит — через rooms_refill выходит следующий; тихо rooms_wait — вступает другой отряд, а потом выходят ещё
for id = 2, 5 do if G.is_awake(id) then kill(id) end end
tick(2); assert(attackers() == 0); tick(4); assert(attackers() == 2, "the next ones come: " .. attackers())
tick(10); assert(f.squads.far, "the next squad does not wait for long")
tick(50); assert(logged("more men may leave their rooms"))
rooms(); objs[2].sees = true; tick(1); objs[2].sees = false; for _, id in ipairs({ 1, 2, 3, 4, 5, 14 }) do kill(id) end
tick(3); assert(f.last_men and f.squads.far and logged("3 left, all of them come")); tick(4); assert(attackers() == 3 and not T.is_support(f, f.npcs[13]), attackers())
-- идти некому (весь отряд выбит) — следующий вступает через rooms_empty, а не через rooms_wait
rooms(); objs[2].sees = true; tick(1); objs[2].sees = false; for id = 1, 5 do kill(id) end
f.last_men = nil; tick(4); assert(f.squads.far, "nobody is left to come: the next squad at once")
-- граната в здании: командиру мешают стены — по его приказу бросает ближайший, кому не мешают; в запасе у командира на одну меньше
rooms(); f.squads.near = true; objs[1].items = 2; objs[1].object = function(_, s) return s == "grenade_rgd5" and objs[1].items > 0 and { id = function() return 900 end } or nil end
function alife_release_id(id) assert(id == 900); objs[1].items = objs[1].items - 1 end
can_throw = function(p) return p.x < 124 end; tick(5)
local nade; for _, s in ipairs(smoked) do nade = s.item == "grenade_rgd5" and s or nade end
assert(nade and nade.id ~= 1 and objs[1].items < 2 and spoke(nade.id .. ":grenade") and logged("commander 1 orders"))
-- дым раскрылся, а никто не идёт — выходят ближайшие
rooms(); f.squads.near = true; f.sent = { near = 2 }; objs[1].items = 0; assert(attackers() == 0)
tick(11); assert(#smoked > 0 and smoked[1].item == "grenade_smoke"); for _, r in pairs(f.npcs) do r.active = nil end
smoked[1].boom(vector():set(100, 0, 98)); assert(attackers() == 2 and logged("2 men are to go"), attackers())
-- этажом выше — отряд не вступает, хотя сверху он рядом
rooms(); objs[4].pos:set(105, 6, 100); f.squad_dist = 14; tick(2); assert(next(f.squads) == nil); objs[4].pos:set(105, 1, 100); tick(1); assert(f.squads.near)
-- своя squad_dist у боя: в 20 м отряд ещё ждёт, при общих 25 — уже вступает
squads(two); hidden = function() return true end; f.squad_dist = 14; me:set(100, 0, 100); tick(2); objs[4].pos:set(120, 0, 100); tick(2); assert(next(f.squads) == nil)
f.squad_dist = nil; tick(2); assert(f.squads.near and logged("the player is close"))
squads(two); hidden = function() return true end; tick(2)
assert(not f.squads.near and not f.squads.far and attackers() == 0, "nobody has noticed him yet")
objs[2].sees = true; tick(1); objs[2].sees = false; assert(f.squads.near and not f.squads.far and logged("squad near joins"))
tick(25); for id = 11, 14 do assert(not G.is_awake(id) and not kind(id), "the far squad stays") end
assert(attackers() == 3 and logged("commander 1 ") and not logged("commander 11 "))
-- командир ближних убит — на одного меньше; дальние вступили — их командир ведёт
kill(1); assert(T.headless(f)); me:set(100, 0, 110); fire("npc_on_hit_callback", objs[12], 0.1, nil, db.actor)
assert(f.squads.far and not T.headless(f)); logs = {}; tick(20); assert(logged("commander 11 ") and not logged("commander 1 "))
squads(two); hidden = function() return true end; objs[2].sees = true; tick(1)
for id = 1, 4 do kill(id) end
tick(10); assert(not f.squads.far); tick(8); assert(f.squads.far and logged("squad far joins the fight (it is quiet)")); tick(3); assert(attackers() > 0)
-- издали (дальше squad_see): увидел — вступает один; ранен или убит — отряд, только если другие не воюют
squads(two); hidden = function() return true end; me:set(100, 0, 60)
objs[12].sees = true; tick(1); objs[12].sees = false
assert(f.npcs[12].joined and next(f.squads) == nil and logged("one man of far (assault) joins"), "only he joins")
assert(not G.is_dormant(f, f.npcs[12]) and G.is_dormant(f, f.npcs[14]))
fire("npc_on_hit_callback", objs[12], 0.1, nil, db.actor); assert(f.squads.far, "nobody else fights: the squad joins")
squads(two); hidden = function() return true end; me:set(100, 0, 60); f.squads.near = true
fire("npc_on_hit_callback", objs[12], 0.1, nil, db.actor); assert(f.npcs[12].joined and not f.squads.far)
kill(14); assert(not f.squads.far and not f.npcs[14].joined, "another squad fights")
-- прежний отряд жив, но давно тихо — следующий вступает; убитый или видящий игрока боец счёт сбрасывает
squads(two); hidden = function() return true end; f.squads.near = true
tick(20); assert(not f.squads.far); kill(4); tick(25); assert(not f.squads.far, "a kill starts the count again")
tick(8); assert(f.squads.far and logged("squad far joins the fight (quiet for too long)"))
squads(two); hidden = function() return true end; f.squads.near = true; objs[2].sees = true; tick(40); assert(not f.squads.far)
-- игрок подошёл
squads(two); hidden = function() return true end; me:set(100, 0, 170); tick(1); assert(f.squads.far and not f.squads.near)
