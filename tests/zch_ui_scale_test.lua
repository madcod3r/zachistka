-- Тест zch_ui_scale: X окон на широком экране (как _16 XML). Запуск: lua5.1 tests/zch_ui_scale_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local wide = false
utils_xml = { is_widescreen = function() return wide end }
local U = setmetatable({}, { __index = _G }); zch_ui_scale = U
setfenv(assert(loadfile(SCRIPTS .. "/zch_ui_scale.script")), U)()

assert(U.x(272) == 272 and U.w(480) == 480, "4:3 - as is")
wide = true
assert(U.x(512) == 512, "centre stays")
assert(U.x(173) == 241 and U.w(677) == 542, "like Anomaly message_box_16 (240 / 541)")
assert(U.x(272) == 320 and U.w(480) == 384, "F8 window: same as zch_dev_16.xml background")
utils_xml = nil
assert(U.x(272) == 272, "no utils_xml - as is")
print("ALL OK")
