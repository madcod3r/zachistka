-- Тест zch_loot (шаг 2.2): снаряжение врагов из тиров по ролям. Запуск: lua5.1 tests/zch_loot_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local SCRIPTS = ROOT .. "/mod/gamedata/scripts"
local CONFIGS = ROOT .. "/mod/gamedata/configs"
local logged = {}
local function log_has(s) for _, l in ipairs(logged) do if l:find(s, 1, true) then return true end end end

local function parse_file(path)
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
	return secs, order
end
local overrides = {}   -- путь -> { секция = { ключ = значение } } поверх файла
function ini_file(path)
	local secs, order = parse_file(path)
	for s, keys in pairs(overrides[path] or {}) do
		if keys == false then secs[s] = nil else
			secs[s] = secs[s] or {}; order[s] = order[s] or {}
			for k, v in pairs(keys) do if secs[s][k] == nil then order[s][#order[s] + 1] = k end; secs[s][k] = v end
		end
	end
	return {
		section_exist = function(_, s) return secs[s] ~= nil end,
		line_count = function(_, s) return #(order[s] or {}) end,
		r_line_ex = function(_, s, i) local k = order[s][i + 1]; return true, k, secs[s][k] end,
		r_string_ex = function(_, s, k) if secs[s] and secs[s][k] and secs[s][k] ~= "" then return secs[s][k] end end,
	}
end
ini_sys = { section_exist = function() return true end, r_string_ex = function() return "x.ogf" end }

zch_mcm = { get = function() return nil end }   -- без MCM: заряженных стволов нет (charged_chance 0)
local run_id, rolls, zone_tier = "run-a", {}, 1
zch_main = { log = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end,
	state = function() return { run_id = run_id } end }
zch_encounters = {
	ROLES = { assault = true, sniper = true, mg = true, shotgun = true, commander = true },
	FACTIONS = { stalker = true, bandit = true, army = true, dolg = true, freedom = true, csky = true,
		ecolog = true, killer = true, monolith = true, renegade = true, greh = true, isg = true },
	zone_tier = function() return zone_tier end,
	roll = function(g) return rolls[g] or 0 end,
	is_lair = function(enc) return enc.type == "monsters" end,
}
local function load(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)()
	return env
end
local T = load("zch_tiers")
local L = load("zch_loot")
local function in_list(x, list) for _, v in ipairs(list) do if v == x then return true end end end

-- 1. генератор: детерминирован, в границах, разные seed — разные ряды
local a, b, c = L.new_rng(42), L.new_rng(42), L.new_rng(43)
local same, diff = true, false
for _ = 1, 50 do
	local x, y, z = a(7), b(7), c(7)
	assert(x >= 1 and x <= 7)
	if x ~= y then same = false end
	if x ~= z then diff = true end
end
assert(same and diff)
local r = L.new_rng(1); for _ = 1, 100 do local v = r(); assert(v >= 0 and v <= 99) end
assert(L.hash("abc") == L.hash("abc") and L.hash("abc") ~= L.hash("abd") and L.hash("") == 5381)

-- 2. роли в T1 (Кордон)
local enc = { group = "atp", faction = "bandit" }
local npcs = {
	{ role = "assault", rank = "novice" }, { role = "shotgun", rank = "novice" },
	{ role = "sniper", rank = "trainee" }, { role = "mg", rank = "veteran" }, { role = "commander", rank = "veteran" },
}
local plan = L.plan(enc, npcs)
assert(in_list(plan[1].weapon, T.weapons(1, "smg")) and plan[1].tier == 1, "T1 assault -> smg (no rifles in T1)")
assert(in_list(plan[2].weapon, T.weapons(1, "shotgun")))
assert(in_list(plan[3].weapon, T.weapons(1, "sniper")))
assert(in_list(plan[4].weapon, T.weapons(2, "mg")) and plan[4].tier == 2, "mg: next tier (tier_bonus 1)")
assert(in_list(plan[5].weapon, T.weapons(2, "rifle")) and plan[5].tier == 2, "commander: next-tier rifle")
assert(plan[5].helmet and in_list(plan[5].helmet, T.helmets(1)), "commander: helmet 100%")
-- потолок бонуса энкаунтера (АТП: tier_bonus = 0) — командир и пулемётчик со стволом тира зоны
local capped = L.plan({ group = "atp", faction = "bandit", tier_bonus = 0 }, npcs)
assert(capped[5].tier == 1 and in_list(capped[5].weapon, T.weapons(1, "smg")), "capped commander: T1 smg")
assert(capped[4].tier == 1, "capped mg: T1")
assert(capped[1].weapon == plan[1].weapon, "others unchanged")
for i = 1, #plan do
	assert(in_list(plan[i].outfit, T.outfits(1, "bandit")), "bandit or common T1 outfit")
	assert(plan[i].secondary == nil or in_list(plan[i].secondary, T.weapons(1, "pistol")))
end

-- 3. детерминизм: тот же забег/энкаунтер/ролл -> то же; другой ролл или забег -> другое
local function sig(p) local t = {}; for i = 1, #p do t[i] = L.describe(p[i]) end; return table.concat(t, " | ") end
local base = sig(plan)
assert(sig(L.plan(enc, npcs)) == base, "same fight -> same gear")
local many = {}
for _ = 1, 30 do many[#many + 1] = { role = "assault", rank = "novice" } end
local base_many = sig(L.plan(enc, many))
rolls.atp = 1
assert(sig(L.plan(enc, many)) ~= base_many, "after a clear-out (roll+1) the gear changes")
rolls.atp = nil; run_id = "run-b"
assert(sig(L.plan(enc, many)) ~= base_many, "another run -> other gear")
run_id = "run-a"
assert(sig(L.plan(enc, many)) == base_many)
-- разнообразие: 30 штурмовиков получают больше одного вида ПП
local kinds = {}; for _, g in ipairs(L.plan(enc, many)) do kinds[g.weapon] = true end
local nk = 0; for _ in pairs(kinds) do nk = nk + 1 end
assert(nk >= 4, "variety: " .. nk)

-- 4. состав главнее таблицы: секция — она, "-" (false) — своё из профиля
local fixed = L.plan(enc, { { role = "assault", rank = "novice", weapon = "wpn_custom_gun", outfit = false } })[1]
assert(fixed.weapon == "wpn_custom_gun" and fixed.tier == nil and fixed.outfit == nil)
-- правка одного NPC не меняет снаряжение остальных
local edited = { npcs[1], { role = "commander", rank = "novice", weapon = "wpn_x" }, npcs[3], npcs[4], npcs[5] }
local p2 = L.plan(enc, edited)
assert(L.describe(p2[1]) == L.describe(plan[1]) and L.describe(p2[5]) == L.describe(plan[5]))

-- 5. командир — ствол следующего тира (T2 -> T3); тира выше нет — тир зоны (T5 -> T6 нет -> T5)
zone_tier = 2
local p3 = L.plan(enc, { { role = "commander", rank = "veteran" }, { role = "assault", rank = "novice" } })
assert(in_list(p3[1].weapon, T.weapons(3, "rifle")) and p3[1].tier == 3, "T2 commander -> T3 gun")
assert(in_list(p3[2].weapon, T.weapons(2, "rifle")), "T2 assault -> rifle")
zone_tier = 5
local p3b = L.plan(enc, { { role = "commander", rank = "veteran" } })
assert(in_list(p3b[1].weapon, T.weapons(5, "rifle")) and p3b[1].tier == 5, "no T6 -> zone tier")
zone_tier = 1

-- 6. нет правил роли / неизвестный класс — запись в лог, без ошибки Lua
overrides["zch\\tiers.ltx"] = { role_sniper = false, role_mg = { classes = "rifle, laser" } }
L.reload()
local p4 = L.plan(enc, { { role = "sniper", rank = "novice" }, { role = "mg", rank = "novice" } })
assert(p4[1].weapon == nil and log_has("no [role_sniper]"))
assert(log_has("[role_mg] unknown weapon class laser") and in_list(p4[2].weapon, T.weapons(2, "rifle")))
overrides = {}; L.reload()

-- 7. строка для лога
assert(L.describe({ weapon = "wpn_ak74", tier = 2, secondary = "wpn_pb", outfit = "novice_outfit", helmet = "helm_bandana" })
	== "wpn_ak74 (T2) + wpn_pb, novice_outfit, helm_bandana")
assert(L.describe({}) == "own weapon, own outfit")

-- 8. состояние лута (шаг 2.3): диапазоны MCM, перепутанные границы, командир
local mcm = { cond_min = 50, cond_max = 80, cond_cmd_min = 80, cond_cmd_max = 95 }
zch_mcm = { get = function(k) return mcm[k] end }
for _ = 1, 200 do
	local c = L.roll_condition("assault"); assert(c >= 0.5 and c <= 0.8)
	c = L.roll_condition("commander"); assert(c >= 0.8 and c <= 0.95)
end
mcm.cond_min, mcm.cond_max = 90, 30
for _ = 1, 50 do local c = L.roll_condition("mg"); assert(c >= 0.3 and c <= 0.9, "min > max -> swapped") end
mcm.cond_min, mcm.cond_max = 0, 500
for _ = 1, 50 do local c = L.roll_condition("mg"); assert(c >= 0.01 and c <= 1, "clamped to 1..100%") end

-- 9. чистый труп (шаг 2.6): GAMMA ничего не кладёт врагам режима, с трупа убирается всё, кроме снаряжения
local fight_npcs, active = { [77] = { role = "assault" } }, true
zch_fight = { npc_record = function(id) return fight_npcs[id] end }
zch_main.is_active = function() return active end
zch_main.dbg = function() end
local original_calls = 0
death_manager = { create_release_item = function() original_calls = original_calls + 1; return 555 end }
local registered = {}
RegisterScriptCallback = function(name, fn) registered[name] = fn end
L.on_game_start(); L.on_game_start()   -- повторный вызов не оборачивает дважды
local function npc_obj(id, inv, sec)
	return { id = function() return id end, section = function() return sec or "stalker" end,
		iterate_inventory = function(self, fn, obj) for _, it in ipairs(inv or {}) do
			fn(obj, { id = function() return it.id end, section = function() return it.section end, gear = it.gear }) end end }
end
assert(death_manager.create_release_item(npc_obj(77)) == nil and original_calls == 0, "mode enemy: no GAMMA loot")
assert(death_manager.create_release_item(npc_obj(78)) == 555 and original_calls == 1, "other npc")
assert(death_manager.create_release_item(npc_obj(79, nil, "zch_enc_bandit_1")) == nil and original_calls == 1,
	"mode enemy after the fight (record gone): by section")
active = false
assert(death_manager.create_release_item(npc_obj(77)) == 555 and original_calls == 2, "mode off")
active = true
zch_economy = { gear_kind = function(item) return item.gear end,
	is_damaged_ammo = function(sec) return sec:find("_bad$") ~= nil end }
IsAmmo = function(item) return item:section():find("^ammo_") ~= nil end
local released, alive_ids = {}, { [1] = true, [2] = true, [3] = true, [4] = true }
alife_object = function(id) return alive_ids[id] and {} or nil end
alife_release_id = function(id) released[#released + 1] = id end
local corpse = npc_obj(77, { { id = 1, section = "wpn_ak74", gear = "weapon" }, { id = 2, section = "bread" },
	{ id = 3, section = "novice_outfit", gear = "armor" }, { id = 4, section = "wpn_knife" }, { id = 5, section = "gone" },
	{ id = 6, section = "ammo_9x19_fmj" }, { id = 7, section = "ammo_9x19_fmj_bad" } })
alive_ids[6], alive_ids[7] = true, true
assert(L.strip_corpse(corpse) == 4)
assert(table.concat(released, ",") == "2,4,7", "junk, knife, damaged ammo removed; gear and good ammo kept")
-- колбэк смерти: через секунду состояние и чистка
local timers = {}
CreateTimeEvent = function(a, b, delay, fn) timers[#timers + 1] = fn end
level = { object_by_id = function(id) return id == 77 and corpse or nil end }
itms_manager = { process_item = function() end }
released = {}
registered.npc_on_death_callback(corpse)
assert(#timers == 1 and timers[1]() == true and #released == 3)

-- 10. превью лута (шаг 2.4): сводка по видам, тир выше зоны, своё снаряжение, совпадение с боем
active = true
local sum = L.summary({
	{ weapon = "wpn_a", tier = 1, outfit = "o1", helmet = "h1" },
	{ weapon = "wpn_a", tier = 1, secondary = "wpn_p", outfit = "o1" },
	{ weapon = "wpn_c", tier = 2, outfit = "o2", helmet = "h1" },
	{ outfit = nil },
})
assert(#sum.weapons == 3 and sum.weapons[1].sec == "wpn_c" and sum.weapons[1].tier == 2, "higher tier first")
assert(sum.weapons[2].sec == "wpn_a" and sum.weapons[2].count == 2, "then by count")
assert(sum.weapons[3].sec == "wpn_p" and sum.weapons[3].tier == nil)
assert(sum.own_weapon == 1 and sum.own_outfit == 1)
assert(#sum.outfits == 2 and sum.outfits[1].sec == "o1" and sum.outfits[1].count == 2)
assert(#sum.helmets == 1 and sum.helmets[1].count == 2)

local names = { wpn_a = "Gun A", wpn_c = "Gun C" }
ui_item = { get_sec_name = function(sec) return names[sec] or "" end }
assert(L.item_name("wpn_a") == "Gun A" and L.item_name("o1") == "o1", "no name -> section")
ui_item = { get_sec_name = function() error("broken") end }
assert(L.item_name("wpn_a") == "wpn_a", "name lookup error -> section")
ui_item = nil

game = { translate_string = function(id) return ({ st_zch_loot_cond = "cond %d-%d%%",
	st_zch_loot_cond_cmd = ", cmd %d-%d%%" })[id] or id end }
mcm = { cond_min = 50, cond_max = 80, cond_cmd_min = 80, cond_cmd_max = 95, enemy_mult = 1 }
zch_fight.scaled_npcs = function(list, mult)
	assert(mult == 1); local out = {}; for i, n in ipairs(list) do out[i] = n end; return out
end
local enc2 = { group = "atp", faction = "bandit", npcs = npcs }
local lines = L.preview_lines(enc2)
assert(lines[1] == "st_zch_loot_weapons" and lines[#lines] == "cond 50-80%, cmd 80-95%", lines[#lines])
local text = L.preview_text(enc2)
assert(text == table.concat(lines, "\\n") and text:find("(T2)", 1, true), "commander/mg: next tier marked")
-- превью = бой: те же предметы, что в plan() для того же состава
local all = {}; for _, g in ipairs(L.plan(enc2, npcs)) do all[g.weapon] = true; all[g.outfit] = true end
for sec in pairs(all) do assert(text:find(sec, 1, true), "preview lists " .. sec) end
assert(L.preview_text(enc2) == text, "deterministic until the fight")
rolls.atp = 1
assert(L.preview_text({ group = "atp", faction = "bandit", npcs = many }) ~=
	(function() rolls.atp = nil; return L.preview_text({ group = "atp", faction = "bandit", npcs = many }) end)(),
	"after a clear-out the preview changes")
-- без командира — без его диапазона; "-" в составе -> своё снаряжение
local lines2 = L.preview_lines({ group = "x", faction = "bandit",
	npcs = { { role = "assault", rank = "novice", weapon = false, outfit = false } } })
assert(lines2[#lines2] == "cond 50-80%")
assert(lines2[1] == "st_zch_loot_weapons" and lines2[2] == "  st_zch_loot_own")

-- 11. заряженный ствол (шаг 2.8): только командир, шанс MCM, прицел-вариант, апгрейды по сторонам ряда
local function up(sec, prop) return { section = sec, prop = { prop or "prop_damage" } } end
utils_item = { get_upgrades_tree = function(w)
	return {
		[1] = { up(w .. "_1a"), up(w .. "_1b"), up(w .. "_1c"), up(w .. "_1d"), up(w .. "_1e"), up(w .. "_1f") },
		[2] = { up(w .. "_2a"), up(w .. "_2b"), up(w .. "_2c", "prop_not_available"), up(w .. "_2d") },
		[3] = { up(w .. "_3a"), up(w .. "_3b") },
	} end }
local variants = {}
ini_sys = {
	section_exist = function(_, s) return variants[s] ~= false end,
	r_string_ex = function(_, s, k) if k == "scopes" then return "kobra, nope, okp, ots2_upgr_kit" end; return k == "visual" and "x.ogf" or nil end,
}
mcm = { cond_min = 50, cond_max = 80, cond_cmd_min = 80, cond_cmd_max = 95, enemy_mult = 1, charged_chance = 100 }
L.reload()
local squad = { { role = "assault", rank = "novice" }, { role = "commander", rank = "veteran" },
	{ role = "commander", rank = "veteran", weapon = "wpn_fixed" } }
local enc2 = { group = "atp", faction = "bandit", tier_bonus = 0 }
variants = {}
local got = L.plan(enc2, squad, "seed-1")
assert(got[1].charged == nil, "assault never charged")
assert(got[3].charged == nil, "weapon from the composition: not charged")
local ch = assert(got[2].charged, "commander charged at 100%")
assert(ch.scope == "kobra" or ch.scope == "nope" or ch.scope == "okp", "not an upgrade kit: " .. tostring(ch.scope))
assert(L.weapon_section(got[2]) == got[2].weapon .. "_" .. ch.scope, "spawned as the scope variant")
assert(#ch.upgrades >= 2 and #ch.upgrades <= 6, "2..3 rows (tree has 3), up to 2 per row: " .. #ch.upgrades)
local w = got[2].weapon
for _, u in ipairs(ch.upgrades) do
	assert(not u:find("_1e") and not u:find("_1f"), "max_tier 2: columns 5-6 never")
	assert(u ~= w .. "_2c" and u ~= w .. "_2d", "unavailable upgrade breaks the row")
	local row = u:sub(#w + 2, #w + 2)
	for _, v in ipairs(ch.upgrades) do
		if v ~= u and v:sub(#w + 2, #w + 2) == row then
			local s1, s2 = u:byte(-1) % 2, v:byte(-1) % 2
			assert(s1 == s2, "one side per row: " .. u .. " / " .. v)
		end
	end
end
-- детерминирован: тот же бой — тот же заряд; превью его не выдаёт
local again = L.plan(enc2, squad, "seed-1")
assert(again[2].charged.scope == ch.scope and table.concat(again[2].charged.upgrades, ",") == table.concat(ch.upgrades, ","))
assert(L.describe(got[2]):find("CHARGED", 1, true), "debug log shows it")
-- прицелы без вариант-секции не выбираются
variants = { [w .. "_kobra"] = false, [w .. "_nope"] = false }
assert(table.concat(L.scope_variants(w), ",") == "okp")
variants = { [w .. "_kobra"] = false, [w .. "_nope"] = false, [w .. "_okp"] = false }
local no_scope = L.plan(enc2, squad, "seed-1")[2]
assert(no_scope.charged and no_scope.charged.scope == nil and L.weapon_section(no_scope) == no_scope.weapon,
	"no scope variant: plain gun, still upgraded")
-- шанс 0 — никогда
mcm.charged_chance = 0
for i = 1, 20 do assert(L.plan(enc2, squad, "s" .. i)[2].charged == nil) end
-- шанс 15: примерно 15% командиров на 400 боях
mcm.charged_chance = 15
local hits = 0
for i = 1, 400 do if L.plan(enc2, squad, "c" .. i)[2].charged then hits = hits + 1 end end
assert(hits > 30 and hits < 95, "about 15%: " .. hits)
-- состояние 95..100
for _ = 1, 30 do local c = L.roll_charged_condition(); assert(c >= 0.95 and c <= 1) end

-- 12. после смерти: апгрейды ставятся с force_upgrade, сообщение; без заряда — ничего
local installed, forced, msg = {}, {}, nil
inventory_upgrades = { force_upgrade = false }
actor_menu = { set_msg = function(_, t) msg = t end }
game = game or {}; game.translate_string = function(id) return id end
ui_item = { get_sec_name = function(s) return "Name " .. s end }
local gun = { section = function() return "wpn_bizon_kobra" end,
	install_upgrade = function(_, u) forced[#forced + 1] = inventory_upgrades.force_upgrade
		if u == "bad" then error("no such upgrade") end; installed[#installed + 1] = u end }
level = { object_by_id = function(id) return id == 900 and gun or nil end }
fight_npcs = { [77] = { role = "commander", charged = { item_id = 900, upgrades = { "u1", "bad", "u2" } } },
	[78] = { role = "assault" } }
-- запасной ствол появляется только на трупе, один раз
do
	local made, processed = {}, nil
	alife_object = function(id) return { id = id } end
	alife_create_item = function(sec, se) made[#made + 1] = sec .. "@" .. se.id; return { id = 555 } end
	itms_manager = { process_item = function(sec, id, t) processed = { sec, id, t.cond } end }
	fight_npcs[79] = { role = "assault", sidearm = "wpn_pb" }
	assert(L.give_sidearm(79) and made[1] == "wpn_pb@79" and processed[2] == 555 and processed[3] > 0)
	assert(not L.give_sidearm(79) and not L.give_sidearm(78) and #made == 1); fight_npcs[79] = nil
end
assert(L.charge_weapon(77) == 2 and table.concat(installed, ",") == "u1,u2")
assert(forced[1] == true and forced[3] == true and inventory_upgrades.force_upgrade == false, "force_upgrade only while installing")
assert(log_has("! loot: upgrade bad") and log_has("charged wpn_bizon_kobra from npc 77, 2/3"))
assert(msg and msg:find("st_zch_charged_found Name wpn_bizon_kobra", 1, true))
assert(L.charge_weapon(78) == nil and L.charge_weapon(79) == nil)
-- апгрейд, который движок не поставил (false), не считается; без апгрейдов — без сообщения
msg, installed = nil, {}
gun.install_upgrade = function() return false end
assert(L.charge_weapon(77) == 0 and msg == nil, "nothing installed: no message")

print("ALL OK")
