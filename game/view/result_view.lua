-- Экран результата боя: победа/поражение, золото этапа, кнопка продолжения.
local i18n = require("game.platform.i18n")
local app_state = require("game.app_state")
local poki = require("game.platform.poki")
local match = require("game.core.match")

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

function M.show(self, state, stage, opts)
	local bv = self.bv
	if not bv or self.result then return end
	opts = opts or {}
	local L = bv.L
	local root = new_box(bv.root, 0, 0, L.vw, L.vh, vmath.vector4(0.02, 0.02, 0.05, 0.66))
	gui.set_pivot(root, gui.PIVOT_SW)

	local cx, cy = L.vw * 0.5, L.vh * 0.5
	local tall = opts.second_wind and 500 or 430
	local panel = new_panel(root, cx, cy, 560, tall, vmath.vector4(0.12, 0.10, 0.16, 0.97))
	new_panel(root, cx, cy + tall / 2 - 65, 520, 8, vmath.vector4(0.35, 0.28, 0.16, 1))

	local victory = state.winner == "A"
	new_text(root, cx, cy + 92, i18n.t(victory and "victory" or "defeat"), 1.8,
		victory and vmath.vector4(1.0, 0.84, 0.30, 1) or vmath.vector4(0.95, 0.35, 0.30, 1))
	if victory and stage then
		new_text(root, cx, cy + 30, i18n.t("gold") .. " +" .. tostring(stage.gold or 0), 1.0,
			vmath.vector4(0.96, 0.82, 0.42, 1))
		local coin = new_sprite(root, "ui", "cost_gem", cx - 70, cy + 30, 34, 34)
		gui.animate(coin, "position.y", cy + 74, gui.EASING_OUTQUAD, 0.7)
		gui.animate(coin, "color.w", 0, gui.EASING_INQUAD, 0.7)
	end
	new_text(root, cx, cy - 22, i18n.t("stage", { n = app_state.stage_no }), 0.8,
		vmath.vector4(0.72, 0.68, 0.76, 1))

	local btn = new_sprite(root, "ui", "btn_wide", cx, cy - 110, 300, 86)
	gui.set_slice9(btn, vmath.vector4(18, 18, 18, 18))
	new_text(root, cx, cy - 110, i18n.t(victory and "next_battle" or "retry"), 0.85,
		vmath.vector4(1, 1, 1, 1))

	local second = nil
	if opts.second_wind then
		second = new_sprite(root, "ui", "btn_rewarded", cx, cy - 190, 300, 72)
		gui.set_slice9(second, vmath.vector4(16, 16, 16, 16))
		new_text(root, cx - 18, cy - 190, i18n.t("second_wind"), 0.75, vmath.vector4(1, 1, 1, 1))
	end

	self.result = {
		root = root,
		button = btn,
		second = second,
		winner = state.winner,
		action = victory and "next_battle" or "retry",
		ad_pending = false,
	}
end

local function close(self)
	local r = self.result
	self.result = nil
	if r and r.root then gui.delete_node(r.root) end
	return r
end

function M.on_input(self, action_id, action)
	if not self.result then return false end
	if self.result.ad_pending then return true end
	if action.pressed and gui.pick_node(self.result.button, action.x, action.y) then
		local r = close(self)
		msg.post("#main", "battle_over", {
			winner = r.winner,
			stage = app_state.stage_no,
			action = r.action,
		})
		return true
	end
	if action.pressed and self.result.second and gui.pick_node(self.result.second, action.x, action.y) then
		self.result.ad_pending = true
		poki.rewarded_break(function(ok)
			if not self.result then return end
			if not ok then
				self.result.ad_pending = false
				return
			end
			close(self)
			if match.revive(app_state.match, "A", 6) and self.on_revive then
				self.on_revive(self)
			end
		end)
		return true
	end
	return true
end

function M.clear(self)
	if self.result and self.result.root then gui.delete_node(self.result.root) end
	self.result = nil
end

return M
