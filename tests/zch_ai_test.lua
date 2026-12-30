-- Тест zch_ai (тревога, посты) и команд zch ai на заглушках движка. Запуск: lua5.1 tests/zch_ai_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end -- как штатный printf: только %s
function printf(fmt, ...) print(engine_fmt(fmt, ...)) end
USE_MARSHAL = true; DEV_DEBUG = true

local V = {}; V.__index = V
function vector() return setmetatable({x=0,y=0,z=0}, V) end
function V:set(x,y,z) self.x,self.y,self.z=x,y,z; return self end
function V:distance_to(o) return math.sqrt((self.x-o.x)^2 + (self.y-o.y)^2 + (self.z-o.z)^2) end

clsid = { online_offline_group_s = 1, online_offline_group = 2 }
local now = 0
function time_global() return now end

-- игровые объекты
local G = {}; G.__index = G
local function obj(id, x) return setmetatable({ _id = id, pos = vector():set(x or 0,0,0), _alive = true, seen = {} }, G) end
function G:id() return self._id end
function G:alive() return self._alive end
function G:position() return self.pos end
function G:best_enemy() return self.enemy end
function G:best_danger() return self.danger end
function G:see() return self.sees or false end
function G:parent() return self._parent end
function G:level_vertex_id() return 777 end
function G:make_object_visible_somewhen(o) self.seen[#self.seen+1] = o:id() end

local actor = obj(0, 0)
db = { actor = actor, dynamic_ltx = {} }
local online = {}
level = { object_by_id = function(id) return online[id] end }
function IsStalker() return true end

-- отряды: 100 (режима: 101, 102, 103), 200 (чужой: 201)
local objects = {}
local function squad(id, members)
	local s = { id = id, m = members }
	function s:clsid() return clsid.online_offline_group_s end
	function s:squad_members() local i = 0; return function() i = i + 1; return self.m[i] end end
	objects[id] = s
	for _, mid in ipairs(members) do
		objects[mid.id] = { id = mid.id, group_id = id, m_smart_terrain_id = 50 }
		online[mid.id] = obj(mid.id, mid.id - 100)
	end
	return s
end
squad(100, { {id=101}, {id=102}, {id=103} }); squad(200, { {id=201} })
local unregistered = {}
objects[50] = { unregister_npc = function(_, se) unregistered[se.id] = true end }
function alife_object(id) return objects[id] end

local gs = { zch = { schema = 1, enabled = true, squads = { [100] = { section = "x", smart = "s" } } } }
alife_storage_manager = { get_state = function() return gs end }
axr_main = { config = { r_value=function() end, w_value=function() end, save=function() end } }
local callbacks = {}
function RegisterScriptCallback(name, fn)
	if name == "npc_on_silent_kill_callback" then error("no such callback") end
	callbacks[name] = fn
end
function create_ini_file(text) return { text = text } end
local logic = {}
modules = { stype_stalker = 0 }
xr_logic = {
	configure_schemes = function(npc, ini, fname) logic[npc:id()] = { ini = ini, fname = fname } end,
	determine_section_to_activate = function() return "beh@zch_post" end,
	activate_by_section = function(npc, ini, section) logic[npc:id()].section = section end,
}
local cmds = {}; debug_cmd_list = { command_get_list = function() return cmds end }
SIMBOARD = { smarts_by_names = {} }

local function load_mod(name)
	local env = setmetatable({}, {__index=_G}); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS.."/"..name..".script")), env)(); if env.on_game_start then env.on_game_start() end
end
load_mod("zch_main"); load_mod("zch_travel"); load_mod("zch_squad"); load_mod("zch_ai"); load_mod("zch_debug")
local function zch(s) local r = cmds.zch(nil, s, nil, {}); print("> zch "..s.."  =>  "..tostring(r)); return r end
local entry = gs.zch.squads[100]
local n101, n102, n103, n201 = online[101], online[102], online[103], online[201]

-- недоступный колбэк не ломает загрузку
assert(callbacks.npc_on_hit_callback and not callbacks.npc_on_silent_kill_callback)
-- чужой отряд игнорируется
callbacks.npc_on_hit_callback(n201, 0.5, nil, actor, 15); assert(objects[200] and not gs.zch.squads[200])
-- тихое убийство до тревоги
callbacks.npc_on_death_callback(n103, actor); assert(entry.quiet_kills == 1 and entry.alarm == nil)
-- убийство оружием игрока (Stealth Kill Detection Fix) тоже засчитывается
local knife = obj(900); knife._parent = actor
callbacks.npc_on_death_callback(n103, knife); assert(entry.quiet_kills == 2)
-- выстрел не игрока не поднимает тревогу; выстрел игрока — alert
callbacks.npc_on_hear_callback(n101, 555, "WPN_shoot", 400, 1, nil); assert(entry.alarm == nil)
callbacks.npc_on_hear_callback(n101, 0, "ITM_drop", 4, 1, nil); assert(entry.alarm == nil)
callbacks.npc_on_hear_callback(n101, 0, "WPN_shoot", 400, 1, nil)
assert(entry.alarm == zch_ai.LEVEL_ALERT and entry.alarm_reason == "heard WPN_shoot at 20m")
-- опасность при update (раз в секунду на NPC)
n102.danger = { type = function() return 4 end }
callbacks.npc_on_update(n102); assert(entry.alarm == zch_ai.LEVEL_ALERT)
-- игрок — лучший враг: combat; распространение выключено
n102.enemy = actor; callbacks.npc_on_update(n102); assert(entry.alarm == zch_ai.LEVEL_ALERT, "throttled")
now = 1000; callbacks.npc_on_update(n102)
assert(entry.alarm == zch_ai.LEVEL_COMBAT and entry.alarm_npc == 102 and #n101.seen == 0)
-- тревога не падает; убийство в бою — не тихое
callbacks.npc_on_hear_callback(n101, 0, "WPN_shoot", 4, 1, nil); assert(entry.alarm == zch_ai.LEVEL_COMBAT)
callbacks.npc_on_death_callback(n103, actor); assert(entry.quiet_kills == 2)
-- распространение: остальные живые члены узнают об игроке
assert(zch("ai propagate on") == "zch ai propagate := on" and zch_ai.propagate)
zch("ai reset"); assert(entry.alarm == nil and entry.quiet_kills == nil)
n103._alive = false
callbacks.npc_on_hit_callback(n101, 0.3, nil, actor, 15)
assert(entry.alarm == zch_ai.LEVEL_COMBAT and n102.seen[1] == 0 and #n101.seen == 0 and #n103.seen == 0)
callbacks.npc_on_fighting_actor(n102); assert(#n102.seen == 1, "already in combat: no second propagation")
-- status
local r = zch("ai status"); assert(r:find("100:combat", 1, true) and r:find("propagate=true", 1, true))
assert(zch_ai.describe_npc(n102):find("102(alive enemy=actor danger=corpse sees_actor=false actor=2m)", 1, true))
assert(zch("ai propagate maybe"):find("usage"))
-- пост: динамический LTX, снятие со смарта, активация секции, запись в состояние
assert(zch("ai post 999"):find("usage"))
n101._alive = true; n101.pos = vector():set(1,0,0)
assert(zch("ai post near hide") == "zch ai post := npc 101 -> lvid 777 (hide)")
local ltx = db.dynamic_ltx.zch_post_101
assert(ltx and ltx.text:find("target = lvid:777", 1, true) and ltx.text:find("wait_anim = hide", 1, true))
assert(logic[101].fname == "*zch_post_101" and logic[101].section == "beh@zch_post" and unregistered[101])
assert(gs.zch.posts[101].lvid == 777 and gs.zch.posts[101].anim == "hide")
-- загрузка: LTX постов пересоздаются до загрузки NPC
db.dynamic_ltx = {}
callbacks.load_state(gs); assert(db.dynamic_ltx.zch_post_101.text:find("lvid:777", 1, true))
callbacks.load_state({}); callbacks.load_state(nil)

-- лут NPC: участники боя не обыскивают трупы и не подбирают предметы, остальные — как было
local fight_ids = { [7] = true }
zch_fight = { npc_record = function(id) return fight_ids[id] and {} or nil end }
local saved_active = zch_main.is_active
zch_main.is_active = function() return true end
local cls = { evaluate = function(self) return "orig" end }
local mod = { evaluator_corpse = cls }
assert(zch_ai.wrap_loot_evaluator(mod, "evaluator_corpse") == true)
assert(zch_ai.wrap_loot_evaluator(mod, "evaluator_corpse") == false, "wrapped once")
assert(zch_ai.wrap_loot_evaluator(mod, "nosuch") == false)
local function npc(id) return { id = function() return id end } end
assert(cls.evaluate({ object = npc(7) }) == false, "fight npc: no looting")
assert(cls.evaluate({ object = npc(8) }) == "orig", "other npc: as before")
zch_main.is_active = function() return false end
assert(cls.evaluate({ object = npc(7) }) == "orig", "mode off: as before")

-- camper: участник боя, чья цель — игрок, воюет обычным AI; остальные и без врага — как было
zch_main.is_active = function() return true end
xr_combat_ignore = { fighting_with_actor_npcs = { [7] = true, [8] = true } }
local target = db.actor
local function fighter(id) return { id = function() return id end, best_enemy = function() return target end } end
local camper = { evaluator_close_combat = { evaluate = function() return false end } }
assert(zch_ai.wrap_camper_evaluator(camper) == true)
assert(zch_ai.wrap_camper_evaluator(camper) == false, "wrapped once")
do   -- rx_ff не держит наших бойцов с наведённым молчащим стволом, чужих — как раньше
	local ff = { evaluator_dont_shoot = { evaluate = function() return true end } }
	local old = zch_garrison; zch_garrison = { leads = function(id) return id == 5 end }
	local old_storage = db.storage; db.storage = { [5] = { rx_dont_shoot = true } }
	assert(zch_ai.wrap_ff(ff) and not zch_ai.wrap_ff(ff))
	local function ask(id) return ff.evaluator_dont_shoot.evaluate({ object = { id = function() return id end } }) end
	assert(ask(5) == false and db.storage[5].rx_dont_shoot == false and ask(6) == true)
	zch_garrison, db.storage = old, old_storage
end
local eval = camper.evaluator_close_combat.evaluate
assert(eval({ object = fighter(7) }) == true, "fighting the actor: normal combat")
assert(eval({ object = fighter(8) }) == false, "not a fight npc: as before")
xr_combat_ignore.fighting_with_actor_npcs[7] = nil
assert(eval({ object = fighter(7) }) == false, "combat ignored: as before, no planner deadlock")
xr_combat_ignore.fighting_with_actor_npcs[7] = true
target = nil
assert(eval({ object = fighter(7) }) == false, "no enemy: camper works as before")
zch_main.is_active = saved_active

-- место в здании: своё поведение; спит — на месте лицом к двери, по тревоге приседает; проснулся — к игроку
local ltx2 = zch_ai.post_ltx_text(5, "hide", 90)
assert(ltx2:find("behavior_state = zch_hold", 1, true) and ltx2:find("target = lvid:5", 1, true))
local awake, sent, state, extra = false, nil, nil, nil
local goal, noise
zch_hands = { draw = function() return false end }
db.storage = {}
zch_garrison = { known_place = function() end, fire_step = function() return firing end, has_target = function() return target end, is_awake = function() return awake end, goal = function() return goal end, heard = function() return noise end,
	is_facing = function() return facing end }
game_object = { level_path = 1 }
utils_obj = { send_to_nearest_accessible_vertex = function(_, l) sent = l; return l end }
state_mgr = { set_state = function(_, s, _, _, e) state, extra = s, e end }
level.vertex_position = function() return vector():set(0, 0, 0) end
function G:set_path_type() end; function G:set_desired_direction() end; function G:set_desired_position() end
zch_ai.set_post(n101, 5, "hide", 90)
entry.alarm = nil; n101.pos = vector():set(10, 0, 0)
local act = { object = n101, st = { desired_target = { level_vertex_id = 5, position = vector():set(0, 0, 0) } } }
zch_ai.hold_position(act); assert(sent == 5 and state == "assault", "goes to the post")
n101.pos = vector():set(0.5, 0, 0); zch_ai.hold_position(act)
assert(state == "guard" and math.abs(extra.look_position.x - 10.5) < 0.01 and math.abs(extra.look_position.z) < 0.01, "calm, looks east")
facing = true; zch_ai.hold_position(act); assert(state == "threat" and extra.look_object == db.actor); facing = nil
noise = vector():set(3, 0, 4); zch_ai.hold_position(act); assert(extra.look_position == noise, "turns to the noise at once"); noise = nil
zch_ai.hold_position(act); assert(math.abs(extra.look_position.x - 10.5) < 0.01, "and back")
entry.alarm = zch_ai.LEVEL_COMBAT; now = now + 5000; zch_ai.hold_position(act); assert(state == "hide")
awake = true; zch_ai.hold_position(act); assert(sent == 777 and state == "assault", "awake - to the player")
-- приказ (отход, обход) важнее; новое место — в посте и в LTX
goal = 42; zch_ai.hold_position(act); assert(sent == 42, "an order first"); goal, awake = nil, false
assert(zch_ai.move_post(n101:id(), 9, 45) and not zch_ai.move_post(424242, 9, 45))
n101.pos = vector():set(10, 0, 0); zch_ai.hold_position(act); assert(sent == 9 and state == "assault", "holds the new place")
-- смарт сменил логику — место возвращается; своя — не трогаем
db.storage[101] = { active_section = "beh@zch_post" }; assert(not zch_ai.restore_post(n101))
db.storage[101].active_section = "walker@x"; logic[101] = nil
assert(zch_ai.restore_post(n101) and logic[101].section == "beh@zch_post" and gs.zch.posts[101].lvid == 9)
-- засада: анимация сбрасывается один раз
local cleared, anim = 0, { states = { current_state = "hide" } }
function anim:set_state(s, fast) assert(s == nil and fast == true); self.states = {} end; function anim:set_control() end
n101.clear_animations = function() cleared = cleared + 1 end; db.storage[101].state_mgr = { animation = anim }
assert(zch_ai.stand_up(n101) and not zch_ai.stand_up(n101) and cleared == 1)
print("ALL OK")
