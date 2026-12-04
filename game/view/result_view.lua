-- Экран результата боя: победа/поражение, золото этапа, кнопка продолжения.
local i18n = require("game.platform.i18n")
local app_state = require("game.app_state")

local M = {}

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
	gui.set_size(n, vmath.vector3(900, 90, 0))
	gui.set_color(n, color or vmath.vector4(1, 1, 1, 1))
	gui.set_parent(n, parent)
	return n
end

local function new_panel(parent, x, y, w, h, color)
	local n = new_sprite(parent, "ui", "panel", x, y, w, h)
	gui.set_slice9(n, vmath.vector4(20, 20, 20, 20))
	gui.set_color(n, color)
	return n
end

function M.show(self, state, stage)
	local bv = self.bv
	if not bv or self.result then return end
	local L = bv.L
	local root = new_box(bv.root, 0, 0, L.vw, L.vh, vmath.vector4(0.02, 0.02, 0.05, 0.66))
	gui.set_pivot(root, gui.PIVOT_SW)

	local cx, cy = L.vw * 0.5, L.vh * 0.5
	local panel = new_panel(root, cx, cy, 560, 430, vmath.vector4(0.12, 0.10, 0.16, 0.97))
	new_panel(root, cx, cy + 150, 520, 8, vmath.vector4(0.35, 0.28, 0.16, 1))

	local victory = state.winner == "A"
	new_text(root, cx, cy + 92, i18n.t(victory and "victory" or "defeat"), 1.8,
		victory and vmath.vector4(1.0, 0.84, 0.30, 1) or vmath.vector4(0.95, 0.35, 0.30, 1))
	if stage then
		new_text(root, cx, cy + 30, i18n.t("gold") .. " +" .. tostring(stage.gold or 0), 1.0,
			vmath.vector4(0.96, 0.82, 0.42, 1))
	end
	new_text(root, cx, cy - 22, i18n.t("stage", { n = app_state.stage_no }), 0.8,
		vmath.vector4(0.72, 0.68, 0.76, 1))

	local btn = new_sprite(root, "ui", "btn_wide", cx, cy - 110, 300, 86)
	gui.set_slice9(btn, vmath.vector4(18, 18, 18, 18))
	new_text(root, cx, cy - 110, i18n.t(victory and "next_battle" or "retry"), 0.85,
		vmath.vector4(1, 1, 1, 1))

	self.result = {
		root = root,
		button = btn,
		winner = state.winner,
		action = victory and "next_battle" or "retry",
	}
end

function M.on_input(self, action_id, action)
	if not self.result then return false end
	if action.pressed and gui.pick_node(self.result.button, action.x, action.y) then
		local r = self.result
		self.result = nil
		if r.root then gui.delete_node(r.root) end
		msg.post("#main", "battle_over", {
			winner = r.winner,
			stage = app_state.stage_no,
			action = r.action,
		})
		return true
	end
	return true
end

function M.clear(self)
	if self.result and self.result.root then gui.delete_node(self.result.root) end
	self.result = nil
end

return M
