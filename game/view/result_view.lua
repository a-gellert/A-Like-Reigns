-- Экран результата боя: победа/поражение, золото этапа, кнопка продолжения.
local app_state = require("game.app_state")
local poki = require("game.platform.poki")
local audio = require("game.platform.audio")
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
	local victory = state.winner == "A"
	local tall = opts.second_wind and 470 or 400
	-- окно влетает с отскоком; всё содержимое — дети окна
	local win = new_box(root, cx, cy, 1, 1, vmath.vector4(0, 0, 0, 0))
	gui.set_scale(win, vmath.vector3(0.6, 0.6, 1))
	gui.animate(win, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.35)
	new_panel(win, 0, 0, 440, tall, vmath.vector4(0.12, 0.10, 0.16, 0.97))

	-- главный значок: корона или череп, с ореолом
	local top = tall / 2 - 92
	local glow = new_sprite(win, "ui", "fx_glow", 0, top, 300, 300)
	gui.set_color(glow, victory and vmath.vector4(1, 0.8, 0.3, 0.55) or vmath.vector4(0.9, 0.25, 0.2, 0.45))
	local icon = new_sprite(win, "ui", victory and "ic_crown" or "skull", 0, top, 150, 150)
	gui.set_scale(icon, vmath.vector3(0.2, 0.2, 1))
	gui.animate(icon, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.45, 0.12)

	if victory and stage then
		local gy = top - 112
		local coin = new_sprite(win, "ui", "ic_coin", -36, gy, 52, 52)
		new_text(win, 26, gy, "+" .. tostring(stage.gold or 0), 1.1, vmath.vector4(0.96, 0.82, 0.42, 1))
		gui.set_scale(coin, vmath.vector3(0.2, 0.2, 1))
		gui.animate(coin, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.35, 0.35)
		timer.delay(0.4, false, function() audio.play("coin") end)
	end

	local by = -tall / 2 + (opts.second_wind and 170 or 80)
	local btn = new_sprite(win, "ui", "btn_wide", 0, by, 220, 86)
	gui.set_slice9(btn, vmath.vector4(18, 18, 18, 18))
	if victory then gui.set_color(btn, vmath.vector4(0.55, 0.9, 0.6, 1)) end
	new_sprite(win, "ui", victory and "ic_next" or "ic_retry", 0, by, 60, 60)

	local second = nil
	if opts.second_wind then
		-- rewarded: фиолетовая (не зелёная), значок видео, не крупнее основной
		local sy = -tall / 2 + 70
		second = new_sprite(win, "ui", "btn_rewarded", 0, sy, 220, 72)
		gui.set_slice9(second, vmath.vector4(16, 16, 16, 16))
		new_sprite(win, "ui", "ic_video", -62, sy, 40, 40)
		new_sprite(win, "ui", "heart_green", 12, sy, 40, 40)
		new_text(win, 62, sy, "+6", 0.8, vmath.vector4(1, 1, 1, 1))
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
		audio.play("click")
		local r = close(self)
		msg.post("#main", "battle_over", {
			winner = r.winner,
			stage = app_state.stage_no,
			action = r.action,
		})
		return true
	end
	if action.pressed and self.result.second and gui.pick_node(self.result.second, action.x, action.y) then
		audio.play("click")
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
