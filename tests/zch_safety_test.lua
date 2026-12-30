-- Тест zch_safety и modxml_zch на заглушках движка. Запуск: lua5.1 tests/zch_safety_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end
local printed = {}
function printf(fmt, ...) local s = engine_fmt(fmt, ...); printed[#printed + 1] = s; print(s) end
USE_MARSHAL = true; DEV_DEBUG = false

local cfg = {}
axr_main = { config = { r_value = function(_, s, k, t) local v = cfg[s .. "&" .. k]; if t == 1 then return v == "true" end; return v end,
	w_value = function(_, s, k, v) cfg[s .. "&" .. k] = v end, save = function() end } }
local gs = {}
alife_storage_manager = { get_state = function() return gs end }
local callbacks = {}
function RegisterScriptCallback(name, fn) callbacks[name] = callbacks[name] or {}; table.insert(callbacks[name], fn) end
local function fire(name, ...) for _, fn in ipairs(callbacks[name] or {}) do fn(...) end end
local now = 0
function time_global() return now end
level = { name = function() return "l01_escape" end }

-- выживание GAMMA
local thirst_on, sleep_on = true, true
actor_status_thirst = { toggle_feature = function(v) thirst_on = v end }
actor_status_sleep = { toggle_feature = function(v) sleep_on = v end }
db = { actor = { satiety = 0.3 } }

local function load_mod(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)(); if env.on_game_start then env.on_game_start() end
end
local cmds = {}; function exec_console_cmd(c) cmds[#cmds + 1] = c end
load_mod("zch_main"); load_mod("zch_safety"); load_mod("modxml_zch")

-- режим выключен: выживание и задания как обычно
fire("on_game_load"); fire("actor_on_update")
assert(thirst_on and sleep_on and db.actor.satiety == 0.3)
assert(zch_safety.dialog_allowed() == true)

-- режим включён
zch_main.enable("test")
fire("on_game_load"); now = 1; fire("actor_on_update")
assert(not thirst_on and not sleep_on and db.actor.satiety == 1, "survival off")
assert(zch_safety.dialog_allowed() == false, "tasks hidden")
-- настройки сложности снова включили жажду, голод упал -> через период снова выключено
thirst_on = true; db.actor.satiety = 0.5
now = 2000; fire("actor_on_update"); assert(thirst_on, "throttled")
now = 6000; fire("actor_on_update"); assert(not thirst_on and db.actor.satiety == 1)

-- как в движке: db.actor.satiety при чтении всегда 1, настоящее значение — cast_Actor():conditions():GetSatiety()
local real = 0.2
local cond = { GetSatiety = function() return real end }
db.actor = setmetatable({ cast_Actor = function() return { conditions = function() return cond end } end }, {
	__index = function(_, k) if k == "satiety" then return 1 end end,
	__newindex = function(_, k, v) if k == "satiety" then real = v end end })
assert(zch_safety.actor_satiety(db.actor) == 0.2)
now = 6001; fire("actor_on_update"); assert(real == 1, "engine actor fed despite satiety reading 1")

-- DXML: всем диалогам gameplay\*.xml, кроме разрешённых, предусловие в начало
local inserted = {}
local dialogs = { "dm_init_trader", "dm_ordered_task_dialog", "drx_sl_mechanic_task_dialog", "dm_lifestyle", "dm_init_mechanic" }
local xml = {
	query = function(_, q) assert(q == "dialog"); local r = {}; for _, id in ipairs(dialogs) do r[#r + 1] = { id = id } end; return r end,
	getElementAttr = function(_, el) return { id = el.id } end,
	insertFromXMLString = function(_, s, el, pos) inserted[#inserted + 1] = { s = s, id = el.id, pos = pos } end,
}
modxml_zch.on_xml_read()
fire("on_xml_read", [[ui\ui_pda.xml]], xml); assert(#inserted == 0, "only gameplay files")
fire("on_xml_read", [[gameplay\dialogs_escape.xml]], xml)
assert(#inserted == 3 and inserted[1].pos == 0)
assert(inserted[1].s == "<precondition>zch_safety.dialog_allowed</precondition>")
local hidden = {}; for _, i in ipairs(inserted) do hidden[i.id] = true end
assert(hidden.dm_ordered_task_dialog and hidden.drx_sl_mechanic_task_dialog and hidden.dm_lifestyle)
assert(not hidden.dm_init_trader and not hidden.dm_init_mechanic, "trade and mechanic kept")
assert(printed[#printed]:find("3 dialogs hidden"))
-- колесо мыши: один раз на профиль и только в режиме
if not zch_main.is_active() then zch_main.enable("test") end
cmds, cfg["zch&wheel_off"] = {}, nil
assert(zch_safety.wheel_off() and cmds[1] == "mouse_wheel_change_weapon 0"); cfg["zch&wheel_off"] = "true"; assert(not zch_safety.wheel_off() and #cmds == 1)
print("ALL OK")
