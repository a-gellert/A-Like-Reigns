-- Лавка: сундуки, карты дня, покупки за валюту площадки.
-- Состав каждого сундука написан до покупки. Покупки видны, только если площадка вернула каталог;
-- цену и значок валюты даёт она же.
local app_state = require("game.app_state")
local E = require("game.data.economy")
local economy = require("game.meta.economy")
local portal = require("game.platform.portal")
local iap = require("game.platform.iap")
local currency_icon = require("game.view.currency_icon")
local hero_tile = require("game.view.hero_tile")
local describe = require("game.view.describe")
local i18n = require("game.platform.i18n")
local W = require("game.view.widgets")

local M = {}
local C = W.C

local function no_gold(self, price)
	W.toast(self.ui, self.root, self.L, i18n.t("need_gold", { n = W.num(price - app_state.progress.gold) }))
end

local function header(root, x, y, w, str)
	W.text(root, x, y, str, 30, { w = w, color = C.gold })
end

-- ---------------------------------------------------------------- сундуки
local function got_chest(self, loot, from)
	if not loot then return end
	app_state.persist(true)
	portal.event("chest_open", { kind = loot.kind, from = from })
	self.open_loot(loot)
end

local function chest_tile(self, root, x, y, w, h, kind, no_note)
	local c = E.CHESTS[kind]
	local g = W.group(root, x, y)
	W.slice(g, "panel_dark", 0, 0, w, h)
	-- картинка занимает всё, что осталось над подписями и кнопкой
	local img = math.min(w - 24, h - 190)
	W.sprite(g, "ui", "chest_" .. kind, 0, h / 2 - img * 0.5 - 10, img, img * 0.944)
	local ty = -h / 2 + 146
	W.icon_text(g, "ic_coins", -w * 0.22, ty, c.gold, 25, { color = C.gold })
	W.icon_text(g, "ic_cards", w * 0.22, ty, c.cards, 25)
	if not no_note then W.text(g, 0, ty - 36, i18n.t("chest_heroes", { n = c.heroes }), 18, { w = w - 24, color = C.soft }) end
	return g, ty - 36
end

local function chests(self, root, cx, y, w, h)
	local p = app_state.progress
	local tw = (w - 28) / 3
	local by = -h / 2 + 48
	local now = app_state.now()

	-- бесплатный сундук раз в 4 часа, в промежутке — за ролик
	local left = economy.free_chest_left(p, now)
	local g, note_y = chest_tile(self, root, cx - tw - 14, y, tw, h, "common", left > 0)
	if left <= 0 then
		W.button(self.ui, "chest_free", g, 0, by, tw - 28, 76, "green", { label = i18n.t("free"), pulse = true, px = 28,
			on = function() got_chest(self, economy.take_free_chest(p, app_state.now()), "free") end })
	elseif portal.rewarded_supported() and economy.ad_chests_left(p) > 0 then
		W.button(self.ui, "chest_ad", g, 0, by, tw - 28, 76, "purple", { video = true, label = i18n.t("open"), px = 26,
			sub = i18n.t("chest_ad_left", { n = economy.ad_chests_left(p) }),
			on = function()
				if self.busy then return end
				self.busy = true
				portal.rewarded("chest", function(ok)
					self.busy = nil
					if not ok then
						if self.root then W.toast(self.ui, self.root, self.L, i18n.t("ad_fail")) end
						return
					end
					local loot = economy.take_ad_chest(p)
					app_state.persist(true)
					if self.root then got_chest(self, loot, "ad") end
				end)
			end })
	else
		self.wait_label = W.text(g, 0, by, "", 26, { w = tw - 30, color = C.soft })
	end
	if left > 0 then
		self.timer_label = W.text(g, 0, note_y, "", 20, { w = tw - 24, color = C.gold })
	end

	for i, kind in ipairs({ "common", "big" }) do
		local c = E.CHESTS[kind]
		g = chest_tile(self, root, cx + (i - 1) * (tw + 14), y, tw, h, kind)
		W.button(self.ui, "buy_" .. kind, g, 0, by, tw - 28, 76, "gold", { price = c.price, px = 30, enabled = p.gold >= c.price,
			on = function() got_chest(self, economy.buy_chest(p, kind), "gold") end,
			on_disabled = function() no_gold(self, c.price) end })
	end
end

local function offers(self, root, cx, y, w, h)
	local p = app_state.progress
	local tw = (w - 28) / 3
	for i, o in ipairs((p.daily and p.daily.offers) or {}) do
		local def = E.OFFERS[i]
		local x = cx + (i - 2) * (tw + 14)
		local g = W.group(root, x, y)
		W.slice(g, "panel_dark", 0, 0, tw, h)
		local s = math.min(tw - 26, h - 142)
		W.sprite(g, "heroes", o.hero, 0, h / 2 - 12 - s / 2, s, s, o.sold and C.grey or C.white)
		W.text(g, tw / 2 - 22, h / 2 - 6 - s + 14, "x" .. def.cards, 36, { align = "right", color = C.green })
		W.text(g, 0, -h / 2 + 108, describe.hero_name(o.hero), 22, { w = tw - 24, color = C.cream })
		local by = -h / 2 + 48
		if o.sold then
			W.icon_text(g, "ic_check", 0, by, i18n.t("sold"), 24, { w = tw - 30, color = C.soft })
		else
			local free = def.price == 0
			W.button(self.ui, "offer_" .. i, g, 0, by, tw - 28, 76, free and "green" or "gold", {
				price = not free and def.price or nil, label = i18n.t("free"), px = 28, pulse = free, enabled = p.gold >= def.price,
				on = function()
					local ok, got = economy.buy_offer(p, i)
					if not ok then return end
					app_state.persist(true)
					portal.event("offer_buy", { slot = i, hero = got.hero })
					self.open_loot({ gold = 0, cards = { got } }, "daily_offers")
				end,
				on_disabled = function() no_gold(self, def.price) end })
		end
	end
end

-- ---------------------------------------------------------------- покупки
local function iap_text(def)
	if def.id:sub(1, 5) == "gold_" then return i18n.t("iap_gold", { gold = W.num(def.gold) }), nil end
	return i18n.t("iap_" .. def.id), i18n.t("iap_" .. def.id .. "_text", { gold = def.gold and W.num(def.gold) or "" })
end

local function buy_button(self, g, def, x, y, w, h)
	local p = app_state.progress
	if def.kind ~= "use" and economy.owns(p, def.id) then
		W.icon_text(g, "ic_check", x, y, i18n.t("bought"), 26, { w = w, color = C.green })
		return
	end
	local item = iap.item(def.id)
	local b = W.button(self.ui, "iap_" .. def.id, g, x, y, w, h, "green", { label = item.price, px = 28,
		on = function()
			if iap.is_busy() then return end
			portal.event("iap_click", { id = def.id })
			iap.buy(p, def.id, function() app_state.persist(true) end, function(status)
				if status == "ok" then portal.event("iap_ok", { id = def.id }) end
				if not self.root then return end
				self.refresh_bar()
				self.redraw()
				if status == "ok" then
					W.toast(self.ui, self.root, self.L, i18n.t("buy_ok"))
				elseif status == "unavailable" then
					W.toast(self.ui, self.root, self.L, i18n.t("buy_fail"))
				end
			end)
		end })
	currency_icon.attach(self, b, item, w, h)
end

local function purchases(self, root, A, y1)
	local cx = (A.x0 + A.x1) / 2
	local wide, packs = {}, {}
	for _, def in ipairs(E.IAP) do
		if iap.item(def.id) then
			local list = def.kind == "use" and packs or wide
			list[#list + 1] = def
		end
	end
	local W0 = A.w - 28
	local L = self.L
	local y = y1
	if L.landscape then
		-- слева наборы строками, справа золото
		local lw = W0 * 0.60
		local h = math.min(210, (y1 - A.y0 - 20) / math.max(1, #wide) - 14)
		for i, def in ipairs(wide) do
			M.wide_row(self, root, def, A.x0 + 14 + lw / 2, y - h / 2 - (i - 1) * (h + 14), lw, h)
		end
		local rx, rw = A.x0 + 14 + lw + 14, W0 - lw - 14
		for i, def in ipairs(packs) do
			M.wide_row(self, root, def, rx + rw / 2, y - h / 2 - (i - 1) * (h + 14), rw, h)
		end
		return
	end
	-- на вытянутом экране строки выше, остаток делится между верхом и низом
	local room = y1 - A.y0 - 20 - #wide * 14
	local h = math.min(236, (room - 270) / math.max(1, #wide))
	local th = math.min(330, room - #wide * h)
	y = y1 - (room - #wide * h - th) * 0.35
	for _, def in ipairs(wide) do
		M.wide_row(self, root, def, cx, y - h / 2, W0, h)
		y = y - h - 14
	end
	local tw = (W0 - 28) / 3
	for i, def in ipairs(packs) do
		local g = W.group(root, cx + (i - (#packs + 1) / 2) * (tw + 14), y - th / 2)
		W.slice(g, "panel_dark", 0, 0, tw, th)
		W.icon(g, def.icon, 0, 52 + (th - 270) * 0.2, 124 + (th - 270) * 0.5)
		W.text(g, 0, -34 - (th - 270) * 0.25, iap_text(def), 25, { w = tw - 24, color = C.gold })
		buy_button(self, g, def, 0, -th / 2 + 48, tw - 28, 74)
	end
end

function M.wide_row(self, root, def, x, y, w, h)
	local g = W.group(root, x, y)
	W.slice(g, "panel_dark", 0, 0, w, h)
	local icon = math.min(130, h - 40)
	W.icon(g, def.icon, -w / 2 + icon / 2 + 22, 0, icon)
	local bw = 176
	local tx = -w / 2 + icon + 42
	local tw = w - icon - bw - 80
	local title, text = iap_text(def)
	if text then
		W.text(g, tx, h / 2 - 40, title, 30, { align = "left", w = tw, color = C.gold })
		W.text(g, tx + tw / 2, -18, text, 21, { w = tw, h = h - 84, wrap = true, color = C.cream, outline = false })
	else
		W.text(g, tx, 0, title, 30, { align = "left", w = tw, color = C.gold })
	end
	buy_button(self, g, def, w / 2 - bw / 2 - 20, 0, bw, 84)
end

-- ---------------------------------------------------------------- экран
function M.build(self, root, A)
	local L = self.L
	local cx = (A.x0 + A.x1) / 2
	self.timer_label, self.wait_label = nil, nil
	local y1 = A.y1
	local has_iap = iap.supported() and next(iap.catalog) ~= nil
	local sub = has_iap and self.shop_sub or "chests"
	if has_iap then
		W.segments(self.ui, root, cx, A.y1 - 44, math.min(A.w - 24, 700), 78, {
			{ id = "chests", label = i18n.t("chests"), icon = "ic_gift" },
			{ id = "purchases", label = i18n.t("purchases"), icon = "ic_crown" },
		}, sub, function(id) self.shop_sub = id; self.redraw() end)
		y1 = A.y1 - 98
	end
	if sub == "purchases" then purchases(self, root, A, y1); return end
	if L.landscape then
		local w = (A.w - 28 - 40) / 2
		local h = math.min(500, y1 - A.y0 - 80)
		local lx, rx = A.x0 + 14 + w / 2, A.x1 - 14 - w / 2
		header(root, lx, y1 - 32, w, i18n.t("chests"))
		chests(self, root, lx, y1 - 64 - h / 2, w, h)
		header(root, rx, y1 - 32, w, i18n.t("daily_offers"))
		offers(self, root, rx, y1 - 64 - h / 2, w, h)
	else
		local room = (y1 - A.y0 - 2 * 60 - 20) / 2
		local h = math.min(450, room)
		y1 = y1 - (room - h) * 0.7
		header(root, cx, y1 - 30, A.w - 40, i18n.t("chests"))
		chests(self, root, cx, y1 - 60 - h / 2, A.w - 28, h)
		header(root, cx, y1 - 60 - h - 34, A.w - 40, i18n.t("daily_offers"))
		offers(self, root, cx, y1 - 60 - h - 64 - h / 2, A.w - 28, h)
	end
end

function M.update(self)
	if not self.timer_label then return end
	local left = economy.free_chest_left(app_state.progress, app_state.now())
	if left <= 0 then self.redraw(); return end
	W.set_text(self.timer_label, i18n.t("free") .. ": " .. describe.time_left(left))
	if self.wait_label then W.set_text(self.wait_label, i18n.t("chest_wait", { t = describe.time_left(left) })) end
end

return M
