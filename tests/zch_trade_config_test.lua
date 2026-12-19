-- Конфиги торговца хайдаута согласованы: всё из [stock_t*] (configs\zch\economy.ltx), кроме обычных
-- расходников, открыто для продажи в [zch_sell] (items\trade\trade_zch_hideout.ltx) — иначе торговец
-- его не покажет. Запуск: lua5.1 tests/zch_trade_config_test.lua
local ROOT = (arg and arg[0]:match("^(.*)/tests/") or ".") .. "/mod/gamedata/configs"

local function sections(path)
	local out, cur = {}, nil
	for line in io.lines(path) do
		line = line:gsub(";.*", "")
		local name = line:match("^%s*%[([^%]]+)%]")
		if name then
			cur = name
			out[cur] = out[cur] or {}
		elseif cur then
			local k, v = line:match("^%s*([%w_%.]+)%s*=%s*(.-)%s*$")
			if k then out[cur][k] = v end
		end
	end
	return out
end

local eco = sections(ROOT .. "/zch/economy.ltx")
local trade = sections(ROOT .. "/items/trade/trade_zch_hideout.ltx")
local sell
for name, keys in pairs(trade) do
	if name:match("^zch_sell") then sell = keys end
end
assert(sell, "no [zch_sell] in the trade config")

-- открывать нужно то, что пресеты GAMMA закрывают: обвесы, ремнаборы, наборы для апгрейдов
local function needs_opening(sec)
	return sec:match("^toolkit_") or sec:match("^sewing_kit") or sec:match("^upgr_") or sec:match("^device_") or sec == "kobra"
		or sec == "okp" or sec == "eot"
end

local checked, kits = 0, {}
for name, keys in pairs(eco) do
	local tier = name:match("^stock_t(%d+)$")
	if tier then
		for sec in pairs(keys) do
			if needs_opening(sec) then
				assert(sell[sec], sec .. " is in [" .. name .. "] but not opened in [zch_sell]")
				checked = checked + 1
			end
			local lvl = sec:match("^upgr_[wo]_(%d)_")
			if lvl then
				-- решение автора 2026-12-19: набор уровня N — с тира N
				assert(tonumber(lvl) == tonumber(tier), sec .. " must be in stock_t" .. lvl)
				kits[#kits + 1] = sec
			end
		end
	end
end
assert(#kits == 18, "6 upgrade kit types x 3 levels, got " .. #kits)
assert(checked >= 18 + 6 + 3, "checked " .. checked)
assert(eco.stock_t2.device_pda_2 and not eco.stock_t1.device_pda_2, "PDA 2.0 (body marks) from the second zone")
assert(eco.stock_t3.device_pda_3 and eco.stock_t4.device_pda_milspec, "PDA 3.1 from T3, Milspec from T4")
print("ALL OK")
