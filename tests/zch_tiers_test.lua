-- Тест zch_tiers (шаг 2.1): разбор configs\zch\tiers.ltx с проверкой секций. Запуск: lua5.1 tests/zch_tiers_test.lua
-- Что все секции реального tiers.ltx есть в сборке GAMMA — проверяет tools/arsenal.py check.
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local CONFIGS = ROOT .. "/mod/gamedata/configs"
local logged = {}
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end

zch_main = { log = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end }
-- как в zch_encounters.FACTIONS
zch_encounters = { FACTIONS = { stalker = true, bandit = true, army = true, dolg = true, freedom = true, csky = true,
	ecolog = true, killer = true, monolith = true, renegade = true, greh = true, isg = true } }

local function ini_from(t)
	return {
		section_exist = function(_, s) return t[s] ~= nil end,
		line_count = function(_, s) return #(t[s] or {}) end,
		r_line_ex = function(_, s, i) local kv = t[s][i + 1]; return true, kv[1], kv[2] end,
	}
end

local function parse_file(path)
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
	return t
end

local fake = nil
function ini_file(path) return ini_from(fake or parse_file(path)) end

-- все секции предметов «есть», кроме перечисленных
local missing = {}
local no_model = {}
ini_sys = { section_exist = function(_, s) return not missing[s] end,
	r_string_ex = function(_, s, k) assert(k == "visual"); return not no_model[s] and "x.ogf" or nil end }

local function load()
	local chunk = assert(loadfile(SCRIPTS .. "/zch_tiers.script"))
	local env = setmetatable({}, { __index = _G })
	setfenv(chunk, env)
	chunk()
	return env
end

-- 1. Реальный конфиг: T1-T5, без ошибок, советские винтовки только с T2, западные и 9x39 — с T3.
local tiers = load()
local order = tiers.tiers()
assert(#order == 5 and order[1] == 1 and order[5] == 5, "tiers 1-5 in config")
assert(#tiers.errors() == 0, "real config has no errors: " .. table.concat(tiers.errors(), "; "))
no_model.wpn_ak105_swamp = true
local t3 = load()
for _, w in ipairs(t3.weapons(3, "rifle")) do assert(w ~= "wpn_ak105_swamp", "a gun without a model is not given") end
assert(#t3.weapons(3, "rifle") == #tiers.weapons(3, "rifle") - 1 and log_has("wpn_ak105_swamp has no visual"))
no_model = {}; logged = {}
assert(#tiers.weapons(1, "pistol") >= 5 and tiers.weapons(1, "pistol")[1] == "wpn_pm")
assert(#tiers.weapons(1, "rifle") == 0, "no assault rifles in T1")
assert(#tiers.weapons(2, "rifle") >= 5)
for _, w in ipairs(tiers.weapons(2, "rifle")) do assert(w:match("^wpn_ak"), "T2 rifles are AK family: " .. w) end
local t3 = {}
for _, w in ipairs(tiers.weapons(3, "rifle")) do t3[w] = true end
assert(t3.wpn_m4a1_siber and t3.wpn_val and not t3.wpn_ak74, "T3 rifles: western and 9x39, no T2 AKs")
assert(#tiers.weapons(3, "sniper") >= 3 and #tiers.weapons(3, "mg") >= 2 and #tiers.helmets(3) >= 3)
assert(#tiers.outfits(3, "bandit") > #tiers.outfits(3, "nobody"), "T3 bandits have own outfits")
-- T4: тяжёлая броня без экзоскелетов, гаусс и экзо — только T5
assert(#tiers.weapons(4, "rifle") >= 5 and #tiers.weapons(4, "sniper") >= 3 and #tiers.weapons(4, "pistol") >= 3)
for n = 1, 4 do
	for _, o in ipairs(tiers.outfits(n, "dolg")) do assert(not o:find("exo") and not o:find("nosorog"), "no exo before T5: " .. o) end
	for _, w in ipairs(tiers.weapons(n, "sniper")) do assert(w ~= "wpn_gauss", "gauss is T5 only") end
end
local t5 = {}
for _, o in ipairs(tiers.outfits(5, "nobody")) do t5[o] = true end
assert(t5.exo_outfit and tiers.helmets(5)[1] == "helm_exo", "T5: exoskeletons")
local gauss = false
for _, w in ipairs(tiers.weapons(5, "sniper")) do gauss = gauss or w == "wpn_gauss" end
assert(gauss and #tiers.weapons(5, "mg") >= 1 and #tiers.weapons(5, "rifle") >= 5, "T5: gauss, MGs, rifles")
assert(#tiers.weapons(6, "rifle") == 0 and #tiers.helmets(6) == 0, "missing tier -> empty")
-- броня: своя фракция + общая
local bandit = tiers.outfits(1, "bandit")
local has_own, has_any = false, false
for _, o in ipairs(bandit) do
	if o == "bandit_novice_outfit" then has_own = true end
	if o == "novice_outfit" then has_any = true end
end
assert(has_own and has_any, "bandit gets own and common outfits")
assert(#tiers.outfits(1, "monolith") == #tiers.outfits(1, "nobody"), "faction without own list -> common only")
assert(tiers.summary(1):match("^T1: .*pistol %d+.*; outfits .*any %d+.*; helmets %d+$"))
assert(tiers.summary(6) == "T6: none")

-- 2. Ошибки: нет секции, повтор, неизвестный ключ и фракция — пропуск с записью в лог.
missing = { wpn_ghost = true }
fake = {
	tier_1 = {
		{ "pistol", "wpn_pm, wpn_ghost, wpn_pm, wpn_pb" },
		{ "laser", "wpn_x" },
		{ "outfit_martians", "novice_outfit" },
		{ "outfit_bandit", "bandit_novice_outfit" },
		{ "helmet", "helm_bandana" },
	},
}
tiers = load()
assert(#tiers.weapons(1, "pistol") == 2 and tiers.weapons(1, "pistol")[2] == "wpn_pb")
local errs = table.concat(tiers.errors(), "\n")
assert(errs:find("tier_1.pistol: no item section wpn_ghost", 1, true))
assert(errs:find("tier_1.pistol: wpn_pm listed twice", 1, true))
assert(errs:find("tier_1.laser: unknown key", 1, true))
assert(errs:find("tier_1.outfit_martians: unknown faction martians", 1, true))
assert(#tiers.errors() == 4)
assert(log_has("! tiers: tier_1.pistol: no item section wpn_ghost"))
assert(#tiers.outfits(1, "bandit") == 1 and #tiers.helmets(1) == 1)

-- 3. Пустой конфиг — одна ошибка, пустые списки.
fake = {}
tiers = load()
assert(#tiers.tiers() == 0 and #tiers.errors() == 1 and tiers.errors()[1]:find("no [tier_N]", 1, true))
assert(#tiers.weapons(1, "pistol") == 0)

-- 4. reload перечитывает конфиг.
fake = { tier_2 = { { "smg", "wpn_mp5" } } }
assert(#tiers.reload().order == 1 and tiers.weapons(2, "smg")[1] == "wpn_mp5")

print("ALL OK")
