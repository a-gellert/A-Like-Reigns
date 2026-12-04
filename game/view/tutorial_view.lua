-- Обучение боя 1 без текста: рука-указатель показывает жест.
--   1) тащит «призрак» карты Воина к врагу (повтор), у цели пульсирует кольцо;
--   2) когда ходить нечем — «нажимает» на «Конец хода».
-- Слой только рисует; данные (какая карта, сколько энергии) берёт из state.
local app_state = require("game.app_state")

local M = {}

local C = { clear = vmath.vector4(0, 0, 0, 0) }

local function new_box(parent, x, y, w, h, color)
	local n = gui.new_box_node(vmath.vector3(x, y, 0), vmath.vector3(w, h, 0))
	gui.set_pivot(n, gui.PIVOT_CENTER)
	if color then gui.set_color(n, color) end
	if parent then gui.set_parent(n, parent) end
	return n
end
local function new_sprite(parent, atlas, image, x, y, w, h)
	local n = new_box(parent, x, y, w, h)
	gui.set_texture(n, atlas)
	if image then gui.play_flipbook(n, image) end
	return n
end

local function find_warrior(state)
	for _, uid in ipairs(state.sides.A.hand) do
		local def = state.cards[uid] and state.cards[uid].def
		if def == "warrior_1" or def == "warrior_2" then return uid end
	end
	return nil
end

local function ensure(self)
	local bv = self.bv
	if not bv then return nil end
	if self.tv and self.tv.root then return self.tv end
	local tv = { root = new_box(bv.root, 0, 0, 1, 1, C.clear), t = 0 }
	gui.set_pivot(tv.root, gui.PIVOT_SW)
	tv.ghost = new_sprite(tv.root, "ui", "card_strike", 0, 0, 96, 132)
	tv.ring = new_sprite(tv.root, "ui", "fx_ring", 0, 0, 120, 120)
	tv.hand = new_sprite(tv.root, "ui", "ic_hand", 0, 0, 92, 92)
	self.tv = tv
	return tv
end

local function hide_all(tv)
	gui.set_visible(tv.hand, false)
	gui.set_visible(tv.ghost, false)
	gui.set_visible(tv.ring, false)
end

function M.clear(self)
	if self.tv and self.tv.root then gui.delete_node(self.tv.root) end
	self.tv = nil
end

local function current_hint(self, state, stage)
	if not stage or not stage.ftue then return nil end
	if app_state.progress and app_state.progress.ftue_done then return nil end
	if self.hv and (self.hv.selected or self.hv.mode or self.hv.held) then return nil end
	if state.turn ~= 1 or state.active ~= "A" or state.phase == "over" or self.input_locked then return nil end
	local side = state.sides.A
	if side.cards_played == 0 then
		local uid = find_warrior(state)
		if uid then return "drag", uid end
		return nil
	end
	if side.energy < 1 or #side.hand == 0 then return "end" end
	return nil
end

local function smooth(t) return t * t * (3 - 2 * t) end

function M.update(self, dt)
	local state = app_state.match
	local bv = self.bv
	if not state or not bv then
		if self.tv then hide_all(self.tv) end
		return
	end
	local hint, uid = current_hint(self, state, app_state.stage)
	if not hint then
		if self.tv then hide_all(self.tv) end
		return
	end
	local tv = ensure(self)
	if not tv then return end
	-- поверх руки, даже если её перестроили (оба узла — дети bv.root, сосед явный)
	if self.hv and self.hv.root then gui.move_above(tv.root, self.hv.root) end
	tv.t = (tv.t or 0) + dt

	if hint == "drag" then
		local c = self.hv and self.hv.cards and self.hv.cards[uid]
		local target = bv.slots.B1
		if not c or not target then hide_all(tv); return end
		-- цикл 2,2 с: пауза → тащим → у цели → растворяемся
		local cycle = tv.t % 2.2
		local move = smooth(math.min(1, math.max(0, (cycle - 0.35) / 0.9)))
		local sx, sy = c.x, c.y + 40
		local tx, ty = target.center.x, target.center.y
		-- путь — дуга вверх, как стрелка прицела
		local mx, my = (sx + tx) / 2, math.max(sy, ty) + 80
		local u = 1 - move
		local x = u * u * sx + 2 * u * move * mx + move * move * tx
		local y = u * u * sy + 2 * u * move * my + move * move * ty
		local fade = 1
		if cycle > 1.75 then fade = math.max(0, 1 - (cycle - 1.75) / 0.35) end
		if cycle < 0.2 then fade = cycle / 0.2 end

		gui.set_visible(tv.ghost, true)
		gui.set_position(tv.ghost, vmath.vector3(x, y, 0))
		gui.set_rotation(tv.ghost, vmath.vector3(0, 0, -8 * math.sin(move * math.pi)))
		local gs = 1 - 0.35 * move
		gui.set_scale(tv.ghost, vmath.vector3(gs, gs, 1))
		gui.set_color(tv.ghost, vmath.vector4(1, 1, 1, 0.55 * fade))

		gui.set_visible(tv.hand, true)
		gui.set_position(tv.hand, vmath.vector3(x + 26, y - 34, 0))
		local press = (cycle > 0.25 and cycle < 1.3) and 0.9 or 1
		gui.set_scale(tv.hand, vmath.vector3(press, press, 1))
		gui.set_color(tv.hand, vmath.vector4(1, 1, 1, fade))

		local at_target = cycle > 1.25 and cycle < 1.9
		gui.set_visible(tv.ring, at_target)
		if at_target then
			local k = (cycle - 1.25) / 0.65
			gui.set_position(tv.ring, vmath.vector3(tx, ty, 0))
			gui.set_scale(tv.ring, vmath.vector3(0.8 + k * 1.2, 0.8 + k * 1.2, 1))
			gui.set_color(tv.ring, vmath.vector4(1, 0.85, 0.3, 1 - k))
		end
	else
		local e = bv.S.end_turn
		gui.set_visible(tv.ghost, false)
		gui.set_visible(tv.ring, true)
		local cycle = tv.t % 1.2
		local tap = cycle < 0.25 and 0.85 or 1
		gui.set_visible(tv.hand, true)
		gui.set_position(tv.hand, vmath.vector3(e.x + 30, e.y - 40 + (cycle < 0.25 and 0 or 10), 0))
		gui.set_scale(tv.hand, vmath.vector3(tap, tap, 1))
		gui.set_color(tv.hand, vmath.vector4(1, 1, 1, 1))
		local k = cycle / 1.2
		gui.set_position(tv.ring, vmath.vector3(e.x, e.y, 0))
		gui.set_scale(tv.ring, vmath.vector3(1 + k * 1.4, 1 + k * 1.4, 1))
		gui.set_color(tv.ring, vmath.vector4(0.6, 1, 0.6, 1 - k))
	end
end

return M
