-- Обучение в бою 1: рука показывает жест, строка подсказки говорит, что делать.
--   1) тащит карту Воина к врагу; 2) объясняет цель боя; 3) когда энергия кончилась — «Конец хода».
-- Слой только рисует; что подсказать, решает по state.
local app_state = require("game.app_state")
local i18n = require("game.platform.i18n")
local W = require("game.view.widgets")

local M = {}
local V3, V4 = vmath.vector3, vmath.vector4

local function active(self)
	local p = app_state.progress
	return app_state.stage and app_state.stage.ftue and not (p and p.ftue_done) and not self.autoplay
end

local function find_warrior(state)
	for _, uid in ipairs(state.sides.A.hand) do
		local def = state.cards[uid].def
		if def == "warrior_1" or def == "warrior_2" then return uid end
	end
	return state.sides.A.hand[1]
end

local function ensure(self)
	if self.tv then return self.tv end
	local tv = { root = W.group(self.bv.root), t = 0 }
	gui.set_pivot(tv.root, gui.PIVOT_SW)
	tv.ghost = W.group(tv.root)
	tv.ghost_art = W.sprite(tv.ghost, "cards", "art_warrior_1", 0, 22, 100, 100)
	tv.ghost_frame = W.sprite(tv.ghost, "ui", "card_strike", 0, 0, 104, 145)
	tv.ring = W.icon(tv.root, "fx_ring", 0, 0, 130)
	tv.hand = W.icon(tv.root, "ic_hand", 0, 0, 104)
	self.tv = tv
	return tv
end

function M.clear(self)
	if self.tv then gui.delete_node(self.tv.root) end
	self.tv = nil
	self.tutorial_text = nil
end

-- "drag" | "goal" | "end" | nil
local function step_for(self, state)
	if not active(self) or state.phase == "over" or state.active ~= "A" or self.input_locked then return nil end
	local side = state.sides.A
	if state.turn == 1 and side.cards_played == 0 then return "drag" end
	if side.energy < 1 then return "end" end
	if state.turn == 1 then return "goal" end
	return nil
end

-- в первый ход обучения игрок сам нажимает «Конец хода»
function M.wants_end_turn(self)
	local state = app_state.match
	return active(self) and state and state.turn == 1 or false
end

local function smooth(t) return t * t * (3 - 2 * t) end

function M.update(self, dt)
	local state, bv = app_state.match, self.bv
	if not state or not bv then return end
	local step = not self.fx and step_for(self, state) or nil
	self.tutorial_text = step == "drag" and i18n.t("tutorial_drag") or step == "goal" and i18n.t("tutorial_goal")
		or step == "end" and i18n.t("tutorial_end_turn") or nil
	local busy = self.hv and (self.hv.selected or self.hv.held or self.hv.mode)
	if not step or step == "goal" or busy or self.result then
		if self.tv then gui.set_enabled(self.tv.root, false) end
		return
	end
	local tv = ensure(self)
	gui.set_enabled(tv.root, true)
	if self.hv then gui.move_above(tv.root, self.hv.root) end
	tv.t = tv.t + dt

	if step == "drag" then
		local c = self.hv.cards[find_warrior(state)]
		local target = bv.slots.B1
		if not c then gui.set_enabled(tv.root, false); return end
		-- цикл 2,2 с: пауза → тащим → у цели → растворяемся
		local cycle = tv.t % 2.2
		local move = smooth(math.min(1, math.max(0, (cycle - 0.35) / 0.9)))
		local sx, sy, tx, ty = c.x, c.y + 40, target.center.x, target.center.y
		local mx, my = (sx + tx) / 2, math.max(sy, ty) + 80
		local u = 1 - move
		local x = u * u * sx + 2 * u * move * mx + move * move * tx
		local y = u * u * sy + 2 * u * move * my + move * move * ty
		local fade = cycle > 1.75 and math.max(0, 1 - (cycle - 1.75) / 0.35) or (cycle < 0.2 and cycle / 0.2 or 1)
		gui.set_enabled(tv.ghost, true)
		gui.set_position(tv.ghost, V3(x, y, 0))
		gui.set_rotation(tv.ghost, V3(0, 0, -8 * math.sin(move * math.pi)))
		gui.set_scale(tv.ghost, V3(1 - 0.35 * move, 1 - 0.35 * move, 1))
		W.alpha(tv.ghost_art, 0.75 * fade)
		W.alpha(tv.ghost_frame, 0.75 * fade)
		gui.set_position(tv.hand, V3(x + 30, y - 40, 0))
		local press = (cycle > 0.25 and cycle < 1.3) and 0.9 or 1
		gui.set_scale(tv.hand, V3(press, press, 1))
		gui.set_color(tv.hand, V4(1, 1, 1, fade))
		local k = (cycle - 1.25) / 0.65
		W.show(tv.ring, k > 0 and k < 1)
		if k > 0 and k < 1 then
			gui.set_position(tv.ring, V3(tx, ty, 0))
			gui.set_scale(tv.ring, V3(0.8 + k * 1.2, 0.8 + k * 1.2, 1))
			gui.set_color(tv.ring, V4(1, 0.85, 0.3, 1 - k))
		end
	else
		local e = bv.S.end_turn
		local cycle = tv.t % 1.2
		local tap = cycle < 0.25 and 0.85 or 1
		gui.set_enabled(tv.ghost, false)
		W.show(tv.ring, true)
		gui.set_position(tv.hand, V3(e.x + 30, e.y - 46 + (cycle < 0.25 and 0 or 10), 0))
		gui.set_scale(tv.hand, V3(tap, tap, 1))
		gui.set_color(tv.hand, W.C.white)
		local k = cycle / 1.2
		gui.set_position(tv.ring, V3(e.x, e.y, 0))
		gui.set_scale(tv.ring, V3(1 + k * 1.4, 1 + k * 1.4, 1))
		gui.set_color(tv.ring, V4(0.6, 1, 0.6, 1 - k))
	end
end

return M
