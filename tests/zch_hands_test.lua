-- Тест zch_hands: ствол всегда в руках. Запуск: lua5.1 tests/zch_hands_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local clock, cb, state, sent = 0, {}, nil, nil
function time_global() return clock end
function RegisterScriptCallback(n, fn) cb[n] = fn end
function IsWeapon(w) return w.gun == true end
zch_main = { log = function(m) error(m) end, dbg = function() end }
zch_ai = { stand_up = function() end }
utils_obj = { send_to_nearest_accessible_vertex = function(_, l) sent = l end }
state_mgr = { set_state = function(_, s) state = s end }
db = { actor = {} }
state_lib = { states = { walk = { weapon = "strapped" }, assault = { weapon = "unstrapped" } } }
action_base = { initialize = function() end }; object = { idle = 9 }
local strapped = 0
state_mgr_weapon = { act_state_mgr_weapon_strapp = { initialize = function() strapped = strapped + 1 end },
	eva_state_mgr_weapon = { evaluate = function() return "base" end } }
local gun = { gun = true, id = function() return 5 end }
local function man(sec) local n = { out = false }
	n.id = function() return 1 end; n.alive = function() return true end; n.section = function() return sec end
	n.weapon_unstrapped = function() return n.out end; n.best_weapon = function() return gun end; n.active_item = n.best_weapon
	n.set_item = function(_, what, w) n.item = what; assert(w == gun) end; n.aim_time = function(_, _, ms) n.aim = ms end
	n.set_desired_position = function() end; n.level_vertex_id = function() return 77 end; return n end
local H = setmetatable({}, { __index = _G }); zch_hands = H
setfenv(assert(loadfile(ROOT .. "/mod/gamedata/scripts/zch_hands.script")), H)(); H.on_game_start(); cb.on_game_load()
local foe, other = man("zch_enc_army_1"), man("sim_default_army_1")
-- враг режима ствол не вешает, чужой — как в игре
local act, eva = state_mgr_weapon.act_state_mgr_weapon_strapp, state_mgr_weapon.eva_state_mgr_weapon
act.initialize({ object = foe }); assert(foe.item == 9 and strapped == 0); act.initialize({ object = other }); assert(strapped == 1)
local function ready(n, st) return eva.evaluate({ object = n, st = { target_state = st } }) end
assert(ready(foe, "walk") == false); foe.out = true; assert(ready(foe, "walk") == true)
assert(ready(foe, "assault") == "base" and ready(other, "walk") == "base" and not H.wrap_weapon(state_mgr_weapon))
-- не в руках — стоит и достаёт, не дольше 3 с; потом пробует снова; чужих не держит
assert(not H.draw(foe)); foe.out = false; assert(H.draw(foe) and state == "threat" and sent == 77)
clock = 2900; assert(H.draw(foe)); clock = 3100; assert(not H.draw(foe)); clock = 7100; assert(H.draw(foe))
foe.out = true; assert(not H.draw(foe) and not H.draw(other))
-- прицеливание — один раз на ствол
assert(H.quick_aim(foe, 150) and foe.aim == 150 and not H.quick_aim(foe, 150) and not H.quick_aim(other, 0))
-- игрок рядом ходит, враг за ним доворачивается: state_mgr заперт, спуск жмём сами (автор 2026-12-31: «пялился и не стрелял»)
move, object.fire1, db.storage = { stand = 1, crouch = 5, standing = 6 }, 7, {}
state_lib.states.threat_fire = { weapon = "fire", movement = 1, mental = 3, bodystate = 6 }
state_lib.states.threat = { weapon = "unstrapped", movement = 1, mental = 3, bodystate = 6 }
local looked, me = 0, { position = function() return { x = 0, y = 0, z = 4 } end }
level = { object_by_id = function(id) return id == 0 and me or nil end }
state_mgr_direction = { look_at_object = function() looked = looked + 1 end, turn = function() looked = looked + 1 end }
local mgr = { target_state = "threat_fire", look_object = 0 }; db.storage[1] = { state_mgr = mgr }
local dir, turning, set = { x = 0.2, y = 0, z = 1 }, true, {}
foe.is_body_turning = function() return turning end; foe.sight_params = function() return {} end
foe.position = function() return { x = 0, y = 0, z = 0 } end; foe.direction = function() return dir end
for _, k in ipairs({ "movement_type", "mental_state", "body_state" }) do
	foe["target_" .. k] = function() return set[k] end; foe["set_" .. k] = function(_, v) set[k] = v end end
foe.item = nil; assert(H.trigger(foe) and foe.item == 7 and looked == 1 and set.movement_type == 1 and set.body_state == 6)
foe.item = nil; turning = false; assert(not H.trigger(foe) and not foe.item, "state_mgr does it himself"); turning = true
mgr.target_state = "threat"; assert(not H.trigger(foe)); mgr.target_state = "threat_fire"
dir = { x = 1, y = 0, z = 0 }; assert(not H.trigger(foe) and not foe.item, "not aimed yet"); dir = { x = 0, y = 0, z = 1 }
foe.out = false; assert(not H.trigger(foe)); foe.out = true
mgr.look_object, mgr.look_position = nil, { x = 0, y = 0, z = 9 }; assert(H.trigger(foe) and foe.item == 7)
print("ALL OK")
