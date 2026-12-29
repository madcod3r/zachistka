-- Тест разметки точек (zch_spots и команда zch spot). Запуск: lua5.1 tests/zch_spots_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logged = {}
function printf(fmt, s) logged[#logged + 1] = s end
local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir)
getFS = function() return { update_path = function(_, root, name) assert(root == "$logs$"); return dir .. "/" .. name end } end
local function load(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)()
	return env
end
load("zch_main"); load("zch_spots")
local point = { x = 115.987, y = -7.6, z = -16.5, yaw = 1.25, lvid = 448197, gvid = 444, level = "l01_escape" }
zch_travel = { capture_actor_point = function() return point end }
local cmds = {}; debug_cmd_list = { command_get_list = function() return cmds end }
DEV_DEBUG = true
load("zch_debug").on_game_start()
assert(cmds.zch, "zch command registered")
local function zch(txt) return cmds.zch(nil, txt, nil, {}) end

assert(zch("spot"):find("kinds: back | box | enemy | entry | portal | spawn"))
local r = zch("spot atp entry north hill")
assert(r == "zch spot := atp.entry.1 = 115.99, -7.60, -16.50, 1.250, 448197, 444, l01_escape ; north_hill", r)
assert(zch("spot ATP entry"):find("atp.entry.2 = ") and not zch("spot atp entry"):find("; "))
assert(zch("spot atp back"):find("atp.back.1 ="))
assert(zch("spot hideout box"):find("hideout.box.1 ="))
assert(zch("spot atp door"):find("unknown kind 'door'"))
assert(zch("spot at-p entry"):find("group must be"))
assert(zch("spot list atp"):find("^zch spot list := 4 spots"))
assert(zch("spot list"):find("5 spots"))
assert(zch("spot undo"):find("hideout.box.1"))
assert(zch("spot list"):find("4 spots"))
local f = io.open(dir .. "/zch_spots.txt"); local text = f:read("*a"); f:close()
assert(select(2, text:gsub("\n", "")) == 4 and text:find("^atp.entry.1 = "), text)

-- точки F8 (метка f8) читаются обратно: группа, вид, точка — по порядку файла
assert(zch_spots.add("farm", "entry", "f8", point) and zch_spots.add("agroprom_hideout", "portal", "f8", point))
local f8 = zch_spots.labeled("f8")
assert(#f8 == 2 and f8[1][1] == "farm" and f8[1][2] == "entry" and f8[1][3].lvid == 448197
	and f8[2][1] == "agroprom_hideout" and f8[2][2] == "portal", "f8 points read back")
assert(#zch_spots.labeled("nope") == 0)
zch_spots.undo(); zch_spots.undo()

-- go: точка из файла → переход
local went
zch_travel.travel = function(p) went = p; return true end
zch_travel.format_point = function(p) return p.x .. "," .. p.lvid end
assert(zch("spot go atp.entry.1"):find("115.99,448197") and went.yaw == 1.25 and went.level == "l01_escape")
assert(zch("spot go nope.entry.1"):find("no such spot"))

-- автоподбор: сетка есть везде, кроме юга; «стены» закрывают точки на востоке
local V = {}; V.__index = V
function vector() return setmetatable({ x = 0, y = 0, z = 0 }, V) end
function V:set(x, y, z) self.x, self.y, self.z = x, y, z; return self end
function V:magnitude() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function V:normalize() local m = self:magnitude(); self.x, self.y, self.z = self.x / m, self.y / m, self.z / m; return self end
function V:getH() return math.atan2(-self.x, self.z) end
local verts = {}
level = { name = function() return "l01_escape" end,
	vertex_id = function(p) if p.z < -1 then return 4294967295 end; verts[#verts + 1] = vector():set(p.x + 1, p.y + 2, p.z); return #verts end,
	vertex_position = function(id) return verts[id] end }
local ray_from
function ray_pick()
	local r = {}
	function r:set_position(p) ray_from = p end
	function r:set_direction() end; function r:set_flags(f) assert(f == 2) end
	function r:set_range(d) self.range = d end; function r:query() end
	function r:get_distance() return ray_from.x > 20 and self.range * 0.5 or 0 end
	return r
end
SIMBOARD = { smarts_by_names = {
	esc_smart_terrain_7_11 = { position = vector():set(0, 0, 0), m_game_vertex_id = 444 },
	esc_smart_terrain_5_9 = { position = vector():set(500, 0, 500), m_game_vertex_id = 9 } } }
function game_graph() return { vertex = function(_, gv) return { level_id = function() return gv == 9 and 2 or 1 end } end } end
function alife() return { level_name = function(_, id) return id == 1 and "l01_escape" or "l02_garbage" end } end

local all = zch_spots.candidates(vector():set(0, 0, 0))
assert(#all > 0 and all[1].covered and all[1].radius == 90, "covered + 90 m first")
for _, c in ipairs(all) do assert(c.pos.z >= -1, "no points without nav vertex") end
local picked = zch_spots.pick_spread(all, 3)
for i = 1, #picked do for j = i + 1, #picked do
	local d = math.abs(picked[i].angle - picked[j].angle) % 360; if d > 180 then d = 360 - d end
	assert(d >= 100, "spread") end end

-- переходы рядом со всех сторон (логово кровососов Бара): точки ближе к смарту, до перехода не меньше 30 м
local near = zch_spots.near_level_changer
zch_spots.near_level_changer = function(_, _, min_dist) return min_dist == 60 end
local close = zch_spots.candidates(vector():set(0, 0, 0))
assert(#close > 0, "fallback")
for _, c in ipairs(close) do assert(c.radius <= 60, c.radius) end
zch_spots.near_level_changer = near

local before = #zch_spots.list("atp")
local r = zch("spot auto")
assert(r:find("atp: already has entries") and r:find("elevator: other level") and r:find("farm: smart not found"), r)
zch("spot undo"); zch("spot undo"); zch("spot undo"); zch("spot undo")  -- очистить файл
assert(#zch_spots.list() == 0)
r = zch("spot auto"); assert(r:find("atp: 2 %(1 covered"), r)  -- юг закрыт сеткой: только 2 стороны
local lines = zch_spots.list("atp"); assert(#lines == 2 and lines[1]:find("auto_r90_a%d+_cover"), lines[1])
local p1 = zch_spots.find("atp.entry.1"); assert(p1.gvid == 444 and p1.level == "l01_escape")
assert(zch("spot auto"):find("atp: already has entries"))

os.execute("rm -rf " .. dir)
print("ALL OK")
