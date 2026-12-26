-- Тест zch_campfires: костры в сети всегда горят. Запуск: lua5.1 tests/zch_campfires_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local active, mcm, now, cb = true, { campfires_lit = true }, 0, {}
clsid = { zone_campfire = 1 }
function time_global() return now end
function RegisterScriptCallback(n, f) cb[n] = f end
zch_main = { is_active = function() return active end, dbg = function() end }
zch_mcm = { get = function(k) return mcm[k] end }
local objs = {}
level = { object_by_id = function(id) return objs[id] end }
local function fire(name, cls)
	local o = { on = false, turned = 0 }
	local cf = { is_on = function() return o.on end, turn_on = function() o.on = true; o.turned = o.turned + 1 end }
	function o:clsid() return cls or 1 end
	function o:name() return name end
	function o:get_campfire() assert((cls or 1) == 1, "not a campfire"); return cf end
	return o
end
objs[1], objs[2], objs[4] = fire("a_campfire_1"), fire("campfire_dinamic_0008"), fire("box", 2)
-- 3 - ушёл из сети, 4 - номер достался другому объекту
bind_campfire = { campfires_all = { [1] = {}, [2] = {}, [3] = {}, [4] = {} } }
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_campfires.script")), env)()
env.on_game_start()
local function tick(ms) now = now + ms; cb.actor_on_update() end
active = false; tick(1000); assert(not objs[1].on, "mode off")
active = true; mcm.campfires_lit = false; tick(1000); assert(not objs[1].on, "option off")
mcm.campfires_lit = true; tick(1000); assert(objs[1].on and objs[1].turned == 1 and not objs[2].on)
tick(1000); assert(objs[1].turned == 1, "already on")
objs[1].on = false; tick(500); assert(not objs[1].on); tick(500); assert(objs[1].on, "lit again")
bind_campfire = nil; tick(1000)
print("ALL OK")
