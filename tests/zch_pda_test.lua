-- Тест вкладки «Зачистка» в КПК (этап 3, шаг 0): DXML-кнопка и обёртка pda.set_active_subdialog.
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
assert(table.concat(got, ",") == "eptTasks,eptTaskboard,eptEncyclopedia,eptRadio,eptLogs", table.concat(got, ","))
assert(buttons[2].attr.zch == "1", "our tab in place of the taskboard, same id (J key)")
assert(X.patch_pda_tabs(xml) == nil and #buttons == 5, "not patched twice")
assert(X.PDA_FILES[ [[ui\pda_16.xml]] ] and X.PDA_FILES[ [[ui\pda.xml]] ])
-- без Taskboard-мода: наша кнопка второй
local xml2, buttons2 = fake_xml({ "eptTasks", "eptRanking", "eptLogs" })
assert(X.patch_pda_tabs(xml2) == 3 and buttons2[2].attr.id == "eptTaskboard" and buttons2[3].attr.id == "eptLogs")

-- обёртка: в режиме eptTaskboard — окно zch_ui, вне режима и прочие — оригинал; второй on_game_start не оборачивает
local original_calls = {}
pda = { set_active_subdialog = function(s) original_calls[#original_calls + 1] = s; return "orig:" .. s end }
zch_ui = { pda_tab = function() return "zch-tab" end }
local active = true
zch_main = { is_active = function() return active end }
local callbacks = {}
RegisterScriptCallback = function(name, fn) callbacks[name] = fn end
local P = load("zch_pda")
P.on_game_start(); P.on_game_start()
assert(pda.set_active_subdialog("eptTaskboard") == "zch-tab" and #original_calls == 0)
assert(pda.set_active_subdialog("eptTasks") == "orig:eptTasks" and #original_calls == 1)
active = false
assert(pda.set_active_subdialog("eptTaskboard") == "orig:eptTaskboard", "outside the mode: the taskboard")
-- Taskboard оборачивает поверх на on_game_load — наша обёртка снова встаёт внешней
active = true
local ours = pda.set_active_subdialog
local inner = ours
pda.set_active_subdialog = function(section) if section == "eptTaskboard" then return "taskboard" end return inner(section) end
assert(pda.set_active_subdialog("eptTaskboard") == "taskboard", "the bug: taskboard on top")
callbacks.actor_on_first_update()
assert(pda.set_active_subdialog("eptTaskboard") == "zch-tab", "ours on top again")
assert(P.ensure_outer() == false, "already outer: no extra layer")
active = false
assert(pda.set_active_subdialog("eptTaskboard") == "taskboard", "outside the mode: the taskboard")
-- слот до КПК: 3D КПК (8) не запоминается, закрытие вернёт оружие
local slot = 2
db = { actor = { active_slot = function() return slot end } }
assert(P.weapon_slot() == 0)
callbacks.actor_on_update(); slot = 8; callbacks.actor_on_update()
assert(P.weapon_slot() == 2, "pda slot not remembered")
slot = 3; callbacks.actor_on_update(); assert(P.weapon_slot() == 3)
print("ALL OK")
