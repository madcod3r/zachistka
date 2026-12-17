-- Тест файла лога zch.log (zch_main.log/dbg). Запуск: lua5.1 tests/zch_log_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local engine = {}
function printf(fmt, s) engine[#engine + 1] = s end

local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir)
getFS = function() return { update_path = function(_, root, name) assert(root == "$logs$"); return dir .. "/" .. name end } end
local function read(name) local f = io.open(dir .. "/" .. name, "rb"); if not f then return nil end; local s = f:read("*a"); f:close(); return s end
local function load_main()
	local env = setmetatable({}, { __index = _G }); _G.zch_main = env
	setfenv(assert(loadfile(SCRIPTS .. "/zch_main.script")), env)()
	return env
end

-- пишет и в движок, и в файл; файл дописывается между «запусками игры»
local m = load_main()
m.log("stash %s: %d items", 529, 3)
m.dbg("detail %s", nil)
assert(engine[1] == "[zch] stash 529: 3 items" and engine[2] == "[zch] [dbg] detail nil")
local text = read("zch.log")
assert(text:find("===== game started") and text:find("%d%d:%d%d:%d%d %[zch%] stash 529: 3 items\n"), text)
m = load_main(); m.log("second run")
text = read("zch.log")
local _, starts = text:gsub("===== game started", "")
assert(starts == 2 and text:find("stash 529") and text:find("second run"), "appended")

-- большой файл при старте уходит в zch.prev.log
local f = io.open(dir .. "/zch.log", "ab"); f:write(string.rep("x", 2 * 1024 * 1024 + 1)); f:close()
m = load_main(); m.log("after rotate")
assert(read("zch.prev.log"):find("second run") and read("zch.log"):find("after rotate") and #read("zch.log") < 1000)

-- без файловой системы (или ошибка файла) — лог в движок всё равно работает
getFS = nil
m = load_main(); m.log("no fs")
assert(engine[#engine] == "[zch] no fs")

os.execute("rm -rf " .. dir)
print("ALL OK")
