-- Проигрыватель событий ядра: по очереди, с анимацией, звуком и вибрацией.
-- state к этому моменту уже посчитан до конца; здесь только показ. Здоровье и Щит на столе
-- меняются в момент удара (e.hp, e.shield), после очереди всё сверяется с state.
--
-- Очередь от хода игрока «свободная» (opts.free): пока она идёт, можно играть следующую карту —
-- её события встают в хвост той же очереди. Очереди врага и начала хода блокируют ввод.
local board_view = require("game.view.board_view")
local hand_view = require("game.view.hand_view")
local card_face = require("game.view.card_face")
local cards = require("game.core.cards")
local motion = require("game.view.motion")
local audio = require("game.platform.audio")
local haptics = require("game.platform.haptics")
local i18n = require("game.platform.i18n")
local app_state = require("game.app_state")
local W = require("game.view.widgets")
local TIMING = require("game.view.fx_timing")

local M = {}
local C = W.C
local V3, V4 = vmath.vector3, vmath.vector4
local FIRE, ICE, ACID, BONE = V4(1, 0.62, 0.25, 1), V4(0.60, 0.86, 1, 1), V4(0.62, 1, 0.40, 1), V4(0.85, 0.80, 0.74, 1)

-- чем бьёт герой-маг: картинка, размер, вспышка в точке попадания, цвет
local SHOT = {
	pyromancer = { "fx_comet", 118, 59, "fx_burst", C.white },
	archer = { "fx_beam", 26, 130, "fx_burst", V4(1, 0.95, 0.7, 1), 90 }, -- луч нарисован стоймя
	ice_mage = { "fx_orb", 62, 62, "fx_burst_blue", ICE },
	alchemist = { "fx_orb", 58, 58, "fx_burst", ACID },
}

local function alive(self, token) return self.bv ~= nil and self.bv.token == token end

local function slot(self, ref)
	return ref and self.bv.slots[tostring(ref.side) .. tostring(ref.slot)] or nil
end

-- узел-вспышка: живёт life секунд и удаляется сам
local function spawn(self, image, x, y, w, h, color, life, token)
	local n = W.sprite(self.bv.root, "ui", image, x, y, w, h, color)
	timer.delay(life, false, function() if alive(self, token) then gui.delete_node(n) end end)
	return n
end

local function heart_pos(u) return u.center.x + u.hx, u.center.y + u.hy end

-- всплывающее число: вылетает с отскоком, размер растёт с величиной
local function float_text(self, x, y, text, color, token, size)
	local px = 46 + math.min(size or 0, 12) * 4
	local n = W.text(self.bv.root, x, y, text, px, { color = color })
	local s = W.text_scale(n)
	gui.set_scale(n, V3(s * 0.3, s * 0.3, 1))
	gui.set_rotation(n, V3(0, 0, (math.random() * 2 - 1) * 8))
	gui.animate(n, "scale", V3(s, s, 1), gui.EASING_OUTBACK, 0.22)
	gui.animate(n, "position.y", y + 70, gui.EASING_OUTQUAD, TIMING.float)
	gui.animate(n, "color.w", 0, gui.EASING_INQUAD, TIMING.float * 0.6, TIMING.float * 0.5)
	gui.animate(n, "outline.w", 0, gui.EASING_INQUAD, TIMING.float * 0.6, TIMING.float * 0.5)
	timer.delay(TIMING.float * 1.12, false, function() if alive(self, token) then gui.delete_node(n) end end)
end

local function ring_at(self, x, y, color, token, size)
	size = size or 60
	local n = spawn(self, "fx_ring", x, y, size, size, V4(color.x, color.y, color.z, 1), 0.42, token)
	gui.set_scale(n, V3(0.5, 0.5, 1))
	gui.animate(n, "scale", V3(1.9, 1.9, 1), gui.EASING_OUTQUAD, 0.38)
	gui.animate(n, "color.w", 0, gui.EASING_INQUAD, 0.38)
end

local function glow_at(self, x, y, color, token, size, life)
	local n = spawn(self, "fx_glow", x, y, size, size, V4(color.x, color.y, color.z, 0.8), life + 0.05, token)
	gui.set_scale(n, V3(0.6, 0.6, 1))
	gui.animate(n, "scale", V3(1.2, 1.2, 1), gui.EASING_OUTQUAD, life)
	gui.animate(n, "color.w", 0, gui.EASING_INQUAD, life)
end

-- брызги: n частиц в стороны, падают вниз (случайность — только визуал)
local function burst(self, x, y, image, n, color, token, reach, fall)
	if motion.reduced then return end
	for _ = 1, n do
		local a = math.random() * math.pi * 2
		local d = (0.5 + math.random() * 0.6) * (reach or 90)
		local s = 14 + math.random() * 18
		local life = 0.34 + math.random() * 0.22
		local p = spawn(self, image, x, y, s, s, color, life + 0.04, token)
		gui.set_rotation(p, V3(0, 0, math.random() * 360))
		gui.animate(p, "position.x", x + math.cos(a) * d, gui.EASING_OUTQUAD, life)
		gui.animate(p, "position.y", y + math.sin(a) * d - (fall or 0), fall and gui.EASING_INOUTQUAD or gui.EASING_OUTQUAD, life)
		gui.animate(p, "scale", V3(0.15, 0.15, 1), gui.EASING_INQUAD, life)
	end
end
M.burst = burst

local function shake_slot(self, u, token, k)
	k = k or 1
	local function step(x, t, next_fn)
		gui.animate(u.group, "position.x", x, gui.EASING_OUTQUAD, t, 0, function() if alive(self, token) and next_fn then next_fn() end end)
	end
	local x = u.center.x
	step(x + 9 * k, 0.05, function() step(x - 6 * k, 0.06, function() step(x, 0.07) end) end)
end

-- портрет вспыхивает белым и краснеет (материал flash читает долю белого и красного из цвета)
local function flash(self, u, token, red)
	if u.empty then return end
	gui.set_material(u.portrait, "flash")
	gui.set_color(u.portrait, V4(1, red and 1 or 0, 0, 1))
	gui.animate(u.portrait, "color.x", 0, gui.EASING_OUTQUAD, 0.16)
	gui.animate(u.portrait, "color.y", 0, gui.EASING_INQUAD, 0.32, 0, function()
		if alive(self, token) and not u.dying then
			gui.reset_material(u.portrait)
			gui.set_color(u.portrait, C.white)
		end
	end)
end

local function projectile(self, from, to, shot, token)
	local fx, fy, tx, ty = from.center.x, from.center.y, to.center.x, to.center.y
	local dur = TIMING.projectile
	local n = spawn(self, shot[1], fx, fy, shot[2], shot[3], shot[5], dur + 0.02, token)
	gui.set_rotation(n, V3(0, 0, math.deg(math.atan2(ty - fy, tx - fx)) + (shot[6] or 0)))
	gui.set_scale(n, V3(0.6, 0.6, 1))
	gui.animate(n, "scale", V3(1.1, 1.1, 1), gui.EASING_OUTQUAD, 0.12)
	gui.animate(n, "position", V3(tx, ty, 0), gui.EASING_INQUAD, dur)
	audio.play("whoosh", { gain = 0.7 })
	timer.delay(dur, false, function()
		if not alive(self, token) then return end
		ring_at(self, tx, ty, shot[5], token)
		local b = spawn(self, shot[4], tx, ty, 90, 90, shot[5], 0.34, token)
		gui.set_scale(b, V3(0.4, 0.4, 1))
		gui.animate(b, "scale", V3(1.5, 1.5, 1), gui.EASING_OUTQUAD, 0.24)
		gui.animate(b, "color.w", 0, gui.EASING_INQUAD, 0.26, 0.06)
	end)
	return dur
end

-- лента через экран: портрет или значок и слова
local function banner(self, atlas, image, text, color, token, dur)
	local L, S = self.bv.L, self.bv.S
	local cx, cy = L.vw * 0.5, S.speech.y
	local w = math.min(L.vw + 60, 760)
	local g = W.group(self.bv.root, cx - 60, cy)
	local band = W.ribbon(g, 0, 0, w * 0.86, 96)
	gui.set_color(band, V4(color.x, color.y, color.z, 1))
	local tw = math.min(W.text_width(text, 50, "title"), w * 0.5)
	W.sprite(g, atlas, image, -tw / 2 - 40, 4, 104, 104)
	W.text(g, 32, 4, text, 50, { font = "title", color = C.cream, w = w * 0.5 })
	gui.set_scale(g, V3(0.5, 0.2, 1))
	local hold = math.max(0, dur - 0.40)
	W.seq(g, "scale", { V3(1, 1, 1), gui.EASING_OUTBACK, 0.24 }, { V3(1, 0.01, 1), gui.EASING_INBACK, 0.16, hold })
	W.seq(g, "position.x", { cx, gui.EASING_OUTQUAD, 0.24 }, { cx + 90, gui.EASING_INQUAD, 0.16, hold })
	timer.delay(dur + 0.06, false, function() if alive(self, token) then gui.delete_node(g) end end)
end

-- карта врага: вылетает из его руки, показывает лицо и сгорает
local function show_enemy_card(self, e, def, token)
	local bv, state = self.bv, app_state.match
	local card = state.cards[e.card_uid]
	local S = bv.S
	local w, h = S.hand.card_w * 0.98, S.hand.card_h * 0.98
	local g = W.group(bv.root, S.enemy_hand.x, S.enemy_hand.y)
	local hero = card.owner and state.sides.B.heroes[card.owner]
	local value, color
	if hero then value = card_face.base_value(def, 1, card.plus) else value = card_face.base_value(def, card.lvl) end
	local f = card_face.build(g, def, w, h, { root = g, value = value, value_color = color,
		lvl = hero and hero.lvl or card.lvl, owner = hero and (hero.skin or hero.def) or board_view.commander_image("B") })
	local tx = e.owner.slot == 0 and S.speech.x or bv.slots["B" .. e.owner.slot].center.x
	local lo, hi = w * 0.6, bv.L.vw - w * 0.6
	tx = math.max(lo, math.min(hi, tx))
	local ty = S.speech.y + 10
	gui.set_scale(g, V3(0.05, 0.3, 1))
	gui.animate(g, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.24)
	gui.animate(g, "position", V3(tx, ty, 0), gui.EASING_OUTQUAD, 0.22)
	audio.play("card_flip")
	local hold = self.fx and self.fx.fast and 0.2 or 0.55
	timer.delay(hold, false, function()
		if not alive(self, token) then return end
		if motion.reduced then gui.delete_node(g); return end
		card_face.burn(f, 0.28)
		timer.delay(0.32, false, function() if alive(self, token) then gui.delete_node(g) end end)
	end)
	return hold
end

-- ---------------------------------------------------------------- события
local H = {}

local function strike(self, owner, target, category, def, token)
	if target and owner and category == "spell" then
		if def.id == "lightning" then
			-- молния бьёт сверху
			local x, y = target.center.x, target.center.y
			for i = 1, 2 do
				local b = spawn(self, "fx_beam", x, y + 230, 70, 560, V4(0.75, 0.85, 1, 1), 0.24, token)
				gui.set_rotation(b, V3(0, 0, (i - 1.5) * 9))
				gui.animate(b, "color.w", 0, gui.EASING_INQUAD, 0.22, 0.02)
			end
			glow_at(self, x, y, C.blue, token, 320, 0.3)
			board_view.add_shake(self, 5)
			return 0.1
		end
		return projectile(self, owner, target, { "fx_orb", 72, 72, "fx_burst_blue", C.purple }, token)
	end
	if target and owner and category == "magic" then
		W.seq(owner.group, "position.y", { owner.center.y + 14, gui.EASING_OUTQUAD, 0.1 }, { owner.center.y, gui.EASING_INQUAD, 0.12 })
		return projectile(self, owner, target, SHOT[def.hero] or { "fx_orb", 60, 60, "fx_burst_blue", C.white }, token)
	end
	if target and owner and category == "strike" then
		-- удар: замах назад, бросок к цели, возврат
		local p, t = owner.center, target.center
		local dx, dy = t.x - p.x, t.y - p.y
		gui.move_above(owner.group, target.group)
		W.seq(owner.group, "position",
			{ V3(p.x - dx * 0.05, p.y - dy * 0.05, 0), gui.EASING_OUTQUAD, 0.07 },
			{ V3(p.x + dx * 0.55, p.y + dy * 0.55, 0), gui.EASING_INBACK, 0.15 },
			{ V3(p.x, p.y, 0), gui.EASING_OUTQUAD, 0.24, 0.02 })
		audio.play("whoosh", { gain = 0.6 })
		return 0.21
	end
	-- карта без цели: владелец «выдыхает» эффект
	if owner then
		ring_at(self, owner.center.x, owner.center.y, category == "support" and C.gold or C.blue, token, 130)
		W.seq(owner.group, "scale", { V3(1.1, 1.1, 1), gui.EASING_OUTQUAD, 0.1 }, { V3(1, 1, 1), gui.EASING_OUTBACK, 0.18 })
	end
	return 0.14
end

function H.PLAY(self, e, token)
	local owner, target = slot(self, e.owner), slot(self, e.target)
	local def = cards.get(e.def)
	local wait = 0
	if e.side ~= "A" then
		audio.play("play")
		wait = show_enemy_card(self, e, def, token)
	else
		-- своя карта ещё летит к герою; заклинанию даём показаться в центре
		wait = def.category == "spell" and 0.26 or 0.12
	end
	if owner then board_view.kick_slot(self, owner.key, 0.05) end
	local fx = self.fx
	timer.delay(wait, false, function()
		if alive(self, token) and self.fx == fx then
			local hit = strike(self, owner, target, def.category, def, token)
			fx.resume(hit)
		end
	end)
	return "wait"
end

function H.DAMAGE(self, e, token)
	local u = slot(self, e.target)
	if not u then return 0.05 end
	local hx, hy = heart_pos(u)
	local amount, absorbed = e.amount or 0, e.absorbed or 0
	local lethal = (e.hp or 1) <= 0
	local big = lethal or amount >= 5
	local blocked = amount > 0 and absorbed >= amount
	board_view.set_hp(self, u.key, e.hp)
	board_view.set_shield(self, u.key, e.shield)
	shake_slot(self, u, token, big and 1.6 or 1)
	board_view.add_shake(self, lethal and 9 or (big and 5 or math.min(3, amount * 0.6)))
	board_view.kick_slot(self, u.key, big and 0.12 or 0.06)
	if absorbed > 0 then
		burst(self, u.center.x - u.hx, u.center.y + u.hy, "fx_shard", 5, C.blue, token, 60, 30)
	end
	if blocked then
		audio.play("shield", { pitch = 0.9 })
	elseif e.kind == "poison" then
		audio.play("poison")
		glow_at(self, u.center.x, u.center.y, ACID, token, 200, 0.3)
	else
		audio.play(big and "hit_big" or "hit", { ladder = true })
		if big then haptics.buzz("big") end
		flash(self, u, token, true)
		local size = big and 170 or 120
		local b = spawn(self, "fx_burst", u.center.x, u.center.y, size, size, C.white, 0.3, token)
		gui.set_scale(b, V3(0.4, 0.4, 1))
		gui.animate(b, "scale", V3(1.25, 1.25, 1), gui.EASING_OUTQUAD, 0.2)
		gui.animate(b, "color.w", 0, gui.EASING_INQUAD, 0.22, 0.05)
		local s = spawn(self, "fx_slash", u.center.x, u.center.y, size * 1.1, size * 1.1, C.white, 0.28, token)
		gui.set_rotation(s, V3(0, 0, (math.random() * 2 - 1) * 70))
		gui.set_scale(s, V3(0.5, 0.5, 1))
		gui.animate(s, "scale", V3(1.3, 1.3, 1), gui.EASING_OUTQUAD, 0.16)
		gui.animate(s, "color.w", 0, gui.EASING_INQUAD, 0.18, 0.06)
		burst(self, u.center.x, u.center.y, "fx_spark", big and 11 or 6, big and C.gold or C.white, token, big and 130 or 90)
	end
	u.heart_busy = true
	gui.set_scale(u.heart, V3(1, 1, 1))
	W.seq(u.heart, "scale", { V3(1.4, 1.4, 1), gui.EASING_OUTQUAD, 0.07 }, { V3(1, 1, 1), gui.EASING_OUTBACK, 0.18 }, function() u.heart_busy = nil end)
	float_text(self, hx - 8, hy + 46, "-" .. amount, blocked and C.blue or C.red, token, amount)
	-- «стоп-кадр»: после сильного удара очередь на миг замирает
	return TIMING.damage + (big and 0.1 or 0)
end

function H.HEAL(self, e, token)
	local u = slot(self, e.target)
	if not u or (e.amount or 0) <= 0 then return 0.02 end
	local hx, hy = heart_pos(u)
	board_view.set_hp(self, u.key, e.hp)
	glow_at(self, u.center.x, u.center.y, C.green, token, 220, 0.4)
	burst(self, u.center.x, u.center.y - 30, "ic_plus", 5, C.green, token, 70, -60)
	audio.play("heal")
	board_view.kick_slot(self, u.key, 0.04)
	float_text(self, hx - 8, hy + 46, "+" .. e.amount, C.green, token, e.amount)
	return self.fx.next_is("HEAL") and 0.07 or TIMING.heal
end

function H.SHIELD(self, e, token)
	local u = slot(self, e.target)
	if not u then return 0.02 end
	local x, y = u.center.x - u.hx, u.center.y + u.hy
	local amount = e.amount or 0
	board_view.set_shield(self, u.key, e.shield)
	ring_at(self, x, y, C.blue, token)
	audio.play(amount >= 0 and "shield" or "shield_break")
	if amount < 0 then burst(self, x, y, "fx_shard", 9, C.blue, token, 90, 40) end
	gui.set_scale(u.shield, V3(1.5, 1.5, 1))
	gui.animate(u.shield, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.28)
	float_text(self, x + 6, y + 44, (amount >= 0 and "+" or "") .. amount, C.blue, token, math.abs(amount))
	return self.fx.next_is("SHIELD") and 0.07 or TIMING.shield
end

function H.STATUS(self, e, token)
	local u = slot(self, e.target)
	if u then
		local col = e.status == "poison" and ACID or (e.status == "atk_mod" and ICE or C.gold)
		ring_at(self, u.center.x, u.center.y, col, token, 110)
		burst(self, u.center.x, u.center.y, e.status == "poison" and "fx_dot" or "fx_spark", 6, col, token, 80)
	end
	if e.status == "poison" then audio.play("poison") end
	hand_view.refresh_values(self)
	return TIMING.status
end

function H.PASSIVE(self, e, token)
	local u = slot(self, e.target)
	if u then
		ring_at(self, u.center.x, u.center.y, C.gold, token, 120)
		board_view.kick_slot(self, u.key, 0.05)
	end
	return 0.14
end

-- черта вражеского Командира: он вспыхивает вместе со значком черты
function H.TRAIT(self, e, token)
	local u = slot(self, e.target)
	if u then
		glow_at(self, u.center.x, u.center.y, C.purple, token, 280, 0.35)
		board_view.kick_slot(self, u.key, 0.08)
	end
	local tr = self.bv.trait
	if tr then
		gui.set_scale(tr.group, V3(1.35, 1.35, 1))
		gui.animate(tr.group, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.35)
		ring_at(self, tr.x, tr.y, C.purple, token, 80)
	end
	return 0.22
end

function H.DEATH(self, e, token)
	local u = slot(self, e.target)
	if not u then return 0.05 end
	u.dying = true
	audio.play("death")
	haptics.buzz("big")
	board_view.add_shake(self, 7)
	burst(self, u.center.x, u.center.y, "fx_shard", 10, BONE, token, 130, 60)
	burst(self, u.center.x, u.center.y, "fx_ember", 8, FIRE, token, 110, -70)
	local smoke = spawn(self, "fx_smoke", u.center.x, u.center.y, 210, 210, V4(0.5, 0.45, 0.5, 0.7), 0.6, token)
	gui.animate(smoke, "scale", V3(1.5, 1.5, 1), gui.EASING_OUTQUAD, 0.55)
	gui.animate(smoke, "color.w", 0, gui.EASING_INQUAD, 0.5)
	gui.cancel_animations(u.portrait, "color.x")
	gui.cancel_animations(u.portrait, "color.y")
	gui.set_material(u.portrait, "dissolve")
	gui.set_color(u.portrait, C.white)
	gui.animate(u.portrait, "color.w", 0, gui.EASING_LINEAR, 0.42)
	for _, n in ipairs({ u.heart, u.hp, u.shield, u.shield_text, u.role, u.star }) do W.show(n, false) end
	timer.delay(0.44, false, function()
		if not alive(self, token) then return end
		u.dying = nil
		board_view.set_empty(u)
	end)
	return 0.3
end

function H.BURN(self, e, token)
	if e.zone ~= "hand" or e.side ~= "A" then return 0 end
	local c = hand_view.burn_card(self, e.card_uid)
	if not c then return 0 end
	audio.play("burn")
	burst(self, c.x, c.y + 40, "fx_ember", 8, FIRE, token, 90, -90)
	return 0.18
end

function H.MULLIGAN(self, e, token) return e.side == "A" and 0.18 or 0.1 end

function H.DRAW(self, e, token)
	local bv = self.bv
	if e.side == "A" then
		local fx = self.fx
		if not fx.dealt then
			fx.dealt = true
			hand_view.sync(self, app_state.match) -- новые карты вылетают из колоды одна за другой
		end
		gui.set_scale(bv.deck.back, V3(1.14, 1.14, 1))
		gui.animate(bv.deck.back, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.2)
		return fx.next_is("DRAW") and 0.08 or 0.12
	end
	board_view.sync_side(self, app_state.match)
	return 0.05
end

function H.SHUFFLE(self, e, token)
	if e.side == "A" then
		local d = self.bv.S.deck
		ring_at(self, d.x, d.y, C.blue, token, 90)
		audio.play("shuffle")
	end
	return 0.12
end

function H.TURN(self, e, token)
	self.fx.dealt = nil
	self.played_row = 0
	audio.reset_ladder()
	audio.play(e.side == "A" and "turn" or "turn_enemy")
	board_view.sync_side(self, app_state.match)
	local fury = e.fury or 0
	local dur = TIMING.turn
	if fury > 0 and self.fury_shown ~= fury and e.side == "A" then
		self.fury_shown = fury
		audio.play("fury")
		board_view.add_shake(self, 5)
		hand_view.say(self, i18n.t("fury", { n = fury }), 2.6)
	end
	banner(self, "heroes", board_view.commander_image(e.side), i18n.t(e.side == "A" and "your_turn" or "enemy_turn"),
		e.side == "A" and V4(0.62, 0.85, 1, 1) or C.white, token, dur)
	return dur * 0.7
end

function H.ENERGY(self, e, token)
	if e.side == "A" then
		board_view.sync_side(self, app_state.match)
		audio.play("energy")
	end
	return 0.04
end

function H.SIDE_BUFF(self, e, token)
	local u = self.bv.slots[e.side .. "0"]
	ring_at(self, u.center.x, u.center.y, C.gold, token, 120)
	if e.side == "A" then
		-- вспышка по картам руки: они стали сильнее
		hand_view.refresh_values(self)
		for _, c in pairs(self.hv.cards) do motion.juice(c.body, 0.05, 2, 1) end
		audio.play("combo")
	end
	return 0.2
end

-- конец боя: замедление, вспышка, Командир рассыпается
function H.WIN(self, e, token)
	local won = e.side == "A"
	local u = self.bv.slots[won and "B0" or "A0"]
	local L = self.bv.L
	local x, y = u.center.x, u.center.y
	audio.duck(2.2, 0.15)
	audio.play("finisher")
	haptics.buzz("win")
	board_view.add_shake(self, 14)
	u.dying = true
	local white = W.shade(self.bv.root, L, V4(1, 0.97, 0.9, motion.reduced and 0.25 or 0.75))
	gui.animate(white, "color.w", 0, gui.EASING_OUTQUAD, 0.5)
	local rays = spawn(self, "fx_rays", x, y, 620, 620, V4(1, 0.9, 0.6, 0.9), 1.25, token)
	gui.animate(rays, "euler.z", 60, gui.EASING_LINEAR, 1.25)
	gui.animate(rays, "color.w", 0, gui.EASING_INQUAD, 1.1, 0.1)
	for i = 0, 2 do
		timer.delay(i * 0.16, false, function()
			if not alive(self, token) then return end
			ring_at(self, x, y, won and C.gold or C.red, token, 170 + i * 60)
			burst(self, x, y, "fx_shard", 10, i == 1 and FIRE or BONE, token, 190 + i * 40, 70)
			board_view.add_shake(self, 8)
		end)
	end
	gui.set_material(u.portrait, "dissolve")
	gui.set_color(u.portrait, C.white)
	gui.animate(u.portrait, "color.w", 0, gui.EASING_LINEAR, 0.95, 0.1)
	timer.delay(0.45, false, function() if alive(self, token) then audio.play(won and "win" or "lose") end end)
	timer.delay(1.2, false, function() if alive(self, token) then gui.delete_node(white) end end)
	return 1.35
end

-- ---------------------------------------------------------------- очередь
local function finish(self, fx)
	if self.fx ~= fx then return end
	self.fx = nil
	if not alive(self, fx.token) then return end
	local state = app_state.match
	board_view.sync(self, state)
	hand_view.sync(self, state)
	self.input_locked = state.active ~= "A" or state.phase == "over"
	hand_view.update_buttons(self)
	if fx.on_done then fx.on_done() end
end

local function advance(self, fx)
	if self.fx ~= fx then return end
	if not alive(self, fx.token) then self.fx = nil; return end
	fx.i = fx.i + 1
	local e = fx.events[fx.i]
	if not e then finish(self, fx); return end
	local handler = H[e.e]
	local dur = 0
	if handler then
		local ok, r = pcall(handler, self, e, fx.token)
		if ok then dur = r or 0 else print("ERROR:SCRIPT: [fx] " .. e.e .. ": " .. tostring(r)) end
	end
	if dur == "wait" then return end -- обработчик сам позовёт fx.resume
	fx.resume(dur)
end

-- opts.free — очередь хода игрока: ввод не блокируется, следующие события добавляются в хвост
function M.play(self, events, on_done, speed, opts)
	local free = opts and opts.free and app_state.match.phase ~= "over"
	local fx = self.fx
	if fx and alive(self, fx.token) then
		for _, e in ipairs(events) do fx.events[#fx.events + 1] = e end
		fx.dealt = nil
		if not free then fx.free = false; self.input_locked = true end
		hand_view.update_buttons(self)
		return
	end
	if #events == 0 then if on_done then on_done() end; return end
	fx = { events = {}, i = 0, on_done = on_done, token = self.bv and self.bv.token or 0, speed = speed or 1, free = free }
	for i, e in ipairs(events) do fx.events[i] = e end
	fx.resume = function(dur)
		-- чем длиннее очередь, тем бодрее показ
		local left = #fx.events - fx.i
		local k = fx.speed * (fx.fast and 0.4 or 1) * (left > 10 and 0.7 or 1)
		if dur * k < 0.012 then advance(self, fx) else timer.delay(dur * k, false, function() advance(self, fx) end) end
	end
	fx.next_is = function(name)
		local n = fx.events[fx.i + 1]
		return n and n.e == name or false
	end
	self.fx = fx
	self.input_locked = not free
	hand_view.update_buttons(self)
	advance(self, fx)
end

-- нажатие в чужой ход: показать остаток быстрее
function M.hurry(self) if self.fx and not self.fx.free then self.fx.fast = true end end

function M.cancel(self)
	self.fx = nil
	self.input_locked = false
end

return M
