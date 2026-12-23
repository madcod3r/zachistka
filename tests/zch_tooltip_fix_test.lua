-- zch_tooltip_fix: вылет подсказки улучшения в окне «Подробнее». Запуск: lua5.1 tests/zch_tooltip_fix_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local cb
function RegisterScriptCallback(_, f) cb = f end
zch_main = { dbg = function() end }
local protection = { exo_outfit = 0.2 } -- у оружия защиты нет
better_upgrade_tooltips = setmetatable({ selected_obj_section = "wpn_ak74", selected_obj_id = 1 }, { __index = _G })
local B = better_upgrade_tooltips
function B.get_outfit_value(_, sec, _, _, add) return math.ceil((protection[sec] + add) * 100) end
local calls = 0
ui_itm_details = { UIItemSheet = { Reset = function() calls = calls + 1; return "done" end } }
local F = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_tooltip_fix.script")), F)(); F.on_game_start()

assert(not pcall(B.get_outfit_value, nil, "wpn_ak74", "Shock", nil, 0), "the crash is reproduced")
cb(); cb() -- вторая загрузка не должна обернуть дважды
assert(B.get_outfit_value(nil, "wpn_ak74", "Shock", nil, 0) == 0, "no data - zero, not a crash")
assert(B.get_outfit_value(nil, "exo_outfit", "Shock", nil, 0) == 20, "normal values stay")
local exo = { section = function() return "exo_outfit" end, id = function() return 7 end }
assert(ui_itm_details.UIItemSheet.Reset({}, exo) == "done" and calls == 1, "original Reset runs once")
assert(B.selected_obj_section == "exo_outfit" and B.selected_obj_id == 7, "tooltip uses the item of the window")
better_upgrade_tooltips = nil
assert(F.patch() == false, "no mod - nothing to patch")
print("ALL OK")
