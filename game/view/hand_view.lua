-- Рука игрока: веер карт, перетаскивание и «нажал карту — нажал цель», подсветка целей, превью урона, стрелка.
-- Все игровые данные — из state; здесь хранится только движение.
--
-- Ощущение от карт (пружины — game/view/motion.lua, вид — game/view/card_face.lua):
--   * под курсором карта поднимается, выпрямляется и наклоняется к нему, блик и рисунок смещаются;
--   * соседи раздвигаются, вся рука поворачивается вслед за мышью и «дышит»;
--   * под пальцем карта догоняет его с инерцией и клонится по ходу движения;
--   * новая карта вылетает из колоды рубашкой вверх и переворачивается;
--   * сыгранная летит к герою и сгорает, в неё влетают кристаллы энергии;
--   * следующую карту можно играть, не дожидаясь конца эффектов предыдущей.
-- Рука не пересобирается: sync добавляет новые карты и убирает ушедшие, выбор и перетаскивание остаются.
local cards = require("game.core.cards")
local rules = require("game.core.rules")
local commands = require("game.core.commands")
local match = require("game.core.match")
local board_view = require("game.view.board_view")
local card_face = require("game.view.card_face")
local describe = require("game.view.describe")
local app_state = require("game.app_state")
local motion = require("game.view.motion")
local inspect_view = require("game.view.inspect_view")
local W = require("game.view.widgets")
local audio = require("game.platform.audio")
local haptics = require("game.platform.haptics")
local i18n = require("game.platform.i18n")
local T = require("game.data.tuning")

-- просмотр: задержка курсора над героем (мышь) и долгое нажатие (палец), с
local INSPECT_HOVER = 0.7
local INSPECT_HOLD = 0.45

local M = {}
local C = W.C
local V3, V4 = vmath.vector3, vmath.vector4
local GLOW_GREEN, GLOW_YELLOW, GLOW_WHITE = V4(0.45, 1, 0.45, 1), V4(1.0, 0.84, 0.30, 1), V4(1, 1, 1, 1)

-- настройки ощущения (в одном месте, чтобы подкручивать)
local FEEL = {
	hover_lift = 40, hover_scale = 1.14,
	select_lift = 48, select_scale = 1.10,
	mull_lift = 30,
	turn_lift = 12,
	drag_scale = 1.12, aim_scale = 0.60,
	spread = 34,          -- раздвигание соседей, px
	fan = 5,              -- поворот краёв веера, градусы
	sway_rot = 2.2,       -- поворот всей руки к курсору, градусы
	sway_tilt = 0.22,     -- наклон всей руки к курсору
	parallax = 7,         -- сдвиг рисунка при наклоне, px
	glare = 0.85,         -- яркость блика
	draw_stagger = 0.08,  -- интервал вылета новых карт из колоды, с
	flip = 0.34,          -- переворот новой карты, с
	hero_burn = { 0.13, 0.30 },  -- карта героя: когда загорается и сколько горит, с
	spell_burn = { 0.30, 0.36 }, -- заклинание: сначала крупно в центре
}

local show = W.show

local function my_turn(self, state)
	return state and not self.input_locked and state.active == "A" and state.phase ~= "over"
end

-- ---------------------------------------------------------------- build
local function owner_image(state, card)
	if not card.owner then return board_view.commander_image(card.side) end
	local h = state.sides[card.side].heroes[card.owner]
	return h and (h.skin or h.def) or "paladin"
end

local function hero_level(state, card)
	if not card.owner then return card.lvl or 1 end
	local h = state.sides[card.side].heroes[card.owner]
	return h and h.lvl or 1
end

local function build_card(hv, state, card, cw, ch)
	local def = cards.get(card.def)
	local root = W.group(hv.root)
	local shadow = W.sprite(root, "ui", "card_shadow", 4, -8, cw * 1.29, ch * 1.23, V4(1, 1, 1, 0.45))
	local halo = W.sprite(root, "ui", "fx_halo", 0, 0, cw * 1.5, ch * 1.38, C.clear)
	local value, color = card_face.battle_value(state, card)
	local face = card_face.build(root, def, cw, ch, {
		root = root, value = value, value_color = color,
		lvl = hero_level(state, card), owner = owner_image(state, card),
	})
	local check = W.icon(root, "ic_check", 0, ch / 2 + 6, 46)
	show(check, false)
	local back = W.sprite(root, "ui", "card_back", 0, 0, cw, ch)
	show(back, false)
	card_face.set_playable(face, commands.card_playable(state, card) and true or false)
	return { uid = card.uid, card = card, def = def, root = root, face = face, shadow = shadow, halo = halo,
		check = check, back = back, x = 0, y = 0, cw = cw, ch = ch, halo_a = 0, glare_a = 0, delay = 0 }
end

-- Порядок отрисовки: цепочка move_above с явным соседом.
-- (move_above(node, nil) не используем: узел уходит из-под родителя и переживает удаление руки.)
local function restack(hv)
	local prev = hv.base
	local top = hv.drag_uid or hv.hover_uid or hv.selected
	for _, uid in ipairs(hv.order) do
		local c = hv.cards[uid]
		if c and uid ~= top then gui.move_above(c.root, prev); prev = c.root end
	end
	local c = top and hv.cards[top]
	if c then gui.move_above(c.root, prev); prev = c.root end
	for _, g in ipairs(hv.ghosts) do gui.move_above(g.root, prev); prev = g.root end
	for _, n in ipairs(hv.overlay) do gui.move_above(n, prev); prev = n end
end

-- места карт в веере
local function arrange(self)
	local hv, S = self.hv, self.bv.S.hand
	local n = #hv.order
	local cw = S.card_w
	local step = cw * 0.80
	if n > 1 then step = math.min(step, (S.span - cw) / (n - 1)) end
	local mid = (n + 1) / 2
	for i, uid in ipairs(hv.order) do
		local c = hv.cards[uid]
		c.x = S.x + (i - mid) * step
		c.y = S.y + (1 - math.abs(i - mid) / math.max(1, mid)) * 16
		c.fan = motion.fan(i, n, math.min(FEEL.fan, n * 1.1))
	end
end

function M.refresh_values(self)
	local hv, state = self.hv, app_state.match
	if not hv or not state then return end
	for _, c in pairs(hv.cards) do
		if state.cards[c.uid] then
			local v, color = card_face.battle_value(state, c.card)
			card_face.set_value(c.face, v, color)
		end
	end
end

-- привести руку к state: ушедшие карты убрать, новые выдать из колоды
function M.sync(self, state)
	local hv, bv = self.hv, self.bv
	if not hv or not bv then return end
	local S = bv.S
	local inhand = {}
	for _, uid in ipairs(state.sides.A.hand) do inhand[uid] = true end
	for uid, c in pairs(hv.cards) do
		if not inhand[uid] then
			if hv.selected == uid or hv.drag_uid == uid or (hv.held and hv.held.uid == uid) then M.cancel(self) end
			gui.delete_node(c.root)
			hv.cards[uid] = nil
		end
	end
	if hv.hover_uid and not hv.cards[hv.hover_uid] then hv.hover_uid = nil end
	hv.order = {}
	local fresh = 0
	for i, uid in ipairs(state.sides.A.hand) do
		local c = hv.cards[uid]
		if not c then
			c = build_card(hv, state, state.cards[uid], S.hand.card_w, S.hand.card_h)
			c.body = motion.body(S.deck.x, S.deck.y)
			motion.reset(c.body.scale, 0.3)
			c.delay = fresh * FEEL.draw_stagger
			c.arriving, c.flip = true, 0
			show(c.back, true)
			fresh = fresh + 1
			hv.cards[uid] = c
		end
		hv.order[i] = uid
	end
	arrange(self)
	M.refresh_values(self)
	restack(hv)
end

function M.build(self, L, state)
	local bv = self.bv
	if not bv then return end
	local hv = { root = W.group(bv.root), cards = {}, order = {}, ghosts = {}, overlay = {}, t = 0,
		sway = motion.preset("tilt", 0), token = bv.token, outlines = {}, dims = {} }
	gui.set_pivot(hv.root, gui.PIVOT_SW)
	hv.base = W.group(hv.root)
	self.hv = hv

	-- свечение целей лежит под слотом, затемнение остальных — над ним
	for _, key in ipairs(board_view.KEYS) do
		local u = bv.slots[key]
		local glow = W.sprite(bv.root, "ui", "fx_halo", u.center.x, u.center.y, u.w * 1.36, u.h * 1.30, C.clear)
		gui.move_below(glow, u.group)
		hv.outlines[key] = glow
		local d = W.slice(hv.root, "panel_inset", u.center.x, u.center.y, u.w, u.h, V4(0, 0, 0, 0.55))
		show(d, false)
		hv.dims[key] = d
	end
	local b0 = bv.slots.B0
	hv.lock = W.icon(hv.root, "lock", b0.center.x, b0.center.y + 6, 62)
	show(hv.lock, false)

	hv.preview_text = W.text(hv.root, 0, 0, "", 44, {})
	show(hv.preview_text, false)
	hv.skull = W.icon(hv.root, "skull", 0, 0, 66)
	show(hv.skull, false)
	hv.arrow_layer = W.group(hv.root)
	hv.overlay = { hv.arrow_layer, hv.preview_text, hv.skull }
	M.sync(self, state)
end

-- карта покидает руку: дальше она «призрак» и доживает свою анимацию
local function release_card(self, uid)
	local hv = self.hv
	local c = hv.cards[uid]
	if not c then return nil end
	hv.cards[uid] = nil
	for i, id in ipairs(hv.order) do if id == uid then table.remove(hv.order, i); break end end
	if hv.hover_uid == uid then hv.hover_uid = nil end
	hv.ghosts[#hv.ghosts + 1] = c
	c.halo_a = 0
	gui.set_color(c.halo, C.clear)
	show(c.check, false)
	arrange(self)
	restack(hv)
	return c
end

-- герой погиб: его карта сгорает прямо в руке
function M.burn_card(self, uid)
	local c = self.hv and self.hv.cards[uid]
	if not c then return nil end
	if self.hv.selected == uid or self.hv.drag_uid == uid then M.cancel(self) end
	c = release_card(self, uid)
	c.playing = { x = c.x, y = c.y + 80, t = 0, scale = 1.02, burn_at = 0, burn = 0.42 }
	motion.juice(c.body, 0.06, 6, 1)
	return c
end

-- ---------------------------------------------------------------- targets / arrow / preview
local function target_key(ref)
	if not ref then return nil end
	return ref.side .. tostring(ref.slot)
end

local function clear_arrow(hv)
	if hv.arrow then
		for _, n in ipairs(hv.arrow.segs) do gui.delete_node(n) end
		if hv.arrow.head then gui.delete_node(hv.arrow.head) end
		hv.arrow = nil
	end
end

local function hide_preview(hv)
	show(hv.preview_text, false)
	show(hv.skull, false)
	hv.preview_key = nil
end

local function hide_targets(hv)
	for _, n in pairs(hv.outlines) do gui.set_color(n, C.clear) end
	for _, n in pairs(hv.dims) do show(n, false) end
	show(hv.lock, false)
	hv.aiming = false
	hv.legal = nil
end

local function show_targets(self, card)
	local hv = self.hv
	local state = app_state.match
	local def = cards.get(card.def)
	hv.legal = {}
	if def.target ~= "none" then
		for _, ref in ipairs(rules.legal_targets(state, card) or {}) do
			local key = target_key(ref)
			if hv.outlines[key] then hv.legal[key] = true end
		end
		if def.target == "enemy" and not hv.legal.B0 and rules.has_taunt(state, "B") then
			show(hv.lock, true)
			gui.set_scale(hv.lock, V3(1.4, 1.4, 1))
			gui.animate(hv.lock, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.3)
		end
	end
	for key, n in pairs(hv.dims) do
		show(n, def.target ~= "none" and not hv.legal[key])
	end
	hv.aiming = true
	hv.aim_t = 0
end

local function preview_for(self, card, vx, vy)
	local hv = self.hv
	local state = app_state.match
	local u = board_view.slot_at(self, vx, vy)
	if not u or not hv.legal or not hv.legal[u.key] then
		hide_preview(hv)
		return nil
	end
	if hv.preview_key == u.key then return u end
	local cmd = { t = "PLAY_CARD", side = "A", card_uid = card.uid, target = { side = u.side, slot = u.index } }
	local p = match.preview(state, cmd)
	if not p then hide_preview(hv); return u end

	local amount, kind = nil, nil
	for _, e in ipairs(p.events or {}) do
		local ref = e.target
		if ref and ref.side == u.side and ref.slot == u.index then
			if e.e == "DAMAGE" then amount, kind = e.amount, "damage"; break end
			if e.e == "HEAL" then amount, kind = e.amount, "heal"; break end
			if e.e == "SHIELD" then amount, kind = e.amount, "shield"; break end
		end
	end
	hv.preview_key = u.key

	local hx, hy = u.center.x + u.hx, u.center.y + u.hy
	if kind == "damage" and p.lethal then
		show(hv.preview_text, false)
		show(hv.skull, true)
		gui.set_position(hv.skull, V3(u.center.x, u.center.y + u.h / 2 + 4, 0))
		gui.set_scale(hv.skull, V3(0.3, 0.3, 1))
		gui.animate(hv.skull, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.28)
		return u
	end
	show(hv.skull, false)
	if not amount then show(hv.preview_text, false); return u end
	local prefix = kind == "damage" and "-" or "+"
	show(hv.preview_text, true)
	gui.set_position(hv.preview_text, V3(hx - 4, hy + 50, 0))
	W.set_text(hv.preview_text, prefix .. tostring(amount))
	gui.set_color(hv.preview_text, kind == "damage" and C.red or (kind == "heal" and C.green or C.blue))
	gui.set_scale(hv.preview_text, V3(0.5, 0.5, 1))
	gui.animate(hv.preview_text, "scale", V3(1.1, 1.1, 1), gui.EASING_OUTBACK, 0.22)
	return u
end

local function source_point(self, card)
	local bv = self.bv
	local key = card.owner and ("A" .. tostring(card.owner)) or "A0"
	local u = bv.slots[key]
	if not u then return 0, 0 end
	return u.center.x, u.center.y + (card.owner and 20 or 0)
end

-- дуговая стрелка от владельца; у легальной цели «прилипает» к её центру
local function update_arrow(self, card, vx, vy, snap)
	local hv = self.hv
	local sx, sy = source_point(self, card)
	local ex, ey = vx, vy
	if snap then ex, ey = snap.center.x, snap.center.y end
	local dx, dy = ex - sx, ey - sy
	local dist = math.sqrt(dx * dx + dy * dy)
	if dist < 8 then clear_arrow(hv); return end
	if not hv.arrow then hv.arrow = { segs = {}, head = nil } end
	-- контрольная точка дуги: вверх от середины, тем выше, чем длиннее стрелка
	local mx, my = sx + dx * 0.5, sy + dy * 0.5
	local nx, ny = -dy / dist, dx / dist
	if ny < 0 then nx, ny = -nx, -ny end
	local bend = math.min(120, dist * 0.22)
	local cx, cy = mx + nx * bend, my + ny * bend
	local want = math.max(2, math.min(18, math.floor(dist / 30)))
	for i = #hv.arrow.segs, want + 1, -1 do
		gui.delete_node(hv.arrow.segs[i])
		hv.arrow.segs[i] = nil
	end
	local phase = (hv.t or 0) * 2.2 % 1
	for i = 1, want do
		local n = hv.arrow.segs[i]
		if not n then
			n = W.icon(hv.arrow_layer, "arrow_seg", 0, 0, 36)
			hv.arrow.segs[i] = n
		end
		local t = (i - 1 + phase) / want
		local u = 1 - t
		local px = u * u * sx + 2 * u * t * cx + t * t * ex
		local py = u * u * sy + 2 * u * t * cy + t * t * ey
		local tx = 2 * u * (cx - sx) + 2 * t * (ex - cx)
		local ty = 2 * u * (cy - sy) + 2 * t * (ey - cy)
		gui.set_position(n, V3(px, py, 0))
		gui.set_rotation(n, V3(0, 0, math.deg(math.atan2(ty, tx))))
		local s = 0.7 + 0.5 * t
		gui.set_scale(n, V3(s, s, 1))
	end
	if not hv.arrow.head then
		hv.arrow.head = W.icon(hv.arrow_layer, "arrow_head", 0, 0, 58)
	end
	local htx, hty = 2 * (ex - cx), 2 * (ey - cy)
	gui.set_position(hv.arrow.head, V3(ex, ey, 0))
	gui.set_rotation(hv.arrow.head, V3(0, 0, math.deg(math.atan2(hty, htx))))
	local pulse = snap and (1.15 + 0.12 * math.sin((hv.t or 0) * 14)) or 1
	gui.set_scale(hv.arrow.head, V3(pulse, pulse, 1))
end

-- ---------------------------------------------------------------- выбор
function M.refresh(self)
	local hv = self.hv
	if not hv then return end
	for uid, c in pairs(hv.cards) do
		show(c.check, hv.mode == "mulligan" and hv.mulligan[uid] or false)
	end
end

local function juice(c, s, r, sign)
	if c and c.body then motion.juice(c.body, s, r, sign) end
end

-- короткое сообщение в строке подсказки
function M.say(self, str, sec)
	self.say_text, self.say_t = str, sec or 2.2
end

local function select_card(self, c)
	local hv = self.hv
	hv.selected = c.uid
	hv.mode, hv.mulligan = nil, nil
	juice(c, 0.06, 3, (hv.pointer and hv.pointer.x or c.x) < c.x and -1 or 1)
	audio.play("pick")
	haptics.buzz("tick")
	if c.card.owner then
		board_view.raise_slot(self, "A" .. tostring(c.card.owner), 20)
	else
		board_view.kick_slot(self, "A0")
	end
	self.say_text = nil
	show_targets(self, c.card)
	restack(hv)
	M.refresh(self)
end

function M.cancel(self)
	local hv = self.hv
	if not hv then return end
	clear_arrow(hv)
	hide_preview(hv)
	hide_targets(hv)
	for i = 1, 4 do board_view.raise_slot(self, "A" .. i, 0) end
	local c = hv.drag_uid and hv.cards[hv.drag_uid]
	if c then motion.set_mode(c.body, false) end
	hv.held, hv.drag_uid, hv.selected = nil, nil, nil
	hv.mode, hv.mulligan = nil, nil
	hv.aim_slot = nil
	restack(hv)
	M.refresh(self)
end
local cancel = M.cancel

-- ---------------------------------------------------------------- команды
function M.update_buttons(self)
	local state = app_state.match
	if not self.bv or not state then return end
	local can = my_turn(self, state)
	local side = state.sides.A
	local mull = can and not self.fx and not side.mulligan_used and side.cards_played == 0 and side.energy >= T.mulligan_cost
	local any_play = can and #match.legal_plays(state) > 0
	board_view.set_buttons(self, { end_turn = can, mulligan = mull, hint_end = can and not any_play })
end

function M.end_turn(self)
	local state = app_state.match
	if not my_turn(self, state) then return false end
	local ok, events = match.apply(state, { t = "END_TURN", side = "A" })
	if not ok then return false end
	inspect_view.hide(self)
	cancel(self)
	self.on_events(events)
	return true
end

function M.play_card(self, card_uid, target)
	local state = app_state.match
	if not my_turn(self, state) then return false end
	local card = state.cards[card_uid]
	if not card then return false end
	local def = cards.get(card.def)
	if def.target == "none" then target = nil end
	if def.target ~= "none" and not target then return false end
	if target and not rules.is_legal_target(state, card, target) then return false end

	local before = state.sides.A.energy
	local ok, events = match.apply(state, { t = "PLAY_CARD", side = "A", card_uid = card_uid, target = target })
	if not ok then return false end
	inspect_view.hide(self)
	cancel(self)
	local bv = self.bv
	local c = release_card(self, card_uid)
	if c then
		local u = card.owner and bv.slots["A" .. tostring(card.owner)]
		local b = card.owner and FEEL.hero_burn or FEEL.spell_burn
		c.playing = u and { x = u.center.x, y = u.center.y, t = 0, scale = 0.62, burn_at = b[1], burn = b[2] }
			or { x = bv.S.speech.x, y = bv.S.speech.y, t = 0, scale = 1.35, burn_at = b[1], burn = b[2] }
		motion.set_mode(c.body, true)
		juice(c, -0.08, 0)
		board_view.fly_energy(self, before, def.cost, c.playing.x, c.playing.y)
	end
	board_view.sync_side(self, state)
	M.refresh_values(self)
	self.played_row = (self.played_row or 0) + 1
	audio.play("play", { pitch = 1 + math.min(self.played_row - 1, 6) * 0.06 })
	if def.cost >= 2 then audio.play("slam", { gain = 0.8 }) end
	haptics.buzz(def.cost >= 2 and "hit" or "tick")
	audio.reset_ladder()
	if self.on_card_played then self.on_card_played(self, def) end
	self.on_events(events, { free = true })
	return true, events
end

function M.toggle_mulligan(self)
	local hv, state = self.hv, app_state.match
	if not hv or not my_turn(self, state) then return end
	if hv.mode ~= "mulligan" then
		cancel(self)
		hv.mode, hv.mulligan = "mulligan", {}
		return
	end
	local uids = {}
	for uid in pairs(hv.mulligan) do uids[#uids + 1] = uid end
	table.sort(uids)
	if #uids == 0 then cancel(self); return end
	local ok, events = match.apply(state, { t = "MULLIGAN", side = "A", hand_uids = uids })
	if not ok then return end
	local S = self.bv.S
	cancel(self)
	for _, uid in ipairs(uids) do
		local c = release_card(self, uid) -- уходящие карты переворачиваются и ныряют в колоду
		if c then c.playing = { x = S.deck.x, y = S.deck.y, t = 0, scale = 0.3, fold = true, life = 0.4 } end
	end
	board_view.sync_side(self, state)
	audio.play("shuffle")
	self.on_events(events)
end

local function pick_for_mulligan(self, c)
	local picked = self.hv.mulligan
	if picked[c.uid] then
		picked[c.uid] = nil
		juice(c, 0.04, 2)
		audio.play("place")
	else
		local count = 0
		for _ in pairs(picked) do count = count + 1 end
		if count >= T.mulligan_max then juice(c, 0.02, 6, 1); audio.play("deny"); return end
		picked[c.uid] = true
		juice(c, 0.07, 3)
		audio.play("pick")
	end
	M.refresh(self)
end

-- ---------------------------------------------------------------- ввод
local function in_hand_zone(self, vx, vy)
	local S = self.bv.S
	return vy < S.hand.y + S.hand.card_h / 2 + 8
end

local function card_under(hv, vx, vy)
	-- карта, которая уже под курсором, держится с запасом: иначе мерцает на стыках
	local cur = hv.hover_uid and hv.cards[hv.hover_uid]
	if cur then
		local x, y = motion.pose(cur.body)
		if math.abs(vx - x) <= cur.cw * 0.56 and math.abs(vy - y) <= cur.ch * 0.6 then return cur end
	end
	for i = #hv.order, 1, -1 do
		local c = hv.cards[hv.order[i]]
		if math.abs(vx - c.body.x.x) <= c.cw * 0.5 and vy >= c.y - c.ch * 0.5 and vy <= c.y + c.ch * 0.5 + FEEL.hover_lift then
			return c
		end
	end
	return nil
end

-- почему цель не подошла: словами, если причина в танке
local function explain_target(self, state, card, u)
	if u and u.key == "B0" and cards.get(card.def).target == "enemy" and rules.has_taunt(state, "B") then
		M.say(self, i18n.t("hint_tank"))
	end
end

function M.on_input(self, action_id, action)
	local hv, bv, state = self.hv, self.bv, app_state.match
	if not hv or not bv or not state then return false end
	if action_id == hash("key_space") then
		if action.pressed and my_turn(self, state) then M.end_turn(self); return true end
		return false
	end
	if not (action.pressed or action.released or action.x) then return false end

	local vx, vy = W.pointer(bv.L, action)
	local p = hv.pointer or {}
	p.x, p.y = vx, vy
	if action.pressed then p.down, p.live = true, true
	elseif action.released then p.down, p.live = false, false
	elseif action_id == nil then p.live = true end
	hv.pointer = p
	local can_act = my_turn(self, state)

	if action.pressed then
		-- долгое нажатие на карту или героя откроет просмотр (работает и в ход врага)
		local hit = card_under(hv, vx, vy)
		local pu = not hit and board_view.slot_at(self, vx, vy) or nil
		hv.press = { t = hv.t, x = vx, y = vy, uid = hit and hit.uid, slot = pu and pu.key }
		inspect_view.hide(self)
		if not can_act then return true end

		if hit then
			if hv.mode == "mulligan" then pick_for_mulligan(self, hit); return true end
			if hv.selected == hit.uid then
				if hit.def.target == "none" then M.play_card(self, hit.uid, nil); return true end
				cancel(self) -- второе нажатие по карте с целью снимает выбор
				audio.play("place")
				return true
			end
			local ok, reason = commands.card_playable(state, hit.card)
			if not ok then
				if hv.selected then cancel(self) end
				juice(hit, 0.02, 7, 1)
				audio.play("deny")
				if reason == "no_energy" then
					M.say(self, i18n.t("hint_energy"))
					for i, n in ipairs(bv.energy.nodes) do
						gui.set_scale(n, V3(1.3, 1.3, 1))
						gui.animate(n, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.3, i * 0.02)
					end
				end
				return true
			end
			if hv.selected then cancel(self) end
			local x, y = motion.pose(hit.body)
			hv.held = { card = hit.card, uid = hit.uid, start_x = vx, start_y = vy, moved = false, gx = x - vx, gy = y - vy }
			select_card(self, hit)
			return true
		end

		if hv.selected then
			local card = state.cards[hv.selected]
			if card and pu and rules.is_legal_target(state, card, { side = pu.side, slot = pu.index }) then
				M.play_card(self, card.uid, { side = pu.side, slot = pu.index })
				return true
			end
			if card then explain_target(self, state, card, pu) end
			cancel(self)
			return true
		end
		if hv.mode == "mulligan" then cancel(self); return true end
		return false
	end

	if action.released then
		local inspected = self.iv ~= nil
		hv.press = nil
		inspect_view.hide(self)
		local held = hv.held
		if not held then return inspected end
		local card = held.card
		local def = cards.get(card.def)
		local c = hv.cards[held.uid]
		if inspected and not held.moved then cancel(self); return true end -- это был просмотр

		if not held.moved then
			-- короткое нажатие: карта выбрана, ждём нажатия по цели
			clear_arrow(hv)
			hide_preview(hv)
			hv.held = nil
			return true
		end
		local u = board_view.slot_at(self, vx, vy)
		if def.target == "none" then
			if not in_hand_zone(self, vx, vy) then
				M.play_card(self, card.uid, nil)
			else
				cancel(self)
				juice(c, 0.03, 4, 1)
			end
		elseif u and rules.is_legal_target(state, card, { side = u.side, slot = u.index }) then
			M.play_card(self, card.uid, { side = u.side, slot = u.index })
		else
			explain_target(self, state, card, u)
			cancel(self)
			juice(c, 0.03, 5, (c and c.body.vx or 0) > 0 and -1 or 1) -- вернулась в руку с покачиванием
			audio.play("place")
		end
		return true
	end

	-- движение
	if hv.press then
		local mx, my = vx - hv.press.x, vy - hv.press.y
		if mx * mx + my * my > 144 then
			hv.press = nil -- палец поехал: это перетаскивание, не просмотр
			inspect_view.hide(self)
		end
	end
	local held = hv.held
	if not held then return false end
	local dx, dy = vx - held.start_x, vy - held.start_y
	if not held.moved and (dx * dx + dy * dy) > 144 then
		held.moved = true
		hv.drag_uid = held.uid
		local c = hv.cards[held.uid]
		if c then motion.set_mode(c.body, true) end
		restack(hv)
	end
	if held.moved then
		if cards.get(held.card.def).target ~= "none" and not in_hand_zone(self, vx, vy) then
			local was = hv.aim_slot
			hv.aim_slot = preview_for(self, held.card, vx, vy)
			if hv.aim_slot and hv.aim_slot ~= was then audio.play("hover", { pitch = 1.2 }); haptics.buzz("tick") end
			update_arrow(self, held.card, vx, vy, hv.aim_slot)
		else
			clear_arrow(hv)
			hide_preview(hv)
			hv.aim_slot = nil
		end
	end
	return true
end

-- ---------------------------------------------------------------- update
-- положение, наклон, тень и блик карты по её пружинному телу
local function pose_card(hv, c, glare)
	local x, y, rot, sx, sy, tx, ty, lift = motion.pose(c.body)
	-- переворот: ширина проходит через ноль, на половине рубашка сменяется лицом
	if c.flip then
		local k = c.flip
		sx = sx * math.max(0.03, math.abs(math.cos(math.pi * k)))
		show(c.back, k < 0.5)
		if k >= 1 then c.flip = nil end
	end
	gui.set_position(c.root, V3(x, y, 0))
	gui.set_rotation(c.root, V3(0, 0, rot))
	gui.set_scale(c.root, V3(sx, sy, 1))
	local h = math.max(0, lift)
	gui.set_position(c.shadow, V3(4 - tx * 10, -8 - h * 0.32 - ty * 6, 0))
	local ss = 1 + h * 0.0025
	gui.set_scale(c.shadow, V3(ss, ss, 1))
	W.alpha(c.shadow, motion.clamp(0.42 - h * 0.003, 0.22, 0.5))
	gui.set_position(c.face.art, V3(tx * FEEL.parallax, c.face.art_y + ty * FEEL.parallax, 0))
	card_face.shine(c.face, tx, ty, glare, hv.t + c.x * 0.01)
end

local function update_ghosts(self, dt)
	local hv = self.hv
	for i = #hv.ghosts, 1, -1 do
		local c = hv.ghosts[i]
		local pl = c.playing
		pl.t = pl.t + dt
		motion.update(c.body, { x = pl.x, y = pl.y, rot = 0, lift = 0, lean = false, scale = pl.scale }, dt)
		if pl.fold then
			c.flip = math.max(0, 1 - pl.t / 0.2)
			c.back_shown = true
		end
		if pl.burn_at and not pl.lit and pl.t >= pl.burn_at then
			pl.lit = true
			show(c.shadow, false)
			if motion.reduced then gui.set_enabled(c.root, false) else card_face.burn(c.face, pl.burn) end
		end
		pose_card(hv, c, pl.lit and 0 or 0.6)
		if pl.t > (pl.life or pl.burn_at + pl.burn + 0.05) then
			gui.delete_node(c.root)
			table.remove(hv.ghosts, i)
		end
	end
end

-- просмотр: долгое нажатие на карту или героя, для мыши — задержка курсора над героем
local function update_inspect(self, state, hover, dt)
	local hv, bv = self.hv, self.bv
	local p, press = hv.pointer, hv.press
	local want
	if press and p and p.down and hv.t - press.t > INSPECT_HOLD and not (hv.held and hv.held.moved) then
		want = press.uid and { card = press.uid } or (press.slot and { unit = press.slot })
	elseif p and p.live and not p.down and not hv.drag_uid and not hv.selected and not hover then
		local u = board_view.slot_at(self, p.x, p.y)
		local key = u and u.index > 0 and not u.empty and u.key or nil
		if key ~= hv.look_key or math.abs(p.x - (hv.look_x or 0)) > 8 or math.abs(p.y - (hv.look_y or 0)) > 8 then
			hv.look_key, hv.look_t, hv.look_x, hv.look_y = key, 0, p.x, p.y
		else
			hv.look_t = (hv.look_t or 0) + dt
		end
		if key and hv.look_t > INSPECT_HOVER then want = { unit = key } end
	end
	if want and want.card and state.cards[want.card] and hv.cards[want.card] then
		inspect_view.show_card(self, state, state.cards[want.card])
	elseif want and want.unit then
		local u = bv.slots[want.unit]
		if not u.empty and u.index > 0 then inspect_view.show_unit(self, state, u.side, u.index, u.center.y) end
	elseif self.iv and not (press and p and p.down) then
		inspect_view.hide(self)
	end
end

-- что написать в строке подсказки
local function update_hint(self, state, hover, dt)
	local hv = self.hv
	if self.say_text then
		self.say_t = self.say_t - dt
		if self.say_t <= 0 then self.say_text = nil end
	end
	if self.say_text then board_view.hint(self, nil, self.say_text); return end
	if hv.mode == "mulligan" then board_view.hint(self, nil, i18n.t("hint_mulligan", { n = T.mulligan_max })); return end
	local c = hv.cards[hv.drag_uid or hv.selected or hover or 0]
	if c then
		local v = card_face.battle_value(state, c.card)
		board_view.hint(self, describe.card_name(c.def.id), describe.card(c.def, c.card.lvl, c.card.plus, v))
		return
	end
	board_view.hint(self, nil, self.tutorial_text)
end

function M.update(self, dt)
	local hv, bv, state = self.hv, self.bv, app_state.match
	if not hv or not bv or not state then return end
	hv.t = hv.t + dt
	local p = hv.pointer
	local turn = my_turn(self, state)
	local dragging = hv.drag_uid
	update_ghosts(self, dt)

	-- карта под курсором (на телефоне — только пока палец на экране)
	local hover = nil
	if p and p.live and not dragging then
		local c = card_under(hv, p.x, p.y)
		hover = c and c.uid
	end
	if hover ~= hv.hover_uid then
		local c = hover and hv.cards[hover]
		if c then
			juice(c, 0.035, 2.5, (p.x < c.body.x.x) and 1 or -1)
			if not p.down then audio.play("hover", { gain = 0.7 }) end
		end
		hv.hover_uid = hover
		restack(hv)
	end
	update_inspect(self, state, hover, dt)
	update_hint(self, state, hover, dt)

	local hover_i = nil
	for i, uid in ipairs(hv.order) do if uid == hover then hover_i = i end end

	-- вся рука слегка следит за курсором
	local S = bv.S
	local sway_target = 0
	if p and p.live and not dragging and p.y < S.hand.y + S.hand.card_h * 1.6 then
		sway_target = motion.clamp((p.x - S.hand.x) / (S.hand.span * 0.6), -1, 1)
	end
	local sway = motion.step(hv.sway, sway_target, dt)

	for i, uid in ipairs(hv.order) do
		local c = hv.cards[uid]
		local playable = commands.card_playable(state, c.card) and true or false
		card_face.set_playable(c.face, playable)
		local b = c.body
		local by, br = motion.breath(hv.t, c.x)
		local t = { x = c.x, y = c.y + by, rot = c.fan + br - sway * FEEL.sway_rot, scale = 1, lift = turn and FEEL.turn_lift or 0,
			tilt_x = sway * FEEL.sway_tilt, tilt_y = 0 }
		if hover_i and i ~= hover_i then
			local d = i - hover_i
			t.x = t.x + (d < 0 and -1 or 1) * FEEL.spread / math.max(1, math.abs(d)) ^ 0.7
		end

		local glare, halo_a, halo_col = 0, 0, GLOW_GREEN
		if c.delay > 0 then
			c.delay = c.delay - dt
			t.x, t.y, t.scale, t.lift = S.deck.x, S.deck.y, 0.3, 0
		elseif c.arriving then
			c.arriving = false
			c.flipping = true
			audio.play("card_flip", { ladder = true })
			juice(c, 0.05, 4, (c.x < S.deck.x) and 1 or -1)
		end
		if c.flipping and c.flip then
			c.flip = math.min(1, c.flip + dt / FEEL.flip)
			if c.flip >= 1 then c.flipping = nil end
		end

		if dragging == uid then
			local aim = c.def.target ~= "none" and not in_hand_zone(self, p.x, p.y)
			t.x, t.y = p.x + (hv.held and hv.held.gx or 0), p.y + (hv.held and hv.held.gy or 0)
			t.rot, t.lift = 0, 0
			t.scale = aim and FEEL.aim_scale or FEEL.drag_scale
			if aim then
				-- прицел: карта ждёт над рукой и чуть тянется к курсору — стол и цель открыты
				t.x = c.x + (p.x - c.x) * 0.35
				t.y = S.hand.y + S.hand.card_h * 0.72
			end
			t.tilt_x = motion.clamp(b.vx / 1400, -1, 1)
			glare = 0.6
			halo_a, halo_col = 0.8, GLOW_YELLOW
		elseif hv.selected == uid then
			t.rot = 0
			t.lift = FEEL.select_lift
			t.scale = FEEL.select_scale
			t.tilt_x = 0.25 * math.sin(hv.t * 3.1)
			t.tilt_y = 0.2 * math.sin(hv.t * 2.3)
			glare = 0.5
			halo_a, halo_col = 0.7 + 0.25 * math.sin(hv.t * 6), GLOW_YELLOW
		elseif hv.mode == "mulligan" and hv.mulligan[uid] then
			t.lift = FEEL.mull_lift
			halo_a, halo_col = 0.6, GLOW_WHITE
		elseif hover == uid then
			t.rot = 0
			t.lift = FEEL.hover_lift
			t.scale = playable and FEEL.hover_scale or 1.05
			local x, y = motion.pose(b)
			t.tilt_x = motion.clamp((p.x - x) / (c.cw * 0.5), -1, 1)
			t.tilt_y = motion.clamp((p.y - y) / (c.ch * 0.5), -1, 1)
			glare = FEEL.glare
			if playable and turn then halo_a = 0.65 end
		elseif turn and playable then
			halo_a = 0.22 + 0.10 * math.sin(hv.t * 2.4 + c.x * 0.01)
		end
		if not turn then t.scale = t.scale * 0.97 end

		motion.update(b, t, dt)
		c.glare_a = c.glare_a + (glare - c.glare_a) * math.min(1, dt * 10)
		pose_card(hv, c, c.flip and 0 or c.glare_a)
		c.halo_a = c.halo_a + (halo_a - c.halo_a) * math.min(1, dt * 8)
		gui.set_color(c.halo, V4(halo_col.x, halo_col.y, halo_col.z, c.flip and 0 or c.halo_a))
	end

	-- свечение целей пульсирует, у цели под стрелкой — ярче
	if hv.aiming and hv.legal then
		hv.aim_t = (hv.aim_t or 0) + dt
		local base = (0.45 + 0.22 * math.sin(hv.t * 5)) * math.min(1, hv.aim_t * 5)
		for key, n in pairs(hv.outlines) do
			if hv.legal[key] then
				local col = key:sub(1, 1) == "A" and GLOW_GREEN or GLOW_YELLOW
				gui.set_color(n, V4(col.x, col.y, col.z, hv.aim_slot and hv.aim_slot.key == key and 1 or base))
			end
		end
	end
	if hv.held and hv.held.moved and p then
		-- стрелка живёт и без движения мыши: бегущие сегменты
		if cards.get(hv.held.card.def).target ~= "none" and not in_hand_zone(self, p.x, p.y) then
			update_arrow(self, hv.held.card, p.x, p.y, hv.aim_slot)
		end
	elseif hv.selected and not hv.held and p and p.live then
		-- карта выбрана, курсор над столом — та же стрелка и превью
		local card = state.cards[hv.selected]
		if card and cards.get(card.def).target ~= "none" and not in_hand_zone(self, p.x, p.y) then
			hv.aim_slot = preview_for(self, card, p.x, p.y)
			update_arrow(self, card, p.x, p.y, hv.aim_slot)
		else
			clear_arrow(hv)
			hide_preview(hv)
			hv.aim_slot = nil
		end
	elseif not hv.held then
		hv.aim_slot = nil
	end
	board_view.set_focus(self, hv.aim_slot and hv.aim_slot.key or nil)
end

return M
