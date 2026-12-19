-- Тест логики zch_main/zch_debug на заглушках движка. Запуск: lua5.1 tests/zch_main_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logs = {}
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end -- как штатный printf: только %s
function printf(fmt, ...) local s = engine_fmt(fmt, ...); logs[#logs+1]=s; print(s) end
USE_MARSHAL = true; DEV_DEBUG = true
local gs = {}
alife_storage_manager = { get_state = function() return gs end }
local cfg = {}
axr_main = { config = { r_value=function(_,s,k) return cfg[k] end, w_value=function(_,s,k,v) cfg[k]=v end, save=function() end } }
level_now = "l01_escape"
level = { name=function() return level_now end }
local cbs = {}
function RegisterScriptCallback(n, f) cbs[n]=f end
local cmds = {}
debug_cmd_list = { command_get_list=function() return cmds end }
local function load_mod(name)
  local env = setmetatable({}, {__index=_G}); _G[name]=env
  setfenv(assert(loadfile(SCRIPTS.."/"..name..".script")), env)(); env.on_game_start()
end
load_mod("zch_main"); load_mod("zch_debug")
-- 1. обычная игра: состояние не создаётся
cbs.on_game_load(); assert(gs.zch == nil and not zch_main.is_active(), "normal game polluted")
-- 2. новая игра с галочкой
-- флаг остался от вылетевшей новой игры, а грузится обычный сейв: флаг снят, режим не включён
cfg.new_game_zch_mode = true; cbs.on_game_load()
assert(gs.zch == nil and cfg.new_game_zch_mode == nil, "stale flag must not enable the mode in an old save")
level_now = "fake_start"
cfg.new_game_zch_mode = true; cbs.on_game_load()
assert(gs.zch.enabled and gs.zch.run_id and gs.zch.start_pending and cfg.new_game_zch_mode == nil, "flag not consumed")
level_now = "l01_escape"
-- 3. отладочные команды
print(cmds.zch(nil, "", nil, {})); print(cmds.zch(nil, " status", nil, {}))
print(cmds.zch(nil, "mark", nil, {})); assert(gs.zch.debug_mark)
print(cmds.zch(nil, "bogus", nil, {}))
local run = gs.zch.run_id; print(cmds.zch(nil, "disable", nil, {})); assert(not zch_main.is_active())
print(cmds.zch(nil, "enable", nil, {})); assert(gs.zch.run_id == run, "run id changed")
-- 4. миграция со схемы 0
gs.zch.schema = nil; cbs.on_game_load(); assert(gs.zch.schema == 1)
-- 5. схема новее мода
gs.zch.schema = 99; cbs.on_game_load(); assert(gs.zch.schema == 99)
print("ALL OK")
