-- zch_dev_ui: окно F8 на заглушках. Запуск: lua5.1 tests/zch_dev_ui_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
game = { translate_string = function(id) return id end }
ui_events = { BUTTON_CLICKED = 1, WINDOW_KEY_PRESSED = 2 }
function vector2() return { set = function(self, x, y) self.x, self.y = x, y; return self end } end
function Frect() return { set = function(self) return self end } end
function time_global() return 0 end
db = { actor = { money = function() return 5 end } }
-- размеры берём из настоящего XML
local XML, size = io.open((SCRIPTS:gsub("scripts$", "configs/ui/zch_dev.xml"))):read("*a"), {}
for name, x, y, w, h in XML:gmatch('<([%w_]+) x="(%d+)" y="(%d+)" width="(%d+)" height="(%d+)"') do size[name] = { x, y, w, h } end
local made = {}
WND = { __eq = function() error("No such operator [__eq]") end }   -- как у окон движка (вылет 2026-12-31)
local function wnd(name)
	local s = assert(size[name], name)
	local o = { name = name, x = tonumber(s[1]), y = tonumber(s[2]), w = tonumber(s[3]), h = tonumber(s[4]), shown = true }
	function o:SetWndPos(v) self.x, self.y = v.x, v.y end
	function o:GetWndPos() return { x = self.x, y = self.y } end
	function o:SetWndSize(v) self.w, self.h = v.x, v.y end
	function o:GetWidth() return self.w end
	function o:GetHeight() return self.h end
	function o:TextControl() return { SetText = function(_, t) o.text = t end } end
	function o:Show(v) self.shown = v end
	function o:SetCheck(v) self.check = v end
	function o:SetAutoDelete() end function o:AddItem() end function o:enable_id() end function o:CurrentID() return 0 end
	function o:SetText(t) self.text = t end
	function o:GetText() return self.text end
	made[#made + 1] = o
	return setmetatable(o, WND)
end
local xml = { ParseFile = function() end }
for _, m in ipairs({ "InitStatic", "Init3tButton", "InitCheck", "InitComboBox" }) do xml[m] = function(_, name) return wnd(name) end end
function CScriptXmlInit() return xml end
CUIScriptWnd = { Update = function() end }
local env = setmetatable({}, { __index = _G })
env.super = function() end
env.class = function(name) return function() env[name] = {} end end
local safe, logged = false, {}
env.zch_ui_scale = { x = function(v) return v end, w = function(v) return v end }
env.zch_encounters = { current_zone = function() return "b" end, zone_tier = function() return 2 end }
env.zch_relocate = { zone_title = function(z) return z end }
env.zch_death = { is_safe = function() return safe end }
env.zch_main = { log = function(...) logged[#logged + 1] = string.format(...) end }
local foes = {}
env.zch_diag = { foes = function(n) local t = {} for i = 1, math.min(n, #foes) do t[i] = foes[i] end return t, #foes end }
local KIT = { [1] = { "gun" }, [2] = { "aaa", ("b"):rep(60), "ccc", "ddd", "eee" } }
env.zch_dev = { ZONE_ACTIONS = { "jump" }, KIT_ACTIONS = { "give_kit" }, ENC_ACTIONS = { "enc_portal" },
	HIDEOUT_ACTIONS = { "portal_here", "trader_here", "workbench_here", "to_hideout" }, OTHER_ACTIONS = { "reset_zone", "stats" }, CHECK_ACTION = "safe_death",
	zone_choices = function() return { { "a", "A" }, { "b", "B" } } end, kit_choices = function() return { { 1, "T1" }, { 2, "T2" } } end,
	encounter_choices = function() return { { "e", "E" } } end, fight_group = function() end, label = function(n) return n end,
	kit_lines = function(t) return KIT[t] end,
	act = function(n) if n == "safe_death" then safe = not safe end return "done " .. n, false end }
setfenv(assert(loadfile(SCRIPTS .. "/zch_dev_ui.script")), env)()
local function open()
	made = {}
	local ui = setmetatable({ cb = {} }, { __index = env.UIDev })
	function ui:SetWndRect() end function ui:Register() end
	function ui:AddCallback(id, _, fn) self.cb[id] = fn end
	ui:InitControls(); ui:SetInfo()
	return ui
end
local ui = open()
-- ничего не лежит друг на друге и влезает в фон
local bg; for _, o in ipairs(made) do bg = o.name == "background" and o or bg end
local function box(o) return { x = o.x, y = o.y, w = o.w, h = o.h } end
for i, a in ipairs(ui.items) do
	assert(a.y + a.h <= bg.y + bg.h and a.x + a.w <= bg.x + bg.w, a.name .. " is outside of the window")
	for k = i + 1, #ui.items do
		local b = ui.items[k]
		if not (a.name:find("caption") or b.name:find("caption")) then assert(not env.overlaps(box(a), box(b)), a.name .. " over " .. b.name) end
	end
end
assert(ui.buttons.enc_portal.y == ui.enc_combo.y and ui.buttons.enc_portal.x > ui.enc_combo.x + ui.enc_combo.w, "to the right of the list")
-- комплект — строками, в двух колонках, меняется вместе с тиром
assert(ui.kit_cols[1].text == "- aaa\\n- " .. ("b"):rep(60) and ui.kit_cols[2].text == "- ccc\\n- ddd\\n- eee", ui.kit_cols[1].text)
ui.kit_combo.text = "T1"; ui:Update(); assert(ui.kit_cols[1].text == "- gun" and ui.kit_cols[2].text == "")
-- раскрытый список: всё под ним спрятано, закрыли — вернулось; сам список и кнопка справа видны
ui.zone_combo.h = 360; ui:Update()
assert(not ui.kit_combo.shown and not ui.enc_combo.shown and not ui.buttons.portal_here.shown and ui.zone_combo.shown and ui.buttons.jump.shown)
ui.zone_combo.h = 21; ui:Update()
for _, o in ipairs(ui.items) do assert(o.shown, o.name) end
-- галочка показывает то, что на самом деле
assert(ui.check.check == false); ui.cb.act_safe_death(); assert(safe and ui.check.check == true and ui.info.text:find("^done safe_death"))
-- в бою список врагов влезает на экран
for i = 1, 20 do foes[i] = "foe" .. i end
ui = open(); assert(ui.foes and #logged == 0, logged[1]); assert(ui.foes_max >= 5, ui.foes_max)
print("ALL OK")
