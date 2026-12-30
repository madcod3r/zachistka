-- Тест zch_chat: реплики врагов строками внизу экрана. Запуск: lua5.1 tests/zch_chat_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local clock, hud, on, rows, cb = 0, true, 0, {}, {}
function time_global() return clock end
function main_hud_shown() return hud end
function RegisterScriptCallback(n, f) cb[n] = f end
function get_hud() return { AddDialogToRender = function() on = on + 1 end, RemoveDialogToRender = function() on = on - 1 end } end
local xml = assert(io.open(ROOT .. "/mod/gamedata/configs/ui/zch_hud.xml")):read("*a")
function CScriptXmlInit() return { ParseFile = function() end, InitTextWnd = function(_, name)
	assert(xml:find("<" .. name .. " ", 1, true), name); return { SetText = function(_, t) rows[name] = t end } end } end
function class(name) return function() local c = {}; c.__index = c
	setmetatable(c, { __call = function(k) local o = setmetatable({}, k); o:__init(); return o end }); _G[name] = c end end
function super() end
CUIScriptWnd = {}
zch_main = { log = function(m, e) error(tostring(e)) end }
local C = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(ROOT .. "/mod/gamedata/scripts/zch_chat.script")), C)(); C.on_game_start()
local function tick(ms) clock = clock + (ms or 250); cb.actor_on_update() end
tick(); assert(on == 0, "nothing to show")
C.add("Boss", "left", 5); tick(); assert(on == 1 and rows.say_4 == "Boss: left" and rows.say_3 == "")
clock = clock + 2000; C.add("Gunner", "fire", 5); tick(); assert(rows.say_3 == "Boss: left" and rows.say_4 == "Gunner: fire")
tick(3000); assert(rows.say_3 == "" and rows.say_4 == "Gunner: fire", "the old one is gone")
hud = false; tick(); assert(on == 0, "hidden with the HUD"); hud = true; tick(); assert(on == 1)
for i = 1, 6 do C.add("A", tostring(i), 5) end; tick(); assert(rows.say_1 == "A: 3" and rows.say_4 == "A: 6", "four lines at most")
tick(6000); assert(on == 0, "all gone"); C.add("A", "x", 5); tick(); cb.actor_on_net_destroy(); assert(on == 0)
print("ALL OK")
