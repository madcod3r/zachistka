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
gun.data = { condition = 0.83, upgrades = { "up_b", "up_a" }, ammo_elapsed = 27, ammo_current = 27, ammo_type = 1, addon_flags = 4,
	visual_name = "v", weapon_state = 0 }
gs.se_object[gun.id] = { name = "gun", parts = { barrel = 0.9, trigger = 0.7 } }
local ammo = new_obj("ammo_5.45x39_fmj", vector(), 11, 22, box_id); ammo.data = { condition = 1, upgrades = {}, ammo_left = 17 }
new_obj("medkit", vector(), 11, 22, box_id)
new_obj("medkit", vector(), 11, 22, 999)   -- чужой предмет
assert(#zch_stash.items_of(box_id) == 3)

local fp_gun = zch_stash.fingerprint(gun)
assert(fp_gun == "wpn_ak74 cond=0.830 upg=up_a,up_b ammo=27/27 type=1 addons=4 parts=barrel=0.90,trigger=0.70", fp_gun)
assert(zch_stash.fingerprint(ammo):find("left=17"))
assert(zch("stash dump"):find("3 items"))

-- B: копия в ящик на другом уровне — отпечатки совпадают, детали перенесены на новый id
local r = zch("stash copy " .. box_id .. " gar_smart_terrain_1_5")
local new_box = tonumber(r:match("new stash (%d+)")); assert(r:find("l02_garbage") and r:find("3 items"))
local before, after = {}, {}
for _, se in ipairs(zch_stash.items_of(box_id)) do before[#before + 1] = zch_stash.fingerprint(se) end
for _, se in ipairs(zch_stash.items_of(new_box)) do after[#after + 1] = zch_stash.fingerprint(se); assert(registered[se.id]) end
assert(table.concat(before, "|") == table.concat(after, "|"), "copy keeps everything")
local new_gun = zch_stash.items_of(new_box)[3]; assert(new_gun.sec == "wpn_ak74" and new_gun.id ~= gun.id)
gs.se_object[new_gun.id].parts.barrel = 0.1; assert(gs.se_object[gun.id].parts.barrel == 0.9, "deep copy")

-- ящик в сети: предметы через сам ящик, то же содержимое
online_boxes[box_id] = true; objects[box_id].online = true
assert(#zch_stash.items_of(box_id) == 3)
-- A: ящик в сети не переносится сразу, а ставится в очередь
assert(zch("stash move " .. box_id .. " gar_smart_terrain_1_5"):find("queued"))
assert(teleported == nil)
now = 1000; callbacks.actor_on_update(); assert(teleported == nil, "still online")
-- после загрузки другого уровня ящик вне сети — перенос выполняется
online_boxes[box_id] = nil; objects[box_id].online = false
callbacks.on_game_load(); now = 1100; callbacks.actor_on_update()
assert(teleported.id == box_id and teleported.gvid == 600 and teleported.lvid == 77)
assert(next(gs.zch.stash_moves) == nil, "queue cleared")
-- ящик вне сети переносится сразу
assert(zch("stash move " .. box_id .. " here"):find("l01_escape") and teleported.gvid == 22)
assert(zch("stash move 12345 here"):find("not a stash"))
assert(zch("stash copy " .. box_id .. " nowhere"):find("smart not found"))
assert(zch("stash list"):find(box_id .. ", " .. new_box))
-- лог: штатный printf понимает только %s, наши %d должны быть уже подставлены
assert(not zch_main.format("items=%d", 3):find("%%"))
assert(zch("stash"):find("new | list"))
print("ALL OK")
