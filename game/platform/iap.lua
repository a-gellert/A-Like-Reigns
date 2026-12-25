-- Покупки через Bridge: каталог, покупка, восстановление.
-- Порядок выдачи: выдать → сохранить → списать. Если игра закрылась между шагами,
-- покупка останется несписанной, и restore() при следующем запуске выдаст её.
local bridge_api = require("game.platform.bridge")
local save = require("game.platform.save")
local economy = require("game.meta.economy")
local E = require("game.data.economy")

local M = {}

M.catalog = {}      -- { [id] = { price = "100 YAN", currency_image = url } }
M.loaded = false
local busy = false

function M.supported() return bridge_api.is("payments", "is_supported") end

-- товар можно показывать: площадка вернула его в каталоге
function M.item(id) return M.catalog[id] end
function M.is_busy() return busy end

local function has_digits(s) return type(s) == "string" and s:find("%d") ~= nil end

local function price_text(item)
	if has_digits(item.price) then return item.price end
	if item.priceValue ~= nil then
		return tostring(item.priceValue) .. " " .. tostring(item.priceCurrencyCode or "")
	end
	return nil
end

function M.load_catalog(on_done)
	on_done = on_done or function() end
	if not M.supported() then on_done(false); return end
	local ok = bridge_api.call("payments", "get_catalog", function(_, list)
		M.catalog = {}
		for _, item in ipairs(type(list) == "table" and list or {}) do
			local price = price_text(item)
			if item.id and price and E.iap(item.id) then
				M.catalog[item.id] = { price = price, value = item.priceValue, image = item.priceCurrencyImage }
			end
		end
		M.loaded = true
		on_done(true)
	end, function() on_done(false) end)
	if not ok then on_done(false) end
end

-- выдать, записать, списать расходуемое
local function deliver(progress, id, persist)
	local def = E.iap(id)
	if not def then return false end
	local fresh = economy.grant_iap(progress, id)
	persist()
	save.flush()
	if def.kind ~= "forever" then bridge_api.call("payments", "consume_purchase", id, function() end, function() end) end
	return fresh
end

-- on_done("ok"|"cancel"|"unavailable")
function M.buy(progress, id, persist, on_done)
	local def = E.iap(id)
	if busy or not def or not M.item(id) or save.is_blocked() then on_done("unavailable"); return end
	if def.kind ~= "use" and economy.owns(progress, id) then on_done("unavailable"); return end
	busy = true
	local called = false
	local function finish(status)
		if called then return end
		called = true
		busy = false
		on_done(status)
	end
	local ok = bridge_api.call("payments", "purchase", id, {}, function()
		if called then return end
		deliver(progress, id, persist)
		finish("ok")
	end, function() finish("cancel") end)
	if not ok then finish("unavailable") end
end

-- Проверка при каждом запуске: купленное, но не выданное. on_done(список выданных id)
function M.restore(progress, persist, on_done)
	on_done = on_done or function() end
	if not M.supported() or save.is_blocked() then on_done({}); return end
	local ok = bridge_api.call("payments", "get_purchases", function(_, list)
		local got = {}
		for _, item in ipairs(type(list) == "table" and list or {}) do
			local id = item.id or item.productID or item.productId
			if id and E.iap(id) and deliver(progress, id, persist) then got[#got + 1] = id end
		end
		on_done(got)
	end, function() on_done({}) end)
	if not ok then on_done({}) end
end

return M
