-- Рука игрока: веер карт, drag и Tap-Tap, подсветка целей, превью урона, стрелка прицела.
-- Все данные — из state матча; визуал не хранит игровых значений.
local layout = require("game.view.layout")
local cards = require("game.core.cards")
local rules = require("game.core.rules")
local commands = require("game.core.commands")
local match = require("game.core.match")
local i18n = require("game.platform.i18n")
local board_view = require("game.view.board_view")
local app_state = require("game.app_state")
local T = require("game.data.tuning")

local M = {}

local C = {
	white = vmath.vector4(1, 1, 1, 1),
	grey = vmath.vector4(0.45, 0.45, 0.5, 1),
	green = vmath.vector4(0.35, 0.85, 0.45, 1),
	red = vmath.vector4(0.95, 0.30, 0.25, 1),
	yellow = vmath.vector4(1.0, 0.82, 0.25, 1),
	dark = vmath.vector4(0.07, 0.06, 0.10, 0.92),
	clear = vmath.vector4(0, 0, 0, 0),
}

local CHIP_ICON = {
	damage = "ic_sword",
	shield = "ic_shield",
	heal = "ic_heart",
	poison = "ic_poison",
	atk_mod = "ic_ice",
	draw = "ic_draw",
	energy = "ic_energy",
	turn_bonus = "ic_star",
	next_card_bonus = "ic_fist",
	strike_bonus = "ic_fist",
	strip_shield = "ic_break",
	self_damage = "ic_burn",
}

local SPELL_ICON = {
	lightning = "ic_energy",
	aegis = "ic_shield",
	battle_cry = "ic_fist",
	meteor = "ic_fire",
	light_of_life = "ic_heart",
	shield_break = "ic_break",
	mana_surge = "ic_energy",
}

local CATEGORY_ICON = { strike = "ic_sword", magic = "ic_fire", support = "ic_heart", spell = "ic_star" }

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

local function new_panel(parent, x, y, w, h, color)
	local n = new_sprite(parent, "ui", "panel", x, y, w, h)
	gui.set_slice9(n, vmath.vector4(16, 16, 16, 16))
	gui.set_color(n, color or C.dark)
	return n
end

local function show(node, visible)
	gui.set_visible(node, visible and true or false)
end

local function main_icon(def)
	if def.owner_kind == "commander" then
		return SPELL_ICON[def.id] or "ic_star"
	end
	return CATEGORY_ICON[def.category] or "ic_star"
end

local function chip_icon(op)
	if op.op == "damage" and (op.to == "all_enemies" or op.to == "all_enemy_heroes" or op.to == "random_enemy") then
		return "ic_aoe"
	end
	return CHIP_ICON[op.op] or "ic_star"
end

-- ---------------------------------------------------------------- build
local function build_card(self, hv, state, card, x, y, cw, ch)
	local def = cards.get(card.def)
	local root = new_box(hv.root, x, y, cw * 1.2, ch * 1.1, C.clear)
	local frame = new_sprite(root, "ui", "card_" .. tostring(def.category), 0, 0, cw, ch)

	local playable = commands.card_playable(state, card) and true or false
	if not playable then
		gui.set_color(frame, vmath.vector4(0.75, 0.75, 0.75, 1))
	end

	local cost_x, cost_y = -cw / 2 + 28, ch / 2 - 28
	local gem = new_sprite(root, "ui", "cost_gem", cost_x, cost_y, 34, 34)
	if not playable then gui.set_color(gem, C.grey) end
	new_text(root, cost_x, cost_y, tostring(def.cost), 0.56)

	local owner_img
	if card.owner then
		local h = state.sides[card.side].heroes[card.owner]
		owner_img = h and (h.skin or h.def) or "paladin"
	else
		owner_img = card.side == "A" and "cmdr_player" or "cmdr_goblin"
	end
	new_sprite(root, "heroes", owner_img, cw / 2 - 30, ch / 2 - 30, 40, 40)

	local value, op, base, primary_index = rules.card_display_value(state, card)

	local icon = new_sprite(root, "ui", main_icon(def), 0, 20, 88, 88)
	gui.set_color(icon, vmath.vector4(1, 1, 1, 0.92))
	new_panel(root, 0, 14, 58, 52, vmath.vector4(0.06, 0.05, 0.09, 0.62))
	local value_color = C.white
	if value > base then value_color = C.green elseif value < base then value_color = C.red end
	new_text(root, 0, 14, tostring(value), 1.25, value_color)

	-- Вторичные эффекты: до 3 чипов.
	local chip_index = 0
	for i, o in ipairs(def.ops) do
		if chip_index < 3 and i ~= primary_index then
			local cx = -cw / 2 + 38 + chip_index * 52
			local cy = -ch / 2 + 38
			new_panel(root, cx, cy, 46, 32, C.dark)
			new_sprite(root, "ui", chip_icon(o), cx - 10, cy, 24, 24)
			local chip_value = o.amount
			if type(chip_value) == "table" then chip_value = chip_value[card.lvl or 1] or chip_value[1] end
			if chip_value then new_text(root, cx + 12, cy, tostring(chip_value), 0.42) end
			chip_index = chip_index + 1
		end
	end

	local check = new_sprite(root, "ui", "ic_check", cw / 2 - 22, ch / 2 - 16, 34, 34)
	show(check, false)
	local marks = {}
	for _, m in ipairs({
		{ 0, ch / 2 + 3, cw + 12, 5 },
		{ 0, -ch / 2 - 3, cw + 12, 5 },
		{ -cw / 2 - 3, 0, 5, ch + 12 },
		{ cw / 2 + 3, 0, 5, ch + 12 },
	}) do
		local n = new_box(root, m[1], m[2], m[3], m[4], C.green)
		show(n, false)
		marks[#marks + 1] = n
	end

	return {
		uid = card.uid, card = card, def = def, root = root, frame = frame,
		check = check, marks = marks, x = x, y = y, cw = cw, ch = ch,
		visual_x = x, visual_y = y,
	}
end

function M.build(self, L, state)
	local bv = self.bv
	if not bv then return end
	local old = self.hv
	if old and old.root then gui.delete_node(old.root) end
	self.hv = nil

	local hv = { root = new_box(bv.root, 0, 0, 1, 1, C.clear), cards = {}, order = {}, t = 0 }
	hv.root = hv.root
	gui.set_pivot(hv.root, gui.PIVOT_SW)
	self.hv = hv
	self.input_locked = (state.active ~= "A") or state.phase == "over"

	local S = bv.S
	local hand = state.sides.A.hand
	local n = #hand
	if n == 0 then return end

	local cw, ch = S.hand.card_w, S.hand.card_h
	local step = cw * 0.72
	if n > 1 then step = math.min(step, (S.hand.span - cw) / (n - 1)) end
	if step < cw * 0.36 then step = cw * 0.36 end
	local total = cw + (n - 1) * step
	local mid = (n + 1) / 2

	for i, uid in ipairs(hand) do
		local card = state.cards[uid]
		local x = S.hand.x - total / 2 + cw / 2 + (i - 1) * step
		local arc = (1 - math.abs(i - mid) / math.max(1, mid)) * 16
		local y = S.hand.y + arc
		local c = build_card(self, hv, state, card, x, y, cw, ch)
		hv.cards[uid] = c
		hv.order[i] = uid
	end

	-- Контуры целей (скрыты) и замок на Командире за Танком.
	hv.outlines = {}
	for _, key in ipairs({ "A0", "A1", "A2", "A3", "A4", "B0", "B1", "B2", "B3", "B4" }) do
		local u = bv.slots[key]
		if u then
			local w, h, t = u.w + 12, u.h + 12, 5
			local group = new_box(hv.root, u.center.x, u.center.y, 1, 1, C.clear)
			local bars = {}
			for _, m in ipairs({
				{ 0, h / 2, w, t }, { 0, -h / 2, w, t },
				{ -w / 2, 0, t, h }, { w / 2, 0, t, h },
			}) do
				local n = new_box(group, m[1], m[2], m[3], m[4], C.yellow)
				show(n, false)
				bars[#bars + 1] = n
			end
			hv.outlines[key] = { group = group, bars = bars }
		end
	end
	local b0 = bv.slots.B0
	if b0 then
		hv.lock = new_sprite(hv.root, "ui", "lock", b0.center.x, b0.center.y + 24, 34, 34)
		show(hv.lock, false)
	end

	-- Затемнение нелегальных целей при выборе карты (T12).
	hv.dims = {}
	for _, key in ipairs({ "A0", "A1", "A2", "A3", "A4", "B0", "B1", "B2", "B3", "B4" }) do
		local u = bv.slots[key]
		if u then
			local n = new_box(hv.root, u.center.x, u.center.y, u.w, u.h, vmath.vector4(0, 0, 0, 0.45))
			show(n, false)
			hv.dims[key] = n
		end
	end

	hv.preview_text = new_text(hv.root, 0, 0, "", 1.0, C.white)
	show(hv.preview_text, false)
	hv.skull = new_sprite(hv.root, "ui", "skull", 0, 0, 52, 52)
	show(hv.skull, false)
end

-- ---------------------------------------------------------------- card feedback
local function card_playable_now(state, card)
	return commands.card_playable(state, card) and true or false
end

local function shake_card(c)
	local root = c.root
	local x = c.x
	gui.animate(root, "position.x", x + 9, gui.EASING_OUTQUAD, 0.06, 0, function()
		gui.animate(root, "position.x", x, gui.EASING_INQUAD, 0.08, 0)
	end)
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
end

local function hide_targets(hv)
	for _, o in pairs(hv.outlines or {}) do
		for _, n in ipairs(o.bars) do show(n, false) end
	end
	for _, n in pairs(hv.dims or {}) do show(n, false) end
	if hv.lock then show(hv.lock, false) end
	hv.aiming = false
	hv.legal = nil
end

local function show_outline(o, visible, color)
	for _, n in ipairs(o.bars) do
		show(n, visible)
		if visible and color then gui.set_color(n, color) end
	end
end

local function clear_interaction(self)
	local hv = self.hv
	if not hv then return end
	clear_arrow(hv)
	hide_preview(hv)
	hide_targets(hv)
	if hv.held then
		local key = "A" .. tostring(hv.held.card.owner or 0)
		board_view.raise_slot(self, key, 0)
	end
	hv.held = nil
	hv.selected = nil
	hv.mulligan = nil
	hv.mode = nil
	M.refresh(self)
end

local function show_targets(self, card)
	local hv = self.hv
	local state = app_state.match
	local def = cards.get(card.def)
	hv.legal = {}
	for _, o in pairs(hv.outlines or {}) do show_outline(o, false) end
	if def.target ~= "none" then
		for _, ref in ipairs(rules.legal_targets(state, card) or {}) do
			local key = target_key(ref)
			local o = hv.outlines and hv.outlines[key]
			if o then
				show_outline(o, true, ref.side == "A" and C.green or C.yellow)
				hv.legal[key] = true
			end
		end
		if def.target == "enemy" and not hv.legal.B0 and rules.has_taunt(state, "B") and hv.lock then
			show(hv.lock, true)
		end
	end
	for key, n in pairs(hv.dims or {}) do
		show(n, def.target ~= "none" and not hv.legal[key])
	end
	hv.aiming = true
end

local function preview_for(self, card, vx, vy)
	local hv = self.hv
	local state = app_state.match
	local u = board_view.slot_at(self, vx, vy)
	if not u or not hv.legal or not hv.legal[u.key] then
		hide_preview(hv)
		return
	end
	local cmd = { t = "PLAY_CARD", side = "A", card_uid = card.uid, target = { side = u.side, slot = u.index } }
	local p = match.preview(state, cmd)
	if not p then hide_preview(hv); return end

	local amount, kind = nil, nil
	for _, e in ipairs(p.events or {}) do
		local ref = e.target
		if ref and ref.side == u.side and ref.slot == u.index then
			if e.e == "DAMAGE" then amount, kind = e.amount, "damage"; break end
			if e.e == "HEAL" then amount, kind = e.amount, "heal"; break end
			if e.e == "SHIELD" then amount, kind = e.amount, "shield"; break end
		end
	end

	local hx = u.center.x + u.w / 2 - 26
	local hy = u.center.y - u.h / 2 + 28
	if kind == "damage" and p.lethal then
		show(hv.preview_text, false)
		show(hv.skull, true)
		gui.set_position(hv.skull, vmath.vector3(hx, hy + 6, 0))
		return
	end
	show(hv.skull, false)
	if not amount then hide_preview(hv); return end
	local prefix = kind == "damage" and "-" or "+"
	show(hv.preview_text, true)
	gui.set_position(hv.preview_text, vmath.vector3(hx, hy + 40, 0))
	gui.set_text(hv.preview_text, prefix .. tostring(amount))
	gui.set_color(hv.preview_text, kind == "damage" and C.red or C.green)
end

local function source_point(self, card)
	local bv = self.bv
	local key = card.owner and ("A" .. tostring(card.owner)) or "A0"
	local u = bv.slots[key]
	if not u then return 0, 0 end
	return u.center.x, u.center.y + (card.owner and 20 or 0)
end

local function update_arrow(self, card, vx, vy)
	local hv = self.hv
	local sx, sy = source_point(self, card)
	local dx, dy = vx - sx, vy - sy
	local dist = math.sqrt(dx * dx + dy * dy)
	if dist < 8 then clear_arrow(hv); return end
	local angle = math.atan2(dy, dx)
	if not hv.arrow then hv.arrow = { segs = {}, head = nil } end
	local want = math.max(1, math.min(14, math.floor(dist / 26)))
	for i = #hv.arrow.segs, want + 1, -1 do
		gui.delete_node(hv.arrow.segs[i])
		hv.arrow.segs[i] = nil
	end
	for i = 1, want do
		local n = hv.arrow.segs[i]
		if not n then
			n = new_sprite(hv.root, "ui", "arrow_seg", 0, 0, 32, 32)
			hv.arrow.segs[i] = n
		end
		local t = (i - 0.5) / want
		gui.set_position(n, vmath.vector3(sx + dx * t, sy + dy * t, 0))
		gui.set_rotation(n, vmath.vector3(0, 0, angle))
	end
	if not hv.arrow.head then
		hv.arrow.head = new_sprite(hv.root, "ui", "arrow_head", 0, 0, 44, 44)
	end
	gui.set_position(hv.arrow.head, vmath.vector3(vx, vy, 0))
	gui.set_rotation(hv.arrow.head, vmath.vector3(0, 0, angle))
end

-- ---------------------------------------------------------------- selection
function M.refresh(self)
	local hv = self.hv
	if not hv then return end
	for uid, c in pairs(hv.cards) do
		local raised = false
		if hv.mode == "mulligan" and hv.mulligan and hv.mulligan[uid] then raised = true end
		if hv.selected == uid then raised = true end
		if not (hv.held and hv.held.card.uid == uid and hv.held.moved) then
			gui.set_position(c.root, vmath.vector3(c.x, c.y + (raised and 22 or 0), 0))
		end
		show(c.check, hv.mode == "mulligan" and hv.mulligan and hv.mulligan[uid] or false)
		local selected = (hv.selected == uid)
		for _, m in ipairs(c.marks) do show(m, selected) end
	end
end

local function select_card(self, c)
	local hv = self.hv
	hv.selected = c.uid
	hv.mode = nil
	hv.mulligan = nil
	if c.card.owner then
		board_view.raise_slot(self, "A" .. tostring(c.card.owner), 20)
	end
	show_targets(self, c.card)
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
	end
	hv.held = nil
	hv.selected = nil
	hv.mode = nil
	hv.mulligan = nil
	M.refresh(self)
end

-- ---------------------------------------------------------------- commands
function M.update_buttons(self)
	local bv = self.bv
	local state = app_state.match
	if not bv or not state then return end
	local can_act = state.active == "A" and state.phase ~= "over" and not self.input_locked
	gui.set_color(bv.buttons.end_turn, can_act and C.white or C.grey)

	local side = state.sides.A
	local mull_ok = can_act and not side.mulligan_used and side.cards_played == 0
		and side.energy >= T.mulligan_cost
	if self.hv and self.hv.mode == "mulligan" then mull_ok = can_act end
	gui.set_color(bv.buttons.mulligan, mull_ok and C.white or C.grey)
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
	cancel(self)
	after_command(self, events)
	return true, events
end

local function toggle_mulligan(self)
	local hv = self.hv
	local state = app_state.match
	if not state then return end
	if hv.mode ~= "mulligan" then
		local side = state.sides.A
		if side.mulligan_used or side.cards_played > 0 or side.energy < T.mulligan_cost then return end
		hv.mode = "mulligan"
		hv.mulligan = {}
		hv.selected = nil
		hide_targets(hv)
		M.refresh(self)
		return
	end
	local uids = {}
	for uid in pairs(hv.mulligan) do uids[#uids + 1] = uid end
	if #uids == 0 then
		hv.mode = nil
		hv.mulligan = nil
		M.refresh(self)
		return
	end
	local ok, events = match.apply(state, { t = "MULLIGAN", side = "A", hand_uids = uids })
	if ok then
		hv.mode = nil
		hv.mulligan = nil
		after_command(self, events)
	end
end

local function toggle_mulligan_pick(self, card)
	local hv = self.hv
	local uids = hv.mulligan
	if uids[card.uid] then
		uids[card.uid] = nil
	else
		local count = 0
		for _ in pairs(uids) do count = count + 1 end
		if count >= T.mulligan_max then return end
		uids[card.uid] = true
	end
	M.refresh(self)
end

-- ---------------------------------------------------------------- input
local function in_hand_zone(self, vx, vy)
	local S = self.bv.S
	return vy < S.hand.y + S.hand.card_h / 2 + 16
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

	local can_act = not self.input_locked and state.active == "A" and state.phase ~= "over"

	if action.pressed then
		if not can_act then return true end

		if gui.pick_node(bv.buttons.end_turn, action.x, action.y) then
			M.end_turn(self)
			return true
		end
		if gui.pick_node(bv.buttons.mulligan, action.x, action.y) then
			toggle_mulligan(self)
			return true
		end

		local hit = nil
		for i = #hv.order, 1, -1 do
			local c = hv.cards[hv.order[i]]
			if c and gui.pick_node(c.root, action.x, action.y) then hit = c; break end
		end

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
			if not card_playable_now(state, hit.card) then
				shake_card(hit)
				return true
			end
			if hv.selected and hv.selected ~= hit.uid then
				cancel(self)
			end
			hv.held = { card = hit.card, uid = hit.uid, start_x = vx, start_y = vy, moved = false }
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
		local held = hv.held
		if not held then return false end
		local card = held.card
		local def = cards.get(card.def)

		if held.moved then
			local u = board_view.slot_at(self, vx, vy)
			if def.target == "none" then
				if not in_hand_zone(self, vx, vy) then
					M.play_card(self, card.uid, nil)
				else
					cancel(self)
				end
			elseif u and rules.is_legal_target(state, card, { side = u.side, slot = u.index }) then
				M.play_card(self, card.uid, { side = u.side, slot = u.index })
			else
				cancel(self)
			end
		else
			-- Короткий тап: карта уже выбрана, дальше ждём тап по цели.
			clear_arrow(hv)
			hide_preview(hv)
			if not card.owner then
				board_view.raise_slot(self, "A0", 0)
			end
			hv.held = nil
			M.refresh(self)
		end
		return true
	end

	-- движение
	local held = hv.held
	if held then
		local dx, dy = vx - held.start_x, vy - held.start_y
		if not held.moved and (dx * dx + dy * dy) > 144 then held.moved = true end
		if held.moved then
			local c = hv.cards[held.uid]
			if c then
				gui.set_position(c.root, vmath.vector3(vx, vy + 64, 0))
			end
			update_arrow(self, held.card, vx, vy)
			preview_for(self, held.card, vx, vy)
		end
		return true
	end
	return false
end

function M.update(self, dt)
	local hv = self.hv
	if not hv then return end
	hv.t = (hv.t or 0) + dt
	if hv.aiming then
		local a = 0.42 + 0.28 * math.sin(hv.t * 6)
		for key, o in pairs(hv.outlines or {}) do
			if hv.legal and hv.legal[key] then
				local col = key:sub(1, 1) == "A" and C.green or C.yellow
				for _, n in ipairs(o.bars) do
					gui.set_color(n, vmath.vector4(col.x, col.y, col.z, a))
				end
			end
		end
	end
end

return M
