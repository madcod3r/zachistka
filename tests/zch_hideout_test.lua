-- Тест zch_hideout (шаг 1.4) на заглушках движка. Запуск: lua5.1 tests/zch_hideout_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local CONFIGS = ROOT .. "/mod/gamedata/configs"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end
local logged = {}
function printf(fmt, ...) logged[#logged + 1] = engine_fmt(fmt, ...) end
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end
USE_MARSHAL = true; DEV_DEBUG = true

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
	function o:name() return self.sec .. self.id end
	objects[o.id] = o
	return o
end
function alife_object(id) return objects[id] end
local MECH, SQUAD, BENCH = 50, 51, 52
local squad_moved_to
objects[SQUAD] = { id = SQUAD, name = function() return "squad" end, set_squad_position = function(self, p) squad_moved_to = p end }
objects[MECH] = { id = MECH, name = function() return "mech" end, group_id = SQUAD, alive = function() return true end }
objects[BENCH] = { id = BENCH, online = true, name = function() return "esc_awr_tiski_01" end,
	can_switch_online = function() return true end, can_switch_offline = function() return false end,
	switch_offline = function(self) self.forced = true end }
local switch = {}
local object_calls = 0
local teleported = {}
function alife() return {
	level_name = function() return "l01_escape" end,
	teleport_object = function(_, id, gvid, lvid, pos) teleported[id] = pos end,
	set_switch_online = function(_, id, v) switch[id] = switch[id] or {}; switch[id].online = v end,
	set_switch_offline = function(_, id, v) switch[id] = switch[id] or {}; switch[id].offline = v end,
	object = function(_, id) assert(type(id) == "number", "alife():object takes an id"); object_calls = object_calls + 1; return objects[id] end,
} end
function game_graph() return { vertex = function() return { level_id = function() return 1 end } end } end

-- уровень: ровная сетка, вершина = точка
local online = {}
level = {
	name = function() return "l01_escape" end,
	vertex_id = function(v) level._last = vector():set(v.x, 0, v.z); return 777 end,
	vertex_position = function() return level._last end,
	object_by_id = function(id) return online[id] end,
}
local fire_pos = vector():set(-206, 0, -140)
local fanat = { position = function() return vector():set(-198, 0, -141) end }
local story = {}
function get_story_object_id(sid) return story[sid] end
local created_squads = {}
SIMBOARD = { smarts_by_names = { esc_smart_terrain_2_12 = { position = vector():set(-194, 0, -147), m_game_vertex_id = 378,
	name = function() return "esc_smart_terrain_2_12" end } } }
function SIMBOARD:create_squad(smart, section)
	next_id = next_id + 1
	local sq = { id = next_id, section = section, smart = smart }
	created_squads[#created_squads + 1] = sq
	story.zch_hideout_trader = next_id + 1000
	return sq
end
local infos = {}
db = { actor = { has_info = function(_, i) return infos[i] end, give_info_portion = function(_, i) infos[i] = true end }, campfire_table_by_smart_names = { esc_smart_terrain_2_12 = { { object = { position = function() return fire_pos end } } } } }

grok_bo = { invincible_npcs_sections = {} }
local function load_mod(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)(); if env.on_game_start then env.on_game_start() end
end
local bench_calls = {}
zch_workbench = { ensure = function(p, sec) bench_calls[#bench_calls + 1] = { p = p, sec = sec }; return "created" end }
for _, m in ipairs({ "zch_main", "zch_travel", "zch_encounters", "zch_portal", "zch_stash", "zch_ai", "zch_hideout" }) do load_mod(m) end
local posted
zch_ai.set_post = function(npc, lvid, anim) posted = { id = npc:id(), lvid = lvid, anim = anim } end

local function tick() now = now + 2500; fire("actor_on_update") end

-- режим выключен — ничего
fire("on_game_load"); tick(); assert(next(teleported) == nil and next_id == 100)

zch_main.enable("test")
-- костёр не в сети — ждём
local fires = db.campfire_table_by_smart_names
db.campfire_table_by_smart_names = {}
tick(); assert(next_id == 100, "waits for the campfire")
db.campfire_table_by_smart_names = fires

-- первый проход: своих ящиков у режима нет (вещи — в верстаке, 2026-12-19)
tick()
local st = zch_main.state().hideout
assert(st.boxes_done and (st.boxes == nil or #st.boxes == 0), "no mode stash box")
for id = 101, next_id do assert(not (objects[id] and objects[id].sec == "zch_stash_box"), "no box created") end
-- верстак: переносной HF, ставится сразу рядом (3 м от центра), секция из конфига
assert(st.workbench_done and st.workbench == "created" and #bench_calls == 1, "workbench ensured once")
assert(bench_calls[1].sec == "placeable_workshop", "HF workbench section")
assert(math.abs(math.sqrt((bench_calls[1].p.x - fire_pos.x)^2 + (bench_calls[1].p.z - fire_pos.z)^2) - 3) < 0.01, "workbench 3 m from the center")
local calls = object_calls; tick(); assert(object_calls == calls, "id scan runs once")
assert(squad_moved_to == nil and posted == nil, "no mechanic anymore")
-- торговец: отряд создан один раз на смарте хайдаута и удерживается там
assert(#created_squads == 1 and created_squads[1].section == "zch_hideout_trader_squad", "trader squad spawned")
assert(created_squads[1].scripted_target == "esc_smart_terrain_2_12" and st.trader_done, "trader squad held on the smart")

assert(zch_hideout.is_ready() and log_has("hideout ready"))

-- повторно ничего не создаёт
local n = next_id; tick(); assert(next_id == n and #created_squads == 1 and #bench_calls == 1)

-- новый забег, торговец уже есть (story_id занят) — второй не создаётся
zch_main.state().hideout = { boxes = st.boxes, boxes_done = true, workbench_done = true }
tick(); assert(#created_squads == 1 and zch_main.state().hideout.trader_done and log_has("already exists"))
-- торговец бессмертен в режиме, остальные NPC — нет
local function hit(sec)
	local fl, sh = { ret_value = true }, { power = 1 }
	fire("npc_on_before_hit", { section = function() return sec end }, sh, 0, fl)
	return fl.ret_value, sh.power
end
local ok, power = hit("zch_hideout_trader")
assert(ok == false and power == 0, "trader ignores hits")
ok, power = hit("stalker_1")
assert(ok == true and power == 1, "other NPCs take hits")
assert(grok_bo.invincible_npcs_sections.zch_hideout_trader, "trader is invincible for GBO ballistics")

-- переезд (шаг 4.3): ящик прошлой зоны переносится к костру нового хайдаута вместо нового ящика
local moved_boxes = {}
function TeleportObject(id, pos) moved_boxes[id] = pos end
local old_box = zch_stash.create_box({ x = 0, y = 0, z = 0, lvid = 1, gvid = 1 }, "zch_stash_box")   -- ящик из старого сейва, с вещами
zch_main.state().hideout = { incoming = { old_box, 4242 }, workbench = "here", workbench_done = true }
local before = next_id
tick()
local nh = zch_main.state().hideout
assert(nh.boxes[1] == old_box and #nh.boxes == 1 and nh.incoming == nil, "the old stash is the new hideout's stash")
assert(moved_boxes[old_box] and math.abs(moved_boxes[old_box]:distance_to(fire_pos) - 4) < 0.01, "moved next to the fire")
assert(not moved_boxes[4242], "a removed box is skipped")
for id = before + 1, next_id do assert(not (objects[id] and objects[id].sec == "zch_stash_box"), "no new box created") end
-- пустой старый ящик убирается сам, с вещами — остаётся
local released = {}
function alife_release_id(id) released[id] = true; objects[id] = nil end
online[old_box] = { is_inv_box_empty = function() return false end }
tick(); assert(not released[old_box] and zch_main.state().hideout.boxes[1] == old_box, "box with things stays")
online[old_box] = { is_inv_box_empty = function() return true end }
tick(); assert(released[old_box] and zch_main.state().hideout.boxes == nil and log_has("empty stash box"), "empty box removed")
print("ALL OK")
