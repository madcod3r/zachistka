-- Тест zch_services (этап 7): цены запуска и лечения, оплата, диалог торговца; бесплатный энкаунтер в
-- данных зон. Запуск: lua5.1 tests/zch_services_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local CONFIGS = ROOT .. "/mod/gamedata/configs"

local function read_ini(path)
	local secs, order, cur = {}, {}, nil
	for line in io.lines(path) do
		line = line:gsub(";.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local s = line:match("^%[([^%]]+)%]")
		if s then
			cur = s:match("^([^:]+)")
			secs[cur] = {}
			order[#order + 1] = cur
		elseif cur and line ~= "" then
			local k, v = line:match("^([^=]-)%s*=%s*(.*)$"); if v and not v:find('"') then v = v:gsub("%s", "") end -- пробелы выкидывает и движок
			
			if k then secs[cur][k] = v end
		end
	end
	return secs, order
end

function ini_file(path)
	local secs = read_ini(CONFIGS .. "/" .. path:gsub("\\", "/"))
	return { r_string_ex = function(_, s, k) local v = secs[s] and secs[s][k]; if v ~= "" then return v end end }
end
game = { translate_string = function(id) return id end }
local logged, spent = {}, 0
local mstate = {}
zch_main = { state = function() return mstate end, is_active = function() return true end, log = function(f, ...) logged[#logged + 1] = string.format(f, ...) end }
local mult = 1
zch_mcm = { get = function(k) if k == "price_services" then return mult end end }
local tier = 1
local free_enc = { group = "farm", difficulty = 1, free = true }
zch_encounters = { zone_tier = function() return tier end, is_free = function(e) return e.free == true end,
	is_lair = function(e) return e.type == "monsters" end, is_defense = function(e) return e.type == "defense" end, get = function(g) return g == "atp" and { group = g, difficulty = 4 } or g == "farm" and free_enc or nil end,
	hideout = function() return { trader = "zch_hideout_trader" } end }
zch_stats = { on_spent = function(n) spent = spent + n end }
local healed, hurt_limbs = 0, false
zch_death = { heal_full = function() healed = healed + 1; return true end, limbs_hurt = function() return hurt_limbs end }
function get_story_object_id(sid) return sid == "zch_hideout_trader" and 77 or nil end
local money = 1000
db = { actor = { health = 1, bleeding = 0, radiation = 0, psy_health = 1,
	money = function() return money end, give_money = function(_, n) money = money + n end, give_game_news = function() end } }

local S = setmetatable({}, { __index = _G }); zch_services = S
setfenv(assert(loadfile(SCRIPTS .. "/zch_services.script")), S)()

-- 1. цены: звёзды x ставка тира, множитель MCM, бесплатный — 0
local atp = { group = "atp", difficulty = 2 }
assert(S.launch_price(atp) == 400 and S.launch_price(free_enc) == 0)
tier = 5; assert(S.launch_price(atp) == 5000 and S.heal_price() == 4000)
tier = 9; assert(S.heal_price() == 4000, "tier clamped to 5")
tier = 1; mult = 0.5; assert(S.launch_price(atp) == 200 and S.heal_price() == 200)
mult = 0; assert(S.launch_price(atp) == 0, "MCM 0 - free")
mult = 1

-- 2. оплата: не хватает — отказ, хватает — списано и в итогах
assert(S.launch_blocked(atp) == nil)
money = 300; assert(S.launch_blocked(atp) == "st_zch_svc_need_money")
assert(S.pay(400, "x") == false and money == 300 and spent == 0)
assert(S.launch_blocked(free_enc) == nil, "free - never blocked")
money = 1000; assert(S.pay(400, "launch atp") == true and money == 600 and spent == 400)
assert(S.pay(0) == true and spent == 400)

-- 2а. награда за зачистку: 1.5 цены запуска; логово, бесплатный и неизвестный — ничего
tier = 5; assert(S.launch_price({ difficulty = 4 }) == 10000 and S.clear_reward({ difficulty = 4 }) == 15000)
assert(S.clear_reward({ difficulty = 4, type = "monsters" }) == 0 and S.clear_reward({ difficulty = 3, free = true, group = "x" }) == 0)
money = 0; assert(S.pay_clear("atp") == 15000 and money == 15000 and S.pay_clear("nope") == 0 and money == 15000)
assert(S.clear_reward({ difficulty = 4, garrison = true }) == 30000, "big fight - double")
assert(S.clear_reward({ difficulty = 4, type = "defense" }) == 37500, "defence pays more than a big fight")
tier = 1
-- 1★ (автор 2026-12-26): платят больше, чем раньше за 2★; бесплатный — один раз за забег; награда растёт со звёздами
assert(S.clear_reward({ difficulty = 1 }) == 720, "more than the old 2 stars (600)")
money = 0; assert(S.pay_clear("farm") == 720 and money == 720 and S.pay_clear("farm") == 0 and money == 720, "free 1 star - once")
for n = 1, 4 do assert(S.pay_stars(n) < S.pay_stars(n + 1), "more stars - more money") end
assert(S.pay_stars(3) == 3 and S.pay_stars(5) == 5)

-- 3. лечение у торговца: диалог только у торговца хайдаута, всегда; цел — «лечить нечего»
local trader = { id = function() return 77 end }
local other = { id = function() return 5 end }
local actor = { id = function() return 0 end }
assert(S.heal_dialog_open(actor, trader) == true and S.heal_not_needed() == true, "healthy - dialog, nothing to heal")
assert(S.heal_can_pay() == false and S.heal_cannot_pay() == false)
db.actor.health = 0.6
assert(S.heal_dialog_open(actor, trader) == true and S.heal_dialog_open(actor, other) == false and S.heal_not_needed() == false)
db.actor.health = 1; hurt_limbs = true
assert(S.heal_dialog_open(trader, actor) == true, "a hurt GAMMA limb - dialog")
game.translate_string = function(id) return id == "st_zch_dlg_heal_0" and "Heal %c[d_orange][$price RU]" or id end
assert(S.heal_ask_text() == "Heal %c[d_orange][" .. S.heal_price() .. " RU]", S.heal_ask_text())
game.translate_string = function(id) return id end
money = 100
assert(S.heal_can_pay() == false and S.heal_cannot_pay() == true)
S.heal_do(actor, trader); assert(healed == 0 and money == 100, "no money - no heal")
money = 1000; spent = 0
assert(S.heal_can_pay() == true)
S.heal_do(actor, trader); assert(healed == 1 and money == 600 and spent == 400)

-- 4. данные зон: бесплатный — ровно один на Кордоне и Свалке, самый простой отряд (не логово); дальше их нет (автор
-- 2026-12-29)
local HAS_FREE = { escape = true, garbage = true }
local checked = 0
for name in io.popen('ls "' .. CONFIGS .. '/zch"'):lines() do
	local zone = name:match("^encounters_(.+)%.ltx$")
	if zone then
		local secs = read_ini(CONFIGS .. "/zch/" .. name)
		local free, min_diff = {}, 9
		for g, keys in pairs(secs) do
			if keys.difficulty then
				if keys.type ~= "monsters" then
					min_diff = math.min(min_diff, tonumber(keys.difficulty))
				end
				if keys.free == "true" then
					free[#free + 1] = g
					assert(keys.type ~= "monsters", zone .. ": free must be a squad, not a lair")
				end
			end
		end
		if not HAS_FREE[zone] then
			assert(#free == 0, zone .. ": no free encounter")
		else
			assert(#free == 1, zone .. ": exactly one free encounter, got " .. #free)
			assert(tonumber(secs[free[1]].difficulty) == min_diff, zone .. ": free is the easiest squad")
		end
		checked = checked + 1
	end
end
assert(checked == 11, "11 zones, got " .. checked)
-- ошибка проверки — «лечить нечего», ровно один ответ доступен всегда
local real = zch_death.limbs_hurt
db.actor.health = 1
zch_death.limbs_hurt = function() error("boom") end
assert(S.heal_state() == "none" and S.heal_not_needed() and not S.heal_can_pay() and not S.heal_cannot_pay())
zch_death.limbs_hurt = real
for _, hp in ipairs({ 1, 0.5 }) do
	for _, m in ipairs({ 0, 100000 }) do
		db.actor.health, money = hp, m
		local n = (S.heal_not_needed() and 1 or 0) + (S.heal_can_pay() and 1 or 0) + (S.heal_cannot_pay() and 1 or 0)
		assert(n == 1, "exactly one trader reply")
	end
end
print("ALL OK")
