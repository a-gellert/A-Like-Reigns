-- Меню настроек без текста: шестерёнка → панель из значков.
--   звук вкл/выкл · анимации вкл/выкл · язык (глобус + код) · сброс прогресса (второе нажатие) · закрыть.
-- Пока меню открыто — пауза "menu" (бот не ходит, ввод экрана не принимается).
-- Подключение в экране: build(self, root, L, pos, screen_id) после построения экрана;
-- в on_input первым делом: if settings_view.on_input(self, action_id, action) then return true end
local app_state = require("game.app_state")
local settings = require("game.platform.settings")
local audio = require("game.platform.audio")
local motion = require("game.view.motion")
local progress_model = require("game.meta.progress")

local M = {}

local C = {
	white = vmath.vector4(1, 1, 1, 1),
	clear = vmath.vector4(0, 0, 0, 0),
	dim = vmath.vector4(0.02, 0.02, 0.05, 0.6),
	panel = vmath.vector4(0.12, 0.10, 0.16, 0.97),
	off = vmath.vector4(0.5, 0.5, 0.56, 1),
	danger = vmath.vector4(1, 0.35, 0.3, 1),
}

local function box(parent, x, y, w, h, color)
	local n = gui.new_box_node(vmath.vector3(x, y, 0), vmath.vector3(w, h, 0))
	gui.set_pivot(n, gui.PIVOT_CENTER)
	if color then gui.set_color(n, color) end
	if parent then gui.set_parent(n, parent) end
	return n
end
local function sprite(parent, atlas, image, x, y, w, h)
	local n = box(parent, x, y, w, h)
	gui.set_texture(n, atlas)
	gui.play_flipbook(n, image)
	return n
end
local function text(parent, x, y, value, scale)
	local n = gui.new_text_node(vmath.vector3(x, y, 0), tostring(value))
	gui.set_font(n, "main")
	gui.set_pivot(n, gui.PIVOT_CENTER)
	gui.set_scale(n, vmath.vector3(scale or 1, scale or 1, 1))
	gui.set_size(n, vmath.vector3(400, 80, 0))
	gui.set_parent(n, parent)
	return n
end

function M.build(self, root, L, pos, screen_id, sound_pos)
	local sv = { root = root, L = L, screen = screen_id, open = false, t = 0 }
	local gw, gh = pos.w or 64, pos.h or 64
	sv.gear = sprite(root, "ui", "btn_stone", pos.x, pos.y, gw, gh)
	sv.gear_icon = sprite(root, "ui", "ic_gear", pos.x, pos.y, gw * 0.56, gh * 0.56)
	sv.gear_s = motion.preset("ui", 1)
	sv.gear_kick = motion.preset("kick_s", 0)
	if sound_pos then
		local sw, sh = sound_pos.w or 64, sound_pos.h or 64
		sv.sound = sprite(root, "ui", "btn_stone", sound_pos.x, sound_pos.y, sw, sh)
		local st = settings.get(app_state.progress)
		sv.sound_icon = sprite(root, "ui", st.sound and "ic_sound_on" or "ic_sound_off", sound_pos.x, sound_pos.y, sw * 0.56, sh * 0.56)
		sv.sound_s = motion.preset("ui", 1)
		sv.sound_kick = motion.preset("kick_s", 0)
	end
	self.sv = sv
	return sv
end

local function save()
	if app_state.progress then progress_model.save(app_state.progress) end
end

local function close(self)
	local sv = self.sv
	if not sv or not sv.open then return end
	sv.open = false
	if sv.panel_root then gui.delete_node(sv.panel_root) end
	sv.panel_root = nil
	app_state.set_pause("menu", false)
	audio.play("click")
	if self.on_menu_closed then self.on_menu_closed(self) end
end

local function refresh_sound(sv)
	if not sv.sound_icon then return end
	local s = settings.get(app_state.progress)
	gui.play_flipbook(sv.sound_icon, s.sound and "ic_sound_on" or "ic_sound_off")
end

local function refresh_icons(sv)
	local s = settings.get(app_state.progress)
	gui.play_flipbook(sv.btn.sound.icon, s.sound and "ic_sound_on" or "ic_sound_off")
	gui.play_flipbook(sv.btn.motion.icon, s.motion and "ic_motion" or "ic_motion_off")
	refresh_sound(sv)
	gui.set_text(sv.lang_text, string.upper(s.lang or require("game.platform.i18n").get_language()))
	gui.set_color(sv.btn.reset.icon, sv.reset_armed and C.danger or C.white)
end

local function open(self)
	local sv = self.sv
	local L = sv.L
	sv.open = true
	sv.reset_armed = false
	app_state.set_pause("menu", true)
	audio.play("click")
	local pr = box(sv.root, 0, 0, 1, 1, C.clear)
	gui.set_pivot(pr, gui.PIVOT_SW)
	sv.panel_root = pr
	box(pr, L.vw * 0.5, L.vh * 0.5, L.vw * 1.2, L.vh * 1.2, C.dim)
	local cx, cy = L.vw * 0.5, L.vh * 0.5
	local win = box(pr, cx, cy, 1, 1, C.clear)
	gui.set_scale(win, vmath.vector3(0.7, 0.7, 1))
	gui.animate(win, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.28)
	local panel = sprite(win, "ui", "panel", 0, 0, 520, 220)
	gui.set_slice9(panel, vmath.vector4(20, 20, 20, 20))
	gui.set_color(panel, C.panel)
	sv.panel = panel
	sv.btn = {}
	local ids = { "sound", "motion", "lang", "reset" }
	local icons = { sound = "ic_sound_on", motion = "ic_motion", lang = "ic_globe", reset = "ic_trash" }
	for i, id in ipairs(ids) do
		local x = -180 + (i - 1) * 120
		local b = sprite(win, "ui", "btn_wide", x, 0, 100, 100)
		gui.set_slice9(b, vmath.vector4(18, 18, 18, 18))
		local icon = sprite(win, "ui", icons[id], x, id == "lang" and 12 or 0, 62, 62)
		sv.btn[id] = { node = b, icon = icon }
	end
	sv.lang_text = text(win, sv.btn and -180 + 2 * 120 or 0, -30, "", 0.6)
	sv.close = sprite(win, "ui", "ic_close", 250, 100, 56, 56)
	refresh_icons(sv)
end

local function hit(node, action)
	return node and gui.pick_node(node, action.x, action.y)
end

-- true — ввод съеден меню
function M.on_input(self, action_id, action)
	local sv = self.sv
	if not sv then return false end
	if not sv.open then
		if action.pressed and hit(sv.gear, action) then
			motion.kick(sv.gear_kick, -0.12 * 22)
			open(self)
			return true
		end
		if action.pressed and sv.sound and hit(sv.sound, action) then
			local p = app_state.progress
			local s = settings.get(p)
			s.sound = not s.sound
			settings.apply(p); save()
			refresh_sound(sv)
			motion.kick(sv.sound_kick, -0.12 * 22)
			audio.play("click")
			return true
		end
		return false
	end
	if not action.pressed then return true end
	local p = app_state.progress
	local s = settings.get(p)
	if hit(sv.close, action) then close(self); return true end
	if hit(sv.btn.sound.node, action) then
		s.sound = not s.sound
		settings.apply(p); save()
		audio.play("click")
	elseif hit(sv.btn.motion.node, action) then
		s.motion = not s.motion
		settings.apply(p); save()
		audio.play("click")
	elseif hit(sv.btn.lang.node, action) then
		-- текста в игре почти нет: язык применяется сразу, экран не перестраиваем (меню не закрывается)
		settings.next_lang(p); save()
		audio.play("click")
	elseif hit(sv.btn.reset.node, action) then
		if sv.reset_armed then
			sv.reset_armed = false
			close(self)
			msg.post("#main", "reset_progress")
			return true
		end
		sv.reset_armed = true
		sv.reset_t = 0
		audio.play("deny")
		gui.set_scale(sv.btn.reset.icon, vmath.vector3(1.3, 1.3, 1))
		gui.animate(sv.btn.reset.icon, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.3)
	else
		-- нажатие мимо панели закрывает меню
		if not hit(sv.panel, action) then close(self) end
		return true
	end
	if sv.btn then refresh_icons(sv) end
	return true
end

function M.update(self, dt)
	local sv = self.sv
	if not sv or not sv.gear then return end
	sv.t = sv.t + dt
	local s = motion.step(sv.gear_s, sv.open and 1.1 or 1, dt) + motion.step(sv.gear_kick, 0, dt)
	local rot = sv.open and (sv.t * 40 % 360) or 0
	gui.set_scale(sv.gear, vmath.vector3(s, s, 1))
	if sv.gear_icon then gui.set_scale(sv.gear_icon, vmath.vector3(s, s, 1)) end
	gui.set_rotation(sv.gear, vmath.vector3(0, 0, rot))
	if sv.gear_icon then gui.set_rotation(sv.gear_icon, vmath.vector3(0, 0, rot)) end
	if sv.sound then
		local ss = motion.step(sv.sound_s, 1, dt) + motion.step(sv.sound_kick, 0, dt)
		gui.set_scale(sv.sound, vmath.vector3(ss, ss, 1))
		if sv.sound_icon then gui.set_scale(sv.sound_icon, vmath.vector3(ss, ss, 1)) end
	end
	if sv.reset_armed then
		sv.reset_t = (sv.reset_t or 0) + dt
		if sv.reset_t > 2.5 then
			sv.reset_armed = false
			if sv.btn then refresh_icons(sv) end
		end
	end
end

function M.is_open(self)
	return self.sv and self.sv.open or false
end

-- экран перестраивается (ресайз/язык): закрыть панель без звука, снять паузу меню
function M.reset(self)
	local sv = self.sv
	if sv and sv.open then
		sv.open = false
		app_state.set_pause("menu", false)
	end
	self.sv = nil
end

return M
