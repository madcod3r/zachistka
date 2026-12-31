-- zch_report: статистика боёв в zch_fights.csv. Запуск: lua5.1 tests/zch_report_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logs, cbs, cleared, f = {}, {}, nil, nil
local path = os.tmpname(); os.remove(path)
zch_main = { is_active = function() return true end, log = function(s, ...) logs[#logs + 1] = string.format(s, ...) end }
zch_fight = { current = function() return f end, on_cleared = function(fn) cleared = fn end }
zch_saves = { difficulty_text = function() return " - easy" end, run_number = function() return 41 end }
zch_encounters = { current_zone = function() return "military" end }
getFS = function() return { update_path = function() return path end } end
RegisterScriptCallback = function(k, fn) cbs[k] = fn end
IsStalker = function() return true end; IsWeapon = function() return true end
ini_sys = { r_string_ex = function(_, s) return s == "bandage" and "i_medical" or "i_food" end }
local function pos(x, z) return { x = x, z = z, distance_to = function(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end } end
local me, now = pos(1, 1), 0
db = { actor = { alive = function() return true end, position = function() return me end } }
time_global = function() return now end
local ammo, objs = { [1] = 30, [2] = 30, [3] = 30 }, {}
for id = 1, 3 do objs[id] = { id = function() return id end, see = function() return id == 1 end, alive = function() return true end, position = function() return pos(1, 1 + id * 10) end,
	active_item = function() return { get_ammo_in_magazine = function() return ammo[id] end, get_state = function() return 0 end } end } end
level = { object_by_id = function(id) return objs[id] end }
local R = setmetatable({}, { __index = _G }); setfenv(assert(loadfile(SCRIPTS .. "/zch_report.script")), R)(); R.on_game_start()
local function run(sec) for _ = 1, sec * 2 do now = now + 500; cbs.actor_on_update() end end
local function start() f = { group = "mil_road", defense = true, npcs = { [1] = { alive = true }, [2] = { alive = true }, [3] = { alive = true } } } end
start(); run(5); assert(not f.report, "nothing before the contact")
f.contact = true; run(30); ammo[1] = 20; run(1)
cbs.actor_on_before_hit({ draftsman = objs[1] }); cbs.actor_on_before_hit({ draftsman = { id = function() return 99 end } }); cbs.actor_on_before_hit({})
cbs.actor_on_item_use({ section = function() return "bandage" end }); cbs.actor_on_item_use({ section = function() return "bread" end })
R.on_grenade()
R.on_death(f, 1, true); R.on_death(f, 2, true); f.npcs[1].alive, f.npcs[2].alive = false, false
me = pos(50, 50); run(40); now = now + 60000; run(1)   -- пауза (загрузка) не считается
R.on_death(f, 3, false); cleared("mil_road"); cleared("mil_road")
start(); f.contact = true; run(3); f.by_debug = true; assert(not R.finish(f, "death"), "F8 is not counted")
start(); f.contact = true; run(3); assert(R.finish(f, "death"))
local lines = {}; for l in io.lines(path) do lines[#lines + 1] = l end; os.remove(path)
assert(#lines == 3 and lines[1]:find("^date;run;zone;fight;kind"), #lines)
local want = "41;military;mil_road;defense;easy;cleared;"
assert(lines[2]:find(want, 1, true), lines[2])
local sec, rest = lines[2]:match("cleared;(%d+);(.*)$")
assert(tonumber(sec) >= 70 and tonumber(sec) <= 73 and rest:match("^3;3;2;2;2;15;1;1;1;50:50;5%d$"), lines[2])
assert(lines[3]:find(";death;", 1, true)); for _, l in ipairs(logs) do assert(l:sub(1, 1) ~= "!", l) end
print("ALL OK")
