-- Проигрыватель событий ядра: строго по очереди, ввод заблокирован до конца очереди.
-- Визуал не меняет state: в конце очередь сверяется с state (sync + rebuild).
local layout = require("game.view.layout")
local board_view = require("game.view.board_view")
local hand_view = require("game.view.hand_view")
local cards = require("game.core.cards")
local motion = require("game.view.motion")
local audio = require("game.platform.audio")
local app_state = require("game.app_state")
local beacon = require("game.platform.beacon")
local TIMING = require("game.view.fx_timing")

local M = {}

local C = {
	white = vmath.vector4(1, 1, 1, 1),
	red = vmath.vector4(0.95, 0.28, 0.24, 1),
	green = vmath.vector4(0.35, 0.9, 0.45, 1),
	blue = vmath.vector4(0.45, 0.75, 1.0, 1),
	yellow = vmath.vector4(1.0, 0.82, 0.25, 1),
	purple = vmath.vector4(0.75, 0.45, 1.0, 1),
	clear = vmath.vector4(0, 0, 0, 0),
}

local function new_box(parent, x, y, w, h, color)
	local n = gui.new_box_node(vmath.vector3(x, y, 0), vmath.vector3(w, h, 0))
	gui.set_pivot(n, gui.PIVOT_CENTER)
	if color then gui.set_color(n, color) end
	gui.set_parent(n, parent)
	return n
end

local function new_sprite(parent, atlas, image, x, y, w, h)
	local n = gui.new_box_node(vmath.vector3(x, y, 0), vmath.vector3(w, h, 0))
	gui.set_pivot(n, gui.PIVOT_CENTER)
	gui.set_texture(n, atlas)
	gui.play_flipbook(n, image)
	gui.set_parent(n, parent)
	return n
end

local function new_text(parent, x, y, value, scale, color)
	local n = gui.new_text_node(vmath.vector3(x, y, 0), tostring(value))
	gui.set_font(n, "main")
	gui.set_pivot(n, gui.PIVOT_CENTER)
	gui.set_scale(n, vmath.vector3(scale or 1, scale or 1, 1))
	gui.set_size(n, vmath.vector3(1000, 80, 0))
	gui.set_color(n, color or C.white)
	gui.set_parent(n, parent)
	return n
end

local function alive(self, token)
	return self.bv ~= nil and self.bv.token == token
end

local function slot(self, ref)
	if not ref then return nil end
	return self.bv.slots[tostring(ref.side) .. tostring(ref.slot)]
end

local function heart_pos(u)
	if not u then return 0, 0 end
	if u.commander then
		return u.center.x + u.w / 2 - 20, u.center.y - u.h / 2 + 20
	end
	return u.center.x + u.w / 2 - 26, u.center.y - u.h / 2 + 28
end

-- всплывающее число: вылетает с отскоком, размер растёт с величиной (size — модуль числа)
local function float_text(self, x, y, text, color, token, delay, size)
	local function spawn()
		if not alive(self, token) then return end
		local s = 1.15 + math.min(size or 0, 12) * 0.09
		-- тёмная подложка-контур: цифра читается на любом фоне
		local shadow = new_text(self.bv.root, x + 3, y - 4, text, s * 1.02, vmath.vector4(0.06, 0.02, 0.02, 0.85))
		local n = new_text(self.bv.root, x, y, text, s, color)
		gui.set_scale(shadow, vmath.vector3(s * 0.3, s * 0.3, 1))
		gui.set_scale(n, vmath.vector3(s * 0.3, s * 0.3, 1))
		gui.animate(shadow, "scale", vmath.vector3(s * 1.02, s * 1.02, 1), gui.EASING_OUTBACK, 0.22)
		gui.animate(n, "scale", vmath.vector3(s, s, 1), gui.EASING_OUTBACK, 0.22)
		local rot = (math.random() * 2 - 1) * 8
		gui.set_rotation(shadow, vmath.vector3(0, 0, rot))
		gui.set_rotation(n, vmath.vector3(0, 0, rot))
		gui.animate(shadow, "position.y", y + 64 - 4, gui.EASING_OUTQUAD, TIMING.float, delay or 0)
		gui.animate(n, "position.y", y + 64, gui.EASING_OUTQUAD, TIMING.float, delay or 0)
		gui.animate(shadow, "color.w", 0, gui.EASING_INQUAD, TIMING.float, (delay or 0) + 0.15)
		gui.animate(n, "color.w", 0, gui.EASING_INQUAD, TIMING.float, (delay or 0) + 0.15)
		timer.delay(TIMING.float + (delay or 0) + 0.05, false, function()
			if not alive(self, token) then return end
			if n then gui.delete_node(n) end
			if shadow then gui.delete_node(shadow) end
		end)
	end
	if delay and delay > 0 then
		timer.delay(delay, false, function() spawn() end)
	else
		spawn()
	end
end

local function ring_at(self, x, y, color, token)
	if not alive(self, token) then return end
	local n = new_sprite(self.bv.root, "ui", "fx_ring", x, y, 40, 40)
	gui.set_color(n, color)
	gui.animate(n, "scale", vmath.vector3(1.8, 1.8, 1), gui.EASING_OUTQUAD, 0.35)
	gui.animate(n, "color.w", 0, gui.EASING_INQUAD, 0.35)
	timer.delay(0.4, false, function()
		if alive(self, token) and n then gui.delete_node(n) end
	end)
end

local function shake(self, u, token)
	if not u or not u.group then return end
	local p = gui.get_position(u.group)
	local function step(x, t, next_fn)
		gui.animate(u.group, "position.x", x, gui.EASING_OUTQUAD, t, 0, function()
			if alive(self, token) then next_fn() end
		end)
	end
	step(p.x + 7, 0.05, function()
		step(p.x - 5, 0.06, function()
			step(p.x, 0.07, function() end)
		end)
	end)
end

-- Тряска экрана копится от ударов и затухает (board_view.update), см. board_view.add_shake.
local function screen_shake(self, amount)
	board_view.add_shake(self, amount or 6)
end

-- искры от удара: веер из мелких звёздочек (случайность — только визуал)
local function sparks(self, x, y, n, color, token)
	if not alive(self, token) or motion.reduced then return end
	for _ = 1, n do
		local a = math.random() * math.pi * 2
		local d = 40 + math.random() * 50
		local s = 16 + math.random() * 14
		local node = new_sprite(self.bv.root, "ui", "fx_spark", x, y, s, s)
		gui.set_color(node, color)
		gui.animate(node, "position", vmath.vector3(x + math.cos(a) * d, y + math.sin(a) * d, 0), gui.EASING_OUTQUAD, 0.3)
		gui.animate(node, "scale", vmath.vector3(0.2, 0.2, 1), gui.EASING_INQUAD, 0.3)
		gui.animate(node, "color.w", 0, gui.EASING_INQUAD, 0.3, 0.05)
		timer.delay(0.36, false, function()
			if alive(self, token) and node then gui.delete_node(node) end
		end)
	end
end

local function projectile(self, from_x, from_y, to_x, to_y, image, color, token, w, h, burst)
	if not alive(self, token) then return end
	local n = new_sprite(self.bv.root, "ui", image, from_x, from_y, w or 42, h or 42)
	gui.set_color(n, color or C.white)
	if image == "fx_comet" then
		gui.set_rotation(n, vmath.vector3(0, 0, math.deg(math.atan2(to_y - from_y, to_x - from_x))))
		gui.set_scale(n, vmath.vector3(0.7, 0.7, 1))
		gui.animate(n, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTQUAD, 0.12)
	end
	gui.animate(n, "position", vmath.vector3(to_x, to_y, 0), gui.EASING_INQUAD, TIMING.projectile)
	timer.delay(TIMING.projectile, false, function()
		if not alive(self, token) then return end
		ring_at(self, to_x, to_y, color or C.white, token)
		-- вспышка-звезда в точке попадания
		local b = new_sprite(self.bv.root, "ui", burst or "fx_burst_blue", to_x, to_y, 70, 70)
		gui.set_color(b, color or C.white)
		gui.set_scale(b, vmath.vector3(0.4, 0.4, 1))
		gui.animate(b, "scale", vmath.vector3(1.45, 1.45, 1), gui.EASING_OUTQUAD, 0.22)
		gui.animate(b, "color.w", 0, gui.EASING_INQUAD, 0.26, 0.06)
		sparks(self, to_x, to_y, 7, color or C.yellow, token)
		timer.delay(0.42, false, function()
			if alive(self, token) and b then gui.delete_node(b) end
		end)
		if n then gui.delete_node(n) end
	end)
end

local function banner(self, text, color, token, dur)
	if not alive(self, token) then return end
	local L = self.bv.L
	local cx, cy = L.vw * 0.5, L.vh * 0.5 + 40
	local panel = new_sprite(self.bv.root, "ui", "panel", cx, cy, 520, 96)
	gui.set_slice9(panel, vmath.vector4(20, 20, 20, 20))
	gui.set_color(panel, vmath.vector4(0.06, 0.05, 0.09, 0.92))
	local n = new_text(self.bv.root, cx, cy, text, 1.4, color)
	gui.set_color(n, vmath.vector4(color.x, color.y, color.z, 0))
	gui.animate(panel, "color.w", 0.92, gui.EASING_OUTQUAD, 0.10)
	gui.animate(n, "color.w", 1, gui.EASING_OUTQUAD, 0.10)
	gui.animate(panel, "color.w", 0, gui.EASING_INQUAD, 0.20, (dur or TIMING.turn) - 0.20)
	gui.animate(n, "color.w", 0, gui.EASING_INQUAD, 0.20, (dur or TIMING.turn) - 0.20)
	timer.delay(dur or TIMING.turn, false, function()
		if not alive(self, token) then return end
		if panel then gui.delete_node(panel) end
		if n then gui.delete_node(n) end
	end)
end

-- Плашка без текста: цветная полоса через экран и значок по центру, влетает с отскоком.
local function banner_icon(self, atlas, image, color, token, dur)
	if not alive(self, token) then return end
	local L = self.bv.L
	local cx, cy = L.vw * 0.5, L.vh * 0.5 + 40
	dur = dur or TIMING.turn
	local band = new_box(self.bv.root, cx, cy, L.vw * 1.2, 120, vmath.vector4(color.x * 0.35, color.y * 0.35, color.z * 0.35, 0))
	gui.set_scale(band, vmath.vector3(1, 0.1, 1))
	gui.animate(band, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.18)
	gui.animate(band, "color.w", 0.82, gui.EASING_OUTQUAD, 0.12)
	local glow = new_sprite(self.bv.root, "ui", "fx_glow", cx, cy, 300, 300)
	gui.set_color(glow, vmath.vector4(color.x, color.y, color.z, 0.55))
	local icon = new_sprite(self.bv.root, atlas, image, cx - 160, cy, 132, 132)
	gui.set_scale(icon, vmath.vector3(0.2, 0.2, 1))
	gui.animate(icon, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.3)
	gui.animate(icon, "position.x", cx, gui.EASING_OUTQUAD, 0.25)
	gui.animate(icon, "position.x", cx + 160, gui.EASING_INQUAD, 0.2, dur - 0.2)
	for _, n in ipairs({ band, glow, icon }) do
		gui.animate(n, "color.w", 0, gui.EASING_INQUAD, 0.2, dur - 0.2)
	end
	timer.delay(dur, false, function()
		if not alive(self, token) then return end
		for _, n in ipairs({ band, glow, icon }) do gui.delete_node(n) end
	end)
end

local function flash(self, node, token)
	if not node then return end
	gui.set_color(node, vmath.vector4(1, 1, 1, 0.35))
	gui.animate(node, "color.w", 1, gui.EASING_OUTQUAD, 0.18)
end

-- ---------------------------------------------------------------- handlers
local H = {}

function H.PLAY(self, e, token)
	local owner = slot(self, e.owner)
	local target = slot(self, e.target)
	local def = e.def and cards.get(e.def)
	local category = def and def.category or "strike"
	if e.side ~= "A" then audio.play("play") end -- свой розыгрыш озвучен в момент броска карты
	if owner then board_view.kick_slot(self, owner.key, 0.05) end

	if e.owner and e.owner.slot == 0 then
		-- заклинание Командира: вспышка и снаряд
		if owner then flash(self, owner.portrait, token) end
		if target and owner then
			projectile(self, owner.center.x, owner.center.y, target.center.x, target.center.y,
				"fx_orb", C.purple, token, 64, 64, "fx_burst_blue")
		end
		return TIMING.play.spell
	end

	if target and owner and category ~= "magic" then
		-- удар: рывок владельца к цели и назад
		local p = gui.get_position(owner.group)
		local nx = p.x + (target.center.x - p.x) * 0.28
		local ny = p.y + (target.center.y - p.y) * 0.28
		gui.animate(owner.group, "position", vmath.vector3(nx, ny, 0), gui.EASING_INQUAD, TIMING.play.hit)
		gui.animate(owner.group, "position", vmath.vector3(p.x, p.y, 0), gui.EASING_OUTQUAD, TIMING.play.back, TIMING.play.hit)
		return TIMING.play.hit + TIMING.play.back
	end

	if target and owner then
		-- магия: огненный снаряд, владелец только подпрыгивает
		projectile(self, owner.center.x, owner.center.y, target.center.x, target.center.y,
			"fx_comet", C.white, token, 112, 56, "fx_burst")
		gui.animate(owner.group, "position.y", owner.center.y + 10, gui.EASING_OUTQUAD, 0.1)
		gui.animate(owner.group, "position.y", owner.center.y, gui.EASING_INQUAD, 0.12, 0.1)
		return TIMING.play.magic
	end
	return TIMING.play.windup
end

function H.DAMAGE(self, e, token)
	local u = slot(self, e.target)
	if not u then return TIMING.damage end
	local hx, hy = heart_pos(u)
	if e.absorbed and e.absorbed > 0 then
		local crack = new_sprite(self.bv.root, "ui", "fx_crack", hx - 16, hy, 44, 44)
		gui.set_color(crack, C.blue)
		timer.delay(0.18, false, function()
			if alive(self, token) and crack then gui.delete_node(crack) end
		end)
	end
	shake(self, u, token)
	local amount = e.amount or 0
	local lethal = (e.hp or 1) <= 0
	local big = lethal or amount >= 5
	local blocked = (e.absorbed or 0) >= amount and amount > 0
	-- тряска копится от каждого удара; сильный и смертельный — заметнее
	screen_shake(self, lethal and 9 or (big and 5 or math.min(3, amount * 0.6)))
	board_view.kick_slot(self, u.key, big and 0.12 or 0.06)
	if blocked then
		audio.play("shield", { pitch = 0.9 })
	elseif e.kind == "poison" then
		audio.play("poison")
	else
		audio.play(big and "hit_big" or "hit", { ladder = true })
	end
	if not blocked and e.kind ~= "poison" then
		sparks(self, u.center.x, u.center.y, big and 9 or 5, big and C.yellow or C.white, token)
		-- вспышка удара и белый росчерк
		local burst = new_sprite(self.bv.root, "ui", "fx_burst", u.center.x, u.center.y, big and 120 or 90, big and 120 or 90)
		gui.set_color(burst, vmath.vector4(1, 1, 1, 0.95))
		gui.set_scale(burst, vmath.vector3(0.45, 0.45, 1))
		gui.animate(burst, "scale", vmath.vector3(1.2, 1.2, 1), gui.EASING_OUTQUAD, 0.2)
		gui.animate(burst, "color.w", 0, gui.EASING_INQUAD, 0.24, 0.04)
		local slash = new_sprite(self.bv.root, "ui", "fx_slash", u.center.x, u.center.y, big and 160 or 130, big and 160 or 130)
		gui.set_rotation(slash, vmath.vector3(0, 0, (math.random() * 2 - 1) * 70))
		gui.set_scale(slash, vmath.vector3(0.5, 0.5, 1))
		gui.animate(slash, "scale", vmath.vector3(1.25, 1.25, 1), gui.EASING_OUTQUAD, 0.16)
		gui.animate(slash, "color.w", 0, gui.EASING_INQUAD, 0.2, 0.05)
		timer.delay(0.3, false, function()
			if not alive(self, token) then return end
			if burst then gui.delete_node(burst) end
			if slash then gui.delete_node(slash) end
		end)
	end
	if u.heart then
		gui.set_scale(u.heart, vmath.vector3(1, 1, 1))
		gui.animate(u.heart, "scale", vmath.vector3(1.3, 1.3, 1), gui.EASING_OUTQUAD, 0.08)
		gui.animate(u.heart, "scale", vmath.vector3(1, 1, 1), gui.EASING_INQUAD, 0.12, 0.08)
	end
	if u.portrait then flash(self, u.portrait, token) end
	local txt = "-" .. tostring(amount) .. ((lethal or amount >= 3) and "!" or "")
	float_text(self, hx, hy + 40, txt, C.red, token, (e.absorbed or 0) > 0 and 0.08 or 0, amount)
	-- «стоп-кадр»: после сильного удара очередь на миг замирает — удар успевает «дойти»
	return TIMING.damage + (big and 0.1 or 0)
end

function H.HEAL(self, e, token)
	local u = slot(self, e.target)
	if not u then return TIMING.heal end
	local hx, hy = heart_pos(u)
	ring_at(self, hx, hy, C.green, token)
	if (e.amount or 0) > 0 then
		audio.play("heal")
		board_view.kick_slot(self, u.key, 0.04)
	end
	float_text(self, hx, hy + 40, "+" .. tostring(e.amount or 0), C.green, token, 0, e.amount)
	return TIMING.heal
end

function H.SHIELD(self, e, token)
	local u = slot(self, e.target)
	if not u then return TIMING.shield end
	local hx, hy = heart_pos(u)
	local amount = e.amount or 0
	ring_at(self, hx - 28, hy, C.blue, token)
	audio.play(amount >= 0 and "shield" or "shield_break")
	float_text(self, hx - 28, hy + 40, (amount >= 0 and "+" or "") .. tostring(amount), C.blue, token, 0, math.abs(amount))
	return TIMING.shield
end

function H.STATUS(self, e, token)
	local u = slot(self, e.target)
	if u then ring_at(self, u.center.x, u.center.y, C.purple, token) end
	if e.status == "poison" then audio.play("poison") end
	return TIMING.status
end

function H.PASSIVE(self, e, token)
	local u = slot(self, e.target)
	if u then ring_at(self, u.center.x, u.center.y, C.yellow, token) end
	return TIMING.passive
end

function H.DEATH(self, e, token)
	local u = slot(self, e.target)
	if not u then return TIMING.death.fade end
	local t = TIMING.death.fade
	audio.play("death")
	screen_shake(self, 7)
	sparks(self, u.center.x, u.center.y, 10, vmath.vector4(0.8, 0.75, 0.7, 1), token)
	gui.animate(u.portrait, "color.w", 0, gui.EASING_INQUAD, t)
	gui.animate(u.heart, "color.w", 0, gui.EASING_INQUAD, t)
	gui.animate(u.hp, "color.w", 0, gui.EASING_INQUAD, t)
	timer.delay(t, false, function()
		if not alive(self, token) then return end
		gui.set_visible(u.portrait, false)
		gui.set_visible(u.heart, false)
		gui.set_visible(u.hp, false)
		gui.play_flipbook(u.frame, "slot_empty")
		u.frame_img = "slot_empty"
	end)
	return t
end

function H.BURN(self, e, token)
	local hv = self.hv
	local c = hv and hv.cards and hv.cards[e.card_uid]
	local x, y = self.bv.S.deck.x, self.bv.S.deck.y
	if c then x, y = c.x, c.y end
	audio.play("burn")
	for i = 1, 3 do
		local fx = new_sprite(self.bv.root, "ui", "fx_flame", x + (i - 2) * 18, y + 10, 40, 40)
		gui.set_color(fx, vmath.vector4(1, 0.7, 0.3, 0.9))
		gui.animate(fx, "position.y", y + 60, gui.EASING_OUTQUAD, 0.35)
		gui.animate(fx, "color.w", 0, gui.EASING_INQUAD, 0.35)
		timer.delay(0.4, false, function()
			if alive(self, token) and fx then gui.delete_node(fx) end
		end)
	end
	if c and c.body then
		-- карта взлетает и тает (движение — в hand_view.update)
		c.playing = { x = c.x, y = c.y + 90, t = 0 }
		motion.juice(c.body, 0.06, 6, 1)
	end
	return TIMING.death.burn
end

function H.DRAW(self, e, token)
	local bv = self.bv
	local d = bv.S.deck
	if e.side == "A" then
		-- рука перестраивается из итогового state: новые карты вылетают из колоды на пружинах
		local fx = self.fx
		if fx and not fx.hand_built then
			fx.hand_built = true
			timer.delay(0.12, false, function()
				if not alive(self, token) then return end
				-- Очередь уже закончилась: finish сам пересобрал руку и снял блокировку.
				-- Иначе этот колбэк навсегда оставлял input_locked = true.
				if self.fx ~= fx then return end
				hand_view.build(self, bv.L, app_state.match)
				self.input_locked = true -- очередь ещё идёт
			end)
		end
		gui.set_scale(bv.deck.back, vmath.vector3(1.12, 1.12, 1))
		gui.animate(bv.deck.back, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.2)
		audio.play("draw", { ladder = true })
		return TIMING.draw * 0.5
	end
	local eh = bv.enemy_hand
	local n = new_sprite(bv.root, "ui", "card_back_enemy", d.x, d.y, 34, 48)
	if eh then
		gui.set_position(n, vmath.vector3(eh.x, eh.y - 120, 0))
		gui.animate(n, "position", vmath.vector3(eh.x, eh.y, 0), gui.EASING_OUTQUAD, TIMING.draw)
	end
	timer.delay(TIMING.draw, false, function()
		if alive(self, token) and n then gui.delete_node(n) end
	end)
	return TIMING.draw * 0.6
end

function H.SHUFFLE(self, e, token)
	local d = self.bv.S.deck
	ring_at(self, d.x, d.y, C.blue, token)
	audio.play("shuffle")
	return TIMING.shuffle
end

function H.TURN(self, e, token)
	audio.reset_ladder()
	audio.play(e.side == "A" and "turn" or "turn_enemy")
	-- первая Ярость боя — отдельный «гул»
	if (e.fury or 0) > 0 and not self.fury_announced then
		self.fury_announced = true
		audio.play("fury")
		screen_shake(self, 5)
	end
	banner_icon(self, "heroes", e.side == "A" and "cmdr_player" or "cmdr_goblin",
		e.side == "A" and C.blue or C.red, token, TIMING.turn)
	return TIMING.turn
end

function H.ENERGY(self, e, token)
	return 0.05
end

function H.SIDE_BUFF(self, e, token)
	local u = self.bv.slots[e.side .. "0"]
	if u then ring_at(self, u.center.x, u.center.y, C.yellow, token) end
	return 0.2
end

function H.WIN(self, e, token)
	audio.play(e.side == "A" and "win" or "lose")
	screen_shake(self, e.side == "A" and 4 or 8)
	banner_icon(self, "ui", e.side == "A" and "ic_crown" or "skull",
		e.side == "A" and C.yellow or C.red, token, TIMING.win)
	return TIMING.win
end

-- ---------------------------------------------------------------- queue
local function finish(self, fx)
	if self.fx ~= fx then return end
	self.fx = nil
	if not self.bv or self.bv.token ~= fx.token then return end
	board_view.sync(self, app_state.match)
	hand_view.build(self, self.bv.L, app_state.match)
	hand_view.update_buttons(self)
	beacon.battle(self, app_state.match)
	self.input_locked = (app_state.match.active ~= "A") or app_state.match.phase == "over"
	if fx.on_done then fx.on_done() end
end

function M.next_event(self)
	local fx = self.fx
	if not fx then return end
	if not self.bv or self.bv.token ~= fx.token then self.fx = nil; return end
	fx.i = fx.i + 1
	local e = fx.events[fx.i]
	if not e then finish(self, fx); return end
	local handler = H[e.e]
	local dur = TIMING.unknown
	if handler then
		local ok, result = pcall(handler, self, e, fx.token)
		if ok then dur = result or TIMING.unknown else print("[fx] handler error: " .. tostring(result)) end
	end
	local wait = math.max(0.03, dur * fx.speed)
	timer.delay(wait, false, function()
		M.next_event(self)
	end)
end

function M.play(self, events, on_done, speed_mul)
	if not events or #events == 0 then
		if on_done then on_done() end
		return
	end
	self.fx = {
		events = events,
		i = 0,
		on_done = on_done,
		token = self.bv and self.bv.token or 0,
		speed = ((#events > 12) and 0.66 or 1) * (speed_mul or 1),
	}
	self.input_locked = true
	if hand_view and hand_view.update_buttons then hand_view.update_buttons(self) end
	M.next_event(self)
end

function M.cancel(self)
	self.fx = nil
	self.input_locked = false
end

return M
