-- Рука игрока: веер карт, drag и Tap-Tap, подсветка целей, превью урона, стрелка прицела.
-- Все игровые данные — из state матча; визуал хранит только состояние движения.
--
-- Ощущение от карт (game/view/motion.lua):
--   * каждая карта — пружинное «тело»: позиция, поворот, масштаб, наклон к курсору;
--   * под курсором карта поднимается, выпрямляется, наклоняется к точке курсора,
--     блик едет за курсором, рисунок смещается (параллакс), тень уходит от курсора;
--   * соседи раздвигаются, вся рука слегка поворачивается вслед за мышью и «дышит»;
--   * под пальцем карта догоняет курсор с инерцией и клонится по ходу движения;
--   * карта с целью при прицеливании уменьшается, чтобы не закрывать стол;
--   * любое действие даёт встряску: сжатие, отскок, покачивание.
local layout = require("game.view.layout")
local cards = require("game.core.cards")
local rules = require("game.core.rules")
local commands = require("game.core.commands")
local match = require("game.core.match")
local board_view = require("game.view.board_view")
local app_state = require("game.app_state")
local motion = require("game.view.motion")
local inspect_view = require("game.view.inspect_view")
local audio = require("game.platform.audio")
local i18n = require("game.platform.i18n")
local T = require("game.data.tuning")

-- просмотр: задержка курсора (мышь) и долгое нажатие (тач), с
local INSPECT_HOVER = 0.6
local INSPECT_HOLD = 0.45
local BUTTON_DEBOUNCE = 0.15

local M = {}

local C = {
	white = vmath.vector4(1, 1, 1, 1),
	grey = vmath.vector4(0.45, 0.45, 0.5, 1),
	dimmed = vmath.vector4(0.62, 0.60, 0.66, 1),
	green = vmath.vector4(0.35, 0.85, 0.45, 1),
	red = vmath.vector4(0.95, 0.30, 0.25, 1),
	yellow = vmath.vector4(1.0, 0.82, 0.25, 1),
	cream = vmath.vector4(0.98, 0.93, 0.82, 1),
	clear = vmath.vector4(0, 0, 0, 0),
}

-- настройки ощущения (в одном месте, чтобы подкручивать)
local FEEL = {
	hover_lift = 38, hover_scale = 1.13,
	select_lift = 46, select_scale = 1.10,
	mull_lift = 28,
	turn_lift = 12,
	drag_scale = 1.12, aim_scale = 0.58,
	spread = 34,          -- раздвигание соседей, px
	fan = 5,              -- поворот краёв веера, градусы
	sway_rot = 2.2,       -- поворот всей руки к курсору, градусы
	sway_tilt = 0.22,     -- наклон всей руки к курсору
	parallax = 7,         -- сдвиг рисунка при наклоне, px
	glare = 0.30,         -- яркость блика
	draw_stagger = 0.07,  -- интервал вылета новых карт из колоды, с
}

local CHIP_ICON = {
	damage = "ic_sword", shield = "ic_shield", heal = "ic_heart", poison = "ic_poison",
	atk_mod = "ic_ice", draw = "ic_draw", energy = "ic_energy", turn_bonus = "ic_star",
	next_card_bonus = "ic_fist", strike_bonus = "ic_fist", strip_shield = "ic_break", self_damage = "ic_burn",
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
	gui.set_size(n, vmath.vector3(1000, 80, 0))
	gui.set_color(n, color or C.white)
	if parent then gui.set_parent(n, parent) end
	return n
end

local function show(node, visible)
	gui.set_visible(node, visible and true or false)
end

local function chip_icon(op)
	if op.op == "damage" and (op.to == "all_enemies" or op.to == "all_enemy_heroes" or op.to == "random_enemy") then
		return "ic_aoe"
	end
	return CHIP_ICON[op.op] or "ic_star"
end

local function my_turn(self, state)
	return state and not self.input_locked and state.active == "A" and state.phase ~= "over"
end

-- Затемнение карты обновляется не только при сборке руки: энергия может прийти
-- от эффекта/пассивки в середине хода, и карта должна снова стать активной.
local function set_playable(c, playable)
	playable = playable and true or false
	if c.playable == playable then return end
	c.playable = playable
	if playable then
		gui.set_color(c.frame, C.white)
		gui.set_color(c.gem, C.white)
		gui.set_color(c.art_img, C.white)
		gui.set_color(c.name, C.cream)
		gui.set_color(c.owner, C.white)
	else
		gui.set_color(c.frame, C.dimmed)
		gui.set_color(c.gem, C.grey)
		gui.set_color(c.art_img, vmath.vector4(0.7, 0.7, 0.72, 1))
		gui.set_color(c.name, vmath.vector4(0.7, 0.68, 0.64, 1))
		gui.set_color(c.owner, vmath.vector4(0.7, 0.7, 0.72, 1))
	end
end

-- ---------------------------------------------------------------- build
local function build_card(self, hv, state, card, x, y, cw, ch)
	local def = cards.get(card.def)
	local root = new_box(hv.root, x, y, cw * 1.2, ch * 1.1, C.clear)

	-- слои снизу вверх: тень, ореол, рамка, рисунок, цена/владелец/чипы, блик
	local shadow = new_sprite(root, "ui", "card_shadow", 4, -8, cw * 1.29, ch * 1.23)
	gui.set_color(shadow, vmath.vector4(1, 1, 1, 0.45))
	local halo = new_sprite(root, "ui", "fx_halo", 0, 0, cw * 1.5, ch * 1.38)
	gui.set_color(halo, C.clear)
	local frame = new_sprite(root, "ui", "card_" .. tostring(def.category), 0, 0, cw, ch)

	-- рисунок категории + тёмный ореол под цифрой
	local art = new_box(root, 0, 0, 1, 1, C.clear)
	local category = tostring(def.category)
	local art_img = new_sprite(art, "ui", "art_" .. category, 0, 8, cw * 0.80, cw * 0.80)
	local value_shade = new_sprite(art, "ui", "fx_glow", 0, 8, cw * 0.62, cw * 0.64)
	gui.set_color(value_shade, vmath.vector4(0.03, 0.02, 0.05, 0.62))
	local value, _, base, primary_index = rules.card_display_value(state, card)
	local value_color = C.white
	if value > base then value_color = C.green elseif value < base then value_color = C.red end
	local value_text = new_text(art, 0, 8, tostring(value), 1.52, value_color)

	local cost_x, cost_y = -cw / 2 + 25, ch / 2 - 25
	local gem = new_sprite(root, "ui", "cost_gem", cost_x, cost_y, 40, 40)
	new_text(root, cost_x, cost_y, tostring(def.cost), 0.58)

	local owner_img
	if card.owner then
		local h = state.sides[card.side].heroes[card.owner]
		owner_img = h and (h.skin or h.def) or "paladin"
	else
		owner_img = card.side == "A" and "cmdr_player" or "cmdr_goblin"
	end
	new_sprite(root, "ui", "portrait_ring", cw / 2 - 27, ch / 2 - 27, 46, 46)
	local owner = new_sprite(root, "heroes", owner_img, cw / 2 - 27, ch / 2 - 27, 34, 34)

	-- вторичные эффекты: до 3 маленьких чипов под цифрой
	local chips = {}
	for i, o in ipairs(def.ops) do
		if #chips < 3 and i ~= primary_index then chips[#chips + 1] = o end
	end
	for i, o in ipairs(chips) do
		local cx = (i - (#chips + 1) / 2) * 40
		local cy = -ch / 2 + 70
		local chip_bg = new_sprite(root, "ui", "badge_round", cx, cy, 32, 32)
		gui.set_color(chip_bg, vmath.vector4(1, 1, 1, 0.9))
		new_sprite(root, "ui", chip_icon(o), cx - 6, cy, 18, 18)
		local chip_value = o.amount
		if type(chip_value) == "table" then chip_value = chip_value[card.lvl or 1] or chip_value[1] end
		if chip_value then new_text(root, cx + 7, cy, tostring(chip_value), 0.34) end
	end

	-- надпись категории на нижней плашке
	local name = new_text(root, 0, -ch / 2 + 27, string.upper(i18n.t("card_" .. category)), 0.42, C.cream)

	-- блик: мягкое пятно внутри карты (обрезано по карте), ездит за курсором
	local clip = new_box(root, 0, 0, cw - 14, ch - 14, C.white)
	gui.set_clipping_mode(clip, gui.CLIPPING_MODE_STENCIL)
	gui.set_clipping_visible(clip, false)
	local glare = new_sprite(clip, "ui", "fx_glow", 0, 0, cw * 1.25, cw * 1.25)
	gui.set_color(glare, C.clear)

	local check = new_sprite(root, "ui", "ic_check", 0, ch / 2 + 6, 40, 40)
	show(check, false)

	local playable = commands.card_playable(state, card) and true or false
	if not playable then
		gui.set_color(frame, C.dimmed)
		gui.set_color(gem, C.grey)
		gui.set_color(art_img, vmath.vector4(0.7, 0.7, 0.72, 1))
		gui.set_color(name, vmath.vector4(0.7, 0.68, 0.64, 1))
		gui.set_color(owner, vmath.vector4(0.7, 0.7, 0.72, 1))
	end

	return {
		uid = card.uid, card = card, def = def, root = root, frame = frame, shadow = shadow,
		halo = halo, art = art, glare = glare, check = check, value_text = value_text,
		art_img = art_img, name = name, owner = owner, gem = gem,
		x = x, y = y, cw = cw, ch = ch, playable = playable,
		glare_a = 0, halo_a = 0, delay = 0,
	}
end

-- Порядок отрисовки внутри hv.root: цепочка move_above с явным соседом.
-- (move_above(node, nil) не используем: узел уходит из-под родителя и переживает удаление руки.)
local function restack(hv)
	if not hv.base then return end
	local prev = hv.base
	local top = hv.drag_uid or hv.hover_uid or hv.selected
	for i = 1, #hv.order do
		local uid = hv.order[i]
		local c = hv.cards[uid]
		if c and c.root and uid ~= top then
			gui.move_above(c.root, prev)
			prev = c.root
		end
	end
	local c = top and hv.cards[top]
	if c and c.root then
		gui.move_above(c.root, prev)
		prev = c.root
	end
	-- служебные слои руки всегда поверх карт
	for _, n in ipairs(hv.overlay or {}) do
		gui.move_above(n, prev)
		prev = n
	end
end

function M.build(self, L, state)
	local bv = self.bv
	if not bv then return end
	local old = self.hv
	local old_cards = old and old.cards
	if old and old.root and old.token == bv.token then
		-- карты удаляем явно (страховка), затем корень руки
		for _, c in pairs(old.cards or {}) do
			if c.root then gui.delete_node(c.root); c.root = nil end
		end
		gui.delete_node(old.root)
		for _, n in ipairs(old.board_nodes or {}) do gui.delete_node(n) end
	end
	self.hv = nil

	local hv = {
		root = new_box(bv.root, 0, 0, 1, 1, C.clear), cards = {}, order = {}, t = old and old.t or 0,
		sway = old and old.sway or motion.preset("tilt", 0), overlay = {}, token = bv.token,
	}
	gui.set_pivot(hv.root, gui.PIVOT_SW)
	hv.base = new_box(hv.root, 0, 0, 1, 1, C.clear) -- нижний якорь порядка карт
	hv.pointer = old and old.pointer
	self.hv = hv
	self.input_locked = (state.active ~= "A") or state.phase == "over"

	local S = bv.S
	local hand = state.sides.A.hand
	local n = #hand

	if n > 0 then
		local cw, ch = S.hand.card_w, S.hand.card_h
		local step = cw * 0.72
		if n > 1 then step = math.min(step, (S.hand.span - cw) / (n - 1)) end
		if step < cw * 0.36 then step = cw * 0.36 end
		local total = cw + (n - 1) * step
		local mid = (n + 1) / 2
		local new_index = 0
		for i, uid in ipairs(hand) do
			local card = state.cards[uid]
			local x = S.hand.x - total / 2 + cw / 2 + (i - 1) * step
			local arc = (1 - math.abs(i - mid) / math.max(1, mid)) * 16
			local y = S.hand.y + arc
			local c = build_card(self, hv, state, card, x, y, cw, ch)
			c.fan = motion.fan(i, n, FEEL.fan)
			local prev = old_cards and old_cards[uid]
			if prev and prev.body then
				c.body = prev.body -- карта уже была в руке: продолжаем её движение
			else
				-- новая карта вылетает из колоды маленькой и «раскрывается»
				c.body = motion.body(S.deck.x, S.deck.y)
				motion.reset(c.body.scale, 0.3)
				c.delay = new_index * FEEL.draw_stagger
				c.arriving = true
				new_index = new_index + 1
			end
			hv.cards[uid] = c
			hv.order[i] = uid
		end
	end

	-- свечение легальных целей — в слое стола ПОД слотом (иначе тонирует весь слот)
	hv.outlines = {}
	hv.board_nodes = {}
	for _, key in ipairs({ "A0", "A1", "A2", "A3", "A4", "B0", "B1", "B2", "B3", "B4" }) do
		local u = bv.slots[key]
		if u then
			local glow = new_sprite(bv.root, "ui", "fx_halo", u.center.x, u.center.y, u.w * 1.34, u.h * 1.28)
			gui.set_color(glow, C.clear)
			gui.move_below(glow, u.group)
			hv.outlines[key] = { glow = glow }
			hv.board_nodes[#hv.board_nodes + 1] = glow
		end
	end
	local b0 = bv.slots.B0
	if b0 then
		hv.lock = new_sprite(hv.root, "ui", "lock", b0.center.x, b0.center.y + 24, 40, 40)
		show(hv.lock, false)
	end

	-- затемнение нелегальных целей при выборе карты
	hv.dims = {}
	for _, key in ipairs({ "A0", "A1", "A2", "A3", "A4", "B0", "B1", "B2", "B3", "B4" }) do
		local u = bv.slots[key]
		if u then
			local d = new_box(hv.root, u.center.x, u.center.y, u.w, u.h, vmath.vector4(0, 0, 0, 0.45))
			show(d, false)
			hv.dims[key] = d
		end
	end

	-- превью и стрелка — над картами
	hv.preview_text = new_text(hv.root, 0, 0, "", 1.1, C.white)
	show(hv.preview_text, false)
	hv.skull = new_sprite(hv.root, "ui", "skull", 0, 0, 58, 58)
	show(hv.skull, false)
	hv.arrow_layer = new_box(hv.root, 0, 0, 1, 1, C.clear)
	hv.overlay = { hv.arrow_layer, hv.preview_text, hv.skull }
	restack(hv)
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
	for _, o in pairs(hv.outlines or {}) do gui.set_color(o.glow, C.clear) end
	for _, n in pairs(hv.dims or {}) do show(n, false) end
	if hv.lock then show(hv.lock, false) end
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
			if hv.outlines and hv.outlines[key] then hv.legal[key] = true end
		end
		if def.target == "enemy" and not hv.legal.B0 and rules.has_taunt(state, "B") and hv.lock then
			show(hv.lock, true)
			gui.set_scale(hv.lock, vmath.vector3(1.4, 1.4, 1))
			gui.animate(hv.lock, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.3)
		end
	end
	for key, n in pairs(hv.dims or {}) do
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

	local hx = u.center.x + u.w / 2 - 26
	local hy = u.center.y - u.h / 2 + 28
	if kind == "damage" and p.lethal then
		show(hv.preview_text, false)
		show(hv.skull, true)
		gui.set_position(hv.skull, vmath.vector3(u.center.x, u.center.y + u.h / 2 + 4, 0))
		gui.set_scale(hv.skull, vmath.vector3(0.3, 0.3, 1))
		gui.animate(hv.skull, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.28)
		return u
	end
	show(hv.skull, false)
	if not amount then show(hv.preview_text, false); return u end
	local prefix = kind == "damage" and "-" or "+"
	show(hv.preview_text, true)
	gui.set_position(hv.preview_text, vmath.vector3(hx, hy + 44, 0))
	gui.set_text(hv.preview_text, prefix .. tostring(amount))
	gui.set_color(hv.preview_text, kind == "damage" and C.red or (kind == "heal" and C.green or vmath.vector4(0.5, 0.75, 1, 1)))
	gui.set_scale(hv.preview_text, vmath.vector3(0.5, 0.5, 1))
	gui.animate(hv.preview_text, "scale", vmath.vector3(1.1, 1.1, 1), gui.EASING_OUTBACK, 0.22)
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
			n = new_sprite(hv.arrow_layer, "ui", "arrow_seg", 0, 0, 34, 34)
			hv.arrow.segs[i] = n
		end
		local t = (i - 1 + phase) / want
		local u = 1 - t
		local px = u * u * sx + 2 * u * t * cx + t * t * ex
		local py = u * u * sy + 2 * u * t * cy + t * t * ey
		local tx = 2 * u * (cx - sx) + 2 * t * (ex - cx)
		local ty = 2 * u * (cy - sy) + 2 * t * (ey - cy)
		gui.set_position(n, vmath.vector3(px, py, 0))
		gui.set_rotation(n, vmath.vector3(0, 0, math.deg(math.atan2(ty, tx))))
		local s = 0.7 + 0.5 * t
		gui.set_scale(n, vmath.vector3(s, s, 1))
	end
	if not hv.arrow.head then
		hv.arrow.head = new_sprite(hv.arrow_layer, "ui", "arrow_head", 0, 0, 52, 52)
	end
	local htx, hty = 2 * (ex - cx), 2 * (ey - cy)
	gui.set_position(hv.arrow.head, vmath.vector3(ex, ey, 0))
	gui.set_rotation(hv.arrow.head, vmath.vector3(0, 0, math.deg(math.atan2(hty, htx))))
	local pulse = snap and (1.15 + 0.12 * math.sin((hv.t or 0) * 14)) or 1
	gui.set_scale(hv.arrow.head, vmath.vector3(pulse, pulse, 1))
end

-- ---------------------------------------------------------------- selection
function M.refresh(self)
	local hv = self.hv
	if not hv then return end
	for uid, c in pairs(hv.cards) do
		if c.check then show(c.check, hv.mode == "mulligan" and hv.mulligan and hv.mulligan[uid] or false) end
	end
end

local function juice(c, s, r, sign)
	if c and c.body then motion.juice(c.body, s, r, sign) end
end

local function select_card(self, c)
	local hv = self.hv
	hv.selected = c.uid
	hv.mode = nil
	hv.mulligan = nil
	juice(c, 0.06, 3, (hv.pointer and hv.pointer.x or c.x) < c.x and -1 or 1)
	audio.play("pick")
	if c.card.owner then
		board_view.raise_slot(self, "A" .. tostring(c.card.owner), 20)
	else
		board_view.kick_slot(self, "A0")
	end
	show_targets(self, c.card)
	restack(hv)
	M.refresh(self)
end

local function cancel(self)
	local hv = self.hv
	if not hv then return end
	clear_arrow(hv)
	hide_preview(hv)
	hide_targets(hv)
	if hv.held and hv.held.card.owner then
		board_view.raise_slot(self, "A" .. tostring(hv.held.card.owner), 0)
	elseif hv.selected then
		local c = hv.cards[hv.selected]
		if c and c.card.owner then board_view.raise_slot(self, "A" .. tostring(c.card.owner), 0) end
	end
	if hv.drag_uid then
		local c = hv.cards[hv.drag_uid]
		if c then motion.set_mode(c.body, false) end
	end
	hv.held = nil
	hv.drag_uid = nil
	hv.selected = nil
	hv.mode = nil
	hv.mulligan = nil
	restack(hv)
	M.refresh(self)
end

-- ---------------------------------------------------------------- commands
function M.update_buttons(self)
	local bv = self.bv
	local state = app_state.match
	if not bv or not state then return end
	local can_act = state.active == "A" and state.phase ~= "over" and not self.input_locked
	local side = state.sides.A
	local mull_ok = can_act and not side.mulligan_used and side.cards_played == 0
		and side.energy >= T.mulligan_cost
	if self.hv and self.hv.mode == "mulligan" then mull_ok = can_act end
	local any_play = can_act and #match.legal_plays(state) > 0
	board_view.set_buttons(self, { end_turn = can_act, mulligan = mull_ok, hint_end = can_act and not any_play })
end

local function after_command(self, events)
	if self.on_events then
		self.on_events(events)
		return
	end
	board_view.sync(self, app_state.match)
	M.build(self, self.bv.L, app_state.match)
	M.update_buttons(self)
end

function M.end_turn(self)
	local state = app_state.match
	if not state or self.input_locked or state.active ~= "A" or state.phase == "over" then return false end
	local ok, events = match.apply(state, { t = "END_TURN", side = "A" })
	if not ok then return false end
	board_view.kick_button(self, "end_turn")
	audio.play("click")
	inspect_view.hide(self)
	cancel(self)
	after_command(self, events)
	return true, events
end

function M.play_card(self, card_uid, target)
	local state = app_state.match
	if not state or self.input_locked or state.active ~= "A" then return false end
	local card = state.cards[card_uid]
	if not card then return false end
	local def = cards.get(card.def)
	if def.target == "none" then target = nil end
	if def.target ~= "none" and not target then return false end
	if target and not rules.is_legal_target(state, card, target) then return false end

	local ok, events = match.apply(state, { t = "PLAY_CARD", side = "A", card_uid = card_uid, target = target })
	if not ok then return false end
	-- сыгранная карта улетает к владельцу и тает (узел живёт до перестройки руки)
	local hv = self.hv
	local c = hv and hv.cards[card_uid]
	if c then
		local key = card.owner and ("A" .. tostring(card.owner)) or "A0"
		local u = self.bv.slots[key]
		c.playing = { x = u and u.center.x or c.x, y = u and u.center.y or c.y, t = 0 }
		motion.set_mode(c.body, true)
		juice(c, -0.08, 0)
	end
	audio.play("play")
	audio.reset_ladder()
	inspect_view.hide(self)
	cancel(self)
	after_command(self, events)
	return true, events
end

local function toggle_mulligan(self)
	local hv = self.hv
	local state = app_state.match
	if not state then return end
	board_view.kick_button(self, "mulligan")
	audio.play("click")
	if hv.mode ~= "mulligan" then
		local side = state.sides.A
		if side.mulligan_used or side.cards_played > 0 or side.energy < T.mulligan_cost then return end
		cancel(self)
		hv.mode = "mulligan"
		hv.mulligan = {}
		M.refresh(self)
		return
	end
	local uids = {}
	for uid in pairs(hv.mulligan) do uids[#uids + 1] = uid end
	table.sort(uids)
	if #uids == 0 then
		hv.mode = nil
		hv.mulligan = nil
		M.refresh(self)
		return
	end
	local ok, events = match.apply(state, { t = "MULLIGAN", side = "A", hand_uids = uids })
	if ok then
		-- уходящие карты ныряют обратно в колоду
		local S = self.bv.S
		for _, uid in ipairs(uids) do
			local c = hv.cards[uid]
			if c then c.playing = { x = S.deck.x, y = S.deck.y, t = 0 } end
		end
		hv.mode = nil
		hv.mulligan = nil
		after_command(self, events)
	end
end

local function toggle_mulligan_pick(self, card)
	local hv = self.hv
	local uids = hv.mulligan
	local c = hv.cards[card.uid]
	if uids[card.uid] then
		uids[card.uid] = nil
		juice(c, 0.04, 2)
		audio.play("place")
	else
		local count = 0
		for _ in pairs(uids) do count = count + 1 end
		if count >= T.mulligan_max then juice(c, 0.02, 6, 1); audio.play("deny"); return end
		uids[card.uid] = true
		juice(c, 0.07, 3)
		audio.play("pick")
	end
	M.refresh(self)
end

-- ---------------------------------------------------------------- input
local function in_hand_zone(self, vx, vy)
	local S = self.bv.S
	return vy < S.hand.y + S.hand.card_h / 2 + 8
end

local function card_under(hv, vx, vy)
	-- текущая карта под курсором — с запасом (гистерезис), иначе мерцает на стыках
	local cur = hv.hover_uid and hv.cards[hv.hover_uid]
	if cur and cur.root and not cur.playing then
		local x, y = motion.pose(cur.body)
		if math.abs(vx - x) <= cur.cw * 0.58 and math.abs(vy - y) <= cur.ch * 0.6 then return cur end
	end
	for i = #hv.order, 1, -1 do
		local c = hv.cards[hv.order[i]]
		if c and c.root and not c.playing then
			local x = c.body.x.x
			local y = c.y
			if math.abs(vx - x) <= c.cw * 0.5 and vy >= y - c.ch * 0.5 and vy <= y + c.ch * 0.5 + FEEL.hover_lift then
				return c
			end
		end
	end
	return nil
end

function M.on_input(self, action_id, action)
	local hv = self.hv
	local bv = self.bv
	local state = app_state.match
	if not hv or not bv or not state then return false end
	if action_id == hash("key_space") then
		if action.pressed and not self.input_locked and state.active == "A" and state.phase ~= "over" then
			M.end_turn(self)
			return true
		end
		return false
	end
	if not (action.pressed or action.released or action.x) then return false end

	local L = bv.L
	local sx = action.screen_x or action.x or 0
	local sy = action.screen_y or action.y or 0
	local vx, vy = layout.to_virtual(L, sx, sy)
	local p = hv.pointer or {}
	p.x, p.y = vx, vy
	if action.pressed then p.down = true; p.live = true
	elseif action.released then p.down = false; p.live = false
	elseif action_id == nil then p.live = true end
	hv.pointer = p

	local can_act = my_turn(self, state)

	if action.pressed then
		-- долгое нажатие на карту или героя откроет просмотр (работает и в ход врага)
		local pc = card_under(hv, vx, vy)
		local pu = (not pc) and board_view.slot_at(self, vx, vy) or nil
		hv.press = { t = hv.t or 0, x = vx, y = vy, uid = pc and pc.uid, slot = pu and pu.key }
		inspect_view.hide(self)
		if not can_act then return true end

		-- защита от двойного нажатия кнопок
		local function debounced()
			if hv.btn_t and (hv.t or 0) - hv.btn_t < BUTTON_DEBOUNCE then return true end
			hv.btn_t = hv.t or 0
			return false
		end
		if board_view.button_hit(self, "end_turn", action.x, action.y) then
			if not debounced() then M.end_turn(self) end
			return true
		end
		if board_view.button_hit(self, "mulligan", action.x, action.y) then
			if not debounced() then toggle_mulligan(self) end
			return true
		end

		local hit = card_under(hv, vx, vy)
		if hit then
			if hv.mode == "mulligan" then
				toggle_mulligan_pick(self, hit.card)
				return true
			end
			if hv.selected == hit.uid then
				if hit.def.target == "none" then
					M.play_card(self, hit.uid, nil)
					return true
				end
				return true
			end
			if not commands.card_playable(state, hit.card) then
				juice(hit, 0.02, 7, 1) -- «нельзя»: покачивание
				audio.play("deny")
				return true
			end
			if hv.selected and hv.selected ~= hit.uid then cancel(self) end
			local x, y = motion.pose(hit.body)
			hv.held = { card = hit.card, uid = hit.uid, start_x = vx, start_y = vy, moved = false,
				gx = x - vx, gy = y - vy }
			select_card(self, hit)
			return true
		end

		if hv.selected then
			local card = state.cards[hv.selected]
			local u = board_view.slot_at(self, vx, vy)
			if card and u and rules.is_legal_target(state, card, { side = u.side, slot = u.index }) then
				M.play_card(self, card.uid, { side = u.side, slot = u.index })
				return true
			end
			cancel(self)
			return true
		end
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

		if inspected and not held.moved then
			-- это был просмотр (долгое нажатие), а не выбор карты
			cancel(self)
			return true
		end

		if held.moved then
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
				cancel(self)
				juice(c, 0.03, 5, (c and c.body.vx or 0) > 0 and -1 or 1) -- вернулась в руку с покачиванием
				audio.play("place")
			end
		else
			-- короткий тап: карта выбрана, ждём тап по цели
			clear_arrow(hv)
			hide_preview(hv)
			if not card.owner then board_view.raise_slot(self, "A0", 0) end
			hv.held = nil
			M.refresh(self)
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
	if held then
		local dx, dy = vx - held.start_x, vy - held.start_y
		if not held.moved and (dx * dx + dy * dy) > 144 then
			held.moved = true
			hv.drag_uid = held.uid
			local c = hv.cards[held.uid]
			if c then motion.set_mode(c.body, true) end
			restack(hv)
		end
		if held.moved then
			local def = cards.get(held.card.def)
			if def.target ~= "none" and not in_hand_zone(self, vx, vy) then
				local u = preview_for(self, held.card, vx, vy)
				update_arrow(self, held.card, vx, vy, u)
				hv.aim_slot = u
			else
				clear_arrow(hv)
				hide_preview(hv)
				hv.aim_slot = nil
			end
		end
		return true
	end
	return false
end

-- ---------------------------------------------------------------- update
local function hover_target(hv, c, p, t)
	local x, y = motion.pose(c.body)
	t.tilt_x = motion.clamp((p.x - x) / (c.cw * 0.5), -1, 1)
	t.tilt_y = motion.clamp((p.y - y) / (c.ch * 0.5), -1, 1)
end

function M.update(self, dt)
	local hv = self.hv
	if not hv then return end
	local bv = self.bv
	local state = app_state.match
	hv.t = (hv.t or 0) + dt
	local p = hv.pointer
	local turn = my_turn(self, state)
	local dragging = hv.drag_uid

	-- карта под курсором (на тач-устройствах — только пока палец на экране)
	local hover = nil
	if p and p.live and not dragging and not self.input_locked then
		local c = card_under(hv, p.x, p.y)
		hover = c and c.uid
	end
	if hover ~= hv.hover_uid then
		local c = hover and hv.cards[hover]
		if c then
			juice(c, 0.035, 2.5, (p.x < c.body.x.x) and 1 or -1)
			if not (p and p.down) then audio.play("hover", { gain = 0.7 }) end
		end
		hv.hover_uid = hover
		restack(hv)
	end

	-- просмотр: долгое нажатие (тач/мышь) или задержка курсора (мышь) над картой/героем
	if state and bv then
		local want = nil
		local press = hv.press
		if press and p and p.down and (hv.t - press.t) > INSPECT_HOLD and not (hv.held and hv.held.moved) then
			want = press.uid and ("card" .. press.uid) or (press.slot and ("unit" .. press.slot))
		elseif p and p.live and not p.down and not dragging and not hv.selected and not hv.aiming then
			local key = hover and ("card" .. hover) or nil
			if not key then
				local u = board_view.slot_at(self, p.x, p.y)
				if u and u.index > 0 then
					local h = state.sides[u.side].heroes[u.index]
					if h and h.alive then key = "unit" .. u.key end
				end
			end
			if key ~= hv.look_key or math.abs(p.x - (hv.look_x or 0)) > 8 or math.abs(p.y - (hv.look_y or 0)) > 8 then
				hv.look_key, hv.look_t, hv.look_x, hv.look_y = key, 0, p.x, p.y
			else
				hv.look_t = (hv.look_t or 0) + dt
			end
			if key and hv.look_t > INSPECT_HOVER then want = key end
		end
		if want then
			if want:sub(1, 4) == "card" then
				local uid = tonumber(want:sub(5))
				local c = hv.cards[uid]
				if c and state.cards[uid] then
					local v = rules.card_display_value(state, state.cards[uid])
					inspect_view.show_card(self, state, state.cards[uid], v, c.y)
				end
			else
				local key = want:sub(5)
				local u = bv.slots[key]
				if u and u.index > 0 then inspect_view.show_unit(self, state, u.side, u.index, u.center.y) end
			end
		elseif self.iv and not (press and p and p.down) then
			inspect_view.hide(self)
		end
	end
	local hover_i = nil
	for i = 1, #hv.order do if hv.order[i] == hover then hover_i = i end end

	-- вся рука слегка следит за курсором
	local sway_target = 0
	if p and bv and p.live and not dragging then
		local S = bv.S
		if p.y < S.hand.y + S.hand.card_h * 1.6 then
			sway_target = motion.clamp((p.x - S.hand.x) / (S.hand.span * 0.6), -1, 1)
		end
	end
	local sway = motion.step(hv.sway, sway_target, dt)

	for i = 1, #hv.order do
		local uid = hv.order[i]
		local c = hv.cards[uid]
		if c and c.root then
			if state and not c.playing then
				local can_play = commands.card_playable(state, c.card)
				set_playable(c, can_play)
			end
			local b = c.body
			local t = { x = c.x, y = c.y, rot = c.fan, scale = 1, lift = 0, tilt_x = sway * FEEL.sway_tilt, tilt_y = 0 }
			local by, br = motion.breath(hv.t, c.x)
			t.y = t.y + by
			t.rot = t.rot + br - sway * FEEL.sway_rot
			if turn then t.lift = FEEL.turn_lift end
			if hover_i and i ~= hover_i then
				local d = i - hover_i
				t.x = t.x + (d < 0 and -1 or 1) * FEEL.spread / math.max(1, math.abs(d)) ^ 0.7
			end

			local glare_target, halo_target, halo_col = 0, 0, C.green
			if c.delay > 0 then
				c.delay = c.delay - dt
				t.x, t.y, t.scale, t.lift = bv.S.deck.x, bv.S.deck.y, 0.3, 0
			elseif c.arriving then
				c.arriving = false
				juice(c, 0.05, 4, (c.x < bv.S.deck.x) and 1 or -1)
			end

			if c.playing then
				local pl = c.playing
				pl.t = pl.t + dt
				t.x, t.y, t.rot, t.lift, t.lean = pl.x, pl.y, 0, 0, false
				t.scale = math.max(0.05, 0.9 - pl.t * 3.2)
				gui.set_color(c.frame, vmath.vector4(1, 1, 1, math.max(0, 1 - pl.t * 3)))
				if pl.t > 0.35 then gui.set_enabled(c.root, false) end
			elseif dragging == uid then
				local aim = cards.get(c.card.def).target ~= "none" and p and not in_hand_zone(self, p.x, p.y)
				t.x, t.y = p.x + (hv.held and hv.held.gx or 0), p.y + (hv.held and hv.held.gy or 0)
				t.rot, t.lift = 0, 0
				t.scale = aim and FEEL.aim_scale or FEEL.drag_scale
				if aim then
					-- прицел: карта ждёт над рукой и чуть тянется к курсору — стол и цель открыты
					t.x = c.x + (p.x - c.x) * 0.35
					t.y = bv.S.hand.y + bv.S.hand.card_h * 0.72
				end
				t.tilt_x = motion.clamp(b.vx / 1400, -1, 1)
				t.tilt_y = 0
				glare_target = 0.18
				halo_target, halo_col = 0.7, C.yellow
			elseif hover == uid then
				t.rot = 0
				t.lift = FEEL.hover_lift
				t.scale = c.playable and FEEL.hover_scale or 1.05
				hover_target(hv, c, p, t)
				glare_target = FEEL.glare
				if c.playable and turn then halo_target, halo_col = 0.55, C.green end
			elseif hv.selected == uid then
				t.rot = 0
				t.lift = FEEL.select_lift
				t.scale = FEEL.select_scale
				t.tilt_x = 0.25 * math.sin(hv.t * 3.1)
				t.tilt_y = 0.2 * math.sin(hv.t * 2.3)
				glare_target = 0.16
				halo_target, halo_col = 0.6 + 0.25 * math.sin(hv.t * 6), C.yellow
			elseif hv.mode == "mulligan" and hv.mulligan and hv.mulligan[uid] then
				t.lift = FEEL.mull_lift
				halo_target, halo_col = 0.5, C.white
			elseif turn and c.playable then
				halo_target = 0.16 + 0.08 * math.sin(hv.t * 2.4 + c.x * 0.01)
			end
			if not turn and not c.playing then t.scale = t.scale * 0.97 end

			motion.update(b, t, dt)
			local x, y, rot, sx, sy, tx, ty, lift = motion.pose(b)
			gui.set_position(c.root, vmath.vector3(x, y, 0))
			gui.set_rotation(c.root, vmath.vector3(0, 0, rot))
			gui.set_scale(c.root, vmath.vector3(sx, sy, 1))

			-- тень уходит от курсора и расплывается с высотой
			local h = math.max(0, lift)
			gui.set_position(c.shadow, vmath.vector3(4 - tx * 10, -8 - h * 0.32 - ty * 6, 0))
			local ss = 1 + h * 0.0025
			gui.set_scale(c.shadow, vmath.vector3(ss, ss, 1))
			gui.set_color(c.shadow, vmath.vector4(1, 1, 1, motion.clamp(0.42 - h * 0.003, 0.22, 0.5)))
			-- рисунок «приподнят» над рамкой: смещается к курсору
			gui.set_position(c.art, vmath.vector3(tx * FEEL.parallax, ty * FEEL.parallax, 0))
			-- блик
			c.glare_a = c.glare_a + (glare_target - c.glare_a) * math.min(1, dt * 10)
			gui.set_position(c.glare, vmath.vector3(tx * c.cw * 0.42, ty * c.ch * 0.42, 0))
			gui.set_color(c.glare, vmath.vector4(1, 1, 1, c.glare_a))
			-- ореол
			c.halo_a = c.halo_a + (halo_target - c.halo_a) * math.min(1, dt * 8)
			gui.set_color(c.halo, vmath.vector4(halo_col.x, halo_col.y, halo_col.z, c.halo_a))
		end
	end

	-- подсветка легальных целей: мягкое пульсирующее свечение, у цели под стрелкой — ярче
	if hv.aiming and hv.legal then
		hv.aim_t = (hv.aim_t or 0) + dt
		local base = 0.35 + 0.2 * math.sin(hv.t * 5)
		for key, o in pairs(hv.outlines or {}) do
			if hv.legal[key] then
				local col = key:sub(1, 1) == "A" and C.green or C.yellow
				local a = base * math.min(1, hv.aim_t * 5)
				if hv.aim_slot and hv.aim_slot.key == key then a = 0.95 end
				gui.set_color(o.glow, vmath.vector4(col.x, col.y, col.z, a))
			end
		end
	end
	if hv.held and hv.held.moved and p then
		-- стрелка «живёт» и без движения мыши: бегущие сегменты
		local def = cards.get(hv.held.card.def)
		if def.target ~= "none" and not in_hand_zone(self, p.x, p.y) then
			update_arrow(self, hv.held.card, p.x, p.y, hv.aim_slot)
		end
	elseif hv.selected and not hv.held and p and p.live and state then
		-- Tap-Tap: карта выбрана, курсор над столом — та же стрелка и превью
		local card = state.cards[hv.selected]
		local def = card and cards.get(card.def)
		if def and def.target ~= "none" and not in_hand_zone(self, p.x, p.y) then
			hv.aim_slot = preview_for(self, card, p.x, p.y)
			update_arrow(self, card, p.x, p.y, hv.aim_slot)
		else
			if hv.arrow then clear_arrow(hv) end
			hide_preview(hv)
			hv.aim_slot = nil
		end
	elseif not hv.held then
		hv.aim_slot = nil
	end
	board_view.set_focus(self, hv.aim_slot and hv.aim_slot.key or nil)
end

return M
