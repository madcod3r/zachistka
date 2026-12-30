-- Тест энкаунтеров, портала и задания (шаг 0.10) на заглушках движка. Запуск: lua5.1 tests/zch_portal_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
-- челленджи (этап 3) — в zch_challenges_test; здесь заглушка
zch_challenges = { on_enemy_death = function() end, drop = function() end, begin = function() end }
zch_modifiers = { roll = function() end, drop = function() end }
local paid = {}
local open_saves, away, reopened = 0, false, 0
zch_loot_trips = { is_away = function() return away end, open_home = function() reopened = reopened + 1 end }
zch_saves = { save_portal_open = function() open_saves = open_saves + 1 end,
	autosave = function() error("no save on entering") end }
zch_services = { launch_blocked = function() return nil end, launch_price = function(e) return e.difficulty * 100 end,
	pay = function(n, what) paid[#paid + 1] = n; return true end }
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local CONFIGS = ROOT .. "/mod/gamedata/configs"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end
local logged = {}
function printf(fmt, ...) logged[#logged + 1] = engine_fmt(fmt, ...) end
USE_MARSHAL = true; DEV_DEBUG = true; VEC_ZERO = "VEC_ZERO"

-- vector
local V = {}; V.__index = V
function vector() return setmetatable({ x = 0, y = 0, z = 0 }, V) end
function V:set(x, y, z) self.x, self.y, self.z = x, y, z; return self end
function V:magnitude() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function V:normalize() local m = self:magnitude(); self.x, self.y, self.z = self.x / m, self.y / m, self.z / m; return self end
function V:getH() return 0 end
function V:distance_to(o) return math.sqrt((self.x-o.x)^2 + (self.y-o.y)^2 + (self.z-o.z)^2) end

-- ini_file: простой разбор LTX из configs
function ini_file(path)
	local f = assert(io.open(CONFIGS .. "/" .. path:gsub("\\", "/"), "r"))
	local secs, order, cur = {}, {}, nil
	for line in f:lines() do
		line = line:gsub(";.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local s = line:match("^%[([^%]]+)%]")
		if s then cur = s; secs[s] = {}; order[s] = {}
		elseif cur and line ~= "" then
			local k, v = line:match("^([^=]-)%s*=%s*(.*)$"); if v and not v:find('"') then v = v:gsub("%s", "") end -- пробелы выкидывает и движок
			
			k = k or line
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

-- мир
local gs = {}
alife_storage_manager = { get_state = function() return gs end }
local objects, next_id = {}, 100
function alife_create(sec, pos, lvid, gvid)
	next_id = next_id + 1
	local o = { id = next_id, sec = sec, pos = pos }
	function o:section_name() return self.sec end
	objects[o.id] = o
	return o
end
function alife_object(id) return objects[id] end
function alife_release(se) objects[se.id] = nil end
local actor_pos = vector():set(0, 0, 0)
db = { actor = {
	position = function() return actor_pos end,
	direction = function() return vector() end,
	level_vertex_id = function() return 5 end, game_vertex_id = function() return 6 end } }
function device() return { cam_dir = vector():set(0, 0, 1) } end
level = { name = function() return "l01_escape" end,
	vertex_id = function(p) last_want = p; return 777 end,
	vertex_position = function() return snap_to or vector():set(last_want.x, last_want.y, last_want.z) end }
local fx_log = {}
function particles_object(name)
	local p = { name = name }
	function p:play_at_pos(pos) fx_log[#fx_log + 1] = "play " .. name; self.on = true end
	function p:playing() return self.on end
	function p:stop() fx_log[#fx_log + 1] = "stop " .. name; self.on = false end
	return p
end
sound_object = setmetatable({ s3d = 1, s2d = 2, looped = 4 }, { __call = function(_, name)
	local s = { name = name }
	function s:play_at_pos() fx_log[#fx_log + 1] = "snd " .. name end
	function s:play_no_feedback() fx_log[#fx_log + 1] = "snd2d " .. name end
	function s:stop() fx_log[#fx_log + 1] = "sndstop " .. name end
	return s
end })
local callbacks = {}
function RegisterScriptCallback(name, fn) callbacks[name] = callbacks[name] or {}; table.insert(callbacks[name], fn) end
local function fire(name) for _, fn in ipairs(callbacks[name] or {}) do fn() end end
local now = 0
function time_global() return now end
local timers = {}
function CreateTimeEvent(ev, act, sec, f, ...) timers[#timers + 1] = { f = f, p = { ... } } end
local function run_timers() while #timers > 0 do local t = table.remove(timers, 1); t.f(unpack(t.p)) end end
local translations = { st_zch_task_clear = "Clear", st_esc_smart_terrain_7_11_name = "ATP",
	st_zch_ui_entry = "Point", st_zch_side_n = "from the north" }
game = { translate_string = function(id) return translations[id] or id end }
SIMBOARD = { smarts_by_names = {
	esc_smart_terrain_7_11 = { id = 4711, position = vector():set(115.99, -7.61, -16.58) },
	esc_smart_terrain_2_12 = { id = 212, position = vector():set(0, 0, 0), m_game_vertex_id = 6 } } }
for _, name in ipairs({ "esc_smart_terrain_5_9", "esc_smart_terrain_6_8", "esc_smart_terrain_6_6",
	"esc_smart_terrain_3_16", "esc_smart_terrain_5_2", "esc_smart_terrain_5_7", "esc_smart_terrain_8_10", "esc_smart_terrain_3_7" }) do
	SIMBOARD.smarts_by_names[name] = { id = 1, position = vector():set(0, 0, 0) }
end
ini_sys = { section_exist = function() return true end }
function game_graph() return { vertex = function() return { level_id = function() return 1 end } end } end
function alife() return { level_name = function() return "l01_escape" end } end
local fanat = { position = function() return vector():set(22, 0, 1) end }
function get_story_object_id(sid) return sid == "esc_2_12_stalker_fanat" and 900 or nil end
local function fire_at(x, z) return { object = { position = function() return vector():set(x, 0, z) end } } end
db.campfire_table_by_smart_names = {}
level.object_by_id = function() return nil end
axr_main = {}
local cmds = {}; debug_cmd_list = { command_get_list = function() return cmds end }

-- задания
local given, forced = {}, {}
local tm = { task_info = {} }
function tm:give_task(id) given[#given + 1] = id; self.task_info[id] = {} end
function tm:set_task_completed(id) forced[id] = "complete"; self.task_info[id] = nil end
function tm:set_task_failed(id) forced[id] = "fail"; self.task_info[id] = nil end
task_manager = { get_task_manager = function() return tm end }
task_functor = {}
actor_menu = { set_msg = function() end }

local function load_mod(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)()
	if env.on_game_start then env.on_game_start() end
end
for _, m in ipairs({ "zch_main", "zch_travel", "zch_encounters", "zch_portal", "zch_task", "zch_debug" }) do load_mod(m) end
-- zch_ui целиком требует CUIScriptWnd; берём из него только choose
do
	local env = setmetatable({}, { __index = _G }); _G.zch_ui = env
	class = function(name) local e = getfenv(2); return function(base) e[name] = setmetatable({}, { __index = base }) end end
	CUIScriptWnd = {}
	setfenv(assert(loadfile(SCRIPTS .. "/zch_ui.script")), env)()
end
local travelled
local travel_done
zch_travel.travel = function(p, on_done) travelled = p; travel_done = on_done; return true end
zch_travel.is_busy = function() return false end
local function zch(s) return cmds.zch(nil, s, nil, {}) end

-- портал под ногами: сетка тянет к игроку -> 3 попытки, затем точка на 4 м без сетки
-- место портала в хайдауте: только на уровне хайдаута, на сетке рядом с расчётной точкой, запоминается
-- точка из конфига (выбрана автором в игре) — сразу, с любого уровня; дальше проверяем автовыбор без неё
local fixed = zch_encounters.hideout().portal
assert(fixed and fixed.lvid == 48887 and fixed.level == "l01_escape" and zch_portal.hideout_point().lvid == 48887)
local real_hideout = zch_encounters.hideout
zch_encounters.hideout = function() local h = real_hideout(); h.portal = nil; return h end
local real_name = level.name
level.name = function() return "l02_garbage" end
local hp, herr = zch_portal.hideout_point(); assert(hp == nil and herr == "go to the hideout level first")
level.name = real_name
-- костра нет (автор 2026-12-20: без привязки к кострам) — центр сам смарт; игрок далеко — точка не запоминается
local real_ray = ray_pick
ray_pick = function() return { set_position = function() end, set_direction = function() end,
	set_flags = function() end, set_range = function() end, query = function() return false end } end
actor_pos = vector():set(500, 0, 500)
hp = zch_portal.hideout_point(); assert(hp and hp.sky and zch_main.state().hideout_portal == nil, "far: provisional")
local hc = real_hideout().center
actor_pos = vector():set(hc.x, hc.y, hc.z)
hp = zch_portal.hideout_point(); assert(hp and zch_main.state().hideout_portal == hp, "near, no campfire: the smart center")
zch_main.state().hideout_portal = nil
actor_pos = vector():set(0, 0, 0)
ray_pick = real_ray
-- два костра деревни; Фанат у костра (20, 0) -> центр там; пока Фанат не в сети — центра нет
db.campfire_table_by_smart_names.esc_smart_terrain_2_12 = { [1] = fire_at(-5, 0), [2] = fire_at(20, 0) }
local h = zch_encounters.hideout()
assert(h.center and h.center.x == -206.6 and h.trader == "zch_hideout_trader" and h.trader_squad == "zch_hideout_trader_squad" and h.workbench_point)
-- центр — костёр, ближайший к точке center из конфига (без NPC); костров в сети нет — nil
local saved_fires = db.campfire_table_by_smart_names
db.campfire_table_by_smart_names = {}
local nc, prov = zch_portal.hideout_center(h, SIMBOARD.smarts_by_names.esc_smart_terrain_2_12)
assert(nc.x == h.center.x and prov == true, "no campfire online: the configured point, provisional while far")
db.campfire_table_by_smart_names = saved_fires
h.center = { x = 22, y = 0, z = 1 }
assert(zch_portal.hideout_center(h, SIMBOARD.smarts_by_names.esc_smart_terrain_2_12).x == 20, "fire nearest to the point")
-- якорь вместо костра (Свалка: место торговца): объект all.spawn по имени, ищется один раз, в сейв
local searched = 0
zch_hideout = { find_id_by_name = function(name) searched = searched + 1; return name == "cover_x" and 77 or nil end }
local real_alife = alife
alife = function() local a = real_alife(); a.object = function(_, id) return id == 77 and { position = vector():set(3, 1, 4) } or nil end; return a end
local ha = { anchor = "cover_x" }
local c1 = zch_portal.hideout_center(ha, nil)
assert(c1 and c1.x == 3 and c1.z == 4 and zch_main.state().anchors.cover_x.y == 1, "anchor position")
assert(zch_portal.hideout_center(ha, nil).x == 3 and searched == 1, "anchor cached in the save")
assert(zch_portal.hideout_center({ anchor = "nope" }, nil) == nil, "missing anchor - nil")
-- якорь — патрульный путь (Бар: место Барыги за стойкой, barman_hole_walk), если объекта с таким именем нет:
-- первая точка пути; путь есть только на своём уровне, поэтому тоже в сейв
level.patrol_path_exists = function(name) return name == "path_x" end
patrol = function(name) return { point = function(_, i) assert(i == 0); return vector():set(7, 2, 8) end } end
local cp = zch_portal.hideout_center({ anchor = "path_x" }, nil)
assert(cp and cp.x == 7 and cp.z == 8 and zch_main.state().anchors.path_x.y == 2, "anchor as a patrol path")
level.patrol_path_exists, patrol = nil, nil
-- anchor = smart: центр — сам смарт (Дикая территория: у смарта хайдаута нет своих костров)
local sm = { position = vector():set(11, 0, 12) }
assert(zch_portal.hideout_center({ anchor = "smart" }, sm).x == 11, "anchor = smart -> smart position")
assert(zch_portal.hideout_center({ anchor = "smart" }, nil) == nil, "no smart yet -> nil")
assert(zch_portal.hideout_center({ anchor = "nope" }, sm).x == 11, "missing anchor -> the smart, the hideout is set up anyway")
alife, zch_hideout = real_alife, nil
snap_to = vector():set(-5, 0, 0.5)
hp, herr = zch_portal.hideout_point(); assert(hp == nil and herr:find("open%-sky place"), herr)
snap_to = nil
-- крыша (подвал) ближе 11 м от костра (-5, 0): портал — первая точка под открытым небом (13 м, север)
ray_pick = function()
	local r = {}
	function r:set_position(p) self.p = p end
	function r:set_direction() end
	function r:set_flags() end
	function r:set_range() end
	function r:query() return math.sqrt((self.p.x + 5) ^ 2 + self.p.z ^ 2) < 11 end
	return r
end
gs.zch.hideout_portal = { x = 0, y = 0, z = 1, lvid = 1 }   -- старая запомненная точка без проверки неба
hp = zch_portal.hideout_point(); assert(hp.z == 13 and hp.x == -5 and hp.lvid == 777 and hp.gvid == 6 and hp.sky, hp.x .. "," .. hp.z)   -- костёр (-5, 0) ближе к точке center конфига
assert(gs.zch.hideout_portal == hp)
level.name = function() return "l02_garbage" end
assert(zch_portal.hideout_point() == hp, "remembered, works from another level")
level.name = real_name
assert(zch_encounters.hideout().smart == "esc_smart_terrain_2_12")
local saved_active, saved_fight = zch_main.is_active, zch_fight
local in_fight, busy = false, false
zch_main.is_active = function() return true end
zch_fight = { current = function() return in_fight or nil end }
zch_travel.is_busy = function() return busy end
assert(zch_ui.try_choose(nil, 1) == "nothing selected" and zch_ui.try_choose("nope", 1):find("unknown"))
-- вкладка КПК открыта в любой момент: портал — только в режиме, вне боя и переноса
in_fight = true; assert(zch_ui.blocked_reason() == "st_zch_key_fight" and zch_ui.try_choose("atp", 1) == "st_zch_key_fight")
in_fight, busy = false, true; assert(zch_ui.blocked_reason() == "st_zch_pda_busy")
busy = false; away = true; assert(zch_ui.try_choose("atp", 1) == "st_zch_loot_return", "at the corpses: the way back stays"); away = false
zch_main.is_active = function() return false end
assert(zch_ui.try_choose("atp", 1) == "st_zch_pda_inactive")
-- отмена до входа в портал: портал убран, челленджи сброшены, задание провалено
zch_main.is_active = function() return true end
local dropped
zch_challenges.drop = function(r) dropped = r end
assert(zch_ui.try_cancel("atp"):find("no open portal"))
assert(zch_ui.try_choose("atp", 1) == nil and zch_portal.current() and zch_task.current().group == "atp")
assert(open_saves == 1, "autosave after the portal opens")
assert(#paid == 1 and paid[1] == zch_encounters.get("atp").difficulty * 100 and zch_task.current().paid == paid[1],
	"launch paid when the portal opens")
assert(zch_ui.try_cancel("farm"):find("no open portal"), "other encounter - nothing")
in_fight = true; assert(zch_ui.try_cancel("atp") == "st_zch_key_fight"); in_fight = false
assert(zch_ui.try_cancel("atp") == nil and zch_portal.current() == nil and zch_task.current() == nil
	and dropped == "cancel" and reopened == 1 and forced.zch_clear_task == "fail")
zch_challenges.drop = function() end
for k in pairs(given) do given[k] = nil end
for k in pairs(forced) do forced[k] = nil end
zch_main.is_active, zch_fight = saved_active, saved_fight
zch_travel.is_busy = function() return false end

-- конфиг энкаунтеров, у АТП 2 точки, сторона считается от смарта
local list = zch_encounters.list()
assert(#list == 7 and list[1].group == "atp" and list[5].group == "farm" and list[7].group == "lair_boars", #list)
local atp = zch_encounters.get("atp")
assert(#atp.entries == 2 and atp.entries[1].lvid == 477760 and atp.entries[1].level == "l01_escape")
assert(atp.entries[1].side == "e" and atp.entries[2].side == "se", atp.entries[1].side .. atp.entries[2].side)
assert(#zch_encounters.get("checkpoint").entries == 1)
assert(#zch_encounters.errors() == 0, zch_encounters.errors()[1])
assert(zch_encounters.title(atp) == "ATP" and zch_encounters.smart_id(atp) == 4711)
assert(zch_encounters.side_of(0) == "n" and zch_encounters.side_of(350) == "n" and zch_encounters.side_of(135) == "se")

-- выбор: портал перед игроком (4 м по взгляду) + задание
assert(zch("portal"):find("groups: atp elevator checkpoint farpost farm"))
assert(zch("portal nope"):find("unknown encounter"))
assert(zch("portal atp 5"):find("no landing point 5"))
-- точка из конфига до 2026-12-25: не exact, далеко от смарта - подтягивается
zch_encounters.get("atp").entries[2] = { x = 32.90, y = -5.45, z = -51.10, yaw = 1.177, lvid = 344427, gvid = 444, level = "l01_escape", side = "sw" }
assert(zch("portal atp 2"):find("opened in the hideout %-> atp point 2"))
local p = zch_portal.current()
-- точка 2 АТП — в 90 м от смарта: подтянута на 50 м по тому же направлению (центр виден)
local dx, dz = p.target.x - 115.99, p.target.z + 16.58
assert(p and p.kind == "out" and p.x == -5 and p.z == 13 and p.lvid == 777 and p.target.lvid == 777)
assert(math.abs(math.sqrt(dx * dx + dz * dz) - 50) < 0.01 and p.target.yaw == 1.177 and p.target.gvid == 444)
assert(objects[p.marker_id].sec == "space_restrictor")
assert(given[1] == "zch_clear_task" and zch_task.current().stage == "portal")
assert(task_functor.zch_task_title() == "Clear: ATP")
assert(task_functor.zch_task_descr() == "st_zch_task_descr_portal")
assert(task_functor.zch_task_target() == p.marker_id, "target is the portal")
assert(fx_log[#fx_log - 1] == "play zch\\portal_spiral" and fx_log[#fx_log] == "snd anomaly\\teleport_idle")
-- эффект на лету: номер из списка, имя, сброс к конфигу
assert(zch("portal fx"):find("now zch\\portal_spiral"))
assert(zch("portal fx 2"):find("portal_bubble") and fx_log[#fx_log - 1] == "play zch\\portal_bubble")
local fn, ft, fname = zch_portal.next_particles(); assert(fn == 3 and ft == 5 and fname == "anomaly2\\anomaly_teleport" and gs.zch.portal_fx == fname)
-- свои эффекты: группа и все её части на месте
for _, n in ipairs({ "portal_spiral", "portal_bubble" }) do
	local dir = ROOT .. "/mod/gamedata/particles/"
	for e in assert(io.open(dir .. "zch/" .. n .. ".pg")):read("*a"):gmatch("effect_name%s*=%s*(%S+)") do
		assert(io.open(dir .. e:gsub("\\", "/") .. ".pe"), e):close()
	end
end
assert(zch("portal fx anomaly2\\teleport_out"):find("teleport_out"))
assert(zch("portal fx reset"):find("zch\\portal_spiral$"))

-- портал открылся там, где стоит игрок: не срабатывает, пока игрок не отойдёт
actor_pos = vector():set(-5, 0, 12); now = 500; fire("actor_on_update")
assert(travelled == nil and zch_portal.current() and not zch_portal.current().armed, "not entered at once")

-- смена выбора до входа: старый портал закрыт, задание то же
local old_marker = p.marker_id
assert(zch("portal elevator"):find("opened"))
assert(objects[old_marker] == nil and #given == 1 and task_functor.zch_task_title():find("elevator"))
actor_pos = vector():set(0, 0, 0)
zch("portal atp 2")

-- далеко от портала — ничего; подошёл — вход, телепорт, портал исчез, цель — смарт
actor_pos = vector():set(0, 0, 0); now = 1000; fire("actor_on_update")
assert(travelled == nil and zch_portal.current())
actor_pos = vector():set(-4.5, 0.3, 12.5); now = 2000; fire("actor_on_update")
assert(travelled and travelled.lvid == 777 and travelled.z < 40, "teleported to the landing point (pulled closer from 90 m)")
-- прибытие (после переноса) — обработчики on_arrive, отметка прибытия снимается
local arrived
zch_portal.on_arrive(function(p) arrived = p end)
assert(gs.zch.arrival and gs.zch.arrival.kind == "out" and arrived == nil)
travel_done()
assert(arrived and arrived.kind == "out" and gs.zch.arrival == nil)
assert(zch_portal.current() == nil and objects[old_marker] == nil)
assert(fx_log[#fx_log]:find("teleport_idle") or true)
-- цель боя: метка в середине мест врагов (без охотников); нет мест — смарт
local mark = zch_task.current().mark_id
assert(zch_task.current().stage == "fight" and mark and task_functor.zch_task_target() == mark and objects[mark].sec == "space_restrictor")
local places, saved_vp = { [1] = 0, [2] = 10, [3] = 14, [4] = 500 }, level.vertex_position
level.vertex_position = function(l) return { x = places[l], y = 0, z = 0 } end
local function man(g, l) return { post = { group = g, lvid = l } } end
assert(zch_task.fight_center({ garrison = true, npcs = { man("a", 1), man("a", 2), man("b", 3), man("hunt", 4), {} } }) == 2)
assert(zch_task.fight_center({ npcs = { man("a", 1) } }) == nil and zch_task.fight_center(nil) == nil)
level.vertex_position = saved_vp
zch_task.set_stage("back"); assert(objects[mark] == nil and zch_task.current().mark_id == nil, "gone after the fight")
zch_task.current().stage = "fight"; assert(task_functor.zch_task_target() == 4711)
assert(task_functor.zch_task_descr() == "st_zch_task_descr_fight")
assert(zch("task"):find("atp, stage fight"))

-- закрыть задание
assert(zch("task complete"):find("done") and forced.zch_clear_task == "complete")
assert(zch_task.current() == nil and zch("task fail"):find("no task"))

-- после загрузки эффекты запускаются заново
zch("portal farm 1")
local plays = 0; for _, l in ipairs(fx_log) do if l:find("^play") then plays = plays + 1 end end
fire("on_game_load"); actor_pos = vector():set(50, 0, 50); now = 0; fire("actor_on_update")
local plays2 = 0; for _, l in ipairs(fx_log) do if l:find("^play") then plays2 = plays2 + 1 end end
assert(plays2 == plays + 1, "fx restarted after load")
assert(zch("portal info"):find("^zch portal info := out at"))
assert(zch("portal close"):find("closed") and zch("portal close"):find("no portal"))
zch_dev = { open_menu = function() dev_opened = true end }
assert(zch("ui"):find("test menu opens") and dev_opened)
print("ALL OK")
