-- Шестерёнка и окно настроек: звуки, музыка, движение, язык, «сдаться» (в бою), «начать заново».
-- Пока окно открыто — пауза "menu": бот ждёт, ввод экрана не принимается.
-- Экран зовёт build после своей постройки и первым отдаёт сюда ввод.
local app_state = require("game.app_state")
local settings = require("game.platform.settings")
local audio = require("game.platform.audio")
local i18n = require("game.platform.i18n")
local W = require("game.view.widgets")

local M = {}
local C = W.C
local V3 = vmath.vector3

local open

local function close(self)
	local sv = self.sv
	if not sv or not sv.open then return end
	sv.open = false
	W.pop_layer(self.ui)
	gui.delete_node(sv.panel)
	sv.panel = nil
	app_state.set_pause("menu", false)
	if self.on_menu_closed then self.on_menu_closed(self) end
end

-- перерисовать окно на месте (сменился переключатель или язык)
local function redraw(self)
	local sv = self.sv
	W.pop_layer(self.ui)
	gui.delete_node(sv.panel)
	open(self, true)
end

local function toggle(self, key)
	local s = settings.get(app_state.progress)
	s[key] = not s[key]
	settings.apply(app_state.progress)
	app_state.persist()
	audio.play("click")
	redraw(self)
end

local function confirm(self, text, yes, on_yes)
	local sv = self.sv
	W.pop_layer(self.ui)
	gui.delete_node(sv.panel)
	W.push_layer(self.ui)
	local L = sv.L
	sv.panel = W.group(sv.root)
	gui.set_pivot(sv.panel, gui.PIVOT_SW)
	W.shade(sv.panel, L)
	local win = W.group(sv.panel, L.vw / 2, L.vh / 2)
	W.slice(win, "panel_dark", 0, 0, 540, 330)
	W.text(win, 0, 72, text, 28, { w = 460, h = 130, wrap = true, color = C.cream })
	W.button(self.ui, "no", win, -128, -92, 230, 84, "blue", { label = i18n.t("cancel"), on = function() redraw(self) end })
	W.button(self.ui, "yes", win, 128, -92, 230, 84, "red", { label = yes, on = on_yes })
end

open = function(self, again)
	local sv = self.sv
	local L = sv.L
	local s = settings.get(app_state.progress)
	sv.open = true
	W.push_layer(self.ui)
	sv.panel = W.group(sv.root)
	gui.set_pivot(sv.panel, gui.PIVOT_SW)
	local shade = W.shade(sv.panel, L)
	W.hot(self.ui, "shade", shade, function() close(self) end, { still = true })

	local rows = { { "sound", s.sound and "ic_sound_on" or "ic_sound_off", s.sound },
		{ "music", s.music and "ic_music_on" or "ic_music_off", s.music },
		{ "motion", s.motion and "ic_motion" or "ic_motion_off", s.motion } }
	local battle = sv.screen == "battle"
	local w, h = 560, 136 + (#rows + 2) * 92
	local win = W.group(sv.panel, L.vw / 2, L.vh / 2)
	if not again then
		gui.set_scale(win, V3(0.7, 0.7, 1))
		gui.animate(win, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.26)
	end
	local body = W.slice(win, "panel_dark", 0, 0, w, h)
	W.hot(self.ui, "body", body, function() end, { still = true, sound = "none" })
	W.text(win, 0, h / 2 - 52, i18n.t("settings"), 42, { font = "title", color = C.gold })
	W.button(self.ui, "close", win, w / 2 - 44, h / 2 - 46, 64, 60, "grey", { icon = "ic_close", icon_size = 34, on = function() close(self) end })
	local y = h / 2 - 138
	for _, r in ipairs(rows) do
		W.button(self.ui, r[1], win, 0, y, w - 60, 80, r[3] and "green" or "grey",
			{ icon = r[2], label = i18n.t(r[1]), px = 29, on = function() toggle(self, r[1]) end })
		y = y - 92
	end
	W.button(self.ui, "language", win, 0, y, w - 60, 80, "blue", { icon = "ic_globe", label = i18n.t("language"), px = 29,
		on = function()
			settings.next_lang(app_state.progress)
			app_state.persist()
			sv.lang_changed = true
			redraw(self)
		end })
	y = y - 92
	if battle then
		W.button(self.ui, "give_up", win, 0, y, w - 60, 80, "red", { icon = "ic_flag", label = i18n.t("give_up"), px = 29,
			on = function() close(self); msg.post("main:/screens#main", "give_up") end })
	else
		W.button(self.ui, "reset", win, 0, y, w - 60, 80, "red", { icon = "ic_trash", label = i18n.t("reset"), px = 29,
			on = function()
				confirm(self, i18n.t("reset_text"), i18n.t("reset_yes"), function()
					close(self)
					msg.post("main:/screens#main", "reset_progress")
				end)
			end })
	end
end

-- pos: { x, y, w, h } — место шестерёнки
function M.build(self, root, L, pos, screen)
	self.sv = { root = root, L = L, screen = screen, open = false }
	W.button(self.ui, "gear", root, pos.x, pos.y, pos.w, pos.h, "grey", { icon = "ic_gear", icon_size = pos.w * 0.60,
		on = function()
			app_state.set_pause("menu", true)
			if self.on_menu_opened then self.on_menu_opened(self) end
			open(self)
		end })
	if self.sv_keep then
		self.sv_keep = nil
		open(self, true)
	end
end

-- окно меняет размер: открытые настройки останутся открытыми после перестройки экрана
function M.keep(self) self.sv_keep = M.is_open(self) or nil end

-- true — ввод забрало окно
function M.on_input(self, action_id, action)
	if not self.sv or not self.sv.open then return false end
	W.input(self.ui, action)
	return true
end

-- язык сменили: экран перестраивается после закрытия окна, чтобы подписи обновились
function M.update(self, dt)
	local sv = self.sv
	if sv and sv.lang_changed and not sv.open then
		sv.lang_changed = nil
		msg.post("#", "resized")
	end
end

function M.is_open(self) return self.sv and self.sv.open or false end

-- экран перестраивается: окно пропадает вместе с корнем, пауза снимается (если окно не вернётся, см. keep)
function M.reset(self)
	if self.sv and self.sv.open and not self.sv_keep then app_state.set_pause("menu", false) end
	self.sv = nil
end

return M
