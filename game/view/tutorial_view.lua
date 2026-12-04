-- Обучение боя 1: пульсирующий указатель на карту Воина → враг, затем на «Конец хода».
-- Слой только рисует; данные (какая карта, сколько энергии) берёт из state.
local i18n = require("game.platform.i18n")
local app_state = require("game.app_state")

local M = {}

local C = {
	white = vmath.vector4(1, 1, 1, 1),
	yellow = vmath.vector4(1.0, 0.84, 0.30, 1),
	dark = vmath.vector4(0.06, 0.05, 0.09, 0.9),
	clear = vmath.vector4(0, 0, 0, 0),
}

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
local function new_text(parent, x, y, value, scale, color)
	local n = gui.new_text_node(vmath.vector3(x, y, 0), tostring(value))
	gui.set_font(n, "main")
	gui.set_pivot(n, gui.PIVOT_CENTER)
	gui.set_scale(n, vmath.vector3(scale or 1, scale or 1, 1))
	gui.set_size(n, vmath.vector3(900, 80, 0))
	gui.set_color(n, color or C.white)
	gui.set_parent(n, parent)
	return n
end

local function find_warrior(self, state)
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
	local tv = {
		root = new_box(bv.root, 0, 0, 1, 1, C.clear),
		segs = {},
		t = 0,
	}
	gui.set_pivot(tv.root, gui.PIVOT_SW)
	tv.hand = new_sprite(tv.root, "ui", "ic_hand", 0, 0, 82, 82)
	tv.panel = new_sprite(tv.root, "ui", "panel", 0, 0, 560, 54)
	gui.set_slice9(tv.panel, vmath.vector4(16, 16, 16, 16))
	gui.set_color(tv.panel, C.dark)
	tv.text = new_text(tv.root, 0, 0, "", 0.72, C.white)
	tv.head = new_sprite(tv.root, "ui", "arrow_head", 0, 0, 40, 40)
	for i = 1, 8 do
		tv.segs[i] = new_sprite(tv.root, "ui", "arrow_seg", 0, 0, 26, 26)
	end
	self.tv = tv
	return tv
end

local function hide_all(tv)
	gui.set_visible(tv.hand, false)
	gui.set_visible(tv.panel, false)
	gui.set_visible(tv.text, false)
	gui.set_visible(tv.head, false)
	for _, n in ipairs(tv.segs) do gui.set_visible(n, false) end
end

function M.clear(self)
	if self.tv and self.tv.root then gui.delete_node(self.tv.root) end
	self.tv = nil
end

-- Возвращает "drag"|"end"|nil и цель (uid/позиция).
local function current_hint(self, state, stage)
	if not stage or not stage.ftue then return nil end
	if app_state.progress and app_state.progress.ftue_done then return nil end
	if self.hv and (self.hv.selected or self.hv.mode) then return nil end
	if state.turn ~= 1 or state.active ~= "A" or state.phase == "over" then return nil end
	local side = state.sides.A
	if side.cards_played == 0 then
		local uid = find_warrior(self, state)
		if uid then return "drag", uid end
		return nil
	end
	if side.energy < 1 or #side.hand == 0 then
		return "end"
	end
	return nil
end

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
	tv.t = (tv.t or 0) + dt
	local pulse = 0.5 + 0.5 * math.sin(tv.t * 5)
	local L = bv.L

	if hint == "drag" then
		local c = self.hv and self.hv.cards and self.hv.cards[uid]
		if not c then hide_all(tv); return end
		local x, y = c.x, c.y + 92
		gui.set_visible(tv.hand, true)
		gui.set_position(tv.hand, vmath.vector3(x, y, 0))
		gui.set_scale(tv.hand, vmath.vector3(1 + pulse * 0.12, 1 + pulse * 0.12, 1))
		gui.set_color(tv.hand, vmath.vector4(1, 1, 1, 0.75 + pulse * 0.25))

		local target = bv.slots.B1
		local tx, ty = target.center.x, target.center.y
		local n = #tv.segs
		local dx, dy = tx - x, ty - y
		local dist = math.sqrt(dx * dx + dy * dy)
		local angle = math.atan2(dy, dx)
		local want = math.min(n, math.max(1, math.floor(dist / 36)))
		for i = 1, n do
			local seg = tv.segs[i]
			if i <= want then
				local t = (i - 0.5) / want
				gui.set_visible(seg, true)
				gui.set_position(seg, vmath.vector3(x + dx * t, y + dy * t, 0))
				gui.set_rotation(seg, vmath.vector3(0, 0, angle))
				gui.set_color(seg, vmath.vector4(1, 1, 1, 0.35 + pulse * 0.4))
			else
				gui.set_visible(seg, false)
			end
		end
		gui.set_visible(tv.head, true)
		gui.set_position(tv.head, vmath.vector3(tx, ty - 30, 0))
		gui.set_rotation(tv.head, vmath.vector3(0, 0, angle))

		local panel_y = bv.S.hand.y + bv.S.hand.card_h * 0.5 + 46
		gui.set_visible(tv.panel, true)
		gui.set_visible(tv.text, true)
		gui.set_position(tv.panel, vmath.vector3(L.vw * 0.5, panel_y, 0))
		gui.set_position(tv.text, vmath.vector3(L.vw * 0.5, panel_y, 0))
		gui.set_text(tv.text, i18n.t("tutorial_drag"))
	else
		local e = bv.S.end_turn
		gui.set_visible(tv.hand, true)
		gui.set_position(tv.hand, vmath.vector3(e.x, e.y + 8, 0))
		gui.set_scale(tv.hand, vmath.vector3(1 + pulse * 0.12, 1 + pulse * 0.12, 1))
		gui.set_color(tv.hand, vmath.vector4(1, 1, 1, 0.75 + pulse * 0.25))
		for _, seg in ipairs(tv.segs) do gui.set_visible(seg, false) end
		gui.set_visible(tv.head, false)
		local py = e.y + e.r + 52
		gui.set_visible(tv.panel, true)
		gui.set_visible(tv.text, true)
		gui.set_position(tv.panel, vmath.vector3(L.vw * 0.5, py, 0))
		gui.set_position(tv.text, vmath.vector3(L.vw * 0.5, py, 0))
		gui.set_text(tv.text, i18n.t("tutorial_end_turn"))
	end
end

return M
