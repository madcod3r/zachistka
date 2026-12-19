-- zch_main: zch.log больше 2 МБ при старте уходит в zch.prev.log, даже если os.rename не работает.
-- Запуск: lua5.1 tests/zch_log_rotate_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir)
getFS = function() return { update_path = function(_, _, name) return dir .. "/" .. name end } end
function printf() end
USE_MARSHAL = true
local big = io.open(dir .. "/zch.log", "w"); big:write(string.rep("x", 3 * 1024 * 1024)); big:close()
os.rename = function() return nil, "not supported" end   -- как в игре: переименование не удалось
local env = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(SCRIPTS .. "/zch_main.script")), env)()
env.log("hello %s", "world")
local function size(name) local f = io.open(dir .. "/" .. name, "rb"); if not f then return nil end; local n = f:seek("end"); f:close(); return n end
assert(size("zch.prev.log") == 3 * 1024 * 1024, "old log copied to zch.prev.log")
local f = io.open(dir .. "/zch.log", "rb"); local text = f:read("*a"); f:close()
assert(#text < 1000 and text:find("hello world", 1, true), "fresh log keeps being written")
os.execute("rm -rf " .. dir)
print("ALL OK")
