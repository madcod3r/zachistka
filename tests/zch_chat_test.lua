-- Тест zch_chat: реплики врагов сообщениями КПК, как у GAMMA. Запуск: lua5.1 tests/zch_chat_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local got = {}
db = { actor = { give_game_news = function(_, who, what, icon, delay, ms) got[#got + 1] = { who, what, icon, delay, ms } end } }
local C = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(ROOT .. "/mod/gamedata/scripts/zch_chat.script")), C)()
assert(C.add("Boss", "left", 5, "ui_npc_u_1") and got[1][1] == "Boss" and got[1][2] == "left" and got[1][3] == "ui_npc_u_1" and got[1][4] == 0 and got[1][5] == 5000)
assert(C.add("Boss", "left", 5) and got[2][3] == "ui_inGame2_PDA_icon_secret", "no portrait")
db.actor = nil; assert(not C.add("Boss", "left", 5) and #got == 2)
print("ALL OK")
