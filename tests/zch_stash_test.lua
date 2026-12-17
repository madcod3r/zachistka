-- Тест zch_stash (ящики и перенос) на заглушках движка. Запуск: lua5.1 tests/zch_stash_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end -- как штатный printf: только %s
function printf(fmt, ...) print(engine_fmt(fmt, ...)) end
USE_MARSHAL = true; DEV_DEBUG = true

local V = {}; V.__index = V
function vector() return setmetatable({ x = 0, y = 0, z = 0 }, V) end
function V:set(x, y, z) self.x, self.y, self.z = x, y, z; return self end
function dup_table(t) local o = {}; for k, v in pairs(t) do o[k] = type(v) == "table" and dup_table(v) or v end; return o end

clsid = { wpn_ak74 = 10, wpn_ammo = 20, obj_food = 30, inventory_box = 40, online_offline_group_s = 1 }
local KIND = { wpn_ak74 = "weapon", ["ammo_5.45x39_fmj"] = "ammo", medkit = "item", inv_backpack = "box" }
function IsWeapon(o) return o:clsid() == clsid.wpn_ak74 end
function IsAmmo(o) return o:clsid() == clsid.wpn_ammo end

local objects, next_id, registered = {}, 100, {}
local CLS = { weapon = clsid.wpn_ak74, ammo = clsid.wpn_ammo, item = clsid.obj_food, box = clsid.inventory_box }
local function new_obj(sec, pos, lvid, gvid, parent)
	next_id = next_id + 1
	local o = { id = next_id, sec = sec, position = pos, m_level_vertex_id = lvid, m_game_vertex_id = gvid,
		parent_id = parent or 65535, online = false, data = { condition = 1, upgrades = {} } }
	function o:section_name() return self.sec end
	function o:name() return self.sec .. self.id end
	function o:clsid() return CLS[KIND[self.sec]] end
	objects[o.id] = o
	return o
end
function alife_create(sec, pos, lvid, gvid, parent, reg)
	local o = new_obj(sec, pos, lvid, gvid, parent); if reg ~= false then registered[o.id] = true end; return o
end
function alife_object(id) return objects[id] end
local teleported
function TeleportObject(id, pos, lvid, gvid) teleported = { id = id, pos = pos, lvid = lvid, gvid = gvid }
	objects[id].m_game_vertex_id = gvid end
local function getter(se) return dup_table(se.data) end
local function setter(t, se) se.data = dup_table(t) end
utils_stpk = { get_weapon_data = getter, get_ammo_data = getter, get_item_data = getter,
	set_weapon_data = setter, set_ammo_data = setter, set_item_data = setter }
local SIM = { object = function(_, id) return objects[id] end, register = function(_, se) registered[se.id] = true end,
	level_name = function(_, lid) return lid == 2 and "l02_garbage" or "l01_escape" end }
function alife() return SIM end
function game_graph() return { vertex = function(_, g) return { level_id = function() return g >= 500 and 2 or 1 end } end } end

local gs = { se_object = {}, zch = { schema = 1, enabled = true } }
alife_storage_manager = { get_state = function() return gs end }
axr_main = { config = { r_value=function() end, w_value=function() end, save=function() end } }
local timers, msgs, console = {}, {}, {}
function CreateTimeEvent(ev, act, sec, f, ...) timers[#timers + 1] = { f = f, p = { ... } } end
local function run_timers() while #timers > 0 do local t = table.remove(timers, 1); t.f(unpack(t.p)) end end
actor_menu = { set_msg = function(_, text) msgs[#msgs + 1] = text end }
function exec_console_cmd(c) console[#console + 1] = c end
function alife_release(se) objects[se.id] = nil end
function alife_create_item(sec, se_box, t)
	local o = new_obj(sec, vector(), se_box.m_level_vertex_id, se_box.m_game_vertex_id, se_box.id)
	if t and t.cond then o.data.condition = t.cond end
	if t and t.ammo then o.data.ammo_left = t.ammo end
	return o
end
function get_object_story_id() return nil end
local callbacks = {}
function RegisterScriptCallback(name, fn) callbacks[name] = fn end
local now = 0
function time_global() return now end
local cmds = {}; debug_cmd_list = { command_get_list = function() return cmds end }
db = { actor = {
	position = function() return vector():set(1, 2, 3) end,
	direction = function() return { getH = function() return 0 end } end,
	level_vertex_id = function() return 11 end, game_vertex_id = function() return 22 end } }
local online_boxes = {}  -- id ящика -> true: ящик в сети, предметы видны через сам ящик
level = { name = function() return "l01_escape" end,
	object_by_id = function(id)
		if not online_boxes[id] then return nil end
		return { iterate_inventory_box = function(self, fn, box)
			for _, o in pairs(objects) do if o.parent_id == id then fn(box, { id = function() return o.id end }) end end
		end }
	end }
SIMBOARD = { smarts_by_names = { gar_smart_terrain_1_5 = { position = vector():set(5, 6, 7), m_level_vertex_id = 77, m_game_vertex_id = 600 } } }

local function load_mod(name)
	local env = setmetatable({}, {__index=_G}); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS.."/"..name..".script")), env)(); if env.on_game_start then env.on_game_start() end
end
for _, m in ipairs({ "zch_main", "zch_travel", "zch_stash", "zch_debug" }) do load_mod(m) end
local function zch(s) local r = cmds.zch(nil, s, nil, {}); print("> zch "..s.."  =>  "..tostring(r)); return r end

-- ящик и содержимое
local box_id = tonumber(zch("stash new"):match("(%d+)$")); assert(zch_stash.is_box(box_id))
local gun = new_obj("wpn_ak74", vector(), 11, 22, box_id)
gun.data = { condition = 0.83, upgrades = { "up_b", "up_a" }, ammo_elapsed = 27, ammo_type = 1, addon_flags = 4 }
gs.se_object[gun.id] = { name = "gun", parts = { barrel = 0.9, trigger = 0.7 } }
local ammo = new_obj("ammo_5.45x39_fmj", vector(), 11, 22, box_id); ammo.data = { condition = 1, upgrades = {}, ammo_left = 17 }
new_obj("medkit", vector(), 11, 22, box_id)
new_obj("medkit", vector(), 11, 22, 999)   -- чужой предмет

-- ящик вне сети: содержимое не перебираем (обход всех id в игре ломался)
assert(zch_stash.items_of(box_id) == nil)
assert(zch("stash dump"):find("offline"))

-- ящик в сети
online_boxes[box_id] = true; objects[box_id].online = true
assert(#zch_stash.items_of(box_id) == 3)
local fp_gun = zch_stash.fingerprint(gun)
assert(fp_gun == "wpn_ak74 cond=0.830 upg=up_a,up_b ammo=27 type=1 addons=4 parts=barrel=0.90,trigger=0.70", fp_gun)
assert(zch_stash.fingerprint(ammo):find("left=17"))
assert(zch("stash dump"):find("3 items"))

-- перенос: ящик в сети — в очередь, вне сети — сразу
assert(zch("stash move " .. box_id .. " gar_smart_terrain_1_5"):find("queued"))
assert(teleported == nil)
now = 1000; callbacks.actor_on_update(); assert(teleported == nil, "still online")
online_boxes[box_id] = nil; objects[box_id].online = false
callbacks.on_game_load(); now = 1100; callbacks.actor_on_update()
assert(teleported.id == box_id and teleported.gvid == 600 and teleported.lvid == 77)
assert(next(gs.zch.stash_moves) == nil, "queue cleared")
assert(zch("stash move " .. box_id .. " here"):find("l01_escape") and teleported.gvid == 22)
assert(zch("stash move 12345 here"):find("not a stash"))
assert(zch("stash move " .. box_id .. " nowhere"):find("smart not found"))
assert(zch("stash list"):find(tostring(box_id)))
assert(zch("stash"):find("test stash"))

-- самопроверка одной командой: ящик рядом → предметы → перенос на Свалку → сравнение после загрузки
local travelled
zch_travel.travel = function(p) travelled = p; return true end
local set_ammo = {}
local orig_obj = level.object_by_id
level.object_by_id = function(id)
	local o = orig_obj(id); if o then return o end
	local se = objects[id]
	if se and se.parent_id and online_boxes[se.parent_id] then
		return { set_ammo_elapsed = function(_, n) set_ammo[id] = n; se.data.ammo_elapsed = n end }
	end
end
local orig_create = zch_stash.create_box
zch_stash.create_box = function(p) local id = orig_create(p); online_boxes[id] = true; objects[id].online = true; return id end
teleported = nil
local r = zch("test stash"); assert(r:find("continues by itself"))
run_timers()
assert(msgs[#msgs]:find("moving you and the stash to l02_garbage"), msgs[#msgs])
assert(travelled and travelled.level == "l02_garbage")
local t = gs.zch.stash_test; assert(t and #t.before == 3 and t.before[3]:find("ammo=13") and t.before[3]:find("prt_w_barrel_1=87"))
assert(zch("test stash"):find("already running"))
-- «загрузка Свалки»: ящик вне сети переносится, потом появляется в сети, сравнение
zch_stash.create_box = orig_create
online_boxes[t.box_id] = nil; objects[t.box_id].online = false
level.name = function() return "l02_garbage" end
callbacks.on_game_load(); now = 5000; callbacks.actor_on_update()
assert(teleported.id == t.box_id and teleported.gvid == 600, "stash moved after load")
online_boxes[t.box_id] = true; objects[t.box_id].online = true
now = 6000; callbacks.actor_on_update()
assert(msgs[#msgs]:find("^zch: OK %- stash %d+ moved to l02_garbage, 3 items, nothing lost"), msgs[#msgs])
assert(gs.zch.stash_test == nil)
assert(not zch_main.format("items=%d", 3):find("%%"))
print("ALL OK")
