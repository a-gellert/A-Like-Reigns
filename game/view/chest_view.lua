-- Окно наград: сундук трясётся, открывается, добыча вылетает по одной. Без сундука — сразу добыча.
-- loot: { kind = "common"|"big"|nil, gold, cards = { {hero, cards}, ... }, unlocked = { {hero=}|{spell=} } }
-- Награда уже зачислена до показа: закрыл вкладку посередине — ничего не потерял.
local W = require("game.view.widgets")
local hero_tile = require("game.view.hero_tile")
local describe = require("game.view.describe")
local motion = require("game.view.motion")
local audio = require("game.platform.audio")
local haptics = require("game.platform.haptics")
local i18n = require("game.platform.i18n")

local M = {}
local C = W.C
local V3, V4 = vmath.vector3, vmath.vector4

function M.is_open(self) return self.chest ~= nil end

local function confetti(root, L, n)
	if motion.reduced then return end
	local cols = { C.gold, C.green, C.blue, C.red, C.purple }
	for i = 1, n do
		local x = math.random() * L.vw
		local y = L.vh + 20 + math.random() * 200
		local s = 14 + math.random() * 14
		local p = W.sprite(root, "ui", "fx_confetti", x, y, s, s, cols[i % #cols + 1])
		local d = 1.8 + math.random() * 1.4
		gui.animate(p, "position.y", -40, gui.EASING_INSINE, d)
		gui.animate(p, "position.x", x + (math.random() * 2 - 1) * 160, gui.EASING_INOUTSINE, d)
		gui.animate(p, "euler.z", (math.random() * 2 - 1) * 900, gui.EASING_LINEAR, d)
	end
end
M.confetti = confetti

local function later(cv, sec, fn)
	timer.delay(sec, false, function() if not cv.closed then fn() end end)
end

local function pop(node, delay)
	gui.set_scale(node, V3(0.05, 0.05, 1))
	gui.animate(node, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.34, delay or 0)
end

local function close(self)
	local cv = self.chest
	if not cv then return end
	cv.closed = true
	W.pop_layer(self.ui)
	gui.delete_node(cv.root)
	self.chest = nil
	if cv.on_done then cv.on_done() end
end

function M.clear(self)
	if self.chest then self.chest.on_done = nil; close(self) end
end

local function reveal(self)
	local cv = self.chest
	local L, loot = cv.L, cv.loot
	cv.stage = "loot"
	local cx = L.vw / 2
	local cards = loot.cards or {}
	local has_gold = (loot.gold or 0) > 0
	local base = L.landscape and L.vh * 0.50 or L.vh * 0.60
	audio.play(loot.kind == "big" and "reward_rare" or "reward")
	haptics.buzz("hit")

	local new = loot.unlocked or {}
	local n = #cards + #new
	local tw, th = 184, 250
	local cols = math.min(n, L.landscape and 5 or 3)
	for i = 1, n do
		local row = math.floor((i - 1) / math.max(1, cols))
		local in_row = math.min(cols, n - row * cols)
		local col = (i - 1) % cols
		local x = cx + (col - (in_row - 1) / 2) * (tw + 22)
		local y = base - row * (th + 20)
		local holder = W.group(cv.root, cx, cv.chest_y or y)
		local c = cards[i]
		if c then
			hero_tile.build(nil, c.hero, 0, 0, tw, th, { root = holder, bar = true, plus = c.cards })
		else
			local u = new[i - #cards]
			if u.hero then
				hero_tile.build(nil, u.hero, 0, 0, tw, th, { root = holder, lvl = 1 })
			else
				W.slice(holder, "panel_dark", 0, 0, tw, th)
				W.sprite(holder, "cards", "art_" .. u.spell, 0, 22, tw - 24, tw - 24)
				W.text(holder, 0, -th / 2 + 30, describe.card_name(u.spell), 22, { w = tw - 20, color = C.cream })
			end
		end
		local d = (i - 1) * 0.16
		pop(holder, d)
		gui.animate(holder, "position", V3(x, y, 0), gui.EASING_OUTBACK, 0.42, d)
		later(cv, d + 0.05, function() audio.play("card_flip", { ladder = true }) end)
	end
	if has_gold then
		local y = n > 0 and base + th / 2 + 70 or base
		local g, t = W.icon_text(cv.root, "ic_coins", cx, y, "+" .. W.num(loot.gold), 56, { color = C.gold, icon = 92 })
		pop(g, 0.05)
		later(cv, 0.1, function() audio.play("coin") end)
	end
	local by = L.landscape and 110 or L.vh * 0.155
	later(cv, 0.35 + n * 0.12, function()
		local b = W.button(self.ui, "chest_close", cv.root, cx, by, 280, 92, "green", { label = i18n.t(cv.button or "claim"), on = function() close(self) end, pulse = true })
		pop(b.holder)
	end)
end

local function open_chest(self)
	local cv = self.chest
	if cv.stage ~= "wait" then return end
	cv.stage = "opening"
	W.drop(self.ui, "chest_tap")
	audio.play("chest_shake")
	local n = cv.node
	local shakes = {}
	for i = 0, 5 do shakes[i + 1] = { (i % 2 == 0 and 7 or -7) * (1 + i * 0.2), gui.EASING_INOUTSINE, 0.07 } end
	shakes[7] = { 0, gui.EASING_INOUTSINE, 0.06 }
	W.seq(n, "euler.z", unpack(shakes))
	later(cv, 0.5, function()
		audio.play("chest_open")
		audio.duck(1.2, 0.3)
		haptics.buzz("big")
		gui.play_flipbook(n, "chest_" .. cv.loot.kind .. "_open")
		gui.set_scale(n, V3(1.35, 0.8, 1))
		gui.animate(n, "scale", V3(1, 1, 1), gui.EASING_OUTELASTIC, 0.7)
		local flash = W.sprite(cv.root, "ui", "fx_glow", cv.L.vw / 2, cv.chest_y + 40, 700, 700, V4(1, 0.9, 0.6, 1))
		gui.animate(flash, "color.w", 0, gui.EASING_OUTQUAD, 0.6)
		confetti(cv.root, cv.L, cv.loot.kind == "big" and 46 or 22)
		gui.animate(n, "position.y", cv.L.landscape and cv.L.vh * 0.17 or cv.L.vh * 0.335, gui.EASING_INOUTQUAD, 0.35, 0.12)
		gui.animate(n, "color.w", cv.L.landscape and 0 or 1, gui.EASING_LINEAR, 0.3, 0.15)
		later(cv, 0.3, function() reveal(self) end)
	end)
end

-- opts: title, button (ключ подписи), on_done
function M.open(self, root, L, loot, opts)
	opts = opts or {}
	M.clear(self)
	W.push_layer(self.ui)
	local cv = { root = W.group(root), L = L, loot = loot, t = 0, on_done = opts.on_done, button = opts.button }
	gui.set_pivot(cv.root, gui.PIVOT_SW)
	self.chest = cv
	local shade = W.shade(cv.root, L, V4(0.05, 0.03, 0.10, 0.88))
	local cx = L.vw / 2
	cv.rays = W.icon(cv.root, "fx_rays", cx, L.vh * 0.55, L.landscape and 900 or 1000, V4(1, 0.82, 0.45, 0.35))
	local title = opts.title or (loot.kind and i18n.t("chest_" .. loot.kind))
	if title then
		local g = W.group(cv.root, cx, L.vh * (L.landscape and 0.90 or 0.86))
		W.ribbon(g, 0, 0, math.min(L.vw - 60, 560), 96)
		W.text(g, 0, 4, title, 44, { font = "title", w = 420, color = C.cream })
		pop(g)
	end
	if loot.kind then
		cv.stage = "wait"
		cv.chest_y = L.vh * 0.5
		cv.node = W.sprite(cv.root, "ui", "chest_" .. loot.kind, cx, L.vh + 200, 324, 306)
		gui.animate(cv.node, "position.y", cv.chest_y, gui.EASING_OUTBOUNCE, 0.6)
		later(cv, 0.24, function() audio.play("slam"); haptics.buzz("hit") end)
		self.ui.tag = "chest_tap"
		W.hot(self.ui, "chest_tap", shade, function() open_chest(self) end, { sound = "click", still = true })
		self.ui.tag = nil
		cv.label = W.text(cv.root, cx, L.vh * 0.5 - 220, i18n.t("open"), 34, { color = C.cream })
		later(cv, 2.2, function() open_chest(self) end) -- сам откроется, если не нажали
	else
		cv.chest_y = L.vh * 0.5
		confetti(cv.root, L, 16)
		later(cv, 0.12, function() reveal(self) end)
	end
end

function M.update(self, dt)
	local cv = self.chest
	if not cv then return end
	cv.t = cv.t + dt
	if not motion.reduced then gui.set_rotation(cv.rays, V3(0, 0, cv.t * 14 % 360)) end
	if cv.stage == "wait" and cv.t > 0.7 and cv.node then
		local s = 1 + 0.03 * math.sin(cv.t * 6)
		gui.set_scale(cv.node, V3(s, 2 - s, 1))
	end
	if cv.label then
		if cv.stage ~= "wait" then W.show(cv.label, false)
		else W.alpha(cv.label, 0.6 + 0.4 * math.sin(cv.t * 5)) end
	end
end

return M
