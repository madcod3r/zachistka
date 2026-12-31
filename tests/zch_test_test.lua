-- Тест сценариев zch test на заглушках движка; читает настоящий configs\zch\test_scenarios.ltx.
-- Запуск: lua5.1 tests/zch_test_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local CONFIGS = ROOT .. "/mod/gamedata/configs"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end -- как штатный printf: только %s
function printf(fmt, ...) print(engine_fmt(fmt, ...)) end
USE_MARSHAL = true; DEV_DEBUG = true; VEC_ZERO = "VEC_ZERO"

local V = {}; V.__index = V
function vector() return setmetatable({x=0,y=0,z=0}, V) end
function V:set(x,y,z) self.x,self.y,self.z=x,y,z; return self end
function V:distance_to(o) return math.sqrt((self.x-o.x)^2 + (self.y-o.y)^2 + (self.z-o.z)^2) end
function V:getH() return math.atan2(-self.x, self.z) end -- как в движке: H — угол в плоскости XZ

-- Мини-парсер LTX: секции, key = value, комментарии после ';'.
local function parse_ltx(path)
	local t, cur = {}, nil
	for line in io.lines(path) do
		line = line:gsub(";.*$", "")
		local sec = line:match("^%s*%[([^%]]+)%]")
		if sec then cur = sec; t[cur] = {} elseif cur then
			local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
			if k then t[cur][k] = v end
		end
	end
	return t
end
local ltx = parse_ltx(CONFIGS .. "/zch/test_scenarios.ltx")
local squads_ltx = parse_ltx(CONFIGS .. "/misc/squad_descr/squad_descr_zch.ltx")
function ini_file(path)
	assert(path == "zch\\test_scenarios.ltx", path)
	return { section_exist = function(_, s) return ltx[s] ~= nil end,
	         r_string_ex = function(_, s, k) return ltx[s] and ltx[s][k] end }
end

-- секция отряда описана с точным составом и без common
local sq = squads_ltx["zch_test_bandits_atp"]
assert(sq and sq.faction == "bandit" and sq.common == nil and sq.npc_random == nil, "squad section must be exact")
local _, members = sq.npc:gsub("sim_default_bandit_%d", "")
assert(members == 6, "6 bandits expected, got " .. members)

local known_items = { wpn_knife=1, wpn_pm=1, ammo_9x18_fmj=1, wpn_ak74=1, ["ammo_5.45x39_fmj"]=1, ["ammo_5.45x39_ap"]=1, stalker_outfit=1, medkit=1,
	bandage=1, stimpack=1, grenade_f1=1, grenade_rgd5=1, zch_test_bandits_atp=1 } -- helm_respirator «нет»
local MAG = { wpn_ak74 = 30, wpn_pm = 8 }
local SLOT = { wpn_knife = 0, wpn_pm = 1, wpn_ak74 = 2, stalker_outfit = 6, grenade_f1 = 3, grenade_rgd5 = 3 }
ini_sys = { section_exist = function(_, s) return known_items[s] ~= nil end,
	r_float_ex = function(_, s, k) return k == "ammo_mag_size" and MAG[s] or nil end }
function SYS_GetParam(t, sec, key, def) if key == "slot" then return SLOT[sec] or def end end
function IsWeapon(o) return o.sec:find("^wpn_") ~= nil end

-- инвентарь игрока: id -> игровой объект
local inv, online, item_id = {}, {}, 5000
local function item(sec)
	item_id = item_id + 1
	local o = { _id = item_id, sec = sec }
	function o:id() return self._id end
	function o:section() return self.sec end
	function o:set_ammo_elapsed(n) self.ammo = n end
	inv[item_id] = o; online[item_id] = o
	return o
end
local given = {}
function alife_create_item(sec, owner) given[sec] = (given[sec] or 0) + 1; return { id = item(sec):id() } end
function alife_release_id(id) inv[id] = nil; online[id] = nil end
item("device_pda_1"); item("device_torch"); item("wpn_abakan"); item("vodka")

local actor = { pos = vector():set(0,0,0), dir = vector() }
db = { actor = { position = function() return actor.pos end, direction = function() return actor.dir end,
	level_vertex_id = function() return 1 end, game_vertex_id = function() return 1 end,
	set_actor_position = function(_, v) actor.pos = v end, set_actor_direction = function(_, y) actor.yaw = y end,
	iterate_inventory = function(self, fn, owner) local l = {} for _, o in pairs(inv) do l[#l+1] = o end
		for _, o in ipairs(l) do fn(owner, o) end end,
	move_to_slot = function(_, o, slot) actor.slots = actor.slots or {}; actor.slots[slot] = o:section()
		actor.slot_ids = actor.slot_ids or {}; actor.slot_ids[slot] = o:id(); actor.moves = (actor.moves or 0) + 1 end,
	item_in_slot = function(_, slot) local id = actor.slot_ids and actor.slot_ids[slot]; return id and { id = function() return id end } end,
	active_slot = function() return actor.active or 0 end,
	activate_slot = function(_, slot) actor.active = slot; actor.activations = (actor.activations or 0) + 1 end } }
local cur_level = "l02_garbage"; local changed
level = { name = function() return cur_level end, vertex_id = function() return 5 end,
	disable_input = function() end, enable_input = function() end, add_pp_effector = function() end,
	object_by_id = function(id) return online[id] end }
function hide_hud_pda() end
function ChangeLevel(pos, lvid, gvid) changed = { lvid = lvid } end
local timers = {}
function CreateTimeEvent(ev, act, sec, f, ...) timers[#timers+1] = {f=f, p={...}} end
local function run_timers() while #timers > 0 do local t = table.remove(timers,1); t.f(unpack(t.p)) end end

clsid = { online_offline_group_s = 1, online_offline_group = 2 }
local objects, next_id, released = {}, 1000, {}
function alife_object(id) return objects[id] or inv[id] end
function alife_release(se) released[se.id] = true; objects[se.id] = nil end
local function smart(name, x, z) local s = { position = vector():set(x,0,z), m_level_vertex_id = 9, m_game_vertex_id = 1 }
	function s:name() return name end; return s end
SIMBOARD = { smarts_by_names = { esc_smart_terrain_7_11 = smart("esc_smart_terrain_7_11", 116, -17),
	esc_smart_terrain_8_10 = smart("esc_smart_terrain_8_10", 212, 62) } }
function SIMBOARD:create_squad(sm, sec)
	next_id = next_id + 1
	local s = { id = next_id, sec = sec, m = {} }
	function s:clsid() return clsid.online_offline_group_s end
	function s:npc_count() return 6 end
	function s:section_name() return self.sec end
	function s:squad_members() return function() end end
	objects[s.id] = s
	return s
end
function game_graph() return { vertex = function() return { level_id = function() return 1 end } end } end
function alife() return { level_name = function() return "l01_escape" end } end
local gs = {}; alife_storage_manager = { get_state = function() return gs end }
axr_main = { config = { r_value=function() end, w_value=function() end, save=function() end } }
function RegisterScriptCallback() end
local cmds = {}; debug_cmd_list = { command_get_list = function() return cmds end }

local function load_mod(name)
	local env = setmetatable({}, {__index=_G}); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS.."/"..name..".script")), env)(); if env.on_game_start then env.on_game_start() end
end
function time_global() return 0 end
load_mod("zch_main"); load_mod("zch_travel"); load_mod("zch_squad"); load_mod("zch_test"); load_mod("zch_debug")
local function zch(s) local r = cmds.zch(nil, s, nil, {}); print("> zch "..s.."  =>  "..tostring(r)); return r end

-- разбор снаряжения
local kit = zch_test.parse_kit("wpn_ak74, ammo_5.45x39_fmj:4 , medkit:3")
assert(#kit == 3 and kit[2].section == "ammo_5.45x39_fmj" and kit[2].count == 4 and kit[1].count == 1)
assert(zch("test"):find("usage")); assert(zch("test nope"):find("not found"))
-- на другом уровне — только переход
assert(zch("test atp"):find("travelling to l01_escape") and changed and next(objects) == nil)
-- на Кордоне: отряд, снаряжение, высадка лицом к АТП
load_mod("zch_travel") -- сброс busy после ChangeLevel
cur_level = "l01_escape"
local old = SIMBOARD:create_squad(nil, "old"); gs.zch = { squads = { [old.id] = {} } }
assert(zch("test atp"):find("6 npc at esc_smart_terrain_7_11", 1, true))
assert(released[old.id], "previous squads removed")
assert(given.wpn_ak74 == 1 and given["ammo_5.45x39_fmj"] == 4 and given.medkit == 3 and not given.helm_respirator)
-- инвентарь очищен (кроме КПК и фонарика), выдан набор
local secs = {}; for _, o in pairs(inv) do secs[o.sec] = (secs[o.sec] or 0) + 1 end
assert(secs.device_pda_1 and secs.device_torch and not secs.wpn_abakan and not secs.vodka)
assert(db.actor.health == 1)
run_timers(); assert(actor.pos.x == 212 and actor.pos.z == 62)
-- надето по слотам (слот = конфиг + 1), первая граната занимает слот, оружие заряжено, активен автомат
assert(actor.slots[3] == "wpn_ak74" and actor.slots[2] == "wpn_pm" and actor.slots[7] == "stalker_outfit"
	and actor.slots[1] == "wpn_knife" and actor.slots[4] == "grenade_f1" and actor.active == 3)
for _, o in pairs(inv) do if MAG[o.sec] then assert(o.ammo == MAG[o.sec]) end end
-- повторное надевание тех же вещей: ничего не перекладывается и оружие заново не достаётся
do
	local ids = {}
	for slot, id in pairs(actor.slot_ids) do ids[#ids + 1] = id end
	local moves, acts = actor.moves, actor.activations
	zch_test.equip(ids)
	assert(actor.moves == moves and actor.activations == acts, "equip is idempotent")
	-- экзоскелет заряжается сразу, даже если движок ещё не переложил его в слот 7 (2026-12-23: power = 0)
	local exo, power = item("exo_outfit"), {}
	SLOT.exo_outfit = 6
	item_exo_device = { is_exo = function(o) return o and o:section() == "exo_outfit" end,
		get_data = function(id) return power[id] end, set_data = function(id, d) power[id] = d end }
	local real_move = db.actor.move_to_slot
	db.actor.move_to_slot = function() end
	zch_test.equip({ exo:id() })
	assert(power[exo:id()] and power[exo:id()].power == 100, "exo is charged before it reaches the slot")
	db.actor.move_to_slot, item_exo_device = real_move, nil
	inv[exo:id()], online[exo:id()] = nil, nil
end
-- повторный запуск: тот же набор, без дублей
zch("test atp"); run_timers()
local n = 0; for _, o in pairs(inv) do if o.sec == "wpn_ak74" then n = n + 1 end end
assert(n == 1, "kit must not duplicate")
local back = vector():set(116 - 212, 0, -17 - 62)
assert(math.abs(actor.yaw - (-back:getH())) < 1e-9, "must face the target smart")
-- nokit: снаряжение не выдаётся повторно
local before = given.wpn_ak74
zch("test atp nokit"); assert(given.wpn_ak74 == before and inv[5001], "nokit keeps inventory")
print("ALL OK")
