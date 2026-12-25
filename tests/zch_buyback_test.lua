-- Тест zch_buyback: вещи после смерти в логове уходят в ящик и выкупаются у торговца один раз.
-- Запуск: lua5.1 tests/zch_buyback_test.lua
local SCRIPTS = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/scripts"
local state, clock, money, news = {}, 0, 100000, {}
local cur_level, online = "pripyat", {}
local server, box_items, inv, released = {}, {}, {}, {}
zch_main = { state = function() return state end, is_active = function() return true end, log = function() end }
zch_travel = { is_busy = function() return false end }
zch_death = { kept = function(sec) return sec == "device_pda" end }
zch_services = { config = function() return { buyback_share = 0.3 } end, mult = function() return 1 end,
	is_hideout_trader = function(a, b) return b == "trader" end,
	pay = function(n) if money < n then return false end money = money - n; return true end }
game = { translate_string = function(id) return id .. " $count $price" end }
function time_global() return clock end
function vector() return { set = function(_, x, y, z) return { x = x, y = y, z = z } end } end
local function item(id, sec, cost, cond)
	server[id] = { id = id }
	return { id = function() return id end, section = function() return sec end, cost = function() return cost end,
		condition = function() return cond end }
end
local function take(list, it) for i, v in ipairs(list) do if v == it then table.remove(list, i) return end end error("not here") end
local function box_obj(id)
	return { id = id, iterate_inventory_box = function(_, fn) for _, it in ipairs(box_items[id]) do fn(nil, it) end end,
		transfer_item = function(_, it, to) assert(to == db.actor); take(box_items[id], it); inv[#inv + 1] = it end }
end
db = { actor = { position = function() return { x = 1, y = 2, z = 3 } end, level_vertex_id = function() return 5 end,
	game_vertex_id = function() return cur_level == "pripyat" and 6 or 7 end, money = function() return money end,
	iterate_inventory = function(_, fn) for _, it in ipairs(inv) do fn(nil, it) end end,
	transfer_item = function(_, it, box) take(inv, it); table.insert(box_items[box.id], it) end,
	give_game_news = function(_, _, t) news[#news + 1] = t end } }
local next_box = 900
function alife_create(sec, pos, lvid, gvid)
	next_box = next_box + 1
	server[next_box] = { id = next_box, m_game_vertex_id = gvid, parent_id = 65535, online = false, pos = pos,
		section_name = function() return sec end }
	box_items[next_box] = {}
	return server[next_box]
end
function alife_object(id) return server[id] end
function alife_release(se) assert(#box_items[se.id] == 0, "never release a box with items"); server[se.id] = nil end
function alife_release_id(id) released[#released + 1] = id; for _, l in pairs(box_items) do
	for i, it in ipairs(l) do if it.id() == id then table.remove(l, i) break end end end end
local teleported
local sim = { set_switch_online = function() end, set_switch_offline = function() end, level_name = function(_, id) return id end,
	teleport_object = function(_, id, gvid) assert(not server[id].online); teleported = id; server[id].m_game_vertex_id = gvid end }
function alife() return sim end
function game_graph() return { vertex = function(_, g) return { level_id = function() return g == 6 and "pripyat" or "bar" end } end } end
level = { name = function() return cur_level end, object_by_id = function(id) return online[id] and box_obj(id) or nil end }
local event
function CreateTimeEvent(_, _, _, fn) event = fn end
local cb = {}
function RegisterScriptCallback(n, fn) cb[n] = fn end
local B = setmetatable({}, { __index = _G }); zch_buyback = B
setfenv(assert(loadfile(SCRIPTS .. "/zch_buyback.script")), B)()
B.on_game_start()
local function tick(n) for _ = 1, n or 1 do clock = clock + 1000; cb.actor_on_update() end end
local function set_online(id, v) online[id] = v; server[id].online = v end
local function replies() return (B.can_pay() and 1 or 0) + (B.cannot_pay() and 1 or 0) + (B.not_ready() and 1 or 0) end
local function die(box)
	local done = 0
	assert(B.store({}, function() done = done + 1 end) == true)
	assert(event() == false and done == 0, "box is not online yet")
	set_online(box, true)
	assert(event() == false and done == 0, "items are moving")
	clock = clock + 1000
	assert(event() == true and done == 1)
end

-- нет предложения — нет строки
assert(B.dialog_open("a", "trader") == false and B.price() == 0 and replies() == 1)

-- смерть: всё, кроме КПК, в ящике; цена 30% с износом
inv = { item(1, "device_pda", 500, 1), item(2, "wpn", 90000, 0.5), item(3, "exo", 100000, 1), item(4, "medkit", 1000, 1) }
die(901)
assert(#inv == 1 and #box_items[901] == 3 and server[901].pos.y == -48)
assert(B.price() == 43800 and news[1]:find("43800"), B.price())
assert(B.dialog_open("a", "trader") and not B.dialog_open("a", "other") and B.ask_text():find("3 43800"))
tick(5); assert(server[901] and #box_items[901] == 3, "offer waits")

-- переезд: ящик переносится, пока вне сети; до появления в сети — «подожди»
cur_level = "bar"; set_online(901, false)
assert(B.not_ready() and replies() == 1); B.buy(); assert(money == 100000)
tick(); assert(teleported == 901); teleported = nil; tick(); assert(teleported == nil, "moved once")
set_online(901, true)

-- мало денег, затем выкуп: вещи те же самые, один раз, пустой ящик убран
money = 100; assert(B.cannot_pay() and replies() == 1); B.buy(); assert(money == 100 and #inv == 1)
money = 50000; assert(B.can_pay() and replies() == 1); B.buy()
assert(money == 6200 and #inv == 4 and inv[2].id() == 2 and not B.dialog_open("a", "trader"))
B.buy(); assert(money == 6200, "once")
tick(); assert(server[901], "empty box is checked several times"); tick(3)
assert(server[901] == nil and next(state.buyback) == nil)

-- вторая смерть без выкупа: прежние вещи пропадают, новое предложение остаётся
die(902); inv[#inv + 1] = item(9, "wpn2", 1000, 1); die(903)
tick(5)
assert(#released == 3 and server[902] == nil and #box_items[903] == 1 and B.price() == 300)

-- терять нечего — ни предложения, ни ящика; ящик не вышел в сеть — вещи не трогаются, done всё равно вызван
state.buyback = {}; inv = {}; die(904); assert(not B.dialog_open("a", "trader")); tick(5); assert(server[904] == nil)
inv = { item(10, "wpn", 100, 1) }
local done = false
B.store({}, function() done = true end); clock = clock + 6000; event(); clock = clock + 1000; assert(event() == true)
assert(done and #inv == 1 and not B.dialog_open("a", "trader"))
alife_create = function() return nil end
assert(B.store({}, function() end) == false)
print("ALL OK")
