-- Тест zch_saves (сохранения режима) на заглушках движка. Запуск: lua5.1 tests/zch_saves_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
-- настройки MCM: без ui_mcm — значения по умолчанию
zch_mcm = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_mcm.script")), zch_mcm)()
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end
function printf(fmt, ...) print(engine_fmt(fmt, ...)) end
USE_MARSHAL = true; DEV_DEBUG = true

-- конфиг профиля (axr_main.config) в памяти; w_value без значения пишет пустую строку, как в движке
local cfg, cfg_saved = {}, 0
axr_main = { config = {
	r_value = function(_, s, k, typ) local v = cfg[s .. "&" .. k]; if typ == 1 then return v == "true" end; return v end,
	w_value = function(_, s, k, v) cfg[s .. "&" .. k] = v ~= nil and tostring(v) or "" end,
	save = function() cfg_saved = cfg_saved + 1 end,
} }
local gs = {}
alife_storage_manager = { get_state = function() return gs end }

local callbacks = {}
function RegisterScriptCallback(name, fn) callbacks[name] = fn end
-- как _g.exec_console_cmd: сначала команда, потом колбэк с частями команды
local console, saves, deleted = {}, {}, {}
function str_explode(s, sep) local t = {}; for w in s:gmatch("[^" .. sep .. "]+") do t[#t + 1] = w end; return t end
function exec_console_cmd(cmd)
	console[#console + 1] = cmd
	local name = cmd:match("^save (.+)$"); if name then saves[name] = true end
	if callbacks.on_console_execute then callbacks.on_console_execute(unpack(str_explode(cmd, " "))) end
end
ui_load_dialog = { saved_game_extension = ".scop", file_exist = function(f) return saves[(f:gsub("%.scop$", ""))] == true end,
	delete_save_game = function(name) deleted[#deleted + 1] = name; saves[name] = nil end }
local events = {}
function CreateTimeEvent(a, b, _, fn) events[a .. b] = fn end
local function run_events() for _ = 1, 3 do local now = events; events = {}; for _, fn in pairs(now) do fn() end end end
local msgs = {}
actor_menu = { set_msg = function(_, text) msgs[#msgs + 1] = text end }
game = { translate_string = function(s) return s end }
db = { actor = { alive = function() return true end } }
level = { name = function() return "l01_escape" end }

local function load_mod(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)(); if env.on_game_start then env.on_game_start() end
end
local zone = "cordon"
local done, difficulty = 0, 0
zch_encounters = { zone_name = function() return zone end, progress = function() return done, done > 0 and 6 or 0 end }
game_difficulties = { get_game_factor = function() return difficulty end }
FS = { FS_ListFiles = 1, FS_RootOnly = 2 }; function bit_or(a, b) return a + b end
getFS = function() return { file_list_open_ex = function()
	local l = {}; for n in pairs(saves) do l[#l + 1] = n .. ".scop" end
	return { Size = function() return #l end, GetAt = function(_, i) return { NameFull = function() return l[i + 1] end } end } end } end
local fight, task = nil, nil
zch_fight = { current = function() return fight end }
zch_task = { current = function() return task end }
local unregistered, yacs_calls = {}, 0
function UnregisterScriptCallback(name, fn) unregistered[name] = fn end
local function yacs_key() yacs_calls = yacs_calls + 1 end
ish_campfire_saving = { on_before_save_input = function() yacs_calls = yacs_calls + 1 end, on_key_release = yacs_key }
load_mod("zch_main"); load_mod("zch_saves")
-- YACS: вне режима работает как обычно, исходный обработчик снят
assert(unregistered.on_key_release == yacs_key and callbacks.on_key_release == ish_campfire_saving.on_key_release)
callbacks.on_key_release(1); ish_campfire_saving.on_before_save_input({}); assert(yacs_calls == 2)
assert(zch_saves.mute_yacs() == false, "patched once")

-- режим выключен: ничего не блокируется, чужие сейвы не трогаем, автосейва нет
local f = { ret = false }; callbacks.on_before_save_input(f, 2, "save"); assert(f.ret == false)
exec_console_cmd("save player - quicksave_1"); run_events(); assert(#deleted == 0)
assert(zch_saves.autosave("x") == nil)

-- режим включён: во время энкаунтера (бой / задание с порталом) ручной сейв запрещён
zch_main.enable("test")
local run = zch_main.state().run_id
callbacks.on_key_release(1); ish_campfire_saving.on_before_save_input({})
assert(yacs_calls == 2, "campfire saves are silent in the mode")
fight = {}
callbacks.on_before_save_input(f, 2, "save")
assert(f.ret == true and msgs[1] == "st_zch_save_blocked", "manual save blocked in a fight")
assert(console[#console] == "main_menu off" and next(events) == nil)
fight, task = nil, { stage = "fight" }
f.ret = false; callbacks.on_before_save_input(f, 2, "save")
assert(f.ret == true and msgs[2] == "st_zch_save_blocked" and next(events) == nil, "blocked after the portal")
task = nil

-- автосейв: один слот забега, номер растёт, свой сейв не удаляется
assert(zch_saves.autosave("portal") == 1)
assert(zch_saves.autosave("return") == 2)
assert(saves["zachistka - run 1 - cordon - hideout"] and zch_main.state().run_no == 1, "slot: run number and zone")
assert(cfg["zch&run_counter"] == "1", "run counter kept in the profile")
run_events(); assert(#deleted == 0, "own save kept")

-- чужой сейв (сон, таймер GAMMA) удаляется после записи
exec_console_cmd("save player - sleep")
assert(saves["player - sleep"]); run_events()
assert(deleted[1] == "player - sleep" and not saves["player - sleep"], "foreign save deleted")

-- метка контакта: вне сейва, сразу на диск
assert(zch_saves.get_contact() == nil)
zch_saves.set_contact("esc_atp")
local m = zch_saves.get_contact()
assert(m.run_id == run and m.seq == 2 and m.encounter == "esc_atp" and cfg_saved > 0)

-- загрузка сейва #2 (вход в портал) после контакта = откат
assert(zch_saves.is_rollback())
callbacks.on_game_load(); run_events()
assert(msgs[#msgs] == "st_zch_rollback", "rollback punished")
assert(zch_saves.get_contact() == nil, "mark cleared after punishment")

-- зачистка: метка снята, автосейв в хайдауте; старый сейв уже не откат
zch_saves.set_contact("esc_atp")
zch_saves.clear_contact("cleared")
zch_saves.autosave("hideout")
assert(not zch_saves.is_rollback())

-- метка другого забега не влияет
cfg["zch&contact"] = "other-run|99|esc_farm"
zch_main.state().save_seq = 1
assert(not zch_saves.is_rollback(), "other run ignored")
-- сейв новее метки — не откат
cfg["zch&contact"] = run .. "|1|esc_farm"
zch_main.state().save_seq = 2
assert(not zch_saves.is_rollback(), "newer save is fine")
zch_main.state().save_seq = 1
assert(zch_saves.is_rollback(), "same seq is rollback")
-- переезд в другую зону: новый файл, прежний файл забега удаляется
local n_deleted = #deleted
zone = "garbage"
zch_saves.autosave("new zone"); run_events()
assert(saves["zachistka - run 1 - garbage - hideout"] and deleted[#deleted] == "zachistka - run 1 - cordon - hideout"
	and #deleted == n_deleted + 1, "previous zone file deleted")
zch_saves.autosave("again"); run_events()
assert(#deleted == n_deleted + 1, "same name: nothing deleted")

-- забег, начатый до номеров (в сейве только run_id): файл с хэшем удаляется после первого сейва
zch_main.state().save_slot = nil
zch_saves.autosave("legacy"); run_events()
assert(deleted[#deleted] == "zachistka - " .. run, "legacy hash file deleted")

-- вне энкаунтера: ручной сейв идёт в слот забега, как автосейв (игровой отменён)
local seq = zch_main.state().save_seq
f.ret = false; callbacks.on_before_save_input(f, 1, "save")
assert(f.ret == true and console[#console] == "main_menu off", "game save replaced")
run_events()
assert(zch_main.state().save_seq == seq + 1 and console[#console] == "save zachistka - run 1 - garbage - hideout" and msgs[#msgs] == "st_zch_save_done", "manual save into the run slot")

-- портал открыт, игрок ещё в хайдауте: F5 работает; автосейв после открытия — если не вошёл и не отменил
local travelling = false
zch_travel = { is_busy = function() return travelling end }
task = { stage = "portal" }; seq = zch_main.state().save_seq
callbacks.on_before_save_input(f, 1, "save"); run_events()
assert(zch_main.state().save_seq == seq + 1 and msgs[#msgs] == "st_zch_save_done", "manual save with an open portal")
zch_saves.save_portal_open(); run_events(); assert(zch_main.state().save_seq == seq + 2)
zch_saves.save_portal_open(); travelling = true; run_events(); travelling = false
zch_saves.save_portal_open(); task.stage = "fight"; run_events()
zch_saves.save_portal_open(); task = nil; run_events()
assert(zch_main.state().save_seq == seq + 2, "entered or cancelled: no save")
-- два слота: открытый портал — отдельно, хайдаут цел; возврат портал не трогает, смерть удаляет
local HOME_SLOT = "zachistka - run 1 - garbage"
assert(saves[HOME_SLOT .. " - hideout"] and saves[HOME_SLOT .. " - before fight"] and zch_main.state().save_slot == HOME_SLOT)
zch_saves.autosave("hideout"); run_events()
assert(console[#console] == "save " .. HOME_SLOT .. " - hideout" and saves[HOME_SLOT .. " - before fight"])
zch_saves.autosave("death"); run_events()
assert(saves[HOME_SLOT .. " - hideout"] and not saves[HOME_SLOT .. " - before fight"], "the portal save would undo the death")
-- F5 в убежище — то же имя; сейвы со старыми именами "- manual" и "- portal" убираются
saves[HOME_SLOT .. " - portal"], saves[HOME_SLOT .. " - manual"] = true, true
zch_saves.autosave("manual"); run_events()
assert(saves[HOME_SLOT .. " - hideout"] and not saves[HOME_SLOT .. " - manual"] and saves[HOME_SLOT .. " - portal"])
task = { stage = "portal" }; zch_saves.autosave("manual"); task = nil; run_events()
assert(saves[HOME_SLOT .. " - before fight"] and not saves[HOME_SLOT .. " - portal"] and saves[HOME_SLOT .. " - hideout"])
-- смена зоны: удаляются оба прежних
task = { stage = "portal" }; zch_saves.autosave("portal open"); task = nil
zone = "bar"; zch_saves.autosave("relocate"); run_events()
assert(saves["zachistka - run 1 - bar - hideout"] and not saves[HOME_SLOT .. " - hideout"] and not saves[HOME_SLOT .. " - before fight"])

-- счёт боёв и сложность в имени: прежний файл хайдаута убран, портал и чужие забеги целы
done, difficulty = 2, 1; saves["zachistka - run 11 - bar"] = true
task = { stage = "portal" }; zch_saves.autosave("portal open"); task = nil; run_events()
assert(saves["zachistka - run 1 - bar 2 of 6 - easy - before fight"] and saves["zachistka - run 1 - bar - hideout"])
done = 3; zch_saves.autosave("hideout"); run_events()
assert(saves["zachistka - run 1 - bar 3 of 6 - easy - hideout"] and not saves["zachistka - run 1 - bar - hideout"]
	and saves["zachistka - run 1 - bar 2 of 6 - easy - before fight"] and saves["zachistka - run 11 - bar"])
zch_saves.autosave("death"); run_events(); assert(not saves["zachistka - run 1 - bar 2 of 6 - easy - before fight"])
done, difficulty = 0, 0

-- следующий забег (новая игра): следующий номер, старый счётчик в профиле
zone = "cordon"
gs.zch = nil
zch_main.enable("test")
zch_saves.autosave("start")
assert(saves["zachistka - run 2 - cordon - hideout"] and cfg["zch&run_counter"] == "2", "next run gets the next number")
print("ALL OK")
