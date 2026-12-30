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
			local k, v = line:match("^%s*([%w_%.%-]+)%s*=%s*(.-)%s*$")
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
	return sec:match("^toolkit_") or sec:match("^sewing_kit") or sec:match("^upgr_") or sec:match("^device_")
		or sec:match("^equ_")   -- рюкзаки GAMMA (в пресетах их нет)
		or sec:match("^af_kevlar") or sec:match("^af_plates") or sec:match("^batteries_exo") or sec:match("^exo_power")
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
				-- решение автора 2026-12-19: набор уровня N — с тира N (дальше можно только добавить количество)
				assert(tonumber(lvl) <= tonumber(tier), sec .. " must not be sold before T" .. lvl)
				local first = eco["stock_t" .. lvl][sec]
				assert(first, sec .. " must be in stock_t" .. lvl)
				if tonumber(lvl) == tonumber(tier) then
					kits[#kits + 1] = sec
				else
					assert(tonumber(keys[sec]) > tonumber(first), sec .. ": more on a later tier, or remove the line")
				end
			end
		end
	end
end
assert(#kits == 18, "6 upgrade kit types x 3 levels, got " .. #kits)
assert(checked >= 18 + 6, "checked " .. checked)
-- обвесы: открыты все из пресета w_addons GAMMA (решение автора 2026-12-19), ассортимент — по стволам зоны
local opened = 0
for _, k in ipairs({ "kobra", "okp", "eot", "1p29", "wpn_sil_tgp-a", "wpn_addon_grenade_launcher" }) do
	assert(sell[k] == "1, 1", k .. " must be opened in [zch_sell]")
end
for _ in pairs(sell) do opened = opened + 1 end
assert(opened >= 182, "all GAMMA attachments opened, got " .. opened)
assert(eco.addons and tonumber(eco.addons.count) >= 1, "[addons] count in economy.ltx")
-- автор 2026-12-29: все обвесы к стволам тира зоны, без потолка цены (самый дорогой — 253200)
for _, k in ipairs({ "dot", "optic", "silencer", "launcher" }) do
	for v in eco.addons[k]:gmatch("%d+") do assert(tonumber(v) >= 300000, k .. ": all attachments are sold") end
end
for _, k in ipairs({ "pm_upgr_kit", "kurtz", "acog2x", "wpn_sil_grot" }) do assert(sell[k] == "1, 1", k .. " must be opened") end
assert(eco.stock_t2.device_pda_2 and not eco.stock_t1.device_pda_2, "PDA 2.0 (body marks) from the second zone")
assert(eco.stock_t3.device_pda_3 and eco.stock_t4.device_pda_milspec, "PDA 3.1 from T3, Milspec from T4")
-- автор 2026-12-19: жгуты (лучше бинтов) с T1; рюкзаки по тирам, на T2-T3 со стартовым (+21 кг) тяжело
assert(eco.stock_t1.jgut, "tourniquets from T1")
assert(eco.stock_t1.equ_small_pack and eco.stock_t2.equ_small_military_pack and eco.stock_t2.equ_military_pack
	and eco.stock_t3.equ_tourist_pack, "backpacks by tier")
-- автор 2026-12-22: против контролёров — Этаперазин с T2 (первый контролёр — Тёмная долина); 2026-12-26: без пси-блокады
assert(eco.stock_t2.antiemetic, "Etaperazine from T2")
for t = 1, 5 do assert(not eco["stock_t" .. t].drug_psy_blockade, "no psi-block for sale") end
assert(not eco.stock_t1.salicidic_acid and eco.stock_t2.salicidic_acid, "salicylic acid from Garbage")
for _, k in ipairs({ "morphine", "medkit_army" }) do assert(eco.stock_t3[k] and not eco.stock_t2[k] and not eco.stock_t1[k], k .. " from T3") end
-- F8 «Прыжок» (автор 2026-12-19): у каждого тира зон забега — полный тестовый комплект: ствол с патронами,
-- броня, шлем, рюкзак, аптечки, жгуты, ремнабор, и деньги
local mode = sections(ROOT .. "/zch/mode.ltx")
local zones = sections(ROOT .. "/zch/zones.ltx").zones
local tiers_seen = 0
for name, file in pairs(zones) do
	if name ~= "order" and name ~= "closed" then
		local enc = sections(ROOT .. "/" .. file:gsub("\\", "/"))
		local tier = enc.zone and enc.zone.tier
		local kit = tier and mode.dev["kit_t" .. tier]
		assert(kit, name .. ": no [dev] kit_t" .. tostring(tier))
		assert(tonumber(mode.dev["money_t" .. tier]), name .. ": no [dev] money_t" .. tier)
		for _, need in ipairs({ "wpn_", "ammo_", "_outfit", "helm_", "equ_", "medkit", "jgut", "bandage", "toolkit_" }) do
			assert(kit:find(need, 1, true), name .. ": kit_t" .. tier .. " has no " .. need)
		end
		tiers_seen = tiers_seen + 1
	end
end
assert(tiers_seen >= 6, "zones checked: " .. tiers_seen)
print("ALL OK")
