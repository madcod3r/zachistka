-- Тест zch_fight (шаг 1.6) на заглушках движка. Запуск: lua5.1 tests/zch_fight_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
-- челленджи (этап 3) — в zch_challenges_test; здесь заглушка
zch_challenges = { on_enemy_death = function() end, drop = function() end, begin = function() end }
local mod_drops = {}
zch_modifiers = { roll = function() end, drop = function(r) mod_drops[#mod_drops + 1] = r end }
local cleared_paid = {}
zch_services = { pay_clear = function(g) cleared_paid[#cleared_paid + 1] = g end }
local stats_kills = {}
zch_stats = { on_enemy_death = function(id, by_actor) stats_kills[#stats_kills + 1] = { id, by_actor } end }
local skip_result = false
zch_lair = { after_death = function() return false end, skip_waves = function() return skip_result end, SQUAD_SECTION = "zch_enc_monster_squad" }
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
-- настройки MCM: без ui_mcm — значения по умолчанию
zch_mcm = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_mcm.script")), zch_mcm)()
-- заряженный ствол (шаг 2.8) — в zch_loot_test; здесь выключен: id забега случайный, иначе тест плавает
do local get = zch_mcm.get; zch_mcm.get = function(k) if k == "charged_chance" then return 0 end return get(k) end end
local CONFIGS = ROOT .. "/mod/gamedata/configs"
local function engine_fmt(fmt, ...) local p, i = { ... }, 0; return (tostring(fmt):gsub("%%s", function() i = i + 1; return tostring(p[i]) end)) end
local logged = {}
function printf(fmt, ...) logged[#logged + 1] = engine_fmt(fmt, ...) end
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end
USE_MARSHAL = true

local V = {}; V.__index = V
function vector() return setmetatable({ x = 0, y = 0, z = 0 }, V) end
function V:set(x, y, z) self.x, self.y, self.z = x, y, z; return self end
function V:distance_to(o) return math.sqrt((self.x-o.x)^2 + (self.y-o.y)^2 + (self.z-o.z)^2) end

function ini_file(path)
	local f = assert(io.open(CONFIGS .. "/" .. path:gsub("\\", "/"), "r"))
	local secs, order, cur = {}, {}, nil
	for line in f:lines() do
		line = line:gsub(";.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local s = line:match("^%[([^%]]+)%]")
		if s then cur = s; secs[s] = {}; order[s] = {}
		elseif cur and line ~= "" then
			local k, v = line:match("^([^=]-)%s*=%s*(.*)$"); if v and not v:find('"') then v = v:gsub("%s", "") end -- пробелы выкидывает и движок
			; k = k or line
			secs[cur][k] = v or ""; order[cur][#order[cur] + 1] = k
		end
	end
	f:close()
	-- АТП в игре — большой бой (zch_garrison, конец теста); остальное проверяется на простом отряде из 5
	local OLD = { atp = { "assault, trainee", "assault, trainee", "assault, novice", "shotgun, trainee", "commander, experienced" },
		elevator = { "sniper, experienced", "assault, trainee", "assault, trainee", "assault, novice", "shotgun, novice" },
		farm = { "assault, novice", "assault, novice", "shotgun, trainee", "assault, trainee" } }
	for group, list in pairs(GARRISON and {} or OLD) do
		if secs[group] then
			for k in pairs(secs[group]) do if k:match("^npc_") or k:match("^post_") then secs[group][k] = nil end end
			for i, v in ipairs(list) do secs[group]["npc_" .. i] = v end
		end
	end
	return {
		section_exist = function(_, s) return secs[s] ~= nil end,
		line_count = function(_, s) return #(order[s] or {}) end,
		r_line_ex = function(_, s, i) local k = order[s][i + 1]; return true, k, secs[s][k] end,
		r_string_ex = function(_, s, k) if secs[s] and secs[s][k] ~= "" then return secs[s][k] end return nil end,
	}
end

-- system.ltx: секции NPC и отрядов мода + предметы составов
local sys = {}
for _, file in ipairs({ "mod_system_zch_npc.ltx", "misc/squad_descr/squad_descr_zch.ltx" }) do
	for line in io.lines(CONFIGS .. "/" .. file) do
		local s = line:match("^%[([^%]:]+)%]"); if s then sys[s] = true end
	end
end
ini_sys = { section_exist = function(_, s) return sys[s] or s:match("^wpn_") or s:match("_outfit$") or s:match("^helm_")
	or s == "tch_helmet" end, r_string_ex = function() return "x.ogf" end }

local gs = {}
alife_storage_manager = { get_state = function() return gs end }
axr_main = { config = { r_value = function() end, w_value = function() end, save = function() end } }
local callbacks = {}
function RegisterScriptCallback(name, fn) callbacks[name] = callbacks[name] or {}; table.insert(callbacks[name], fn) end
local function fire(name, ...) for _, fn in ipairs(callbacks[name] or {}) do fn(...) end end
local now = 0
function time_global() return now end

-- сервер
local objects, next_id, items = {}, 1000, {}
local released = {}
local item_secs = {}
function alife_object(id)
	if item_secs[id] then return { id = id, section_name = function() return item_secs[id] end } end
	return objects[id]
end
function alife_release(o) released[o.id] = true; objects[o.id] = nil end
-- предметы — серверные объекты (их id нужен для состояния лута, шаг 2.3)
function alife_create_item(sec, owner)
	items[owner.id] = items[owner.id] or {}; table.insert(items[owner.id], sec)
	next_id = next_id + 1; item_secs[next_id] = sec
	return { id = next_id }
end
local events = {}
function CreateTimeEvent(ev, id, delay, fn) events[ev .. "/" .. id] = fn end
local processed = {}
itms_manager = { process_item = function(sec, id, t) processed[id] = { sec = sec, cond = t.cond } end }
local smart_atp = { id = 7, position = vector():set(100, 0, 0), m_level_vertex_id = 555, m_game_vertex_id = 444,
	name = function() return "esc_smart_terrain_7_11" end }
local smarts = { esc_smart_terrain_7_11 = smart_atp }
for _, n in ipairs({ "esc_smart_terrain_5_9", "esc_smart_terrain_6_8", "esc_smart_terrain_6_6",
	"esc_smart_terrain_3_16", "esc_smart_terrain_5_2", "esc_smart_terrain_5_7", "esc_smart_terrain_8_10", "esc_smart_terrain_3_7" }) do
	smarts[n] = { id = 1, position = vector():set(0, 0, 0), m_level_vertex_id = 1, m_game_vertex_id = 1,
		name = function() return n end }
end
local function new_squad(section)
	next_id = next_id + 1
	local sq = { id = next_id, sec = section, members = {} }
	function sq:section_name() return self.sec end
	function sq:clsid() return "squad" end
	function sq:npc_count() return #self.members end
	function sq:add_squad_member(sec, pos, lvid, gvid)
		next_id = next_id + 1
		local npc = { id = next_id, sec = sec, alive_flag = true, group_id = self.id, lvid = lvid }
		function npc:alive() return self.alive_flag end
		objects[npc.id] = npc
		table.insert(self.members, npc.id)
		return npc.id
	end
	objects[sq.id] = sq
	return sq
end
clsid = { online_offline_group_s = "squad", online_offline_group = "squad" }
SIMBOARD = { smarts_by_names = smarts, squads = {} }
function SIMBOARD:create_squad(smart, section) return new_squad(section) end
function SIMBOARD:setup_squad_and_group(se) se.grouped = true end
function game_graph() return { vertex = function() return { level_id = function() return 1 end } end } end
function alife() return { level_name = function() return "l01_escape" end } end

-- уровень: сетка везде; холм на северо-востоке (x > 30, z > 20)
level = {
	name = function() return "l01_escape" end,
	vertex_id = function(v) level._last = v; return 900 + math.floor(v.x) end,
	vertex_position = function() local v = level._last; local y = (v.x > 30 and v.z > 20) and 12 or 0
		return vector():set(v.x, y, v.z) end,
	object_by_id = function(id) return nil end,
}
db = { storage = {} }

local function load_mod(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)(); if env.on_game_start then env.on_game_start() end
end
for _, m in ipairs({ "zch_main", "zch_travel", "zch_encounters", "zch_squad", "zch_ai", "zch_tiers", "zch_loot" }) do
	load_mod(m)
end
-- портал и задание: только то, что нужно бою
local portal_handlers = {}
local opened
local HOME = { x = 1, y = 2, z = 3, level = "l01_escape" }
local arrive_handlers = {}
zch_portal = { on_enter = function(fn) portal_handlers[#portal_handlers + 1] = fn end,
	on_arrive = function(fn) arrive_handlers[#arrive_handlers + 1] = fn end,
	hideout_point = function() return HOME end,
	current = function() return opened end, close = function() opened = nil end, mark_on_map = function() marked = true end,
	open = function(at, target, kind) opened = { at = at, target = target, kind = kind } end }
local task
zch_task = { current = function() return task end,
	set_stage = function(s) task = task or {}; task.stage = s end }
local saves = { contact = {}, cleared = 0, autosaves = {} }
zch_saves = { set_contact = function(g) table.insert(saves.contact, g) end,
	clear_contact = function() saves.cleared = saves.cleared + 1 end,
	autosave = function(r) table.insert(saves.autosaves, r) end }
local msg
actor_menu = { set_msg = function(_, text) msg = text end }
game = { translate_string = function(s) return s end }
local posts = {}
zch_ai.set_post = function(npc, lvid, anim) posts[npc:id()] = { lvid = lvid, anim = anim } end
load_mod("zch_fight")
zch_main.enable("test")
local cleared_groups = {}
zch_fight.on_cleared(function(g) cleared_groups[#cleared_groups + 1] = g end)

-- секции: ранг -> ближайший существующий уровень
assert(zch_fight.npc_section("bandit", "novice") == "zch_enc_bandit_0")
assert(zch_fight.npc_section("army", "veteran") == "zch_enc_army_3")
assert(zch_fight.npc_section("renegade", "master") == "zch_enc_renegade_2", "renegade has no tier 3-4")
assert(zch_fight.npc_section("isg", "novice") == "zch_enc_isg_1", "isg has no tier 0")

local function in_list(x, list) for _, v in ipairs(list) do if v == x then return true end end end

-- 1. старт АТП: 5 NPC по составу, снаряжение из тиров по ролям (шаг 2.2), статус active
local n = assert(zch_fight.start("atp"))
local f = zch_fight.current()
assert(n == 5 and f.group == "atp" and zch_encounters.status("atp") == "active")
local squad = objects[f.squad_id]
assert(squad.sec == "zch_enc_bandit_squad" and #squad.members == 5)
assert(gs.zch.squads[f.squad_id], "mode squad: kept by silence, alarm by zch_ai")
local first = objects[squad.members[1]]
assert(first.sec == "zch_enc_bandit_1" and first.grouped, "trainee -> tier 1")
-- штурмовик T1: винтовок в T1 нет -> ПП; броня бандита или общая T1
assert(in_list(items[first.id][1], zch_tiers.weapons(1, "smg")), "T1 assault -> smg: " .. tostring(items[first.id][1]))
local first_outfit
for _, sec in ipairs(items[first.id]) do if sec:match("_outfit$") then first_outfit = sec end end
assert(in_list(first_outfit, zch_tiers.outfits(1, "bandit")), "T1 bandit outfit: " .. tostring(first_outfit))
local commander = squad.members[5]
-- командир АТП: ствол тира зоны (tier_bonus = 0 у первого энкаунтера, решение автора 2026-12-18)
assert(objects[commander].sec == "zch_enc_bandit_2" and in_list(items[commander][1], zch_tiers.weapons(1, "smg")),
	"ATP commander -> T1 smg: " .. tostring(items[commander][1]))
assert(in_list(items[commander][#items[commander]], zch_tiers.helmets(1)), "commander always has a helmet")
-- то же снаряжение при повторном плане того же боя (превью, повтор после смерти)
local atp_npcs = zch_fight.scaled_npcs(zch_encounters.get("atp").npcs, 1)
local p1 = zch_loot.plan(zch_encounters.get("atp"), atp_npcs)
local p2 = zch_loot.plan(zch_encounters.get("atp"), atp_npcs)
for i = 1, #p1 do assert(zch_loot.describe(p1[i]) == zch_loot.describe(p2[i]), "deterministic plan") end
assert(p1[1].weapon == items[first.id][1], "the fight used the same plan")
assert(f.pending[commander] and f.pending[commander].lvid == 555 and f.pending[commander].anim == "guard",
	"commander: post at the smart center")
assert(f.pending[first.id] == nil, "assault: smart jobs")
local again, why = zch_fight.start("farm"); assert(not again and why:find("already"))

-- пост ставится, когда NPC в сети
local online = {}
level.object_by_id = function(id) return online[id] end
db.storage[commander] = {}
online[commander] = { id = function() return commander end, alive = function() return true end }
now = 5000; fire("actor_on_update")
assert(posts[commander] and posts[commander].anim == "guard" and f.pending[commander] == nil)

-- бойцы боя враждебны игроку; уже враждебных не трогаем
game_object = { enemy = 2, neutral = 1, friend = 0 }
local rel, set = 1, nil
online[commander].relation = function() return rel end
online[commander].force_set_goodwill = function(_, v, who) set, rel = v, 2; assert(who == db.actor) end
now = now + 2000; fire("actor_on_update"); assert(set == -3000, "neutral npc made hostile")
set = nil; assert(zch_fight.make_hostile(f) == 0 and set == nil, "once")
assert(zch_fight.make_hostile(nil) == 0 and zch_fight.make_hostile({ lair = true, npcs = f.npcs }) == 0)

-- контакт: бой чужого отряда — нет; отряд боя перешёл в бой — метка один раз
fire("npc_on_death_callback", { id = function() return 4242 end }, nil)
zch_ai.on_combat(function() end)
local function npc_obj(id) return { id = function() return id end } end
gs.zch.squads[777] = {}
assert(not zch_fight.contact_for_test)
for _, fn in ipairs(callbacks.actor_on_hit_callback or {}) do fn(db.actor, 0.1, nil, npc_obj(4242), 0) end
assert(#saves.contact == 0 and not f.contact, "hit by a stranger: no contact")
for _, fn in ipairs(callbacks.actor_on_hit_callback or {}) do fn(db.actor, 0.1, nil, npc_obj(commander), 0) end
assert(f.contact and saves.contact[1] == "atp", "hit by an encounter npc: contact")
assert(not zch_fight.contact("again") and #saves.contact == 1, "contact is set once")

-- 2. смерти: последний убит -> cleared, обработчики
local function kill(id) objects[id].alive_flag = false; fire("npc_on_death_callback", { id = function() return id end }, nil) end
for i = 1, 3 do kill(squad.members[i]) end
-- четвёртого убила граната своего: игра о смерти не сообщает, замечаем сами за секунду и один раз
do
	local id, sent, was_send, was_is, was_obj = squad.members[4], 0, SendScriptCallback, IsStalker, level.object_by_id
	SendScriptCallback = function(name, victim, who) sent = sent + 1; assert(who:id() == id); fire(name, victim, who) end
	IsStalker = function() return true end
	objects[id].alive_flag = false
	level.object_by_id = function(i) if i == id then return { id = function() return id end, alive = function() return false end } end return was_obj(i) end
	now = now + 2000; fire("actor_on_update"); assert(sent == 1 and not f.npcs[id].alive and zch_fight.alive_count() == 1)
	now = now + 2000; fire("actor_on_update"); assert(sent == 1, "once")
	SendScriptCallback, IsStalker, level.object_by_id = was_send, was_is, was_obj
end
assert(zch_fight.alive_count() == 1 and not f.cleared and #cleared_groups == 0)
kill(squad.members[1])   -- повторная смерть не считается

-- состояние лута (шаг 2.3): через секунду после смерти — в диапазоне MCM, у командира выше
local first_rec = zch_fight.npc_record(squad.members[1])
assert(first_rec and next(first_rec.cond), "item conditions rolled at spawn")
assert(events["zch_loot/cond_" .. squad.members[1]], "condition applied after death, delayed")
assert(zch_loot.apply_conditions(squad.members[1]) == #items[squad.members[1]])
for item_id, c in pairs(first_rec.cond) do
	assert(processed[item_id] and processed[item_id].cond == c and c >= 0.5 and c <= 0.8, "ordinary 50-80%")
end
for _, c in pairs(zch_fight.npc_record(squad.members[5]).cond) do assert(c >= 0.8 and c <= 0.95, "commander 80-95%") end
assert(zch_loot.apply_conditions(424242) == 0, "not a fight npc")
assert(zch_fight.alive_count() == 1)
fire("npc_on_death_callback", { id = function() return 4242 end }, nil)   -- чужой NPC
kill(commander)
assert(f.cleared and zch_encounters.status("atp") == "cleared" and cleared_groups[1] == "atp")
assert(log_has("fight atp: CLEARED") and not released[f.squad_id], "squad stays for looting")
-- портал возврата: без высадки через портал — первая точка входа; цель — портал хайдаута
assert(opened and opened.kind == "back" and opened.target == HOME and opened.at == zch_encounters.get("atp").back)
assert(task.stage == "back" and msg == "st_zch_cleared")
assert(saves.cleared == 1, "contact mark cleared on clear-out")
-- вход в портал возврата — бой окончен
local RET = { kind = "back", x = 5, y = 6, z = 7, lvid = 8, gvid = 9, level = "l01_escape", target = HOME }
for _, fn in ipairs(portal_handlers) do fn(RET) end
assert(zch_fight.current() == nil and zch_encounters.status("atp") == "cleared")
task = nil

-- прибытие через портал — автосейв
local function arrive(kind) for _, fn in ipairs(arrive_handlers) do fn({ kind = kind }) end end
arrive("out"); assert(#saves.autosaves == 0, "no save after the landing")
-- в хайдауте портала больше нет: ходки за лутом убраны (автор 2026-12-30)
opened = nil; arrive("back"); assert(saves.autosaves[1] == "hideout" and opened == nil)

-- 3. следующий бой; снайпер — на высоте (холм NE), hide
level.object_by_id = function() return nil end
assert(zch_fight.start("elevator") == 5)
f = zch_fight.current()
local sniper
for id, rec in pairs(f.npcs) do if rec.role == "sniper" then sniper = id end end
assert(f.pending[sniper] and f.pending[sniper].anim == "hide", "sniper post on the high ground")

-- переход отряда боя в бой (zch_ai) — контакт
local sniper_obj = { id = function() return sniper end }
gs.zch.squads[f.squad_id] = gs.zch.squads[f.squad_id] or {}
zch_ai.raise(sniper_obj, zch_ai.LEVEL_COMBAT, "test")
assert(f.contact and saves.contact[2] == "elevator")

-- 4. загрузка: исчезнувший участник считается убитым
local gone
for id, rec in pairs(f.npcs) do if rec.role == "shotgun" then gone = id end end
objects[gone] = nil
fire("on_game_load")
assert(f.npcs[gone].alive == false and zch_fight.alive_count() == 4)

-- 5. stop (отладка): отряд удалён, статус обратно
assert(zch_fight.stop("test") and released[f.squad_id] and zch_encounters.status("elevator") == "not_cleared")
assert(zch_fight.current() == nil and mod_drops[#mod_drops] == "test", "uncleared fight drops the modifier")

-- 6. вход в портал на энкаунтер запускает бой, старые трупы перед ним убираются; портал возврата — нет
local cleaned = 0
zch_bodies = zch_bodies or {}; zch_bodies.clean_old = function() cleaned = cleaned + 1 end
for _, fn in ipairs(portal_handlers) do fn({ kind = "back" }) end
assert(zch_fight.current() == nil)
task = { group = "farm", stage = "portal" }
local LANDING = { x = 9, y = 9, z = 9 }
for _, fn in ipairs(portal_handlers) do fn({ kind = "out", target = LANDING }) end
f = zch_fight.current()
assert(cleaned == 1)
assert(f and f.group == "farm" and f.landing == LANDING and zch_encounters.status("farm") == "active")
-- зачистка: портал возврата в точке высадки
for id in pairs(f.npcs) do objects[id].alive_flag = false; fire("npc_on_death_callback", { id = function() return id end }, nil) end
assert(opened.at == zch_encounters.get("farm").back and opened.kind == "back", "back point of the encounter wins")

-- MCM «зачистить сейчас»: онлайн — kill (смерть через колбэк), офлайн — сразу отметка
task = nil
assert(zch_fight.kill_all("t") == nil, "no fight")
assert(zch_fight.start("farm") == 4)
f = zch_fight.current()
local killed = {}
-- половина участников онлайн (по порядку id; не по чётности — id зависят от числа выданных предметов)
local ids = {}; for id in pairs(f.npcs) do ids[#ids + 1] = id end; table.sort(ids)
local online = {}; for i = 1, #ids, 2 do online[ids[i]] = true end
level.object_by_id = function(id)
	if online[id] then
		return { alive = function() return true end, kill = function(self, who)
			killed[#killed + 1] = id; objects[id].alive_flag = false
			fire("npc_on_death_callback", { id = function() return id end }, who) end }
	end
end
assert(zch_fight.kill_all("t") == 4 and f.cleared and zch_encounters.status("farm") == "cleared" and #killed > 0)
-- смерть после зачистки до возврата: энкаунтер не засчитан
assert(zch_fight.stop("death", true) and zch_encounters.status("farm") == "not_cleared" and zch_fight.current() == nil)
-- логово: живых нет, следующая волна ещё не вышла — «убить остаток» пропускает волны и зачищает бой
level.object_by_id = function() return nil end
assert(zch_fight.start("farm"))
for _, rec in pairs(zch_fight.current().npcs) do rec.alive = false end
skip_result = true
assert(zch_fight.kill_all("t") == 0 and zch_fight.current().cleared and zch_encounters.status("farm") == "cleared", "waves skipped, cleared")
skip_result = false
assert(zch_fight.stop("death", true))

-- два снайпера (множитель x2): разные посты на высоте, не ближе 10 м
zch_fight.stop("t")
local real_get = zch_mcm.get
zch_mcm.get = function(k) if k == "enemy_mult" then return 2 end return real_get(k) end
level.object_by_id = function() return nil end
assert(zch_fight.start("elevator") == 10)
local sniper_posts = {}
for id, rec in pairs(zch_fight.current().npcs) do
	if rec.role == "sniper" then sniper_posts[#sniper_posts + 1] = zch_fight.current().pending[id] end
end
assert(#sniper_posts == 2 and sniper_posts[1] and sniper_posts[2] and sniper_posts[1].lvid ~= sniper_posts[2].lvid)
assert(log_has("sniper post lvid"))
zch_mcm.get = real_get
zch_fight.stop("t")

-- MCM: множитель числа врагов и сдвиг ранга
local comp = { { role = "assault" }, { role = "sniper" }, { role = "commander" } }
local function roles(l) local r = {} for _, n in ipairs(l) do r[#r + 1] = n.role end return table.concat(r, ",") end
assert(roles(zch_fight.scaled_npcs(comp, 1)) == "assault,sniper,commander")
assert(roles(zch_fight.scaled_npcs(comp, 2)) == "assault,sniper,assault,sniper,commander")
assert(roles(zch_fight.scaled_npcs(comp, 0.5)) == "assault,commander")
assert(roles(zch_fight.scaled_npcs({ { role = "assault" } }, 0.1)) == "assault", "at least one")
assert(zch_fight.npc_section("bandit", "trainee", 2) == "zch_enc_bandit_3")
assert(zch_fight.npc_section("bandit", "master", 1) == "zch_enc_bandit_4" and zch_fight.npc_section("bandit", "novice", -2) == "zch_enc_bandit_0")
assert(#stats_kills >= 1, "stats: enemy deaths reported")
assert(#cleared_paid > 0, "clear reward is paid on return")
-- 7. большой бой: каждый на своём месте, лишние (множитель MCM) — охотники без места
if zch_fight.current() then zch_fight.stop("test") end
GARRISON = true
load_mod("zch_tactics"); load_mod("zch_garrison")
zch_encounters.reset_cache(); zch_encounters.set_status("atp", "not_cleared")
level.vertex_position = function(lvid) return vector():set(lvid, 0, 0) end
local old_get = zch_mcm.get
zch_mcm.get = function(k) if k == "enemy_mult" then return 1.5 end return old_get(k) end
local total = assert(zch_fight.start("atp"))
f = zch_fight.current()
local groups, placed, extra = {}, 0, 0
for id, rec in pairs(f.npcs) do
	groups[rec.group] = (groups[rec.group] or 0) + 1
	if rec.lvid then
		placed = placed + 1
		assert(objects[id].lvid == rec.lvid and f.pending[id].lvid == rec.lvid and f.pending[id].look, "spawned at the post")
	else
		extra = extra + 1; assert(rec.group == "hunt" and f.pending[id] == nil)
	end
end
assert(total == 15 and placed == 10 and extra == 5 and f.garrison and next(f.awake) == nil, total)
assert(groups.north == 3 and groups.east == 2 and groups.south == 3)
zch_mcm.get = old_get
-- 8. оборона (zch_defense): подготовка, волны с разных сторон, передышка, уход с точки, зачистка
zch_fight.stop("test")
load_mod("zch_defense")
local D, post = zch_defense, zch_encounters.get("farpost")
local where = vector():set(post.hold, 0, 0)
db.actor = { position = function() return where end, alive = function() return true end, id = function() return 0 end }
zch_spots = { covered = function(_, p) return p.lvid ~= post.sides.road.spawn[1] end }
zch_travel.is_busy = function() return false end
local dark = false; zch_travel.is_fading = function() return dark end
-- в сетке теста место = lvid: точки сторон далеко от hold, как в игре, не лежат — расстояние считаем от них
level.vertex_position = function(lvid)
	local p = vector():set(lvid == post.hold and lvid or post.hold + 50, 0, lvid % 7); p.lvid = lvid; return p
end
local ordered, stormed, told = {}, {}, {}
zch_garrison.reveal = function(npc) told[npc:id()] = (told[npc:id()] or 0) + 1 end
zch_garrison.come = function(id) ordered[id] = true end
zch_garrison.storm = function(id, why) stormed[id] = why end
local sent = 0
local function second() now = now + 1000; fire("actor_on_update") end
local function alive_ids() local t = {} for id, r in pairs(f.npcs) do if r.alive then t[#t + 1] = id end end return t end
local function kill_wave() for _, id in ipairs(alive_ids()) do zch_fight.mark_dead_for_debug(id) end end
saves.contact = {}
assert(zch_fight.start("farpost") == 15); f = zch_fight.current()
assert(f.defense and f.garrison and not f.squad_id and #alive_ids() == 0 and D.banner(f) == "st_zch_lair_wave_next")
dark = true; for _ = 1, 10 do second() end; assert(f.wave_wait == 5 and D.banner(f) == nil, "no countdown under the black screen"); dark = false
for _ = 1, 4 do second() end
assert(f.wave == 0 and f.front and #saves.contact == 0, "time to get ready")
second(); assert(f.wave == 1 and #alive_ids() == 4 and saves.contact[1] == "farpost" and gs.zch.squads[f.squad_id].alarm == zch_ai.LEVEL_COMBAT)
local covers = {}
for id, rec in pairs(f.npcs) do
	assert(rec.group == "road" and in_list(rec.born, post.sides.road.spawn) and objects[id].lvid == rec.born, "appears aside")
	assert(rec.born ~= post.sides.road.spawn[1], "not where the player sees")
	assert(in_list(rec.lvid, post.sides.road.cover) and not covers[rec.lvid] and f.pending[id].lvid == rec.lvid); covers[rec.lvid] = true
end
-- вышли в сеть — бегут в укрытия
level.object_by_id = function(id) return objects[id] and { id = function() return id end, alive = function() return true end,
	position = function() return where end, see = function() return false end, relation = function() return 1 end } end
game_object = { enemy = 1 }
for id in pairs(f.npcs) do db.storage[id] = {} end
second(); second(); for id in pairs(f.npcs) do assert(ordered[id] and not f.npcs[id].coming) end
assert(next(stormed) == nil)
for _ = 1, 3 do second() end; for id in pairs(f.npcs) do assert(told[id] and told[id] <= 3, "knows where the player is") end
-- ушёл с точки: отсчёт, потом атакуют все; вернулся — отсчёт снят
where = vector():set(post.hold + 40, 0, 0); for _ = 1, 14 do second() end
assert(next(stormed) == nil and D.banner(f) == "st_zch_def_return"); second(); assert(#alive_ids() == 4 and next(stormed) and f.rush)
where = vector():set(post.hold, 0, 0); second(); assert(not f.out and D.banner(f) == "st_zch_def_hud")
-- волна отбита — передышка, бой не зачищен; отряд удалён игрой — новый
kill_wave(); assert(not f.cleared and f.wave_due and f.wave_wait == 7 and not f.rush)
local old_squad = f.squad_id; objects[old_squad] = nil
for _ = 1, 6 do second() end; assert(f.wave == 1); second()
assert(f.wave == 2 and f.squad_id ~= old_squad and #alive_ids() == 5)
-- отставший далеко — засчитан
local stray = alive_ids()[1]; local near = level.object_by_id
level.object_by_id = function(id) local o = near(id); if o and id == stray then o.position = function() return vector():set(post.hold + 500, 0, 0) end end return o end
for id in pairs(f.npcs) do db.storage[id] = {} end
for _ = 1, 41 do second() end; assert(not f.npcs[stray].alive and #alive_ids() == 4, "got lost")
-- последняя волна: rush — сразу на игрока; убиты — зачищено, портал возврата
kill_wave(); for _ = 1, 7 do second() end; assert(f.wave == 3 and #alive_ids() == 6)
stormed = {}; for id in pairs(f.npcs) do db.storage[id] = {} end; second(); second()
for id, rec in pairs(f.npcs) do if rec.wave == 3 then assert((stormed[id] ~= nil) == (rec.rush == true), rec.group) end end
kill_wave(); assert(f.cleared and msg == "st_zch_def_cleared" and opened.kind == "back" and D.banner(f) == nil)
-- множитель врагов: растёт каждая сторона; «убить остаток» — волны не выходят
assert(#D.wave_npcs(post, 3, 2) == 11, #D.wave_npcs(post, 3, 2)); assert(#D.wave_npcs(post, 2, 0.1) == 2)
zch_fight.stop("test", true); assert(zch_fight.start("farpost")); assert(zch_fight.kill_all("t") == 0 and zch_fight.current().cleared)
print("ALL OK")
