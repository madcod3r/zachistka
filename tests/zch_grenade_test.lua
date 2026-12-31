-- Тест zch_grenade: дуга, стены, полёт, взрыв. Запуск: lua5.1 tests/zch_grenade_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local V = {}; V.__index = V
function vector() return setmetatable({}, V) end
function V:set(x, y, z) self.x, self.y, self.z = x, y, z; return self end
function V:distance_to(o) return math.sqrt((self.x - o.x) ^ 2 + (self.y - o.y) ^ 2 + (self.z - o.z) ^ 2) end
local clock, cb, logs = 0, {}, {}
function time_global() return clock end
function RegisterScriptCallback(n, fn) cb[n] = fn end
zch_main = { log = function(m, ...) local s = string.format(m, ...); assert(s:sub(1, 1) ~= "!", s); logs[#logs + 1] = s end }
local wall = function() return false end   -- wall(p): точка внутри стены
zch_spots = { sees = function(a, b) for k = 0, 10 do local t = k / 10
	if wall({ x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t, z = a.z + (b.z - a.z) * t }) then return false end end return true end }
local me, objs, released, boom = vector():set(30, 0, 0), {}, {}, nil
db = { actor = { position = function() return me end } }
level = { object_by_id = function(id) return objs[id] end }
function alife_release_id(id) released[#released + 1] = id end
local shell = { set_linear_vel = function(s, v) s.v = v end }
function alife_create_item(sec, at)
	local o = { pos = at[1] }
	o.parent = function() return o.owner end; o.position = function() return o.pos end; o.get_physics_shell = function() return shell end
	o.force_set_position = function(_, p) o.pos = p end; o.explode = function() boom = o.pos end
	objs[50] = o; return { id = 50 }
end
local alive = true
local heard = {}
getFS = function() return { exist = function(_, d, n) return d == "$game_sounds$" and n:find("%.ogg$") ~= nil end } end
sound_object = setmetatable({ s3d = 0 }, { __call = function(_, n) return { play_at_pos = function(s) heard[#heard + 1] = s end } end })
objs[1] = { id = function() return 1 end, alive = function() return alive end, critically_wounded = function() return false end,
	object = function(_, s) return s == "rgd" and { id = function() return 9 end } end, level_vertex_id = function() return 1 end, game_vertex_id = function() return 2 end }
local M = setmetatable({}, { __index = _G }); setfenv(assert(loadfile(ROOT .. "/mod/gamedata/scripts/zch_grenade.script")), M)(); M.on_game_start()

-- дуга кончается у земли рядом с игроком, на любом расстоянии броска
local from = vector():set(0, 0, 0)
for _, d in ipairs({ 10, 20, 30, 40 }) do
	local a = assert(M.plan(from, { x = d, y = 0, z = 0 }), d); local p = M.position(a, a.time)
	assert(math.abs(p.x - d) <= 1.6 and math.abs(p.y - 0.2) < 0.01 and a.time < 4, d .. " " .. p.x .. " " .. p.y)
end
-- низкая стена — навесом; под крышей с глухими стенами — никак
wall = function(p) return p.x > 14 and p.x < 16 and p.y < 5 end
local high = assert(M.plan(from, me)); assert(high.vy > 7, high.vy)
wall = function(p) return p.x > 14 and p.x < 16 end; assert(M.plan(from, me) == nil)
wall = function() return false end
-- полёт: говорит, только когда бросил; летит по дуге, лежит, взрывается; из рюкзака ушла одна
local said, arc = 0, M.plan(from, me)
local function run(ms) for _ = 1, ms / 20 do clock = clock + 20; cb.actor_on_update() end end
M.throw(objs[1], arc, "rgd", 1.2, function() said = said + 1 end)
run(1700); assert(said == 0 and not objs[50], "time to shout and to run away"); run(200); assert(said == 1 and released[1] == 9 and #released == 1)
run(400); assert(objs[50].pos.y > 1.7 and objs[50].pos.x > 1 and shell.v.x > 5); assert(not boom)
run(arc.time * 1000); assert(not boom and math.abs(objs[50].pos.x - me.x) < 2); run(1300)
assert(boom and M.count() == 0)
assert(#heard == 2 and heard[1].volume == 1, "bounces")
-- убит до броска — гранаты нет; подобрал игрок — не взорвётся
boom, said, alive, objs[50] = nil, 0, false, nil; M.throw(objs[1], arc, "rgd", 1.2, function() said = said + 1 end); run(6000); assert(said == 0 and not boom and M.count() == 0)
alive = true; M.throw(objs[1], arc, "rgd", 1.2, function() end); run(2100); objs[50].owner = {}; run(6000); assert(not boom and M.count() == 0)
-- дым: в рюкзаке его нет — всё равно летит; раскрылся — сообщает место, из рюкзака ничего не пропало
boom, released, objs[50] = nil, {}, nil; local opened
M.throw(objs[1], arc, "smoke", 1, nil, { free = true, on_boom = function(p) opened = p end }); run(8000)
assert(boom and opened and math.abs(opened.x - me.x) < 2 and #released == 0 and M.count() == 0)
print("ALL OK")
