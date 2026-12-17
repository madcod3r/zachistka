-- Тест zch_squad и команд zch squad на заглушках движка. Запуск: lua5.1 tests/zch_squad_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end -- как штатный printf: только %s
function printf(fmt, ...) print(engine_fmt(fmt, ...)) end
USE_MARSHAL = true; DEV_DEBUG = true

local V = {}; V.__index = V
function vector() return setmetatable({x=0,y=0,z=0}, V) end
function V:set(x,y,z) self.x,self.y,self.z=x,y,z; return self end
function V:distance_to(o) return math.sqrt((self.x-o.x)^2 + (self.y-o.y)^2 + (self.z-o.z)^2) end
function V:getH() return 0 end

clsid = { online_offline_group_s = 1, online_offline_group = 2, smart_terrain = 3, stalker = 4 }
local objects = {}   -- id -> серверный объект
function alife_object(id) return objects[id] end

local function make_smart(id, name, x, z, gv)
	local s = { id = id, position = vector():set(x,0,z), m_level_vertex_id = 1, m_game_vertex_id = gv }
	function s:name() return name end
	function s:clsid() return clsid.smart_terrain end
	objects[id] = s
	return s
end
local smarts = { esc_near = make_smart(10, "esc_near", 20, 0, 1), esc_far = make_smart(11, "esc_far", 300, 0, 1),
                 gar_other = make_smart(12, "gar_other", 5, 0, 2) }

local next_id = 100
local released = {}
local Squad = {}; Squad.__index = Squad
function Squad:section_name() return self.sec end
function Squad:clsid() return clsid.online_offline_group_s end
function Squad:npc_count() return #self.m end
function Squad:squad_members() local i = 0; return function() i = i + 1; return self.m[i] end end
SIMBOARD = { smarts_by_names = smarts }
function SIMBOARD:create_squad(smart, sec)
	next_id = next_id + 1
	local sq = setmetatable({ id = next_id, sec = sec, player_id = "bandit", smart_id = smart.id, online = false,
		current_action = 0, m = {} }, Squad)
	for i = 1, 2 do
		next_id = next_id + 1
		local pos = vector():set(smart.position.x + i, 0, smart.position.z)
		objects[next_id] = { id = next_id, position = pos }
		sq.m[i] = { id = next_id }
	end
	objects[sq.id] = sq
	return sq
end
function alife_release(se) released[se.id] = true; objects[se.id] = nil end

ini_sys = { section_exist = function(_, s) return s == "bandit_sim_squad_novice" end }
local actor_pos = vector():set(0,0,0)
db = { actor = { position = function() return actor_pos end } }
level = { name = function() return "l01_escape" end, object_by_id = function() return nil end }
local gv_level = { [1]=1, [2]=2 }; local level_names = { [1]="l01_escape", [2]="l02_garbage" }
function game_graph() return { vertex = function(_, g) return { level_id = function() return gv_level[g] end } end } end
function alife() return { level_name = function(_, id) return level_names[id] end } end
local gs = {}; alife_storage_manager = { get_state = function() return gs end }
axr_main = { config = { r_value=function() end, w_value=function() end, save=function() end } }
function RegisterScriptCallback() end
local cmds = {}; debug_cmd_list = { command_get_list = function() return cmds end }

local function load_mod(name)
	local env = setmetatable({}, {__index=_G}); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS.."/"..name..".script")), env)(); if env.on_game_start then env.on_game_start() end
end
load_mod("zch_main"); load_mod("zch_travel"); load_mod("zch_squad"); load_mod("zch_debug")
local function zch(s) local r = cmds.zch(nil, s, nil, {}); print("> zch "..s.."  =>  "..tostring(r)); return r end

-- справка и ошибки
assert(zch("squad"):find("spawn <section>", 1, true))
assert(zch("squad spawn"):find("usage"))
assert(zch("squad spawn nope_squad"):find("section not found"))
assert(zch("squad spawn bandit_sim_squad_novice no_smart"):find("smart not found"))
-- без смарта: ближайший на текущем уровне (gar_other ближе, но на другом уровне)
assert(zch("squad spawn bandit_sim_squad_novice"):find("2 members at esc_near (20m away)", 1, true))
local id = zch_squad.list()[1]
local sq = zch_squad.find(id)
assert(sq.scripted_target == "esc_near", "squad must be held at its smart")
assert(gs.zch.squads[id].smart == "esc_near", "squad must be tracked in state")
-- явный смарт
zch("squad spawn bandit_sim_squad_novice esc_far")
assert(#zch_squad.list() == 2)
-- list: дистанции до центра смарта и до игрока
local r = zch("squad list"); assert(r:find(id .. ":2/off@esc_near", 1, true))
local info = zch_squad.describe(id)
assert(info.members[1].to_smart == 1 and math.floor(info.members[1].to_actor) == 21)
assert(zch_squad.format_info(info):find("smart=1m actor=21m", 1, true))
-- free / hold
zch("squad free " .. id); assert(sq.scripted_target == nil)
zch("squad hold " .. id); assert(sq.scripted_target == "esc_near")
zch("squad hold " .. id .. " esc_far"); assert(sq.scripted_target == "esc_far")
assert(zch("squad free 9999"):find("not found"))
-- remove: один, потом все; погибший (исчезнувший) отряд убирается из учёта
assert(zch("squad remove " .. id) == "zch squad remove := " .. id and released[id] and not gs.zch.squads[id])
assert(zch("squad remove " .. id):find("not found"))
zch("squad spawn bandit_sim_squad_novice esc_near")
local gone = zch_squad.list()[1]; objects[gone] = nil
assert(#zch_squad.list() == 1 and not gs.zch.squads[gone])
assert(zch("squad remove all") == "zch squad remove := 1 removed" and #zch_squad.list() == 0)
assert(zch("squad list") == "zch squad list := none")
print("ALL OK")
