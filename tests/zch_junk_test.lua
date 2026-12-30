-- Тест zch_junk: мусор для крафта удаляется из инвентаря игрока в режиме. Запуск: lua5.1 tests/zch_junk_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".")
local CONFIGS = ROOT .. "/mod/gamedata/configs"
function ini_file(path)
	local secs, cur = {}, nil
	for line in io.lines(CONFIGS .. "/" .. path:gsub("\\", "/")) do
		line = line:gsub(";.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local s = line:match("^%[([^%]]+)%]")
		if s then cur = s; secs[s] = {} elseif cur and line ~= "" then local k, v = line:match("^([^=]-)%s*=%s*(.*)$"); if v and not v:find('"') then v = v:gsub("%s", "") end -- пробелы выкидывает и движок
			; if k then secs[cur][k] = v end end
	end
	return { r_string_ex = function(_, s, k) return secs[s] and secs[s][k] end }
end
local active, released, events, cb = true, {}, {}, nil
zch_main = { is_active = function() return active end, dbg = function() end }
zch_economy = { ECONOMY_LTX = "zch\\economy.ltx" }
function alife_object(id) return { id = id } end
function alife_release(se) released[#released + 1] = se.id end
function CreateTimeEvent(_, name, _, fn) events[#events + 1] = fn end
function RegisterScriptCallback(name, fn) if name == "actor_on_item_take" then cb = fn end end
local J = setmetatable({}, { __index = _G }); zch_junk = J
setfenv(assert(loadfile(ROOT .. "/mod/gamedata/scripts/zch_junk.script")), J)()
J.on_game_start()
local function item(sec, id) return { section = function() return sec end, id = function() return id end } end
assert(J.is_junk("jar") and J.is_junk("e_syringe") and J.is_junk("prt_i_plastic") and J.is_junk("prt_i_textolite"))
assert(not J.is_junk("medkit") and not J.is_junk(nil))
cb(item("medkit", 1)); cb(item("e_syringe", 2))
assert(#events == 1); events[1]()
assert(#released == 1 and released[1] == 2)
active = false; cb(item("jar", 3)); assert(#events == 1, "outside the mode - kept")
print("ALL OK")
