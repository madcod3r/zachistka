-- Тест вкладки «Зачистка» в КПК (этап 3, шаг 0): DXML-кнопка и обёртка pda.set_active_subdialog.
-- Запуск: lua5.1 tests/zch_pda_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local function load(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)()
	return env
end
local X = load("modxml_zch")

-- DXML-заглушка: <tab width=550> и 8 кнопок шириной 79
local function fake_xml(ids)
	local tab = { attr = { width = "550" } }
	local buttons = {}
	for _, id in ipairs(ids) do buttons[#buttons + 1] = { attr = { id = id, width = "79", x = "0" } } end
	local x = {}
	function x:query(q)
		if q == "tab" then return { tab } end
		if q == "tab button" then return buttons end
		return {}
	end
	function x:getElementAttr(el) return el.attr end
	function x:setElementAttr(el, a) for k, v in pairs(a) do el.attr[k] = v end end
	function x:insertFromXMLString(str, parent, pos)
		assert(parent == tab)
		local id = str:match('id="([^"]+)"')
		table.insert(buttons, pos + 1, { attr = { id = id, width = "79", x = "0" } })
	end
	return x, buttons
end
local ids = { "eptTasks", "eptTaskboard", "eptRanking", "eptRelations", "eptContacts", "eptEncyclopedia",
	"eptRadio", "eptLogs" }
local xml, buttons = fake_xml(ids)
assert(X.patch_pda_tabs(xml) == 9)
assert(buttons[2].attr.id == "eptZachistka", "second tab, after the tasks")
local step = math.floor((550 - 79) / 8)
for i, b in ipairs(buttons) do assert(tonumber(b.attr.x) == (i - 1) * step, b.attr.id .. " " .. b.attr.x) end
assert(tonumber(buttons[9].attr.x) + 79 <= 550, "fits the tab row")
assert(X.patch_pda_tabs(xml) == nil and #buttons == 9, "not added twice")
assert(X.PDA_FILES[ [[ui\pda_16.xml]] ] and X.PDA_FILES[ [[ui\pda.xml]] ])

-- обёртка: наша вкладка — окно zch_ui, остальные — оригинал; второй on_game_start не оборачивает
local original_calls = {}
pda = { set_active_subdialog = function(s) original_calls[#original_calls + 1] = s; return "orig:" .. s end }
zch_ui = { pda_tab = function() return "zch-tab" end }
local P = load("zch_pda")
P.on_game_start(); P.on_game_start()
assert(pda.set_active_subdialog("eptZachistka") == "zch-tab" and #original_calls == 0)
assert(pda.set_active_subdialog("eptTasks") == "orig:eptTasks" and #original_calls == 1)
print("ALL OK")
