-- Тест zch_autoloot: автолутер GAMMA в режиме берёт стволы и броню целиком. Запуск: lua5.1 tests/zch_autoloot_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logged = {}
local active = true
zch_main = { is_active = function() return active end, dbg = function() end,
	log = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end }
function IsOutfit(o) return o.kind == "outfit" end
function IsHeadgear(o) return o.kind == "helmet" end
function IsWeapon(o) return o.kind == "gun" or o.kind == "knife" end
function IsMelee(o) return o.kind == "knife" end
function IsItem() return false end
db = { actor = { name = "actor" } }

local calls = {}
local function item(kind) return { kind = kind, section = function() return kind end } end
local corpse_items = { item("gun"), item("outfit"), item("helmet"), item("knife"), item("ammo") }
local moved = {}
local corpse = { transfer_item = function(_, obj, to) assert(to == db.actor); moved[#moved + 1] = obj.kind end }
z_auto_looter = {
	cond_weapon_disassemble = function() calls[#calls + 1] = "cond_weapon"; return true end,
	cond_armor_disassemble = function() calls[#calls + 1] = "cond_armor"; return true end,
	cond_ammo_disassemble = function() calls[#calls + 1] = "cond_ammo"; return true end,
	handle_strip = function() calls[#calls + 1] = "strip" end,
	handle_loot = function() calls[#calls + 1] = "loot" end,
	continue_looter = function() calls[#calls + 1] = "continue" end,
	collect_items = function() return corpse_items end,
}
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_autoloot.script")), env)()
env.on_game_start(); env.on_game_start()   -- второй раз не оборачивает повторно
local al = z_auto_looter

-- в режиме: не разбирать, не снимать детали, забрать огнестрел и броню
assert(al.cond_weapon_disassemble(item("gun")) == false and al.cond_armor_disassemble(item("outfit")) == false)
assert(al.cond_ammo_disassemble(item("ammo")) == false, "ammo not broken into powder and bullets")
assert(#calls == 0, "originals not asked")
al.handle_strip(corpse)
assert(calls[1] == "continue", "no stripping, straight on")
al.handle_loot(corpse)
assert(calls[2] == "loot", "original loot runs first")
table.sort(moved)
assert(table.concat(moved, ",") == "gun,helmet,outfit", table.concat(moved, ","))

-- вне режима — как было
active = false; calls = {}; moved = {}
assert(al.cond_weapon_disassemble(item("gun")) == true and al.cond_armor_disassemble(item("outfit")) == true)
assert(al.cond_ammo_disassemble(item("ammo")) == true); calls = {}
al.handle_strip(corpse); al.handle_loot(corpse)
assert(calls[1] == "strip" and calls[2] == "loot" and #moved == 0)

-- без автолутера — запись в лог, без ошибки
z_auto_looter = nil
env.on_game_start()
assert(logged[#logged]:find("no GAMMA autolooter", 1, true))
print("ALL OK")
