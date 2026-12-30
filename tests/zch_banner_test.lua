-- zch_banner: «Волна N из M» сверху экрана весь бой логова. Запуск: lua5.1 tests/zch_banner_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
game = { translate_string = function(id) return id == "st_zch_lair_wave_hud" and "Wave %d of %d" or id == "st_zch_lair_wave_next" and "Wave %d of %d in %d" or id end }
local added, removed = 0, 0
local texts = {}
function get_hud() return { AddDialogToRender = function() added = added + 1 end,
	RemoveDialogToRender = function() removed = removed + 1 end } end
function CScriptXmlInit() return { ParseFile = function() end,
	InitTextWnd = function() return { SetText = function(_, t) texts[#texts + 1] = t end } end } end
-- class "X" (Base): минимальная замена luabind
function class(name)
	return function(_)
		local cls = {}; cls.__index = cls
		setmetatable(cls, { __call = function(c, ...) local o = setmetatable({}, c); o:__init(...); return o end })
		_G[name] = cls
	end
end
function super() end
CUIScriptWnd = {}
local clock, hud_shown, active, fight = 0, true, true, nil
function time_global() return clock end
function main_hud_shown() return hud_shown end
zch_main = { is_active = function() return active end, log = function() end }
zch_fight = { current = function() return fight end }
local cb = {}
function RegisterScriptCallback(n, f) cb[n] = f end
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_banner.script")), env)()
env.on_game_start()
local function tick() clock = clock + 1000; cb.actor_on_update() end

-- текст: только бой логова, не зачищен
assert(env.text_for(nil) == nil)
assert(env.text_for({ lair = false, wave = 1, waves = { 1 } }) == nil, "squad fight - no banner")
assert(env.text_for({ lair = true, wave = 2, waves = { 1, 2, 3 } }) == "Wave 2 of 3")
assert(env.text_for({ lair = true, cleared = true, wave = 3, waves = { 1, 2, 3 } }) == nil)
assert(env.text_for({ lair = true, wave = 1, wave_due = true, wave_wait = 11.5, waves = { 1, 2, 3 } }) == "Wave 2 of 3 in 12")

zch_defense = { banner = function() return "hold" end }
assert(env.text_for({ defense = true }) == "hold")

-- держится весь бой, меняется с волной, текст не перерисовывается зря
fight = { lair = true, wave = 1, waves = { 1, 2, 3 } }
tick(); tick()
assert(added == 1 and #texts == 1 and texts[1] == "Wave 1 of 3", "shown once")
fight.wave = 2; tick()
assert(added == 1 and texts[#texts] == "Wave 2 of 3", "same window, new text")
-- КПК / инвентарь: спрятана, потом снова видна
hud_shown = false; tick(); assert(removed == 1)
hud_shown = true; tick(); assert(added == 2 and texts[#texts] == "Wave 2 of 3")
-- зачищено — пропала
fight.cleared = true; tick(); assert(removed == 2)
tick(); assert(removed == 2, "removed once")
-- выход из игры
fight.cleared = false; tick(); cb.actor_on_net_destroy(); assert(removed == 3)
print("ALL OK")
