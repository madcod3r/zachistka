-- zch_dev: подписи кнопок меню тестов (F8). Запуск: lua5.1 tests/zch_dev_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local TR = { st_zch_dev_jump = "Jump: %s" }
game = { translate_string = function(id) return TR[id] or id end }
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_dev.script")), env)()
assert(env.label("reset_zone") == "st_zch_dev_reset_zone")
-- списки окна: зоны по порядку zones.ltx с названиями, энкаунтеры текущей зоны со звёздами
env.zch_encounters = { title = function(e) return "T_" .. e.group end, zones = function() return { { name = "cordon" }, { name = "agroprom" } } end,
	list = function() return { { group = "agr_nii", smart = "agr_smart_terrain_1_6", difficulty = 5 } } end,
	get = function(g) return g == "agr_nii" and {} or nil end }
env.zch_relocate = { zone_title = function(z) return z == "agroprom" and "Agroprom" or z end }
local zc = env.zone_choices()
assert(#zc == 2 and zc[2][1] == "agroprom" and zc[2][2] == "Agroprom")
local ec = env.encounter_choices()
assert(ec[1][1] == "agr_nii" and ec[1][2] == "T_agr_nii (5*)", ec[1][2])
-- действие получает выбранное в списке; без выбора — подсказка, неизвестное — не роняет
local saved_point
env.zch_fight = { current = function() return nil end }
env.zch_travel = { is_busy = function() return false end, capture_actor_point = function() return { x = 1 } end }
env.zch_relocate.is_relocating = function() return false end
env.zch_points = { set_encounter = function(g, k, p) saved_point = { g, k, p }; return true end }
env.zch_main = { log = function() end, state = function() return {} end }
assert(env.act("enc_portal", nil) == "st_zch_dev_pick_enc")
assert(env.act("enc_portal", "agr_nii") == "st_zch_dev_point_saved" and saved_point[2] == "back" and saved_point[3].x == 1,
	"one button - landing and return in one point (back is set last)")
assert(env.act("jump", nil) == "st_zch_dev_pick_zone")
assert(env.act("nope") == "unknown action nope")
for _, list in ipairs({ env.ENC_ACTIONS, env.HIDEOUT_ACTIONS, env.OTHER_ACTIONS }) do
	for _, name in ipairs(list) do assert(not env.act(name):find("unknown action", 1, true), name) end
end
env.zch_fight.current = function() return { group = "atp" } end
assert(env.act("enc_portal", "agr_nii") == "st_zch_key_fight", "no points of another encounter during a fight")
assert(env.act("portal_here") == "st_zch_key_fight", "no hideout points during a fight")
env.zch_fight.current = function() return { group = "agr_nii" } end
assert(env.fight_group() == "agr_nii", "the fight's encounter is preselected")
assert(env.act("enc_portal", "agr_nii") == "st_zch_dev_point_saved" and saved_point[2] == "back",
	"points of the current fight's encounter - allowed")
-- «в убежище»: в бою нельзя; все убиты — входит в портал возврата, он же закрывает бой (автор 2026-12-31)
local entered
env.zch_portal = { enter_open = function(kind) entered = kind; return true end }
assert(env.act("to_hideout") == "st_zch_key_fight" and not entered)
-- «сброс зоны» посреди боя бросает и бой
local log = {}
env.zch_fight.stop = function(why, all) log[#log + 1] = why .. tostring(all) end
env.zch_task = { finish = function(r) log[#log + 1] = r end }
env.zch_portal.close = function(why) log[#log + 1] = why end
env.zch_encounters.current_zone = function() return "agroprom" end; env.zch_encounters.status = function() return 1 end
env.zch_encounters.STATUS_NOT_CLEARED = 1; env.zch_bodies = { clean_old = function() end }
env.act("reset_zone"); assert(table.concat(log, " ") == "resettrue fail reset", table.concat(log, " "))
env.zch_fight.current = function() return { group = "agr_nii", cleared = true } end
log = {}; env.act("reset_zone"); assert(#log == 0, "cleared: the way back stays")
assert(env.act("to_hideout") == "st_zch_dev_traveling" and entered == "back")
-- галочка «гир остаётся»: подпись одна, состояние показывает сама галочка
local safe = false
env.zch_death = { is_safe = function() return safe end, toggle_safe = function() safe = not safe; return safe end }
assert(env.CHECK_ACTION == "safe_death" and env.label("safe_death") == "st_zch_dev_safe_death")
assert(env.act("safe_death") == "st_zch_dev_safe_death_on" and safe)
assert(env.act("safe_death") == "st_zch_dev_safe_death_off")
-- гир: список тиров, что внутри, выдача в рюкзак (ничего не надевать); «Прыжок» вещей не даёт
local KITS = { kit_t1 = "a", kit_t2 = "b" }
env.ini_file = function() return { r_string_ex = function(_, _, key) return KITS[key] end } end
local given, events, equipped = nil, {}, nil
env.zch_test = { parse_kit = function(s) return { { section = "wpn_" .. s, count = 1 }, { section = "ammo_x", count = 6 }, { section = "upgr", count = 2 },
	{ section = "medkit", count = 4 }, { section = "jgut", count = 1 }, { section = "toolkit_r5", count = 1 } } end,
	give_kit = function(kit) given = kit; return { 11, 12 } end, equip = function(ids, in_bag) equipped = { ids, in_bag } end }
env.zch_loot = { item_name = function(s) return "N:" .. s end }
env.CreateTimeEvent = function(_, _, _, fn) events[#events + 1] = fn end
TR.st_zch_dev_kit_item, TR.st_zch_dev_kit_given = "T%d: %s", "given %d"
TR.st_zch_dev_kit_ammo, TR.st_zch_dev_kit_medicine, TR.st_zch_dev_kit_repair = "a%d", "m%d", "r%d"
local kc = env.kit_choices(); assert(#kc == 2 and kc[2][1] == 2 and kc[2][2] == "T2: N:wpn_b", kc[2][2])
assert(table.concat(env.kit_lines(1), "|") == "N:wpn_a|N:upgr x2|a6|m5|r1"); assert(#env.kit_lines(3) == 0)
assert(env.act("give_kit", nil) == "st_zch_dev_pick_kit" and not given)
assert(env.act("give_kit", 2) == "given 2" and given[1].section == "wpn_b")
events[1](); assert(equipped[1][2] == 12 and equipped[2] == true, "stays in the backpack")
given = nil; env.zch_encounters.zones = function() return {} end
env.zch_relocate.can_start = function() return true end; env.zch_relocate.start = function() return nil end
env.zch_encounters.groups_of = function(z) return z == "cordon" and { "atp", "farm" } or {} end
env.zch_encounters.STATUS_NOT_CLEARED = "not_cleared"
local wrote = {}
env.zch_encounters.status = function(g) return g == "atp" and "cleared" or "not_cleared" end
env.zch_encounters.write_status = function(g, v) wrote[#wrote + 1] = g .. "=" .. v end
assert(env.act("jump", "cordon") == "st_zch_dev_relocating" and not given, "the jump gives nothing")
assert(#wrote == 1 and wrote[1] == "atp=not_cleared", "the target zone starts anew")
print("ALL OK")
