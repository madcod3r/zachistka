-- zch_dev: подписи кнопок меню тестов (F8). Запуск: lua5.1 tests/zch_dev_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
ini_file = function() return { r_string_ex = function(_, sec, key) return sec == "dev" and key == "money_step" and "5000" or nil end } end
local TR = { st_zch_dev_money = "+%d RU", st_zch_dev_jump = "Jump: %s" }
game = { translate_string = function(id) return TR[id] or id end }
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_dev.script")), env)()
-- у денег в подписи сумма шага, а не «%d»
assert(env.label("money") == "+5000 RU", env.label("money"))
assert(env.label("clear_zone") == "st_zch_dev_clear_zone", "other labels as is")
-- списки окна: зоны по порядку zones.ltx с названиями, энкаунтеры текущей зоны со звёздами
env.zch_encounters = { zones = function() return { { name = "cordon" }, { name = "agroprom" } } end,
	list = function() return { { group = "agr_nii", smart = "agr_smart_terrain_1_6", difficulty = 5 } } end,
	get = function(g) return g == "agr_nii" and {} or nil end }
env.zch_relocate = { zone_title = function(z) return z == "agroprom" and "Agroprom" or z end }
local zc = env.zone_choices()
assert(#zc == 2 and zc[2][1] == "agroprom" and zc[2][2] == "Agroprom")
local ec = env.encounter_choices()
assert(ec[1][1] == "agr_nii" and ec[1][2] == "st_agr_smart_terrain_1_6_name (5*)", ec[1][2])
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
env.zch_fight.current = function() return { group = "atp" } end
assert(env.act("enc_portal", "agr_nii") == "st_zch_key_fight", "no points of another encounter during a fight")
assert(env.act("portal_here") == "st_zch_key_fight", "no hideout points during a fight")
env.zch_fight.current = function() return { group = "agr_nii" } end
assert(env.fight_group() == "agr_nii", "the fight's encounter is preselected")
assert(env.act("enc_portal", "agr_nii") == "st_zch_dev_point_saved" and saved_point[2] == "back",
	"points of the current fight's encounter - allowed")
-- места врагов большого боя: выбор по кругу, сохранение места, телепорт; у обычного боя их нет
TR.st_zch_dev_post_info = "%d/%d %s %s"
assert(env.act("post_here", "agr_nii") == "st_zch_dev_post_none" and env.act("post_next", nil) == "st_zch_dev_pick_enc")
local big = { group = "big", smart = "s", garrison = true, npcs = { { index = 1, role = "mg", post = { group = "north", lvid = 5, look = 90 } },
	{ index = 2, role = "sniper", post = { group = "east", lvid = 6, look = 0 } } } }
env.zch_encounters.get = function(g) return g == "big" and big or g == "agr_nii" and {} or nil end
env.zch_fight.current = function() return nil end
env.zch_travel.capture_actor_point = function() return { x = 1, level = "l" } end
env.zch_travel.smart_point = function() return { level = "l", gvid = 3 } end
assert(env.act("post_next", "big") == "2/2 st_zch_foe_sniper st_zch_post_east")
assert(env.act("post_here", "big"):find("2/2") and saved_point[1] == "big" and saved_point[2] == "post_2")
assert(env.act("post_next", "big"):find("1/2"), "round")
local went; env.zch_travel.travel = function(p) went = p end
env.level = { vertex_position = function() return { x = 7, y = 8, z = 9 } end }
assert(env.act("post_go", "big") == "st_zch_dev_traveling" and went.x == 7 and went.lvid == 5 and went.gvid == 3)
-- «Обновить магазин»: торговец в сети — пополнить; нет — подсказка
local restocked
env.zch_economy = { trader_object = function() return nil, "offline" end, restock = function(n) restocked = n end }
assert(env.act("restock") == "st_zch_dev_restock_no_trader" and not restocked, "no trader - nothing restocked")
local trader = { alive = function() return true end }
env.zch_economy.trader_object = function() return trader end
assert(env.act("restock") == "st_zch_dev_restock_done" and restocked == trader, "the trader is restocked")
-- переключатель «При смерти»: подпись показывает, что включено
local safe = false
env.zch_death = { is_safe = function() return safe end, toggle_safe = function() safe = not safe; return safe end }
assert(env.label("safe_death") == "st_zch_dev_safe_death_lost")
assert(env.act("safe_death") == "st_zch_dev_safe_death_on" and env.label("safe_death") == "st_zch_dev_safe_death_kept")
assert(env.act("safe_death") == "st_zch_dev_safe_death_off")
-- комплект «Прыжка» надевается после переезда, один раз
local state, events, equipped = { dev_equip = { 11, 12 } }, {}, nil
env.zch_main = { state = function() return state end, log = function() end }
env.zch_test = { equip = function(ids) equipped = ids end }
env.CreateTimeEvent = function(_, _, _, fn) events[#events + 1] = fn end
env.equip_pending()
assert(state.dev_equip == nil and #events == 1, "equip scheduled, pending cleared")
events[1]()
assert(equipped and equipped[2] == 12, "kit equipped")
env.equip_pending(); assert(#events == 1, "nothing pending - nothing scheduled")
print("ALL OK")
