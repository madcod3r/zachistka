-- Тест zch_travel и команд перемещения на заглушках движка. Запуск: lua5.1 tests/zch_travel_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end -- как штатный printf: только %s
function printf(fmt, ...) print(engine_fmt(fmt, ...)) end
USE_MARSHAL = true; DEV_DEBUG = true; VEC_ZERO = "VEC_ZERO"

-- vector
local V = {}; V.__index = V
function vector() return setmetatable({x=0,y=0,z=0}, V) end
function V:set(x,y,z) self.x,self.y,self.z=x,y,z; return self end
function V:getH() return self.h or 0 end
function V:distance_to(o) return math.sqrt((self.x-o.x)^2 + (self.y-o.y)^2 + (self.z-o.z)^2) end
game = { translate_string = function(id) return id == "st_esc_smart_a_name" and "Village" or id end }

local clock = 1000; function time_global() return clock end
-- таймеры: копим и запускаем вручную
local timers = {}
function CreateTimeEvent(ev, act, sec, f, ...) timers[#timers+1] = {act=act, sec=sec, f=f, p={...}} end
local function run_timers() while #timers > 0 do local t = table.remove(timers,1); t.f(unpack(t.p)) end end

-- мир
local actor = { pos = vector():set(1,2,3), yaw = nil, dir = setmetatable({x=0,y=0,z=1,h=0.5}, V) }
db = { actor = {
	position = function() return actor.pos end,
	direction = function() return actor.dir end,
	level_vertex_id = function() return 111 end, game_vertex_id = function() return 22 end,
	set_actor_position = function(_, v) actor.pos = v end,
	set_actor_direction = function(_, y) actor.yaw = y end,
}}
local input = true; local effects = {}
level = { name = function() return "l01_escape" end,
	vertex_id = function(v) return v.x > 9000 and 4294967295 or 5 end,
	disable_input = function() input = false end, enable_input = function() input = true end,
	add_pp_effector = function(n, id) effects[#effects+1] = n end }
function hide_hud_pda() end
local changed = nil
function ChangeLevel(pos, lvid, gvid, ang, anim) changed = {pos=pos, lvid=lvid, gvid=gvid, anim=anim} end
local smarts = { esc_smart_a = {position=vector():set(10,0,10), m_level_vertex_id=7, m_game_vertex_id=1},
                 gar_smart_b = {position=vector():set(50,0,50), m_level_vertex_id=8, m_game_vertex_id=2} }
SIMBOARD = { smarts_by_names = smarts }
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
load_mod("zch_main"); load_mod("zch_travel"); load_mod("zch_debug")
local function zch(s) local r = cmds.zch(nil, s, nil, {}); print("> zch "..s.."  =>  "..tostring(r)); return r end

-- pos
assert(zch("pos"):find("1.00, 2.00, 3.00 | yaw=-0.500 | lvid=111 | gvid=22 | level=l01_escape", 1, true))
-- tp: затемнение, ввод выключен, перенос по таймеру, ввод возвращается
zch("tp 5 6 7"); assert(not input and effects[1] == "sleep_fade.ppe" and zch_travel.is_busy())
assert(zch("tp 1 1 1"):find("rejected") and #timers == 1, "second tp must be ignored while busy")
run_timers(); assert(input and not zch_travel.is_busy() and actor.pos.x == 5 and actor.pos.z == 7)
clock = 6900; assert(zch_travel.is_fading(), "input is back, the screen is still dark"); clock = 7000; assert(not zch_travel.is_fading())
-- back: возвращает позицию и yaw
zch("back"); run_timers(); assert(actor.pos.x == 1 and actor.yaw == -0.5)
-- плохие аргументы
assert(zch("tp 1 two 3"):find("usage")); assert(zch("tp_smart"):find("usage")); assert(zch("tp_smart nope"):find("not found"))
-- smarts: только текущий уровень
assert(zch("smarts"):find(":= 1 on l01_escape, nearest first: esc_smart_a 12m (Village)", 1, true))
assert(zch("smarts nothing"):find(":= 0 on l01_escape", 1, true))
-- tp_smart на этом уровне — телепорт; на другом — ChangeLevel
zch("tp_smart esc_smart_a"); run_timers(); assert(actor.pos.x == 10 and changed == nil)
zch("tp_smart gar_smart_b"); assert(changed and changed.lvid == 8 and changed.gvid == 2 and changed.anim == true)
-- переход сорвался (скрипты не перезагрузились): пока таймаут не прошёл — занято, потом — свободно
assert(zch_travel.is_busy() and #timers == 1 and timers[1].sec == 15)
run_timers(); assert(not zch_travel.is_busy(), "travel unlocked after failed level change")
-- точка вне AI-сетки: предупреждение, но перенос выполняется
load_mod("zch_travel"); load_mod("zch_debug") -- сбросить busy после ChangeLevel (в игре — перезагрузка скриптов)
zch("tp 9999 0 0"); run_timers(); assert(actor.pos.x == 9999)
print("ALL OK")
