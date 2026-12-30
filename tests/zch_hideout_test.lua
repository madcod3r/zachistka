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
			local k, v = line:match("^([^=]-)%s*=%s*(.*)$"); if v and not v:find('"') then v = v:gsub("%s", "") end -- пробелы выкидывает и движок
			; k = k or line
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
actor_far = false
db = { actor = { position = function() return actor_far and vector():set(5000, 0, 5000) or vector():set(-200, 0, -145) end, has_info = function(_, i) return infos[i] end, give_info_portion = function(_, i) infos[i] = true end }, campfire_table_by_smart_names = { esc_smart_terrain_2_12 = { { object = { position = function() return fire_pos end } } } } }

grok_bo = { invincible_npcs_sections = {} }
local function load_mod(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)(); if env.on_game_start then env.on_game_start() end
end
local bench_calls = {}
zch_workbench = { ensure = function(p, sec) bench_calls[#bench_calls + 1] = { p = p, sec = sec }; return "created" end }
zch_fight = { current = function() return nil end }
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
actor_far = true
tick(); assert(next_id == 100, "far from the hideout, no campfire seen: waits")
actor_far = false
db.campfire_table_by_smart_names = fires

-- первый проход: своих ящиков у режима нет (вещи — в верстаке, 2026-12-19)
tick()
local st = zch_main.state().hideout
assert(st.boxes == nil, "no mode stash box")
-- верстак: переносной HF, ставится в точку автора ([hideout] workbench_point), секция из конфига
assert(st.workbench_done and st.workbench == "created" and #bench_calls == 1, "workbench ensured once")
assert(bench_calls[1].sec == "placeable_workshop", "HF workbench section")
assert(bench_calls[1].p.x == -206.86 and bench_calls[1].p.z == -135.35, "workbench at the author's point")
local calls = object_calls; tick(); assert(object_calls == calls, "id scan runs once")
assert(squad_moved_to == nil and posted == nil, "no mechanic anymore")
-- торговец: отряд создан один раз на смарте хайдаута и удерживается там
assert(#created_squads == 1 and created_squads[1].section == "zch_hideout_trader_squad", "trader squad spawned")
assert(created_squads[1].scripted_target == "esc_smart_terrain_2_12" and st.trader_done, "trader squad held on the smart")

assert(zch_hideout.is_ready() and log_has("hideout ready"))

-- повторно ничего не создаёт
local n = next_id; tick(); assert(next_id == n and #created_squads == 1 and #bench_calls == 1)

-- новый забег, торговец уже есть (story_id занят) — второй не создаётся
zch_main.state().hideout = { workbench_done = true }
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

-- без точки в конфиге — в 3 м от центра хайдаута
local real_hideout = zch_encounters.hideout
zch_encounters.hideout = function() local h = real_hideout(); h.workbench_point = nil; return h end
zch_main.state().hideout = { trader_done = true }
tick(); local bp = bench_calls[#bench_calls].p
assert(math.abs(math.sqrt((bp.x - fire_pos.x)^2 + (bp.z - fire_pos.z)^2) - 3) < 0.01, "workbench 3 m from the center")
zch_encounters.hideout = real_hideout
-- места в 3 м нет (Дикая территория 2026-12-29) — ищем шире; старый сейв с workbench = "none" доделывается
local real_vertex = level.vertex_id
fire("on_game_load")
zch_encounters.hideout = function() local h = real_hideout(); h.workbench_point = nil; return h end
zch_portal.visible = function() return true end
level.vertex_id = function(p) local d = math.sqrt((p.x - fire_pos.x)^2 + (p.z - fire_pos.z)^2); if d < 4.5 then return 4294967295 end; return real_vertex(p) end
zch_main.state().hideout = { trader_done = true, workbench_done = true, workbench = "none" }
assert(not zch_hideout.is_ready())
tick(); bp = bench_calls[#bench_calls].p
assert(bp and math.abs(math.sqrt((bp.x - fire_pos.x)^2 + (bp.z - fire_pos.z)^2) - 5) < 0.01, "wider ring")
assert(zch_hideout.is_ready())
level.vertex_id = real_vertex
zch_encounters.hideout = real_hideout
-- zch_portal ищет якорь хайдаута (Свалка) через zch_hideout.find_id_by_name
assert(zch_hideout.find_id_by_name("squad") == SQUAD and zch_hideout.find_id_by_name("nope") == nil, "find_id_by_name")
-- костра нет (Припять, 2026-12-20; без привязки к кострам): игрок у хайдаута — центр сразу (точка конфига / смарт)
fire("on_game_load")
zch_main.state().hideout = { trader_done = true }
db.campfire_table_by_smart_names = {}
local made = #bench_calls
zch_encounters.hideout = function() local h = real_hideout(); h.workbench_point = nil; h.center = nil; return h end
tick(); assert(#bench_calls == made + 1, "no wait without a campfire")
local sp = SIMBOARD.smarts_by_names.esc_smart_terrain_2_12.position
local wb = bench_calls[#bench_calls].p
assert(math.abs(math.sqrt((wb.x - sp.x)^2 + (wb.z - sp.z)^2) - 3) < 0.01, "workbench around the smart")
zch_encounters.hideout = real_hideout
db.campfire_table_by_smart_names = fires
-- хайдаут зоны перенесли в конфиге (Свалка 2026-12-26), забег уже тут: торговец, верстак и игрок — на новое место, один раз
local removed, placed, trip = {}, nil, nil
zch_squad = { remove = function(id) removed[#removed + 1] = id; objects[id] = nil; story.zch_hideout_trader = nil end }
zch_workbench.place_at = function(p) placed = p end
zch_travel.travel = function(p) trip = p; return true end
objects[900] = { id = 900, position = vector():set(-190, 0, -140), name = function() return "near" end }
zch_main.state().hideout = { trader_done = true, workbench_done = true, trader_squad = 900 }
tick(); assert(#removed == 0 and not trip, "trader is where the config says")
objects[900].position = vector():set(-100, 0, -10)
zch_fight.current = function() return { group = "atp" } end
tick(); assert(#removed == 0, "not during a fight")
zch_fight.current = function() return nil end
local was = #created_squads
tick(); assert(removed[1] == 900 and placed and placed.x == -206.86 and not trip)
tick(); assert(#created_squads == was + 1 and zch_hideout.is_ready(), "a new trader at the new place")
tick(); assert(trip and trip.lvid == 48887 and not zch_main.state().hideout.moving, "the player goes to the hideout portal")
trip = nil; tick(); assert(not trip and #removed == 1, "once")
assert(not log_has("follow config"), "no errors")
-- торговец стоит на своей точке: увели — сразу назад, сколько бы раз ни уводили; рядом — не трогаем
do
	local h, back, put = zch_encounters.hideout(), 0, nil
	local old_vp, floor = level.vertex_position, 0
	level.vertex_position = function(v) if v == 5 then return vector():set(0, floor, 0) end return old_vp(v) end
	local at = vector():set(5, 0, 0)
	local npc = { alive = function() return true end, id = function() return 77 end, position = function() return at end,
		level_vertex_id = function() return 5 end, set_npc_position = function(_, p) back = back + 1; put = p end }
	db.storage = db.storage or {}
	function get_story_object(sid) return sid == h.trader and npc or nil end
	h.trader_point = { x = 0, y = 0, z = 0, level = level.name() }
	zch_encounters.hideout = function() return h end
	for _ = 1, 12 do tick() end
	assert(back == 12 and log_has("trader back to his point"), back)
	at = vector():set(0.4, 0.1, 0); tick(); assert(back == 12)
	-- завис в воздухе — на землю, где стоит
	at = vector():set(0.4, 0.5, 0); tick(); assert(back == 13 and put.y == 0 and put.x == 0.4)
	at = vector():set(0.4, 5, 0); tick(); assert(back == 13, "another floor"); back = 12
	floor = (h.center or { y = -20.2 }).y
	-- точки нет (Кордон): где постоял — там и остаётся
	h.trader_point = nil
	local c = h.center or { x = -206.6, y = -20.2, z = -140.5 }
	at = vector():set(c.x + 2, c.y, c.z); for _ = 1, 7 do tick() end
	assert(back == 12 and zch_main.state().hideout.trader_pin, "pinned")
	at = vector():set(c.x + 5, c.y, c.z); tick(); assert(back == 13)
	level.vertex_position = old_vp
end
-- в каждой зоне у смарта убежища есть работа этого торговца (Янтарь 2026-12-30: смарт сменили, а работа осталась у старого — ушёл)
do
	local dir, n = ROOT .. "/mod/gamedata/configs/", 0
	for file in io.popen('ls "' .. dir .. 'zch/"encounters_*.ltx'):lines() do
		local text = io.open(file):read("*a"); text = text:match("%[hideout%](.*)")
		local smart, trader = text:match("\nsmart%s*=%s*([%w_]+)"), text:match("\ntrader%s*=%s*([%w_]+)")
		local job = io.popen('cat "' .. dir .. 'scripts/"*/smart/mod_' .. smart .. "_zch.ltx"):read("*a")
		assert(job:find(trader .. " = ", 1, true), file .. ": no job for " .. trader .. " at " .. smart); n = n + 1
	end
	assert(n >= 10, n)
end
print("ALL OK")
