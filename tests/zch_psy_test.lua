-- zch_psy: пси-блокада в режиме сильнее замедляет контролёра. Запуск: lua5.1 tests/zch_psy_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata"
function ini_file(path)
	local secs, cur = {}, nil
	for line in io.lines(ROOT .. "/configs/" .. path:gsub("\\", "/")) do
		line = line:gsub(";.*$", "")
		local s = line:match("^%s*%[([^%]]+)%]")
		if s then cur = s; secs[s] = {} elseif cur then
			local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
			if k then secs[cur][k] = v end
		end
	end
	return { r_string_ex = function(_, s, k) return secs[s] and secs[s][k] end }
end
BoosterID = { TelepaticProtection = 6 }
local boosters, active, cb = {}, true, nil
local alcohol = 0.575
local cond = { ChangeAlcohol = function(_, n) alcohol = math.max(0, alcohol + n) end, BoosterForEach = function(_, fn) for t, v in pairs(boosters) do fn(t, 100, v) end end }
db = { actor = { cast_Actor = function() return { conditions = function() return cond end } end } }
zch_main = { is_active = function() return active end, dbg = function() end }
function RegisterScriptCallback(n, f) if n == "actor_on_first_update" then cb = f end end
gunslinger_controller = { get_psy_protection = function() return 2.6 end }
local P = setmetatable({}, { __index = _G })
setfenv(assert(loadfile(ROOT .. "/scripts/zch_psy.script")), P)()
P.on_game_start(); cb()
local gc = gunslinger_controller
assert(P.blockade_mult() > 1, "[psy] blockade_mult in lair.ltx")
assert(gc.get_psy_protection() == 2.6, "no drug - as in GAMMA")
boosters[3] = 1; assert(gc.get_psy_protection() == 2.6, "another booster")
boosters[6] = 0.075; assert(gc.get_psy_protection() == 2.6 * P.blockade_mult(), "drug in the mode")
active = false; assert(gc.get_psy_protection() == 2.6, "outside the mode - as in GAMMA")
active = true; assert(P.patch_controller() == false, "patched once")
assert(gc.get_psy_protection() == 2.6 * P.blockade_mult())
local function item(s) return { section = function() return s end } end
assert(P.on_item_use(item("medkit")) == false and alcohol > 0)
active = false; assert(P.on_item_use(item("antiemetic")) == false and alcohol > 0, "outside the mode - as in GAMMA")
active = true; assert(P.on_item_use(item("antiemetic")) == true and alcohol == 0, "sober")
gunslinger_controller = nil; assert(P.patch_controller() == false, "no mod - no error")
print("ALL OK")
