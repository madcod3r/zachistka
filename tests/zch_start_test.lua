-- Тест галочки «Новой игры» и старта режима (шаг 1.1) на заглушках движка.
-- Запуск: lua5.1 tests/zch_start_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
-- настройки MCM: без ui_mcm — значения по умолчанию
zch_mcm = setmetatable({}, { __index = _G })
local resynced = 0
zch_stats = { resync_money = function() resynced = resynced + 1 end }
setfenv(assert(loadfile(SCRIPTS .. "/zch_mcm.script")), zch_mcm)()
local CONFIGS = ROOT .. "/mod/gamedata/configs"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end
local logged = {}
function printf(fmt, ...) logged[#logged + 1] = engine_fmt(fmt, ...) end
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end
USE_MARSHAL = true; DEV_DEBUG = true; VEC_ZERO = "VEC_ZERO"

local V = {}; V.__index = V
function vector() return setmetatable({ x = 0, y = 0, z = 0 }, V) end
function V:set(x, y, z) self.x, self.y, self.z = x, y, z; return self end
function V:getH() return math.atan2(self.x, self.z) end
function V:distance_to(o) return math.sqrt((self.x-o.x)^2 + (self.y-o.y)^2 + (self.z-o.z)^2) end
local V2 = {}; V2.__index = V2
function vector2() return setmetatable({ x = 0, y = 0 }, V2) end
function V2:set(x, y) self.x, self.y = x, y; return self end

function ini_file(path)
	local f = assert(io.open(CONFIGS .. "/" .. path:gsub("\\", "/"), "r"))
	local secs, cur = {}, nil
	for line in f:lines() do
		line = line:gsub(";.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local s = line:match("^%[([^%]]+)%]")
		if s then cur = s; secs[s] = {}
		elseif cur and line ~= "" then
			local k, v = line:match("^([^=]-)%s*=%s*(.*)$"); if v and not v:find('"') then v = v:gsub("%s", "") end -- пробелы выкидывает и движок
			
			if k then secs[cur][k] = v end
		end
	end
	f:close()
	return {
		section_exist = function(_, s) return secs[s] ~= nil end,
		r_string_ex = function(_, s, k) return secs[s] and secs[s][k] ~= "" and secs[s][k] or nil end,
		r_float_ex = function(_, s, k) return secs[s] and tonumber(secs[s][k]) end,
	}
end

-- конфиг игры (axr_main.config)
local cfg = {}
axr_main = { config = {
	r_value = function(_, s, k) return cfg[s .. "." .. k] end,
	w_value = function(_, s, k, v) cfg[s .. "." .. k] = v end,
	save = function() cfg.saved = (cfg.saved or 0) + 1 end,
} }

------------------------------------------------------------------ меню «Новая игра»
local function check(x, y)
	local c = { checked = false, shown = true, pos = vector2():set(x, y) }
	function c:Show(v) self.shown = v end
	c.enabled = true
	function c:Enable(v) self.enabled = v end
	function c:GetHeight() return 160 end
	function c:GetWidth() return 880 end
	function c:SetWndSize(v) self.size = v end
	function c:SetAutoDelete() end
	function c:Clear() self.cleared = true end
	function c:AddWindow(w) self.added = w end
	function c:GetCheck() return self.checked end
	function c:SetCheck(v) self.checked = v end
	function c:GetWndPos() return self.pos end
	function c:SetWndPos(p) self.pos = p end
	return c
end
ui_events = { BUTTON_CLICKED = 1 }
local started_with
local UI = {}
function UI.Main_Controls(self)
	self.ck_story = check(60, 20); self.ck_hardcore = check(300, 20); self.ck_soulslike_mode = check(60, 70)
	self.ck_soulslike_mode_cap = check(100, 71)
	self.ck_azazel_mode = check(600, 95); self.ck_warfare = check(9999, 200)   -- спрятан другим модом
	self.ck_states = {}
	self.list_map = check(0, 0); self.list_economy = check(0, 0); self.text_money = check(0, 0)
	self.CC = { inventory = check(0, 0), loadout = check(0, 0) }
	self.list_hardcore_lives = check(0, 0); self.ck_routes = check(60, 45); self.ck_conditions = check(600, 20)
	self.scroll_options = check(0, 0); self.templ_options = check(0, 0)
end
function UI.Main_CallBacks(self) end
function UI.OnStartGame(self)
	started_with = { faction = self.selected_faction, map = self.selected_map,
		zch = cfg["character_creation.new_game_zch_mode"] }
end
function UI.OnFactionSelect(self, f) self.selected_faction = f end
function UI.OnRandomize(self) self.selected_faction = "monolith" end
ui_mm_faction_select = { UINewGame = UI }
function CScriptXmlInit()
	return { ParseFile = function() end,
		InitStatic = function() return check(0, 0) end,
		InitCheck = function() return check(0, 0) end }
end
setfenv(assert(loadfile(SCRIPTS .. "/zch_gamemode_injector_mcm.script")), setmetatable({}, { __index = _G }))()

local function new_menu()
	local w = setmetatable({ access = true, selected_faction = "bandit", selected_map = "car_park", callbacks = {} }, { __index = UI })
	function w:Register() end
	function w:AddCallback(id, ev, fn, obj) self.callbacks[#self.callbacks + 1] = { id = id, fn = fn } end
	function w:click(id) for _, c in ipairs(self.callbacks) do if c.id == id then c.fn(self) end end end
	w:Main_Controls(); w:Main_CallBacks()
	return w
end

local w = new_menu()
-- галочка под самой нижней видимой (азазель y=160), спрятанный warfare не считается
assert(w.ck_zch_mode.pos.x == 600 and w.ck_zch_mode.pos.y == 120, "placed at " .. w.ck_zch_mode.pos.y)
assert(w.ck_zch_mode_cap.pos.x == 640 and w.ck_zch_mode_cap.pos.y == 121, "caption offset as Soulslike")
assert(w.ck_states.ck_zch_mode == false, "hint registered")
-- блок режимов ужат до видимой высоты (нет полосы прокрутки) и заново положен в прокрутку
assert(w.templ_options.size.y == 160 and w.scroll_options.cleared and w.scroll_options.added == w.templ_options)
-- включение снимает конфликтующие и ставит Одиночек
w.ck_hardcore.checked = true; w.ck_soulslike_mode.checked = true; w.ck_story.checked = true
w.ck_zch_mode.checked = true; w:click("check_zch_mode")
assert(not w.ck_hardcore.checked and not w.ck_soulslike_mode.checked and not w.ck_story.checked)
assert(w.selected_faction == "stalker")
-- покупка снаряжения, деньги, локация, экономика спрятаны
assert(not w.list_map.shown and not w.list_economy.shown and not w.text_money.shown)
assert(not w.CC.inventory.shown and not w.CC.loadout.shown)
-- конфликтующие галочки и списки Ironman недоступны
assert(not w.ck_hardcore.enabled and not w.ck_story.enabled and not w.list_hardcore_lives.enabled)
assert(not w.ck_conditions.enabled, "Agony disabled")
assert(w.ck_routes.checked and not w.ck_routes.enabled, "Open Zone forced on, disabled")
-- «Случайно» меняет фракцию — возвращаем Одиночек
w:OnRandomize(); assert(w.selected_faction == "stalker")
-- Ironman включили обратно -> наша снимается
w.ck_hardcore.checked = true; w:click("check_hardcore")
assert(not w.ck_zch_mode.checked, "conflict unchecks ours")
assert(w.list_map.shown and w.CC.inventory.shown, "shown again")
assert(w.ck_story.enabled and w.list_hardcore_lives.enabled, "enabled again")
-- старт с галочкой
w.ck_hardcore.checked = true; w.ck_zch_mode.checked = true; w.selected_faction = "dolg"
w:OnStartGame()
assert(started_with.faction == "stalker" and started_with.map == "zch_fanat_fire" and started_with.zch == true)
assert(not w.ck_hardcore.checked)
-- старт без галочки: флаг стирается, выбор игрока не трогаем
local w2 = new_menu(); w2:OnStartGame()
assert(started_with.faction == "bandit" and started_with.map == "car_park" and started_with.zch == nil)

------------------------------------------------------------------ первая загрузка и старт
local gs = {}
alife_storage_manager = { get_state = function() return gs end }
level_now = "fake_start"   -- новая игра грузится через fake_start
level = { name = function() return level_now end,
	vertex_id = function(v) level._last = vector():set(v.x, v.y, v.z); return 777 end,
	vertex_position = function() return level._last end,
	object_by_id = function() return nil end }
local function load_mod(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)()
	if env.on_game_start then env.on_game_start() end
end
local callbacks = {}
function RegisterScriptCallback(name, fn) callbacks[name] = callbacks[name] or {}; table.insert(callbacks[name], fn) end
local function fire(name, ...) for _, fn in ipairs(callbacks[name] or {}) do fn(...) end end
local now = 0
function time_global() return now end
local events = {}
function CreateTimeEvent(ev, id, delay, fn, ...) events[#events + 1] = { fn = fn, args = { ... } } end
local function run_events() local e = events; events = {}; for _, x in ipairs(e) do x.fn(unpack(x.args)) end end

load_mod("zch_main")
-- Soulslike включён -> режим не включается
cfg["character_creation.new_game_zch_mode"] = true
IsSoulslikeMode = function() return true end
fire("on_game_load")
assert(not zch_main.is_active() and log_has("Soulslike mode is active"))
assert(cfg["character_creation.new_game_zch_mode"] == nil, "flag consumed anyway")
IsSoulslikeMode = function() return false end
-- нормальная новая игра
cfg["character_creation.new_game_zch_mode"] = true
fire("on_game_load")
assert(zch_main.is_active() and zch_main.state().start_pending == true)

-- мир для старта
local smart = { position = vector():set(-194, -20, -147), m_game_vertex_id = 454 }
SIMBOARD = { smarts_by_names = { esc_smart_terrain_2_12 = smart } }
level_now = "l01_escape"
function alife() return { level_name = function() return "l01_escape" end } end
function game_graph() return { vertex = function() return { level_id = function() return 1 end } end } end
function get_story_object_id(sid) return sid == "esc_2_12_stalker_fanat" and 900 or nil end
local fire_pos = vector():set(-190, -20, -150)
db = { campfire_table_by_smart_names = { esc_smart_terrain_2_12 = { [1] = { object = { position = function() return fire_pos end } } } } }
local inv = { { sec = "device_pda_1", id = 1 }, { sec = "wpn_sks_b", id = 2 }, { sec = "novice_outfit", id = 3 },
	{ sec = "wpn_knife", id = 4 }, { sec = "bolts_pack", id = 5 }, { sec = "vodka", id = 6 } }
local money = 7000
actor_pos = vector():set(-221, -20, -168)   -- старая точка rookie_village: далеко от костра
turned = nil
db.actor = {
	iterate_inventory = function(_, fn) for _, it in ipairs(inv) do fn(nil, { section = function() return it.sec end, id = function() return it.id end }) end end,
	money = function() return money end,
	give_money = function(_, d) money = money + d end,
	position = function() return actor_pos end,
	set_actor_direction = function(_, yaw) turned = yaw end,
}
local released = {}
function alife_release_id(id) released[#released + 1] = id end
function alife_object(id) return { id = id } end
ini_sys = { section_exist = function() return true end }
local created = {}
function alife_create_item(sec) created[#created + 1] = sec; return { id = 500 + #created } end
-- стартовая точка: в моде лежит только DLTX-добавка к plugins\new_game_start_locations.ltx
local real_ini_file = ini_file
function ini_file(path)
	if path == "plugins\\new_game_start_locations.ltx" then
		path = "plugins\\mod_new_game_start_locations_zch.ltx"
	end
	return real_ini_file(path)
end
local level_change
function ChangeLevel(pos, lvid, gvid, angle) level_change = { pos = pos, angle = angle } end
VEC_ZERO = vector():set(0, 0, 0)
for _, m in ipairs({ "zch_travel", "zch_encounters", "zch_portal", "zch_test", "zch_start" }) do load_mod(m) end

-- перенос игры на стартовую точку режима: взгляд сразу на костёр хайдаута (точка center)
do
	local start = vector():set(-206.50, -19.87, -136.50)
	ChangeLevel(start, 46472, 378, VEC_ZERO)
	local want = vector():set(-206.6 - start.x, 0, -140.5 - start.z):getH()
	assert(math.abs(level_change.angle.y - want) < 1e-9 and level_change.angle.x == 0, "start faces the campfire")
	-- любой другой перенос не трогаем
	ChangeLevel(vector():set(10, 0, 10), 1, 2, VEC_ZERO)
	assert(level_change.angle == VEC_ZERO, "other level changes keep their angles")
	local custom = vector():set(0, 1, 0)
	ChangeLevel(start, 46472, 378, custom)
	assert(level_change.angle == custom, "explicit angles are kept")
end
local tp
zch_travel.teleport_in_level = function(p) tp = p; return true end
local equipped
zch_test.equip = function(ids) equipped = ids; return true end

local weather_reset; zch_modifiers = { normalize = function(why) weather_reset = why end }
fire("on_game_load")
now = 1000; fire("actor_on_update")
assert(tp == nil and zch_main.state().start_pending, "waits START_DELAY")
now = 5000; fire("actor_on_update")
assert(tp and math.abs(tp.x - fire_pos.x) + math.abs(tp.z - fire_pos.z) <= 6.5, "near the fire")
assert(zch_main.state().start_pending == nil and weather_reset == "new game", "day and clear weather")
-- очищено всё, кроме keep: КПК и нож остались, болты удалены
table.sort(released)
assert(table.concat(released, ",") == "2,3,5,6", table.concat(released, ","))
assert(table.concat(created, ",") == "wpn_pm,ammo_9x18_fmj,ammo_9x18_fmj,ammo_9x18_fmj,bandage,bandage,bandage,medkit,medkit,medkit,novice_outfit,helm_rp_bala,device_flashlight", table.concat(created, ","))
assert(money == 1500, money)
run_events(); assert(equipped and equipped[1] == 501 and #equipped == 13 + #inv, "kit first, then kept items")
assert(log_has("new game start"))
-- повторно не стартует
tp = nil; now = 9000; fire("actor_on_update"); assert(tp == nil)

-- игра поставила игрока у костра (своя стартовая точка) -> без переноса и без поворота
-- (взгляд на огонь задан при появлении; игрок мог уже повести мышью)
zch_main.state().start_pending = true
turned = nil
actor_pos = vector():set(fire_pos.x + 5, fire_pos.y, fire_pos.z)
fire("on_game_load"); now = 30000; fire("actor_on_update"); now = 34000; fire("actor_on_update")
assert(tp == nil and turned == nil and zch_main.state().start_pending == nil, "no teleport, no turn near the fire")
assert(log_has("already at the campfire"))

-- костра нет, игрок далеко -> ждём, потом выдаём комплект без переноса
zch_main.state().start_pending = true
db.campfire_table_by_smart_names = {}
created = {}
actor_pos = vector():set(5000, 0, 5000)
fire("on_game_load")
now = 40000; fire("actor_on_update")
now = 50000; fire("actor_on_update"); assert(#created == 0, "still waiting for the hideout center")
now = 110000; fire("actor_on_update")
assert(#created == 13 and tp == nil and log_has("hideout center not known yet"))

assert(resynced >= 1, "stats: start money is not earned")
print("ALL OK")
