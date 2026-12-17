-- Тест разметки точек (zch_spots и команда zch spot). Запуск: lua5.1 tests/zch_spots_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local logged = {}
function printf(fmt, s) logged[#logged + 1] = s end
local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir)
getFS = function() return { update_path = function(_, root, name) assert(root == "$logs$"); return dir .. "/" .. name end } end
local function load(name)
	local env = setmetatable({}, { __index = _G }); _G[name] = env
	setfenv(assert(loadfile(SCRIPTS .. "/" .. name .. ".script")), env)()
	return env
end
load("zch_main"); load("zch_spots")
local point = { x = 115.987, y = -7.6, z = -16.5, yaw = 1.25, lvid = 448197, gvid = 444, level = "l01_escape" }
zch_travel = { capture_actor_point = function() return point end }
local cmds = {}; debug_cmd_list = { command_get_list = function() return cmds end }
DEV_DEBUG = true
load("zch_debug").on_game_start()
assert(cmds.zch, "zch command registered")
local function zch(txt) return cmds.zch(nil, txt, nil, {}) end

assert(zch("spot"):find("kinds: back | box | enemy | entry | portal | spawn"))
local r = zch("spot atp entry north hill")
assert(r == "zch spot := atp.entry.1 = 115.99, -7.60, -16.50, 1.250, 448197, 444, l01_escape ; north_hill", r)
assert(zch("spot ATP entry"):find("atp.entry.2 = ") and not zch("spot atp entry"):find("; "))
assert(zch("spot atp back"):find("atp.back.1 ="))
assert(zch("spot hideout box"):find("hideout.box.1 ="))
assert(zch("spot atp door"):find("unknown kind 'door'"))
assert(zch("spot at-p entry"):find("group must be"))
assert(zch("spot list atp"):find("^zch spot list := 4 spots"))
assert(zch("spot list"):find("5 spots"))
assert(zch("spot undo"):find("hideout.box.1"))
assert(zch("spot list"):find("4 spots"))
local f = io.open(dir .. "/zch_spots.txt"); local text = f:read("*a"); f:close()
assert(select(2, text:gsub("\n", "")) == 4 and text:find("^atp.entry.1 = "), text)
os.execute("rm -rf " .. dir)
print("ALL OK")
