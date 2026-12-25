-- Итог боя: звёзды, золото, открытые герои, сундук; при поражении — предложение ожить и совет.
-- Отчёт (app_state.report) собирает main.script: награды уже зачислены и записаны.
local app_state = require("game.app_state")
local portal = require("game.platform.portal")
local audio = require("game.platform.audio")
local haptics = require("game.platform.haptics")
local i18n = require("game.platform.i18n")
local match = require("game.core.match")
local economy = require("game.meta.economy")
local E = require("game.data.economy")
local describe = require("game.view.describe")
local chest_view = require("game.view.chest_view")
local W = require("game.view.widgets")

local M = {}
local C = W.C
local V3, V4 = vmath.vector3, vmath.vector4

M.REVIVE_HP = 6

local function pop(node, delay, dur)
	gui.set_scale(node, V3(0.05, 0.05, 1))
	gui.animate(node, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, dur or 0.36, delay or 0)
end

local function later(r, sec, fn)
	timer.delay(sec, false, function() if not r.closed then fn() end end)
end

local function open(self, w, h, won, title)
	local L = self.bv.L
	W.push_layer(self.ui)
	local r = { root = W.group(self.bv.root), t = 0 }
	gui.set_pivot(r.root, gui.PIVOT_SW)
	self.result = r
	W.shade(r.root, L, V4(0.05, 0.03, 0.10, 0.80))
	r.rays = W.icon(r.root, "fx_rays", L.vw / 2, L.vh / 2 + h * 0.30, 1000,
		won and V4(1, 0.82, 0.40, 0.45) or V4(0.75, 0.20, 0.22, 0.30))
	local win = W.group(r.root, L.vw / 2, L.vh / 2)
	r.win = win
	pop(win, 0, 0.32)
	W.slice(win, "panel_dark", 0, 0, w, h)
	local rib = W.group(win, 0, h / 2 - 4)
	W.ribbon(rib, 0, 0, w * 0.94, 112)
	W.text(rib, 0, 5, title, 58, { font = "title", w = w * 0.60, color = C.cream })
	return r, win
end

function M.clear(self)
	chest_view.clear(self)
	local r = self.result
	if not r then return end
	r.closed = true
	W.pop_layer(self.ui)
	gui.delete_node(r.root)
	self.result = nil
end

-- ---------------------------------------------------------------- «Ожить»
function M.show_revive(self)
	if self.result then return end
	local w, h = 560, 470
	local r, win = open(self, w, h, false, i18n.t("defeat"))
	W.sprite(win, "heroes", "cmdr_player", 0, 82, 170, 170, V4(0.62, 0.60, 0.70, 1))
	W.icon(win, "heart_green", 74, 20, 84)
	W.text(win, 74, 22, M.REVIVE_HP, 44)
	local offer
	offer = W.button(self.ui, "revive", win, 0, -78, w - 70, 92, "purple", {
		video = true, label = i18n.t("second_wind", { n = M.REVIVE_HP }), px = 30,
		on = function()
			if r.busy then return end
			r.busy = true
			portal.rewarded("revive", function(ok)
				if self.result ~= r then return end
				r.busy = nil
				if not ok then W.toast(self.ui, self.bv.root, self.bv.L, i18n.t("ad_fail")); return end
				M.clear(self)
				local done, events = match.revive(app_state.match, "A", M.REVIVE_HP)
				if done then self.on_revive(events or {}) end
			end)
		end,
	})
	W.button(self.ui, "accept", win, 0, -178, w - 70, 80, "blue", { label = i18n.t("continue"), px = 30,
		on = function()
			if r.busy then return end
			M.clear(self)
			self.on_defeat_accepted()
		end })
end

-- ---------------------------------------------------------------- итог
local function count_gold(r, node, from, to, delay)
	r.count = { node = node, from = from, to = to, t = -(delay or 0), dur = 0.7 }
end

local function leave(self, rep)
	local function go()
		M.clear(self)
		msg.post("main:/screens#main", "result_closed", { action = rep.won and "menu" or "retry" })
	end
	if rep.loot and not rep.loot_shown then
		rep.loot_shown = true
		chest_view.open(self, self.bv.root, self.bv.L, rep.loot, { on_done = go })
	else
		go()
	end
end

function M.show(self, rep)
	if self.result or not rep or not self.bv then return end
	local lines = #(rep.unlocked or {})
	local w = 600
	local total = rep.gold + rep.star_gold
	local h = rep.won and 560 + lines * 84 or total > 0 and 610 or 530
	local r, win = open(self, w, h, rep.won, i18n.t(rep.won and "victory" or "defeat"))
	local y = h / 2 - 96

	if rep.won then
		-- звёзды прилетают по одной
		y = y - 62
		for i = 1, 3 do
			local x, sy, size = (i - 2) * 150, y + (i == 2 and 18 or 0), i == 2 and 150 or 124
			W.icon(win, "star_off", x, sy, size)
			if i <= rep.stars then
				local s = W.icon(win, "star_on", x, sy, size)
				gui.set_scale(s, V3(3, 3, 1))
				W.alpha(s, 0)
				local d = 0.35 + i * 0.24
				gui.animate(s, "scale", V3(1, 1, 1), gui.EASING_INBACK, 0.26, d)
				gui.animate(s, "color.w", 1, gui.EASING_OUTQUAD, 0.12, d)
				later(r, d + 0.24, function()
					audio.play("star", { pitch = 0.9 + i * 0.12 })
					haptics.buzz("hit")
					local ring = W.icon(win, "fx_ring", x, sy, 120, C.gold)
					gui.animate(ring, "scale", V3(2, 2, 1), gui.EASING_OUTQUAD, 0.4)
					gui.animate(ring, "color.w", 0, gui.EASING_INQUAD, 0.4)
				end)
			end
		end
		y = y - 96
		local need = rep.stars == 2 and E.STAR_3 or E.STAR_2
		W.text(win, 0, y, i18n.t("star_rule_" .. rep.stars, { n = math.ceil(rep.max_hp * need) }), 21, { w = w - 70, color = C.soft })
		y = y - 62
		if rep.stars == 3 then later(r, 1.2, function() chest_view.confetti(r.root, self.bv.L, 30) end) end
	else
		y = y - 30
		W.icon(win, "skull", 0, y - 14, 130)
		y = y - 122
		W.text(win, 0, y, i18n.t("tip_" .. rep.tip), 23, { w = w - 80, h = 66, wrap = true, color = C.cream, outline = false })
		y = y - 74
	end

	-- золото считается вслух
	local t
	if total > 0 then
		local g
		g, t = W.icon_text(win, "ic_coins", 0, y, "+" .. W.num(total), 50, { color = C.gold, icon = 80 })
		W.set_text(t, "+0")
		pop(g, 0.25)
		count_gold(r, t, 0, total, 0.5)
		y = y - 72
	end

	for _, u in ipairs(rep.unlocked or {}) do
		local row = W.group(win, 0, y)
		W.slice(row, "panel_light", 0, 0, w - 60, 76)
		if u.hero then
			W.sprite(row, "heroes", u.hero, -(w - 60) / 2 + 46, 0, 62, 62)
			W.text(row, 34, 0, i18n.t("new_hero", { name = describe.hero_name(u.hero) }), 25, { w = w - 170, color = C.ink, outline = false })
		else
			W.sprite(row, "cards", "art_" .. u.spell, -(w - 60) / 2 + 46, 0, 62, 62)
			W.text(row, 34, 0, i18n.t("new_spell", { name = describe.card_name(u.spell) }), 25, { w = w - 170, color = C.ink, outline = false })
		end
		pop(row, 1.0)
		later(r, 1.0, function() audio.play("reward") end)
		y = y - 84
	end

	local by = -h / 2 + 66
	local bw = w - 60
	local can_double = rep.won and total > 0 and not rep.doubled and portal.rewarded_supported()
	if can_double then
		local b
		b = W.button(self.ui, "double", win, 0, by + 100, bw, 84, "purple", {
			video = true, label = i18n.t("double_gold"), sub = "+" .. W.num(total), px = 30,
			on = function()
				if r.busy or rep.doubled then return end
				r.busy = true
				portal.rewarded("double_gold", function(ok)
					if ok then
						rep.doubled = true
						economy.add_gold(app_state.progress, total)
						app_state.persist(true)
					end
					if self.result ~= r then return end
					r.busy = nil
					if ok then
						b.on = nil
						gui.set_enabled(b.holder, false)
						audio.play("coin")
						count_gold(r, t, total, total * 2, 0)
					else
						W.toast(self.ui, self.bv.root, self.bv.L, i18n.t("ad_fail"))
					end
				end)
			end,
		})
	end
	W.button(self.ui, "next", win, 0, by, bw, 92, "green", {
		label = i18n.t(rep.won and "continue" or "retry"), icon = not rep.won and "ic_retry" or nil, px = 36, pulse = true,
		on = function() if not r.busy then leave(self, rep) end end })
	if not rep.won and not rep.ftue then
		-- есть что улучшить — ведём прямо к героям, это короткий путь к победе
		local upgrade = rep.tip == 3
		W.button(self.ui, "to_menu", win, 0, by + 96, bw, 76, "blue", { label = i18n.t(upgrade and "upgrade_heroes" or "to_menu"), px = 28,
			icon = upgrade and "ic_up" or nil,
			on = function() M.clear(self); msg.post("main:/screens#main", "result_closed", { action = upgrade and "heroes" or "menu" }) end })
	end
end

function M.update(self, dt)
	chest_view.update(self, dt)
	local r = self.result
	if not r then return end
	r.t = r.t + dt
	gui.set_rotation(r.rays, V3(0, 0, r.t * 10 % 360))
	local c = r.count
	if c then
		c.t = c.t + dt
		if c.t > 0 then
			local k = math.min(1, c.t / c.dur)
			local v = math.floor(c.from + (c.to - c.from) * (1 - (1 - k) * (1 - k)) + 0.5)
			if v ~= c.shown then
				c.shown = v
				W.set_text(c.node, "+" .. W.num(v))
				audio.play("gold_tick", { gain = 0.5, pitch = 0.9 + 0.5 * k })
			end
			if k >= 1 then r.count = nil; audio.play("coin") end
		end
	end
end

return M
