-- Тест zch_challenges (этап 3): выбор, проверки в бою, итог и награда. Запуск: lua5.1 tests/zch_challenges_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local CONFIGS = ROOT .. "/mod/gamedata/configs"

function ini_file(path)
	local secs, cur = {}, nil
	for line in io.lines(CONFIGS .. "/" .. path:gsub("\\", "/")) do
		line = line:gsub(";.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local s = line:match("^%[([^%]]+)%]")
		if s then cur = s; secs[s] = {}
		elseif cur and line ~= "" then local k, v = line:match("^([^=]-)%s*=%s*(.*)$"); if v and not v:find('"') then v = v:gsub("%s", "") end -- пробелы выкидывает и движок
			; if k then secs[cur][k] = v end end
	end
	return { r_string_ex = function(_, s, k) local v = secs[s] and secs[s][k]; if v ~= "" then return v end end }
end
local KINDS = { wpn_pm = "w_pistol", wpn_mp5 = "w_smg", wpn_knife = "w_melee", medkit = "i_medical", bandage = "i_medical",
	bread = "i_food" }
ini_sys = { r_string_ex = function(_, s, k) if k == "kind" then return KINDS[s] end if k == "inv_name" then return "name_" .. s end end }
game = { translate_string = function(id) return id end }
local logged, news = {}, {}
local state = {}
zch_main = { state = function() return state end, log = function(f, ...) logged[#logged + 1] = string.format(f, ...) end }
local hp = 50
zch_mcm = { get = function(k) if k == "challenge_min_hp" then return hp end end }
local fight
zch_fight = { current = function() return fight end, on_cleared = function() end }
local stats_ch = {}
zch_stats = { on_challenges = function(d, t) stats_ch[#stats_ch + 1] = { d, t } end }
local tier = 1
zch_encounters = { zone_tier = function() return tier end }
zch_portal = { on_enter = function() end }
local money, given = 0, {}
db = { actor = { give_money = function(_, n) money = money + n end, id = function() return 0 end,
	give_game_news = function(_, title, text) news[#news + 1] = text end } }
function alife_create_item(sec) given[#given + 1] = sec end
local now = 0
function time_global() return now end
function RegisterScriptCallback() end

local C = setmetatable({}, { __index = _G }); zch_challenges = C
setfenv(assert(loadfile(SCRIPTS .. "/zch_challenges.script")), C)()

local function new_fight(group, n)
	fight = { group = group, npcs = {} }
	for i = 1, n do fight.npcs[100 + i] = { alive = true } end
end
local function kill(id, bone, wpn, melee)
	if bone then C.on_actor_hit(id, bone, wpn, melee) end
	C.on_enemy_death(id, bone ~= nil)
end
local HEAD, BODY = 15, 12

-- 1. все челленджи активны, выбора нет; строка окна и описание
assert(C.toggle == nil and C.picks == nil, "no picking any more")
assert(C.label("headshots", { difficulty = 2 }) == "st_zch_ch_headshots +800", C.label("headshots", { difficulty = 2 }))
assert(C.label("knife", { difficulty = 1 }) == "st_zch_ch_knife +750")
assert(C.desc("knife") == "st_zch_ch_knife_desc")
assert(C.name("min_hp") == "st_zch_ch_min_hp", "format leaves text without %s as is")
assert(C.begin("all", 1) == #C.config().list and C.current().result.clutch == "active", "begin: all of the list")
C.drop("test")

-- 2. в голову + пистолет: всё в голову из ПМ -> оба выполнены; награда при возврате
assert(C.begin("atp", 2, { "headshots", "pistol" }) == 2)
C.on_item_use("medkit")                       -- боя ещё нет: не считается
new_fight("atp", 3)
kill(101, HEAD, "wpn_pm"); kill(102, HEAD, "wpn_pm")
kill(103)                                     -- убит не игроком: не считается
assert(C.current().actor_kills == 2)
local out = C.on_cleared("atp")
assert(#out.done == 2 and #out.failed == 0)
fight.cleared = true
local m, item = C.pay(function(n) return n == 100 and 99 or 1 end)   -- предмет не выпал
assert(m == (400 + 300) * 2 and item == nil and money == 1400 and C.current() == nil)
assert(#stats_ch == 1 and stats_ch[1][1] == 2 and stats_ch[1][2] == 2, "stats: 2 of 2 challenges")

-- 3. провал сразу: тело / не пистолет; сообщение один раз
money, news = 0, {}
C.begin("farm", 1, { "headshots", "pistol" }); new_fight("farm", 2)
kill(101, BODY, "wpn_mp5")
assert(C.current().result.headshots == "failed" and C.current().result.pistol == "failed" and #news == 0, "no fail message")
kill(102, BODY, "wpn_mp5")
assert(#news == 0)
C.on_cleared("farm"); fight.cleared = true
assert(C.pay() == 0 and money == 0, "nothing done - no reward")

-- 4. нож, без медицины, HP не ниже, без тревоги, клатч
C.begin("x", 1, { "knife", "no_meds" }); new_fight("x", 1)
C.on_item_use("bread")                         -- еда — можно
kill(101, BODY, "wpn_knife", true)
C.on_cleared("x")
assert(C.current().result.knife == "done" and C.current().result.no_meds == "done")
fight.cleared = true; C.pay(function() return 1 end)   -- предмет выпал: первый из списка
assert(given[1] == C.config().items[1][1])

C.begin("x", 1, { "no_meds", "min_hp" }); new_fight("x", 1)
C.on_health(0.6); assert(C.current().result.min_hp == "active")
C.on_health(0.4); assert(C.current().result.min_hp == "failed")
C.on_item_use("bandage"); assert(C.current().result.no_meds == "failed")

C.begin("x", 1, { "silent", "clutch" }); new_fight("x", 4)
kill(101, HEAD, "wpn_pm")                      -- удар до тревоги
assert(C.current().result.silent == "done")
fight.contact = true
now = 0; kill(102, BODY, "wpn_mp5"); now = 6000; kill(103, BODY, "wpn_mp5")
assert(C.current().result.clutch == "done", "3 kills within 10 s (0, 0, 6)")

C.begin("y", 1, { "silent", "clutch" }); new_fight("y", 3); fight.contact = true
now = 0; kill(101, BODY, "wpn_mp5")
assert(C.current().result.silent == "failed", "alarm before the first kill")
now = 20000; kill(102, BODY, "wpn_mp5"); now = 40000; kill(103, BODY, "wpn_mp5")
C.on_cleared("y"); assert(C.current().result.clutch == "failed", "kills too far apart")

C.begin("z", 1, { "silent" }); new_fight("z", 2)
kill(101)                                      -- первое убийство не игроком
assert(C.current().result.silent == "failed")

-- задел игрок, добил не он — не убийство игрока
C.begin("w", 1, { "headshots" }); new_fight("w", 1)
C.on_actor_hit(101, BODY, "wpn_mp5"); C.on_enemy_death(101, false)
C.on_cleared("w")
assert(C.current().actor_kills == 0 and C.current().result.headshots == "failed", "no own kills")

-- 5. сброс (смерть) и пустой список
C.drop("death"); assert(C.current() == nil)
assert(C.begin("atp", 1, {}) == 0 and C.current() == nil)
-- 6. чужой бой не проверяется
C.begin("atp", 1, { "no_meds" }); new_fight("farm", 1)
C.on_item_use("medkit"); assert(C.current().result.no_meds == "active")
-- приз — по тиру зоны; простых аптечек и бинтов нет нигде
for t = 1, 5 do
	assert(#C.config().items[t] > 3, t)
	for _, s in ipairs(C.config().items[t]) do assert(s ~= "medkit" and s ~= "bandage", t .. s) end
end
tier = 5; assert(C.begin("top", 5, { "headshots" }) == 1); new_fight("top", 1); kill(101, HEAD, "wpn_pm"); C.on_cleared("top")
local _, top = C.pay(function() return 1 end); assert(top == C.config().items[5][1], tostring(top))
print("ALL OK")
