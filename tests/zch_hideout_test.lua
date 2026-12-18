-- Тест zch_hideout (шаг 1.4) на заглушках движка. Запуск: lua5.1 tests/zch_hideout_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local CONFIGS = ROOT .. "/mod/gamedata/configs"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end
local logged = {}
function printf(fmt, ...) logged[#logged + 1] = engine_fmt(fmt, ...) end
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end
USE_MARSHAL = true; DEV_DEBUG = true; NO_VERTEX = 4294967295

local V = {}; V.__index = V
function vector() return setmetatable({ x = 0, y = 0, z = 0 }, V) end
function V:set(x, y, z) self.x, self.y, self.z = x, y, z; return self end
function V:getH() return math.atan2(self.x, self.z) end
function V:distance_to(o) return math.sqrt((self.x-o.x)^2 + (self.y-o.y)^2 + (self.z-o.z)^2) end

function ini_file(path)
	local f = assert(io.open(CONFIGS .. "/" .. path:gsub("\\", "/"), "r"))
	local secs, order, cur = {}, {}, nil
	for line in f:lines() do
		line = line:gsub(";.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local s = line:match("^%[([^%]]+)%]")
		if s then cur = s; secs[s] = {}; order[s] = {}
		elseif cur and line ~= "" then
			local k, v = line:match("^([^=]-)%s*=%s*(.*)$"); k = k or line
			secs[cur][k] = v or ""; order[cur][#order[cur] + 1] = k
		end
	end
	f:close()
	return {
		section_exist = function(_, s) return secs[s] ~= nil end,
		line_count = function(_, s) return #(order[s] or {}) end,
		r_line_ex = function(_, s, i) local k = order[s][i + 1]; return true, k, secs[s][k] end,
		r_string_ex = function(_, s, k) return secs[s] and secs[s][k] ~= "" and secs[s][k] or nil end,
	}
end

local gs = {}
alife_storage_manager = { get_state = function() return gs end }
axr_main = { config = { r_value = function() end, w_value = function() end, save = function() end } }
local callbacks = {}
function RegisterScriptCallback(name, fn) callbacks[name] = callbacks[name] or {}; table.insert(callbacks[name], fn) end
local function fire(name, ...) for _, fn in ipairs(callbacks[name] or {}) do fn(...) end end
local now = 0
function time_global() return now end

-- сервер: ящики, техник (в отряде), верстак
local objects, next_id = {}, 100
function alife_create(sec, pos, lvid, gvid)
	next_id = next_id + 1
	local o = { id = next_id, sec = sec, pos = pos }
	function o:section_name() return self.sec end
	objects[o.id] = o
	return o
end
function alife_object(id) return objects[id] end
local MECH, SQUAD, BENCH = 50, 51, 52
local squad_moved_to
objects[SQUAD] = { id = SQUAD, set_squad_position = function(self, p) squad_moved_to = p end }
objects[MECH] = { id = MECH, group_id = SQUAD, alive = function() return true end }
objects[BENCH] = { id = BENCH, online = true }
local teleported = {}
function alife() return {
	level_name = function() return "l01_escape" end,
	teleport_object = function(_, id, gvid, lvid, pos) teleported[id] = pos end,
} end
function game_graph() return { vertex = function() return { level_id = function() return 1 end } end } end
bind_awr = { vice_id = { esc_awr_tiski_01 = BENCH } }

-- уровень: ровная сетка, вершина = точка
local online = {}
level = {
	name = function() return "l01_escape" end,
	vertex_id = function(v) level._last = vector():set(v.x, 0, v.z); return 777 end,
	vertex_position = function() return level._last end,
	object_by_id = function(id) return online[id] end,
}
local fire_pos = vector():set(-200, 0, -140)
local fanat = { position = function() return vector():set(-198, 0, -141) end }
function get_story_object_id(sid)
	if sid == "esc_2_12_stalker_fanat" then return 900 end
	if sid == "esc_smart_terrain_5_7_loner_mechanic_stalker" then return MECH end
end
SIMBOARD = { smarts_by_names = { esc_smart_terrain_2_12 = { position = vector():set(-194, 0, -147), m_game_vertex_id = 378 } } }
db = { actor = {}, campfire_table_by_smart_names = { esc_smart_terrain_2_12 = { { object = { position = function() return fire_pos end } } } } }

local function load_mod(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)(); if env.on_game_start then env.on_game_start() end
end
for _, m in ipairs({ "zch_main", "zch_travel", "zch_encounters", "zch_portal", "zch_stash", "zch_ai", "zch_hideout" }) do load_mod(m) end
local posted
zch_ai.set_post = function(npc, lvid, anim) posted = { id = npc:id(), lvid = lvid, anim = anim } end

local function tick() now = now + 2500; fire("actor_on_update") end

-- режим выключен — ничего
fire("on_game_load"); tick(); assert(next(teleported) == nil and next_id == 100)

zch_main.enable("test")
-- Фанат не в сети — ждём
tick(); assert(next_id == 100, "waits for Fanat")
level.object_by_id = function(id) return id == 900 and fanat or online[id] end

-- первый проход: 3 ящика на юге в 4 м от огня, техник перенесён вне сети, верстак в сети — ждём
tick()
local st = zch_main.state().hideout
assert(#st.boxes == 3 and st.boxes_done, "3 boxes")
for _, id in ipairs(st.boxes) do
	local p = objects[id].pos
	assert(math.abs(p:distance_to(fire_pos) - 4) < 0.01 and p.z < fire_pos.z, "box south of the fire, 4 m")
end
assert(squad_moved_to and objects[SQUAD].scripted_target == "esc_smart_terrain_2_12", "mechanic squad moved and held")
assert(math.abs(squad_moved_to:distance_to(fire_pos) - 7) < 0.01)
assert(not st.mechanic_done and not st.workbench_done and teleported[BENCH] == nil, "online workbench not moved")

-- верстак ушёл из сети, техник ещё нет — верстак переносится рядом с техником, техник ждёт
objects[BENCH].online = false; squad_moved_to = nil
tick()
assert(st.workbench_done and teleported[BENCH] and teleported[BENCH]:distance_to(st.mechanic_point) < 3, "workbench next to mechanic")
assert(squad_moved_to == nil and not st.mechanic_done, "mechanic waits quietly")

-- техник в сети — встаёт на пост у костра
local mech_pos = vector():set(-150, 0, -100)
online[MECH] = { id = function() return MECH end, position = function() return mech_pos end, set_npc_position = function(_, p) mech_pos = p end }
tick()
assert(st.mechanic_done and posted.id == MECH and posted.anim == "guard")
assert(mech_pos:distance_to(fire_pos) - 7 < 0.01, "snapped to the post point")
assert(zch_hideout.is_ready() and log_has("hideout ready"))

-- повторно ничего не создаёт
local n = next_id; tick(); assert(next_id == n)
print("ALL OK")
