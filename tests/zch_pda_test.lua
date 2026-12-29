-- Тест КПК (этап 3): DXML убирает вкладки, снята клавиша Taskboard, слот до КПК.
-- Запуск: lua5.1 tests/zch_pda_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local function load(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)()
	return env
end
local X = load("modxml_zch")

-- DXML-заглушка: <tab width=550> и 8 кнопок шириной 79 через 68 px, как в GAMMA
local function fake_xml(ids)
	local tab = { attr = { width = "550" } }
	local buttons = {}
	for i, id in ipairs(ids) do buttons[#buttons + 1] = { attr = { id = id, width = "79", x = tostring((i - 1) * 68) } } end
	local x = {}
	function x:query(q)
		if q == "tab" then return { tab } end
		if q == "tab button" then local out = {}; for i, b in ipairs(buttons) do out[i] = b end; return out end
		return {}
	end
	function x:getElementAttr(el) return el.attr end
	function x:setElementAttr(el, a) for k, v in pairs(a) do el.attr[k] = v end end
	function x:removeElement(el)
		for i, b in ipairs(buttons) do if b == el then table.remove(buttons, i); return end end
	end
	function x:insertFromXMLString(str, parent, pos)
		assert(parent == tab)
		table.insert(buttons, pos + 1, { attr = { id = str:match('id="([^"]+)"'), zch = str:match('zch="(%d)"'),
			width = "79", x = "0" } })
	end
	return x, buttons
end
local ids = { "eptTasks", "eptTaskboard", "eptRanking", "eptRelations", "eptContacts", "eptEncyclopedia",
	"eptRadio", "eptLogs" }
local xml, buttons = fake_xml(ids)
assert(X.patch_pda_tabs(xml) == 5)
local got = {}
for i, b in ipairs(buttons) do got[i] = b.attr.id; assert(tonumber(b.attr.x) == (i - 1) * 68, b.attr.id .. " " .. b.attr.x) end
assert(table.concat(got, ",") == "eptTasks,eptZch,eptEncyclopedia,eptRadio,eptLogs", table.concat(got, ","))
assert(X.patch_pda_tabs(xml) == nil and #buttons == 5, "not patched twice")
assert(X.zch_tab_button(79, 27):find('id="eptZch"', 1, true) and X.zch_tab_button(79, 27):find("pda_btn_zch", 1, true))
assert(X.PDA_FILES[ [[ui\pda_16.xml]] ] and X.PDA_FILES[ [[ui\pda.xml]] ])
local xml2, buttons2 = fake_xml({ "eptTasks", "eptLogs" })
assert(X.patch_pda_tabs(xml2) == 3 and buttons2[2].attr.id == "eptZch", "nothing to remove - only our tab added")
assert(X.patch_pda_tabs(xml2) == nil and #buttons2 == 3, "our tab once")

-- клавиша Taskboard снимается на первом апдейте
local callbacks, unregistered = {}, {}
RegisterScriptCallback = function(name, fn) callbacks[name] = fn end
UnregisterScriptCallback = function(name, fn) unregistered[#unregistered + 1] = { name, fn } end
local logs = {}
zch_main = { dbg = function() end, log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end }
local clock = 0
function time_global() return clock end
DIK_keys = { DIK_ESCAPE = 1 }
key_bindings = { kACTIVE_JOBS = 51, kCUSTOM20 = 86 }
function dik_to_bind(k) return k == 25 and 51 or 0 end
local P = load("zch_pda")
P.on_game_start()
assert(P.unbind_taskboard_key() == false, "no taskboard module")
local key_fn = function() end
ui_pda_taskboard_tab = { on_key_release = key_fn }
callbacks.actor_on_first_update()
assert(#unregistered == 1 and unregistered[1][1] == "on_key_release" and unregistered[1][2] == key_fn)
-- слот до КПК: 3D КПК (8) не запоминается, закрытие вернёт оружие
local slot = 2
db = { actor = { active_slot = function() return slot end } }
assert(P.weapon_slot() == 0)
callbacks.actor_on_update(); slot = 8; callbacks.actor_on_update()
assert(P.weapon_slot() == 2, "pda slot not remembered")
slot = 3; callbacks.actor_on_update(); assert(P.weapon_slot() == 3)
-- убрать КПК: в руки — оружие, что было до него
local items, asked = { [2] = true, [3] = true }, {}
db.actor.item_in_slot = function(_, s) return items[s] and {} or nil end
db.actor.activate_slot = function(_, s) asked[#asked + 1] = s end
local function at(ms, s) clock, slot = ms, s; callbacks.actor_on_update() end
slot = 8; P.put_away(); assert(#asked == 1 and asked[1] == 3)
at(500, 8); assert(#asked == 1, "the hide animation is still going")
at(900, 3); assert(#asked == 1 and #logs == 0, "the normal case: nothing to fix")
-- КПК вернулся в руки — снова оружие, и строка в логе
callbacks.on_key_press(25); at(1300, 8)
assert(#asked == 2 and asked[2] == 3 and logs[1]:find("pda key 400 ms ago", 1, true), logs[1])
at(1400, 8); assert(#asked == 2, "not every frame")
at(1500, 3); at(5000, 8); assert(#asked == 2 and logs[2]:find("in hands 5000 ms", 1, true), "later the player takes it himself")
at(5100, 8); assert(#logs == 2, "logged once")
-- КПК так и не ушёл; клавиша отменила смену — руки пустые; чужая анимация — не трогаем
at(10000, 3); P.put_away(); at(11600, 8); assert(#asked == 4)
P.put_away(); at(12200, 0); assert(#asked == 5, "another animation: empty hands are left alone")
callbacks.on_key_press(25); at(12300, 0); assert(#asked == 6 and asked[6] == 3)
-- игрок взял другое оружие — не мешаем
at(20000, 3); P.put_away(); at(20500, 2); at(20600, 8); assert(#asked == 7)
-- прежний слот опустел — другое оружие, а не КПК
at(30000, 3); items[3] = nil; slot = 8; P.put_away(); assert(asked[#asked] == 2 and logs[#logs]:find("slot 3 is empty", 1, true))
print("ALL OK")
