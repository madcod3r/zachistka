-- Тест справочника (вкладка КПК «Зачистка»): статьи, списки из конфигов, тексты в обоих языках, вкладка.
-- Запуск: lua5.1 tests/zch_handbook_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local TEXT = ROOT .. "/mod/gamedata/configs/text"

-- строки обоих языков (id -> текст)
local function strings(path)
	local f = assert(io.open(path, "rb")); local s = f:read("*a"); f:close()
	local out = {}
	for id, t in s:gmatch('<string id="([^"]+)">%s*<text>(.-)</text>') do out[id] = t end
	return out
end
local RUS = strings(TEXT .. "/rus/st_zch_handbook.xml")
local ENG = strings(TEXT .. "/eng/st_zch_handbook.xml")
for id in pairs(RUS) do assert(ENG[id], "eng missing " .. id) end
for id in pairs(ENG) do assert(RUS[id], "rus missing " .. id) end

game = { translate_string = function(id) return ENG[id] or id end }
local logged = {}
local active, zone = true, "garbage"
zch_main = { is_active = function() return active end, log = function(f, ...) logged[#logged + 1] = string.format(f, ...) end }
zch_challenges = {
	config = function() return { list = { "headshots", "knife" } } end,
	name = function(id) return "N_" .. id end,
	desc = function(id) return "D_" .. id end,
	reward_money = function(id, stars) return (id == "knife" and 750 or 400) * stars end,
}
zch_modifiers = {
	chance = function(stars) return 15 * stars end,
	config = function() return { list = { { id = "night", money = 300, min_stars = 1, min_tier = 2 }, { id = "night_fog", money = 500, min_stars = 5 } } } end,
	name = function(id) return "M_" .. id end,
	desc = function(id) return "MD_" .. id end,
}
zch_encounters = {
	zones = function() return { { name = "cordon" }, { name = "garbage" } } end,
	current_zone = function() return zone end,
	zone_tier_of = function(z) return z == "cordon" and 1 or 2 end,
}
zch_relocate = { zone_title = function(z) return "Z_" .. z end }
local callbacks = {}
function RegisterScriptCallback(n, f) callbacks[n] = f end

local H = setmetatable({}, { __index = _G }); zch_handbook = H
setfenv(assert(loadfile(SCRIPTS .. "/zch_handbook.script")), H)()

-- 1. каждая статья: заголовок и текст есть в обоих языках; в тексте — настоящие переводы строк
for _, id in ipairs(H.ARTICLES) do
	assert(RUS["st_zch_hb_" .. id] and RUS["st_zch_hb_" .. id .. "_text"], "article " .. id)
	local t = H.text(id)
	assert(t:find("\\n", 1, true) and not t:find("\n", 1, true), "line breaks as two chars \\n only: " .. id)
	assert(not t:find("st_zch_hb_", 1, true), "untranslated id in " .. id .. ": " .. t)
end
assert(RUS.pda_btn_zch and RUS.st_zch_hb_caption)

-- 2. списки из конфигов
local ch = H.text("challenges")
assert(ch:find("N_knife", 1, true) and ch:find("+750 RU per star", 1, true) and ch:find("D_headshots", 1, true), ch)
local md = H.text("modifiers")
assert(md:find("15% per encounter star (75% at 5 stars)", 1, true), md)
assert(md:find("M_night_fog", 1, true) and md:find("5 stars and up only", 1, true) and md:find("+300 RU", 1, true))
assert(md:find("zones of tier T2 and up", 1, true), "night: not in Cordon")
local zn = H.text("zones")
assert(zn:find("1. Z_cordon - T1", 1, true) and zn:find("2. Z_garbage - T2  (you are here)", 1, true), zn)
active = false
assert(not H.text("zones"):find("you are here", 1, true), "no current zone outside the mode")

-- 3. ошибка в данных — статья без списка, лог, без падения
zch_encounters.zones = function() error("boom") end
assert(H.text("zones"):find("zone tier", 1, true) and logged[#logged]:find("boom", 1, true))

-- 4. вкладка: подмена pda.set_active_subdialog на загрузке, чужие вкладки — как были, один раз
local handbook_ui = {}
zch_handbook_ui = { get_ui = function() return handbook_ui end }
pda = { set_active_subdialog = function(s) return "orig:" .. s end }
H.on_game_start()
assert(callbacks.on_game_load)
assert(callbacks.on_game_load() == true and H.patch_pda() == false, "patched once")
assert(pda.set_active_subdialog("eptZch") == handbook_ui and pda.set_active_subdialog("eptLogs") == "orig:eptLogs")
print("ALL OK")
