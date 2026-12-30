-- Тест zch_silence («пустая Зона») на заглушках движка. Запуск: lua5.1 tests/zch_silence_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end -- как штатный printf: только %s
function printf(fmt, ...) print(engine_fmt(fmt, ...)) end
USE_MARSHAL = true; DEV_DEBUG = true

clsid = { online_offline_group_s = 1, online_offline_group = 2, smart_terrain = 3, script_stalker = 4, stalker = 5 }
AC_ID = 0
local now = 0
function time_global() return now end

local objects, released = {}, {}
function alife_object(id) return objects[id] end
function alife_release(se) released[se.id] = true; objects[se.id] = nil; SIMBOARD.squads[se.id] = nil end
SIMBOARD = { squads = {} }
local function squad(id, sec, members, faction)
	local s = { id = id, sec = sec, m = members or {}, player_id = faction or "stalker" }
	function s:clsid() return clsid.online_offline_group_s end
	function s:section_name() return self.sec end
	function s:squad_members() local i = 0; return function() i = i + 1; return self.m[i] end end
	objects[id] = s; SIMBOARD.squads[id] = s
	return s
end
zch_encounters = { hideout = function() return { trader = "esc_m_trader" } end }
local story = { [11] = "esc_2_12_stalker_wolf_squad", [33] = "esc_m_trader", [17] = "esc_military_squad", [18] = "story_dogs" }
is_squad_monster = { monster = true }
game_relations = { is_factions_enemies = function(a, b) return a == "army" and b == "stalker" end }
function get_object_story_id(id) return story[id] end
axr_companions = { companion_squads = { [40] = true } }

local gs = { zch = { schema = 1, enabled = false, squads = { [50] = {} } } }
alife_storage_manager = { get_state = function() return gs end }
axr_main = { config = { r_value=function() end, w_value=function() end, save=function() end } }
local callbacks = {}
function RegisterScriptCallback(name, fn) callbacks[name] = fn end
local cmds = {}; debug_cmd_list = { command_get_list = function() return cmds end }
db = { actor = {} }; level = { name = function() return "l01_escape" end }

local function load_mod(name)
	local env = setmetatable({}, {__index=_G}); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS.."/"..name..".script")), env)(); if env.on_game_start then env.on_game_start() end
end
local starts, skips, stops, storm = 0, 0, 0, false
psi_storm_manager = { CPsiStormManager = { start = function() starts = starts + 1 end, initialize = function(s) s.inited = true end,
	skip_psi_storm = function(s) assert(s.game_time_factor == 6 and s.skip_message == nil); skips = skips + 1 end },
	is_started = function() return storm end, stop_psi_storm = function() stops, storm = stops + 1, false end }
local pre = 0
level_weathers = { WeatherManager = { check_pre_blowout = function(s) pre = pre + 1; s.pre_blowout_period = true end } }
level.get_time_factor = function() return 6 end; level.object_by_id = function(id) return objects[id] end
clsid.level_changer, clsid.level_changer_s = 84, 85
local switched = {}
function alife() return { set_switch_online = function(_, id, v) switched[id] = v end, set_switch_offline = function() end } end
load_mod("zch_main"); load_mod("zch_silence"); load_mod("zch_debug")
local function zch(s) local r = cmds.zch(nil, s, nil, {}); print("> zch "..s.."  =>  "..tostring(r)); return r end

squad(10, "bandit_sim_squad_novice")          -- обычный
squad(11, "esc_wolf")                         -- сюжетный отряд
squad(12, "stalker_sim_squad", { {id = 33} }) -- сюжетный участник (торговец)
squad(13, "dog_squad")                        -- мутанты
squad(40, "companions")                       -- компаньоны
squad(50, "zch_test_bandits_atp")             -- отряд режима
squad(17, "esc_military", nil, "army")        -- сюжетный, но враждебный: удаляется
squad(18, "story_dogs", nil, "monster")       -- сюжетные мутанты: удаляются

-- режим выключен: ничего не блокируется и не удаляется
local f = { disabled = false }; callbacks.on_try_respawn({}, f); assert(f.disabled == false)
local s = { allow = true }; callbacks.on_before_surge(s); assert(s.allow == true)
callbacks.actor_on_update(); assert(next(released) == nil)
assert(zch("silence"):find("not active"))

-- режим включён
gs.zch.enabled = true
callbacks.on_try_respawn({}, f); assert(f.disabled == true)
callbacks.on_before_surge(s); assert(s.allow == false)
local p = { allow = true }; callbacks.on_before_psi_storm(p); assert(p.allow == false)
-- первый шаг после загрузки — полный обход
callbacks.on_game_load(); callbacks.actor_on_update()
assert(released[10] and released[13], "ordinary squads and mutants removed")
assert(released[17] and released[18], "hostile story squads removed")
assert(released[11], "story squad (Wolf) removed")
assert(not released[12] and not released[40] and not released[50], "zone trader/companion/zch kept")
-- новый посторонний отряд: удаляется на следующем шаге, но не раньше периода проверки
squad(14, "night_mutants"); callbacks.server_entity_on_register(objects[14], "sim_squad_scripted")
callbacks.actor_on_update(); assert(not released[14], "throttled")
now = 1000; callbacks.actor_on_update(); assert(released[14])
-- свой отряд, зарегистрированный до записи в состояние, к проверке уже учтён и остаётся
squad(51, "zch_new"); callbacks.server_entity_on_register(objects[51], "sim_squad_scripted"); gs.zch.squads[51] = {}
now = 2000; callbacks.actor_on_update(); assert(not released[51])
-- не-отряды при регистрации игнорируются
callbacks.server_entity_on_register({ id = 99, clsid = function() return clsid.smart_terrain end }, "smart")
now = 3000; callbacks.actor_on_update()
-- периодический полный обход
squad(15, "bandits_walk_in")
now = 61000; callbacks.actor_on_update(); assert(released[15])
-- отладочная команда
squad(16, "late")
assert(zch("silence") == "zch silence := removed=1 kept=4 (companion=1 trader=1 zch=2)")
-- статичные сюжетные NPC вне отрядов (Сидорович) удаляются, торговец хайдаута и NPC в отряде — нет
local function npc(id, name, group)
	local o = { id = id, group_id = group }
	function o:clsid() return clsid.script_stalker end
	function o:name() return name end
	objects[id] = o
	return o
end
npc(500, "sidorovich", 65535)
npc(501, "hideout_trader", 65535)
npc(502, "in_squad", 77)
objects[503] = { id = 503, group_id = 65535, clsid = function() return clsid.smart_terrain end, name = function() return "item" end }
story_objects = { object_id_by_story_id = { sidorovich = 500, [zch_encounters.hideout().trader] = 501, sq = 502, it = 503 } }
assert(zch_silence.static_npcs_sweep() == 1 and released[500] and not released[501] and not released[502] and not released[503], "only Sidorovich")
-- пси-шторм GAMMA запускается без спроса: в режиме — пропуск, вне режима — как было; начатый — остановить
local mgr = setmetatable({ skip_message = true }, { __index = psi_storm_manager.CPsiStormManager })
mgr:start(); assert(starts == 0 and skips == 1 and mgr.inited)
gs.zch.enabled = false; mgr:start(true); assert(starts == 1 and skips == 1); gs.zch.enabled = true
-- гроза перед выбросом: в режиме нет, оставшаяся из сейва сменится; вне режима — как в GAMMA
local wm = setmetatable({ preset = "w_heavy_storm", presets_pre_blowout = { w_heavy_storm = true }, pre_blowout_period = true }, { __index = level_weathers.WeatherManager })
wm:check_pre_blowout(); assert(pre == 0 and wm.pre_blowout_period == false and wm.blowout_override)
wm.preset, wm.blowout_override = "w_clear1", false; wm:check_pre_blowout(); assert(not wm.blowout_override)
gs.zch.enabled = false; wm:check_pre_blowout(); assert(pre == 1 and wm.pre_blowout_period); gs.zch.enabled = true
-- переход на другую локацию — из сети, один раз за загрузку
local off = 0
objects[600] = { id = 600, clsid = function() return 85 end, name = function() return "val_level_changer_to_labx18" end, switch_offline = function() off = off + 1 end }
storm = true; callbacks.on_game_load(); now = now + 1000; callbacks.actor_on_update()
assert(stops == 1 and off == 1 and switched[600] == false and switched[501] == nil)
now = now + 61000; callbacks.actor_on_update(); assert(off == 1 and stops == 1)
-- зона перехода перед переходом: в режиме не переносит, вне режима и прочие телепорты — как было
local moved = 0
local fx = { sr_teleport = function() moved = moved + 1 end }
assert(zch_silence.wrap_teleport(fx) and not zch_silence.wrap_teleport(fx) and not zch_silence.wrap_teleport({}))
local function zone(n) return { name = function() return n end } end
fx.sr_teleport(nil, zone("esc_space_restrictor_to_garbage_1")); assert(moved == 0)
fx.sr_teleport(nil, zone("red_bubble")); assert(moved == 1)
gs.zch.enabled = false; fx.sr_teleport(nil, zone("esc_space_restrictor_to_garbage_1")); assert(moved == 2); gs.zch.enabled = true
-- мод 156 убивает монолит на юге: врагов режима не трогает; чужих и вне режима — как было
local ban = { is_protected = function() return false end }
assert(zch_silence.wrap_south_ban(ban) and not zch_silence.wrap_south_ban(ban) and not zch_silence.wrap_south_ban(nil))
local function man(s) return { section = function() return s end } end
assert(ban.is_protected(man("zch_enc_monolith_1")) and not ban.is_protected(man("sim_default_monolith_1")))
gs.zch.enabled = false; assert(not ban.is_protected(man("zch_enc_monolith_1"))); gs.zch.enabled = true
-- пополнение товара: торговец исчез за 0,1 с — без ошибки
local filled, net = 0, { [7] = true }
level.object_by_id = function(id) return net[id] end
local manager, auto = { update = function() end }, { timed_update = function(n) n:section(); filled = filled + 1; return true end }
assert(zch_silence.wrap_restock(manager, auto) and not zch_silence.wrap_restock(manager, auto))
local trader = { id = function() return 7 end, section = function() assert(net[7], "destroyed object") end }
manager.update(trader); assert(auto.timed_update(trader) == true and filled == 1)
net[7] = nil; assert(auto.timed_update(trader) == true and filled == 1)
-- убийство бойца режима: без штрафа за «нейтрального»; чужие и убитые не игроком — как было
AC_ID = 0
local cbs, fines, counted, plain = {}, 0, {}, 0
local old_reg, old_unreg = RegisterScriptCallback, UnregisterScriptCallback
RegisterScriptCallback = function(_, fn) cbs[fn] = true end; UnregisterScriptCallback = function(_, fn) cbs[fn] = nil end
local gw, st = { relation_kill_check = function() fines = fines + 1 end }, { npc_on_death_callback = function() plain = plain + 1 end,
	increment_statistic = function(k) counted[#counted + 1] = k end }
cbs[gw.relation_kill_check] = true
assert(zch_silence.wrap_kill_penalty(gw, st) and not zch_silence.wrap_kill_penalty(gw, st) and not zch_silence.wrap_kill_penalty(nil, st))
local function killer(id) return { id = function() return id end } end
local function kill(sec, id) for fn in pairs(cbs) do fn(man(sec), killer(id)) end end
kill("zch_enc_freedom_3", 0); assert(fines == 0 and plain == 0 and table.concat(counted, ",") == "killed_stalkers,killed_stalkers_e")
kill("zch_enc_freedom_3", 5); assert(fines == 0 and plain == 1)
kill("sim_default_freedom_3", 0); assert(fines == 1 and plain == 2 and #counted == 2)
RegisterScriptCallback, UnregisterScriptCallback = old_reg, old_unreg
print("ALL OK")
