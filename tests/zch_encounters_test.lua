-- Тест zch_encounters (шаг 1.5): загрузка с проверкой, состав, статусы. Запуск: lua5.1 tests/zch_encounters_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local CONFIGS = ROOT .. "/mod/gamedata/configs"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end
local logged = {}
function printf(fmt, ...) logged[#logged + 1] = engine_fmt(fmt, ...) end
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end
USE_MARSHAL = true

local V = {}; V.__index = V
function vector() return setmetatable({ x = 0, y = 0, z = 0 }, V) end
function V:set(x, y, z) self.x, self.y, self.z = x, y, z; return self end

-- ini из таблицы: { section = { {key, value}, ... } }
local function ini_from(t)
	return {
		section_exist = function(_, s) return t[s] ~= nil end,
		line_count = function(_, s) return #(t[s] or {}) end,
		r_line_ex = function(_, s, i) local kv = t[s][i + 1]; return true, kv[1], kv[2] end,
		r_string_ex = function(_, s, k)
			for _, kv in ipairs(t[s] or {}) do if kv[1] == k then return kv[2] ~= "" and kv[2] or nil end end
			return nil
		end,
	}
end

-- настоящий конфиг: тот же разбор, что в движке (ключ = значение, комментарии после ;)
local function ini_file_real(path)
	local f = assert(io.open(CONFIGS .. "/" .. path:gsub("\\", "/"), "r"))
	local t, cur = {}, nil
	for line in f:lines() do
		line = line:gsub(";.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local s = line:match("^%[([^%]]+)%]")
		if s then cur = s; t[s] = {}
		elseif cur and line ~= "" then
			local k, v = line:match("^([^=]-)%s*=%s*(.*)$"); if v and not v:find('"') then v = v:gsub("%s", "") end -- пробелы выкидывает и движок
			
			t[cur][#t[cur] + 1] = { k or line, v or "" }
		end
	end
	f:close()
	-- как в движке: строки секции отсортированы по ключу (r_line_ex идёт по алфавиту, не по файлу)
	for _, lines in pairs(t) do table.sort(lines, function(a, b) return a[1] < b[1] end) end
	return ini_from(t)
end
local fake = {}
function ini_file(path) return fake[path] or ini_file_real(path) end

-- секции предметов, которые есть в сборке (проверено по конфигам GAMMA, шаг 1.5)
local ITEMS = { dog_weak = true, dog_normal = true, pseudodog_weak = true, flesh_weak = true,
	dog_strong = true, flesh_strong = true, pseudodog_normal = true,   -- Свалка (этап 4)
	flesh_normal = true, boar_normal = true, boar_strong = true,
	snork_weak = true, snork_normal = true, snork_strong = true, bloodsucker_weak = true, bloodsucker_normal = true,
	bloodsucker_strong = true,
	pseudodog_strong = true, psy_dog = true, zombie_weak = true, zombie_normal = true, zombie_strong = true,
	m_controller_normal = true,   -- Тёмная долина (этап 5)
	burer_normal = true, bloodsucker_black_weak = true, bloodsucker_black_normal = true,
	bloodsucker_black_strong = true,   -- Бар
	m_poltergeist_normal_tele = true, m_poltergeist_normal_flame = true, m_poltergeist_normal_black = true,
	fracture_weak = true, fracture_normal = true, fracture_strong = true,   -- Дикая территория
	psysucker_weak = true, psysucker_normal = true, psysucker_strong = true,   -- Янтарь
	chimera_weak = true, chimera_normal = true, chimera_strong = true,   -- Армейские склады
	burer_big = true, burer_normal2 = true }   -- Радар
for _, s in ipairs({ "wpn_pm", "wpn_pb", "wpn_aps", "wpn_bm16", "wpn_toz34_obrez", "wpn_mp5", "wpn_ak74u",
	"wpn_bizon", "wpn_kiparis", "wpn_mp133", "wpn_mosin", "wpn_sks", "wpn_akm", "wpn_ak74", "wpn_rpk74",
	"bandit_novice_outfit", "trenchcoat_outfit", "army_outfit", "military_outfit", "specops_outfit" }) do
	ITEMS[s] = true
end
ini_sys = { section_exist = function(_, s) return ITEMS[s] == true end }

local gs = {}
alife_storage_manager = { get_state = function() return gs end }
axr_main = { config = { r_value = function() end, w_value = function() end, save = function() end } }
function RegisterScriptCallback() end
function time_global() return 0 end
local smarts = {}
for _, n in ipairs({ "esc_smart_terrain_7_11", "esc_smart_terrain_5_9", "esc_smart_terrain_6_8",
	"esc_smart_terrain_6_6", "esc_smart_terrain_3_16", "esc_smart_terrain_5_2", "esc_smart_terrain_5_7", "esc_smart_terrain_8_10", "esc_smart_terrain_3_7",
	"gar_smart_terrain_1_5", "gar_smart_terrain_2_4", "gar_smart_terrain_4_5", "gar_smart_terrain_6_3", "gar_smart_terrain_7_4",
	"gar_smart_terrain_5_2", "gar_smart_terrain_3_7", "gar_smart_terrain_8_5", "gar_smart_terrain_3_5",
	"agr_smart_terrain_2_2", "agr_smart_terrain_5_3", "agr_smart_terrain_7_5", "agr_smart_terrain_4_6",
	"agr_smart_terrain_5_7", "agr_smart_terrain_4_4", "agr_smart_terrain_4_4_near_3", "agr_smart_terrain_5_4", "agr_smart_terrain_1_6", "agr_smart_terrain_6_4", "agr_smart_terrain_1_2",
	"val_smart_terrain_4_0", "val_smart_terrain_6_4", "val_smart_terrain_9_6", "val_smart_terrain_8_6",
	"val_smart_terrain_5_8", "val_smart_terrain_5_7", "val_smart_terrain_7_4", "val_smart_terrain_6_5",
	"val_smart_terrain_1_2", "val_smart_terrain_7_3", "val_smart_terrain_9_4",
	"bar_visitors", "bar_zastava", "bar_zastava_2", "bar_dolg_bunker", "bar_dolg_general", "bar_zastava_dogs_lair",
	"bar_zastava_dogs_lair_2",
	"ros_smart_stalker1", "ros_smart_killers1", "ros_smart_monster5", "ros_smart_monster4", "ros_smart_stalker_killers1",
	"ros_smart_poltergeist2", "ros_smart_snork1",
	"yan_smart_terrain_6_4", "yan_smart_terrain_5_5", "yan_smart_terrain_3_6", "yan_smart_terrain_6_2", "yan_smart_terrain_4_4", "yan_smart_terrain_4_5",
	"yan_smart_terrain_3_4", "yan_smart_terrain_2_5", "yan_smart_terrain_zombi_spawn", "yan_smart_terrain_5_3",
	"mil_smart_terrain_4_5", "mil_smart_terrain_7_12", "mil_smart_terrain_4_8", "mil_smart_terrain_7_7", "mil_smart_terrain_2_4",
	"mil_smart_terrain_2_2", "mil_smart_terrain_3_8", "mil_smart_terrain_2_10", "mil_smart_terrain_2_6",
	"red_smart_terrain_3_2", "red_smart_terrain_3_1", "red_smart_terrain_4_2", "red_smart_terrain_6_6", "red_smart_terrain_5_5",
	"red_bridge_bandit_smart_skirmish", "red_smart_terrain_bridge", "red_smart_terrain_4_5", "red_smart_terrain_monsters_3",
	"rad_valley", "rad_entrance", "rad_prip_road", "rad_freedom_vs_duty", "rad_antenna_patrol", "rad_antenna_camper",
	"rad_antenna_monolith", "rad_zombied1", "rad_rusty_forest_center",
	"pri_a16", "pri_a21_smart_terrain", "pri_b36_smart_terrain", "pri_b35_mercs", "pri_b301", "pri_b306", "pri_sim_1",
	"pri_a17", "pri_a25_smart_terrain" }) do
	smarts[n] = { id = 1, position = vector():set(0, 0, 0) }
end
SIMBOARD = { smarts_by_names = smarts }

local function load_mod(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)(); if env.on_game_start then env.on_game_start() end
end
-- zch_spots.txt заглушкой: точки F8 (метка f8) — { группа, вид, точка }
local spot_lines = {}
zch_spots = { labeled = function(label) assert(label == "f8"); return spot_lines end }
load_mod("zch_main"); load_mod("zch_encounters"); load_mod("zch_points")
zch_main.enable("test")

-- 1. настоящий конфиг Кордона: 7 энкаунтеров без ошибок, состав по сложности (SPEC 3.4)
local E = zch_encounters
assert(#E.errors() == 0, E.errors()[1])
assert(#E.list() == 7)
local want_npcs = { atp = 10, elevator = 8, checkpoint = 10, farm = 6, farpost = 15 }
for _, enc in ipairs(E.list()) do
	assert(enc.difficulty >= 1 and enc.difficulty <= 5 and enc.radius > 0 and enc.descr, enc.group)
	assert(E.status(enc.group) == "not_cleared", enc.group)
	if E.is_lair(enc) then
		assert(#enc.npcs == 0 and #enc.waves == 3, enc.group)
		-- у псов точка портала автора (F8), у остальных логов — auto
		assert(enc.group == "lair_dogs" and enc.entries[1].exact and enc.back.x == enc.entries[1].x
			or enc.auto_entries and #enc.entries == 0, enc.group)
	else
		assert(#enc.npcs == want_npcs[enc.group] and #enc.entries >= 1, enc.group)
	end
end
-- ферма: точка портала автора (F8) — высадка и возврат в одном месте, exact (не подтягивается к смарту)
local farm = E.get("farm")
assert(#farm.entries == 1 and farm.entries[1].exact and farm.back and farm.back.exact
	and farm.back.x == farm.entries[1].x, "farm: author's portal point")
assert(E.get("atp").entries[1].exact and E.get("atp").back.x == E.get("atp").entries[1].x, "atp: author's portal point")
E.set_zone("garbage"); E.reset_cache()
assert(E.get("gar_depot").entries[1].exact and E.get("gar_depot").back.exact, "depot: portal point")
E.set_zone("cordon"); E.reset_cache()
-- логова мутантов (этап 3): волны, состав, точки auto
local dogs = E.get("lair_dogs")
assert(dogs.type == "monsters" and dogs.difficulty == 1 and dogs.faction == nil)
assert(#dogs.waves == 3 and dogs.waves[1][1].count == 3)
assert(E.composition(dogs) == "w1: dog_weak x3; w2: dog_normal x3; w3: dog_normal x2", E.composition(dogs))
assert(E.parse_wave("dog_weak") [1].count == 1)
assert(select(2, E.parse_wave("dog_weak:0")) and select(2, E.parse_wave("nosuch:2")) == "no section nosuch")
zch_spots.auto_points = function(name) return { { x = 1, y = 0, z = 0, lvid = 5, gvid = 6, level = "l01_escape" } } end
local boars = E.get("lair_boars")
assert(E.ensure_entries(boars) and #boars.entries == 1 and boars.entries[1].side)
assert(E.ensure_entries(E.get("atp")), "atp has entries")
local atp = E.get("atp")
assert(atp.faction == "bandit" and atp.difficulty == 4 and atp.commander and atp.commander.weapon == nil,
	"gear from tiers (step 2.2)")
assert(atp.npcs[1].role == "assault" and atp.npcs[1].rank == "trainee" and atp.npcs[1].outfit == nil)
assert(E.zone_tier() == 1)
assert(E.composition(atp) == "assault x7, commander, shotgun x2", E.composition(atp))
assert(E.get("checkpoint").faction == "army" and E.get("checkpoint").difficulty == 4)
-- оборона (zch_defense): точка, стороны, волны; состав всех волн — в npcs
local post = E.get("farpost")
assert(E.is_defense(post) and not E.is_defense(atp) and not E.is_defense(nil) and not post.garrison and not E.is_lair(post))
assert(post.hold == 324709 and post.wave_total == 3 and #post.side_names == 1 and post.commander.wave == 3 and #post.flank == 5)
do
	local n, seen = {}, {}
	for _, npc in ipairs(post.npcs) do n[npc.wave] = (n[npc.wave] or 0) + 1; assert(post.sides[npc.side]) end
	assert(n[1] == 4 and n[2] == 5 and n[3] == 6, "waves grow")
	local roles = {}; for _, npc in ipairs(post.npcs) do roles[npc.wave .. npc.role] = (roles[npc.wave .. npc.role] or 0) + 1 end
	assert(roles["2commander"] == 1 and roles["3commander"] == 1 and roles["3mg"] == 1 and not roles["1commander"] and not roles["2mg"])
	for name, side in pairs(post.sides) do
		assert(name == "road" and #side.spawn >= 6 and #side.cover >= 6, name)
		for _, list in ipairs({ side.spawn, side.cover }) do
			for _, lvid in ipairs(list) do assert(not seen[lvid], "used twice " .. lvid); seen[lvid] = true end
		end
	end
end
local w = E.parse_defense_wave("road:assault/novice,mg/veteran/grenade|west:shotgun/trainee/rush")
assert(#w == 3 and w[2].grenade and not w[2].rush and w[3].side == "west" and w[3].rush)
for _, bad in ipairs({ "", "assault/novice", "road:tank/novice", "road:assault", "road:assault/novice/fly", "road:assaultnovice" }) do
	assert(select(2, E.parse_defense_wave(bad)), bad)
end

-- 2. разбор строки состава
assert(E.parse_npc("sniper, veteran, -, -").weapon == false, "- keeps the profile's item")
assert(E.parse_npc("sniper, veteran").weapon == nil and E.parse_npc("sniper, veteran").outfit == nil, "from tier")
local explicit = E.parse_npc("sniper, veteran, wpn_mosin")
assert(explicit.weapon == "wpn_mosin" and explicit.outfit == nil, "weapon set, outfit from tier")
local n, why = E.parse_npc("pilot, novice, wpn_pm, -"); assert(not n and why:find("role"))
n, why = E.parse_npc("assault, general, wpn_pm, -"); assert(not n and why:find("rank"))
n, why = E.parse_npc("assault, novice, wpn_nope, -"); assert(not n and why:find("weapon"))
n, why = E.parse_npc("assault"); assert(not n and why:find("2..4 fields"))
n, why = E.parse_npc("assault, novice, wpn_pm, -, extra"); assert(not n and why:find("2..4 fields"))

-- 3. битый конфиг: плохие строки пропускаются, плохие энкаунтеры выбрасываются, без ошибок Lua
local P = "100, 0, 100, 0, 1, 2, l01_escape"
fake.broken = ini_from({
	encounters = { { "good" }, { "nosmart" }, { "ghost" }, { "badfaction" }, { "noentry" }, { "nonpc" }, { "good" }, { "absent" } },
	good = { { "smart", "esc_smart_terrain_7_11" }, { "faction", "bandit" }, { "difficulty", "3" }, { "entry_1", P },
		{ "back", "nonsense" },
		{ "npc_1", "assault, novice, wpn_pm, -" }, { "npc_2", "assault, novice, wpn_nope, -" },
		{ "npc_3", "commander, veteran, wpn_ak74, -" }, { "npc_4", "commander, legend, wpn_ak74, -" } },
	nosmart = { { "faction", "bandit" }, { "entry_1", P }, { "npc_1", "assault, novice, -, -" } },
	ghost = { { "smart", "no_such_smart" }, { "faction", "bandit" }, { "entry_1", P }, { "npc_1", "assault, novice, -, -" } },
	badfaction = { { "smart", "esc_smart_terrain_7_11" }, { "faction", "aliens" }, { "entry_1", P }, { "npc_1", "assault, novice, -, -" } },
	noentry = { { "smart", "esc_smart_terrain_7_11" }, { "faction", "army" }, { "npc_1", "assault, novice, -, -" } },
	nonpc = { { "smart", "esc_smart_terrain_7_11" }, { "faction", "army" }, { "entry_1", P }, { "npc_1", "boss, novice, -, -" } },
})
local REAL_ZONES = E.ZONES_LTX
E.ZONES_LTX = "none"; fake.none = ini_from({})   -- без zones.ltx — одна зона из ENCOUNTERS_LTX
E.ENCOUNTERS_LTX = "broken"; E.reset_cache()
local good = E.get("good")
assert(#E.list() == 1 and good and good.difficulty == 3 and good.radius == 50 and good.back == nil)
assert(#good.npcs == 2 and good.commander and good.commander.rank == "veteran", "bad npc lines skipped")
for _, s in ipairs({ "[good] npc_2 skipped: unknown weapon wpn_nope", "[good] npc_4 skipped: second commander",
	"[good] back ignored", "[nosmart] encounter skipped: no smart", "[ghost] encounter skipped: smart not found",
	"[badfaction] encounter skipped: unknown faction aliens", "[noentry] encounter skipped: no entry points",
	"[nonpc] encounter skipped: no valid npc", "[good] encounter skipped: listed twice",
	"[absent] encounter skipped: no section" }) do
	assert(log_has(s), s)
end
assert(#E.errors() == 11, #E.errors())   -- 10 строк выше + "[nonpc] npc_1 skipped: unknown role boss"

-- смарты ещё не зарегистрированы: смарт не проверяется (иначе ранний вызов выбросил бы всё)
SIMBOARD.smarts_by_names = {}; E.reset_cache()
assert(E.get("ghost") and E.get("good"), "no smart check before smarts are registered")
SIMBOARD.smarts_by_names = smarts; E.reset_cache()

-- 4. статус: в состоянии режима (сейв), проверка значений, «все зачищены»
assert(E.status("good") == "not_cleared" and not E.all_cleared())
assert(E.set_status("good", "active") and gs.zch.encounters.good.status == "active")
local ok, err = E.set_status("good", "won"); assert(not ok and err:find("unknown status"))
ok, err = E.set_status("nope", "cleared"); assert(not ok and err:find("unknown encounter"))
assert(E.set_status("good", "cleared") and E.all_cleared() and log_has("encounter good: active -> cleared"))
-- ролл растёт только при переходе в cleared (новое снаряжение для следующего боя)
assert(E.roll("good") == 1)
assert(E.set_status("good", "cleared") and E.roll("good") == 1, "cleared -> cleared keeps the roll")
assert(E.set_status("good", "not_cleared") and E.set_status("good", "cleared") and E.roll("good") == 2)
assert(E.roll("never_seen") == 0)

-- 5. зоны забега (этап 4): порядок из zones.ltx, текущая в сейве, Свалка — T2, хайдаут у Депо
E.ZONES_LTX = REAL_ZONES; E.ENCOUNTERS_LTX = "zch\\encounters_escape.ltx"; E.reset_cache()
local zs = E.zones()
assert(#zs >= 4 and zs[1].name == "cordon" and zs[2].name == "garbage" and zs[3].name == "agroprom"
	and zs[4].name == "darkvalley" and zs[5].name == "bar" and zs[6].name == "yantar" and zs[7].name == "military" and zs[8].name == "red_forest" and zs[9].name == "radar" and zs[10].name == "pripyat" and #zs == 10, "zones in order")
assert(E.current_zone() == "cordon" and E.next_zone() == "garbage" and E.zone_tier() == 1)
assert(E.get("atp") and not E.get("gar_flea"), "cordon data first")
-- метки чужих зон (zch_map убирает): все смарты других зон, своих нет
local fs, own = {}, {}
for _, n in ipairs(E.foreign_smarts()) do fs[n] = true end
for _, e in ipairs(E.list()) do own[e.smart] = true end
assert(fs.agr_smart_terrain_2_2 and #E.foreign_smarts() > 70, "other zones' smarts")
for n in pairs(own) do assert(not fs[n], "own smart is not foreign: " .. n) end
assert(fs.esc_smart_terrain_6_8 and fs.esc_smart_terrain_6_6 and not fs.esc_smart_terrain_7_11, "removed encounters")
-- этап 7: бесплатный энкаунтер Кордона (Ферма) — повторяемый, для «всё зачищено» не нужен
assert(E.is_free(E.get("farm")) and not E.is_free(E.get("atp")) and not E.is_free(nil))
for _, enc in ipairs(E.list()) do
	if not E.is_free(enc) then E.write_status(enc.group, "cleared") end
end
assert(E.status("farm") ~= "cleared" and E.all_cleared(), "all cleared without the free one")
assert(E.write_status("farm", "cleared") and not E.is_done("farm") and E.is_done("atp"), "free - never done")
for _, enc in ipairs(E.list()) do E.write_status(enc.group, "not_cleared") end
gs.zch.hideout = { workbench_done = true }; gs.zch.hideout_portal = { x = 1 }
local ok2, err2 = E.set_zone("no_such_zone"); assert(not ok2 and err2 == "unknown zone")
assert(E.set_zone("garbage") and gs.zch.zone == "garbage" and log_has("zone: cordon -> garbage"))
assert(gs.zch.hideout == nil and gs.zch.hideout_portal == nil, "new zone - new hideout")
assert(gs.zch.past_hideouts.cordon.hideout.workbench_done, "cordon hideout archived")
assert(E.zone_name() == "garbage" and E.zone_tier() == 2 and E.next_zone() == "agroprom")
assert(E.hideout().smart == "gar_smart_terrain_6_3" and E.hideout().trader == "zch_hideout_trader_gar")
assert(E.hideout().center and E.hideout().trader_point.lvid == 254161 and E.hideout().portal.lvid == 247680, "garbage hideout - flea market")
local squads, lairs = 0, 0
for _, enc in ipairs(E.list()) do
	assert(enc.group:find("^gar_"), "garbage groups are prefixed: " .. enc.group)
	if E.is_lair(enc) then lairs = lairs + 1 else squads = squads + 1; assert(enc.faction == "bandit" or enc.faction == "killer") end
end
assert(squads == 3 and lairs == 2, "3 squads + 2 lairs, got " .. squads .. "+" .. lairs)
for _, e in ipairs(E.errors()) do assert(not e:find("gar_"), e) end
assert(not E.get("atp"), "cordon encounters are not in the garbage zone")
assert(E.set_zone("garbage"), "same zone - nothing to do")
-- зона 3 (этап 5): Агропром — T2, хайдаут в тупике тоннеля, военные и бандиты, снорки и кровососы
assert(E.zone_tier_of("agroprom") == 2 and E.zone_tier_of("no_such_zone") == nil)
local ag = E.groups_of("agroprom")
assert(#ag == 4 and ag[1] == "agr_factory", "agroprom groups by [encounters]")
assert(#E.groups_of("no_such_zone") == 0)
local ah = E.hideout_of("agroprom")
assert(ah.smart == "agr_smart_terrain_6_4" and ah.trader == "zch_hideout_trader_agr" and ah.anchor == nil and ah.center)
-- статус энкаунтера другой зоны: set_status его не знает, write_status пишет
assert(not E.set_status("agr_nii", "cleared") and E.write_status("agr_nii", "cleared") and E.status("agr_nii") == "cleared")
assert(not E.write_status("agr_nii", "bogus"))
E.write_status("agr_nii", "not_cleared")
assert(E.set_zone("agroprom") and E.zone_name() == "agroprom" and E.next_zone() == "darkvalley")
local asq, alr = 0, 0
for _, enc in ipairs(E.list()) do
	assert(enc.group:find("^agr_"), "agroprom groups are prefixed: " .. enc.group)
	if E.is_lair(enc) then alr = alr + 1 else asq = asq + 1; assert(enc.faction == "bandit" or enc.faction == "army") end
end
assert(asq == 2 and alr == 2, "2 squads + 2 lairs, got " .. asq .. "+" .. alr)
for _, e in ipairs(E.errors()) do assert(not e:find("agr_"), e) end
assert(E.hideout().trader_point.lvid == 408658 and E.hideout().portal.lvid == 407169, "agroprom hideout - the tunnel")
-- зона 4 (этап 5): Тёмная долина — T2 (командиры с T3), хайдаут в сарае фермы, бандиты и наёмники,
-- псевдособаки и зомби с контролёром
assert(E.zone_tier_of("darkvalley") == 2)
local vh = E.hideout_of("darkvalley")
assert(vh.smart == "val_smart_terrain_4_0" and vh.trader == "zch_hideout_trader_val"
	and vh.trader_squad == "zch_hideout_trader_val_squad" and vh.trader_point.lvid == 58712 and vh.center and vh.anchor == nil)
local vg = E.groups_of("darkvalley")
assert(#vg == 4 and vg[1] == "val_base", "darkvalley groups by [encounters] (sorted, as the engine)")
assert(E.set_zone("darkvalley") and E.zone_name() == "darkvalley" and E.next_zone() == "bar")
local vsq, vlr, top = 0, 0, 0
for _, enc in ipairs(E.list()) do
	assert(enc.group:find("^val_"), "darkvalley groups are prefixed: " .. enc.group)
	if E.is_lair(enc) then vlr = vlr + 1 else vsq = vsq + 1; assert(enc.faction == "bandit" or enc.faction == "killer") end
	top = math.max(top, enc.difficulty or 0)
end
assert(vsq == 2 and vlr == 2 and top == 5, "2 squads + 2 lairs, up to 5 stars, got " .. vsq .. "+" .. vlr)
for _, e in ipairs(E.errors()) do assert(not e:find("val_"), e) end
-- зона 5 (этап 5): Бар — T3, малая (3 отряда Долга + 2 логова), хайдаут во дворе у бара (точки автора)
assert(E.zone_tier_of("bar") == 3)
local bh = E.hideout_of("bar")
assert(bh.smart == "bar_visitors" and bh.anchor == nil and bh.center and bh.trader_point.lvid == 36447
	and bh.workbench_point.lvid == 36100 and bh.portal.lvid == 36436 and bh.trader == "zch_hideout_trader_bar"
	and bh.trader_squad == "zch_hideout_trader_bar_squad")
assert(E.set_zone("bar") and E.zone_name() == "bar" and E.zone_tier() == 3 and E.next_zone() == "yantar")
local bsq, blr = 0, 0
for _, enc in ipairs(E.list()) do
	assert(enc.group:find("^bar_"), "bar groups are prefixed: " .. enc.group)
	if E.is_lair(enc) then blr = blr + 1 else bsq = bsq + 1; assert(enc.faction == "dolg") end
end
assert(bsq == 2 and blr == 2, "2 squads + 2 lairs, got " .. bsq .. "+" .. blr)
for _, e in ipairs(E.errors()) do assert(not e:find("bar_"), e) end
-- Дикая территория убрана (2026-12-30): в порядке зон её нет, но сохранённый там забег грузится и едет на Янтарь
assert(E.set_zone("rostok") and E.current_zone() == "rostok" and E.is_closed_zone() and E.next_zone() == "yantar")
assert(E.hideout().trader == "zch_hideout_trader_ros" and E.zone_tier() == 3 and #E.list() == 0 and #E.errors() == 0)
assert(E.undo_zone("bar") and E.current_zone() == "bar" and not E.is_closed_zone())
local rem = {}; for _, n in ipairs(E.foreign_smarts()) do rem[n] = true end
assert(rem.ros_smart_stalker_killers1 and rem.ros_smart_snork1, "markers of the closed zone are cleaned")
-- зона 7 (этап 5): Янтарь — T3 (командиры с T4), хайдаут у костра Лагеря учёных, наёмники и Монолит
assert(E.zone_tier_of("yantar") == 3)
local yh = E.hideout_of("yantar")
assert(yh.smart == "yan_smart_terrain_5_5" and yh.anchor == nil and yh.trader == "zch_hideout_trader_yan"
	and yh.trader_squad == "zch_hideout_trader_yan_squad")
assert(E.set_zone("yantar") and E.zone_name() == "yantar" and E.next_zone() == "military")
local ysq, ylr = 0, 0
for _, enc in ipairs(E.list()) do
	assert(enc.group:find("^yan_"), "yantar groups are prefixed: " .. enc.group)
	if E.is_lair(enc) then ylr = ylr + 1 else ysq = ysq + 1; assert(enc.faction == "killer" or enc.faction == "monolith") end
end
assert(ysq == 3 and ylr == 2, "3 squads + 2 lairs, got " .. ysq .. "+" .. ylr)
for _, e in ipairs(E.errors()) do assert(not e:find("yan_"), e) end
-- оборона блокпоста (2026-12-30): своя метка у точки высадки, своё название; в другой зоне метка убирается
do
	local gate = E.get("yan_gate")
	assert(E.is_defense(gate) and gate.wave_total == 3 and #gate.npcs == 15 and gate.own_mark)
	assert(#gate.sides.road.cover >= 6 and #gate.sides.road.spawn >= 6, "a point for every man of a wave")
	local made, gone_id, old = {}, nil, { level = level, create = alife_create, obj = alife_object, rel = alife_release, game = game }
	level = setmetatable({ name = function() return "l08_yantar" end }, { __index = old.level })
	alife_create = function(sec, pos, lvid, gvid) made[4242] = { id = 4242, section_name = function() return sec end, lvid = lvid }; return made[4242] end
	alife_object = function(id) return made[id] end
	alife_release = function(se) made[se.id] = nil; gone_id = se.id end
	game = { translate_string = function(id) return id == "st_zch_enc_yan_gate_title" and "Gate" or id end }
	assert(E.smart_id(gate) == nil and #E.update_marks() == 0 and E.smart_id(gate) == 4242 and made[4242].lvid == 150168)
	E.update_marks(); assert(E.title(gate) == "Gate")
	-- портал передвинули — метка переезжает
	made[4242].position = { x = gate.entries[1].x + 1, z = gate.entries[1].z }; assert(#E.update_marks() == 0)
	made[4242].position.x = gate.entries[1].x + 30; local moved = E.update_marks()
	assert(#moved == 1 and moved[1].id == 4242); E.drop_mark("yan_gate"); assert(#E.update_marks() == 0 and E.smart_id(gate) == 4242)
	E.set_zone("military"); local gone = E.update_marks()
	assert(#gone == 1 and gone[1].id == 4242); E.drop_mark(gone[1].group); assert(gone_id == 4242 and #E.update_marks() == 0)
	E.set_zone("yantar")
	local cp = E.get("yan_checkpoint")
	assert(E.is_defense(cp) and cp.wave_total == 3 and #cp.npcs == 15 and not cp.own_mark)
	assert(#cp.sides.east.cover >= 6 and #cp.sides.east.spawn >= 6, "a point for every man of a wave")
	level, alife_create, alife_object, alife_release, game = old.level, old.create, old.obj, old.rel, old.game
end
-- зона 8 (этап 5): Армейские склады — T4 (командиры с T5), центр хайдаута — смарт Кривой балки
assert(E.zone_tier_of("military") == 4)
local mh = E.hideout_of("military")
assert(mh.smart == "mil_smart_terrain_4_5" and mh.anchor == "smart" and mh.trader == "zch_hideout_trader_mil"
	and mh.trader_squad == "zch_hideout_trader_mil_squad")
assert(E.set_zone("military") and E.zone_name() == "military" and E.zone_tier() == 4 and E.next_zone() == "red_forest")
local msq, mlr = 0, 0
for _, enc in ipairs(E.list()) do
	assert(enc.group:find("^mil_"), "military groups are prefixed: " .. enc.group)
	if E.is_lair(enc) then mlr = mlr + 1 else msq = msq + 1; assert(enc.faction == "freedom" or enc.faction == "army") end
end
assert(msq == 2 and mlr == 2, "2 squads + 2 lairs, got " .. msq .. "+" .. mlr)
for _, e in ipairs(E.errors()) do assert(not e:find("mil_"), e) end
-- база Свободы: отряды, у каждого, кроме ворот, один командир
do
	local base, squads, boss, guns = E.get("mil_freedom"), {}, {}, {}
	assert(base.squads and base.garrison and #base.npcs == 22 and #base.flank > 10)
	for _, npc in ipairs(base.npcs) do
		local g = npc.post.group
		squads[g] = (squads[g] or 0) + 1
		boss[g] = (boss[g] or 0) + (npc.role == "commander" and 1 or 0)
		guns[g .. npc.role] = (guns[g .. npc.role] or 0) + 1
	end
	assert(squads.roadblock == 2 and boss.roadblock == 0 and boss.barrack_w == 1 and boss.staff == 1 and boss.barrack_e == 1)
	for _, g in ipairs({ "barrack_w", "staff", "barrack_e" }) do assert(guns[g .. "sniper"] == 1 and guns[g .. "mg"] == 1, g) end
	local road = E.get("mil_road")
	assert(E.is_defense(road) and road.wave_total == 3 and #road.npcs == 18 and road.own_mark and #road.sides.north.spawn >= 4 and #road.sides.south.spawn >= 4)
end
-- зона 9 (этап 5): Рыжий лес — T4, хайдаут у костра Казарм в шахте, военные и Монолит
assert(E.zone_tier_of("red_forest") == 4)
local rfh = E.hideout_of("red_forest")
assert(rfh.smart == "red_smart_terrain_3_2" and rfh.anchor == nil and rfh.trader == "zch_hideout_trader_red"
	and rfh.trader_squad == "zch_hideout_trader_red_squad")
assert(E.set_zone("red_forest") and E.zone_name() == "red_forest" and E.next_zone() == "radar")
local rfs, rfl = 0, 0
for _, enc in ipairs(E.list()) do
	assert(enc.group:find("^red_"), "red forest groups are prefixed: " .. enc.group)
	if E.is_lair(enc) then rfl = rfl + 1 else rfs = rfs + 1; assert(enc.faction == "army" or enc.faction == "monolith") end
end
assert(rfs == 2 and rfl == 2, "2 squads + 2 lairs, got " .. rfs .. "+" .. rfl)
for _, e in ipairs(E.errors()) do assert(not e:find("red_"), e) end
do
	local bridge, tunnel = E.get("red_bridgehead"), E.get("red_tunnel")
	assert(E.is_defense(bridge) and bridge.wave_total == 3 and #bridge.npcs == 18 and bridge.own_mark)
	assert(#bridge.sides.road.spawn >= 7 and #bridge.sides.road.cover >= 7, "a point for every man of a wave")
	assert(bridge.entries[1].lvid == bridge.hold and tunnel.entries[1].lvid == 8135 and tunnel.back.lvid == 8135, "the author's point")
end
-- зона 10 (этап 5): Радар — T5, центр хайдаута — смарт Брошенного танка, только Монолит
assert(E.zone_tier_of("radar") == 5)
local rh = E.hideout_of("radar")
assert(rh.smart == "rad_valley" and rh.anchor == "smart" and rh.trader == "zch_hideout_trader_rad"
	and rh.trader_squad == "zch_hideout_trader_rad_squad")
assert(E.set_zone("radar") and E.zone_name() == "radar" and E.zone_tier() == 5 and E.next_zone() == "pripyat")
local rds, rdl = 0, 0
for _, enc in ipairs(E.list()) do
	assert(enc.group:find("^rad_"), "radar groups are prefixed: " .. enc.group)
	if E.is_lair(enc) then rdl = rdl + 1 else rds = rds + 1; assert(enc.faction == "monolith") end
end
assert(rds == 3 and rdl == 2, "3 squads + 2 lairs, got " .. rds .. "+" .. rdl)
do
	local hold, tunnel, slabs = E.get("rad_scorcher_hold"), E.get("rad_x10"), E.get("rad_slabs_hold")
	for _, enc in ipairs({ hold, slabs }) do
		assert(E.is_defense(enc) and enc.wave_total == 3 and enc.own_mark and enc.entries[1].lvid == enc.hold)
		local men = {}
		for _, npc in ipairs(enc.npcs) do
			local k = npc.side .. npc.wave
			men[k] = (men[k] or 0) + 1
			assert(men[k] <= #enc.sides[npc.side].spawn and men[k] <= #enc.sides[npc.side].cover, "a point for every man: " .. k)
		end
	end
	-- на смартах прежних боёв метки убираются, на смарте обычного боя (X-10) — нет
	local foreign = {}
	for _, smart in ipairs(E.foreign_smarts()) do foreign[smart] = true end
	assert(foreign[hold.smart] and foreign[slabs.smart] and not foreign[tunnel.smart])
	assert(tunnel.garrison and tunnel.squads and #tunnel.npcs == 11)
	assert(tunnel.entries[1].lvid == 37955 and slabs.entries[1].lvid == 86742, "the author's points")
end
for _, e in ipairs(E.errors()) do assert(not e:find("rad_"), e) end
-- зона 11 (этап 5, последняя): Припять — T5, хайдаут у костра Прачечной, Грех и Монолит
assert(E.zone_tier_of("pripyat") == 5)
local ph = E.hideout_of("pripyat")
assert(ph.smart == "pri_a16" and ph.anchor == nil and ph.trader == "zch_hideout_trader_pri"
	and ph.trader_squad == "zch_hideout_trader_pri_squad")
assert(E.set_zone("pripyat") and E.zone_name() == "pripyat" and E.zone_tier() == 5 and E.next_zone() == nil)
local pps, ppl = 0, 0
for _, enc in ipairs(E.list()) do
	assert(enc.group:find("^pri_"), "pripyat groups are prefixed: " .. enc.group)
	if E.is_lair(enc) then ppl = ppl + 1 else pps = pps + 1; assert(enc.faction == "greh" or enc.faction == "monolith") end
end
assert(pps == 6 and ppl == 2, "6 squads + 2 lairs, got " .. pps .. "+" .. ppl)
for _, e in ipairs(E.errors()) do assert(not e:find("pri_"), e) end
assert(E.undo_zone("radar") and E.current_zone() == "radar")
assert(E.undo_zone("red_forest") and E.current_zone() == "red_forest")
assert(E.undo_zone("military") and E.current_zone() == "military")
assert(E.undo_zone("yantar") and E.current_zone() == "yantar")
assert(E.undo_zone("bar") and E.current_zone() == "bar")
assert(E.undo_zone("darkvalley") and E.current_zone() == "darkvalley")
assert(E.undo_zone("agroprom") and E.current_zone() == "agroprom")
-- точки из меню F8 (zch_spots.txt) важнее конфига: хайдаут и энкаунтер
local P1 = { x = 240, y = 2, z = 60, level = "l03_agroprom" }
spot_lines = { { "agroprom_hideout", "portal", P1 }, { "agroprom_hideout", "trader", P1 }, { "agr_nii", "entry", P1 }, { "agr_nii", "back", P1 } }
E.reset_cache()
assert(E.hideout().portal == P1 and E.hideout().trader_point == P1 and E.hideout_of("agroprom").portal == P1)
assert(E.hideout_of("cordon").portal.level == "l01_escape", "other zones keep their config")
assert(#E.get("agr_nii").entries == 1 and E.get("agr_nii").entries[1] == P1 and E.get("agr_nii").back == P1)
assert(#E.get("agr_lair_fork").entries == 0, "auto entries untouched")
-- последняя строка важнее; точки из старых сейвов больше не действуют (автор 2026-12-31: точка живёт в одном месте)
local F1, F2 = { x = 245, y = 0, z = 60, level = "l03_agroprom" }, { x = 246, y = 0, z = 60, level = "l03_agroprom" }
spot_lines = { { "agroprom_hideout", "portal", F1 }, { "agroprom_hideout", "portal", F2 },
	{ "agroprom_hideout", "trader", F1 }, { "agr_nii", "entry", F1 }, { "agr_nii", "back", F2 },
	{ "agr_lair_fork", "box", F1 } }
E.reset_cache()
assert(E.hideout().portal.x == 246 and E.hideout().trader_point.x == 245, "hideout points from the file, last wins")
local nii = E.get("agr_nii")
assert(nii.entries[1].x == 245 and nii.entries[1].exact and nii.back.x == 246, "encounter points from the file, exact")
assert(#E.get("agr_lair_fork").entries == 0, "other kinds ignored")
gs.zch.points = { hideout = { agroprom = { portal = P1 } } }
assert(E.hideout().portal.x == 246, "points in an old save are ignored")
gs.zch.points = nil
-- точка F8 от прежнего хайдаута (Завод, 235 м от тоннеля) не действует
spot_lines = { { "agroprom_hideout", "portal", { x = 19.1, y = 0, z = 9.9, level = "l03_agroprom" } } }
zch_points.reset_file_cache(); assert(E.hideout().portal.lvid == 407169, "a point of the old hideout place is ignored")
spot_lines = {}; E.reset_cache()
assert(E.undo_zone("garbage") and E.current_zone() == "garbage")
-- откат сорвавшегося переезда: зона и хайдаут — как были
assert(E.undo_zone("cordon") and E.current_zone() == "cordon" and gs.zch.hideout.workbench_done and E.get("atp"))
assert(not E.undo_zone("cordon"), "nothing archived any more")
-- точки верстака из конфига (выбраны автором в игре)
assert(E.hideout().workbench == "placeable_workshop" and E.hideout().workbench_point.level == "l01_escape")
assert(E.hideout_of("garbage").workbench_point.level == "l02_garbage")
-- места большого боя: у каждого бойца АТП своё; из F8 (zch_spots.txt) — важнее конфига, группа прежняя
E.set_zone("cordon"); spot_lines = {}; zch_points.reset_file_cache(); E.reset_cache()
gs.zch.points = nil
local seen = {}
for i, npc in ipairs(E.get("atp").npcs) do
	assert(npc.index == i and npc.post and not seen[npc.post.lvid], "post " .. i); seen[npc.post.lvid] = true
end
assert(E.get("atp").garrison and not E.get("lair_dogs").garrison)
assert(#E.get("atp").flank == 9 and E.get("atp").npcs[1].fall.lvid == 439452 and E.get("atp").npcs[1].fall.look == 165)
assert(not E.get("atp").npcs[3].fall and #E.get("checkpoint").flank == 9)
local places = {}
for i, npc in ipairs(E.get("atp").npcs) do
	for _, place in ipairs({ npc.post, npc.fall or false, npc.alt or false }) do
		assert(not place or not places[place.lvid], "place used twice, npc " .. i); if place then places[place.lvid] = true end
	end
	assert((npc.grenade == true) == (i == 3 or i == 9) and (npc.alt ~= nil) == (i <= 8), "npc " .. i)
end
assert(E.parse_post("north, 12, -45").look == -45 and not E.parse_post("north, x, 1") and not E.parse_post("12, 45"))
spot_lines = { { "atp", "post_3", { x = 1, y = 2, z = 3, yaw = math.pi / 2, lvid = 77, gvid = 1, level = "l01_escape" } } }
zch_points.reset_file_cache(); E.reset_cache()
local moved = E.get("atp").npcs[3].post
assert(moved.lvid == 77 and moved.look == 90 and moved.group == "north", "F8 post")
-- у каждого большого боя свои места, без повторов; у каждой группы есть название для F8 (eng)
spot_lines = {}; zch_points.reset_file_cache(); E.reset_cache()
local eng = assert(io.open(SCRIPTS .. "/../configs/text/eng/st_zch.xml")):read("*a")
for _, zone in ipairs({ "bar", "yantar", "military", "red_forest", "radar", "pripyat", "darkvalley", "agroprom", "garbage", "cordon" }) do
	E.set_zone(zone); E.reset_cache()
	assert(#E.errors() == 0, E.errors()[1])
	for _, enc in ipairs(E.list()) do
		local used = {}
		assert((enc.garrison == true or E.is_defense(enc)) == (enc.flank ~= nil and #enc.flank >= (enc.garrison and 9 or 5)), enc.group .. ": every big fight has ways round")
		for _, lvid in ipairs(enc.flank or {}) do
			assert(not used[lvid], enc.group .. " flank " .. lvid); used[lvid] = true
		end
		for _, npc in ipairs(enc.garrison and enc.npcs or {}) do
			assert(npc.post and not used[npc.post.lvid], enc.group .. " post " .. npc.index); used[npc.post.lvid] = true
			assert(eng:find('"st_zch_post_' .. npc.post.group .. '"', 1, true), npc.post.group)
		end
	end
end
assert(E.get("checkpoint").garrison and E.get("checkpoint").commander)
print("ALL OK")
