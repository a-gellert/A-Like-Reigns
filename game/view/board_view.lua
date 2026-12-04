-- Отрисовка стола боя из состояния матча. Все позиции — из layout.slots(L).
-- build создаёт ноды один раз, sync обновляет цифры/состояния без пересоздания.
-- Ключи нод: "A1".."A4", "B1".."B4" (герои), "A0"/"B0" (Командиры).
local cards = require("game.core.cards")
local rules = require("game.core.rules")
local i18n = require("game.platform.i18n")
local T = require("game.data.tuning")

local M = {}

local C = {
	white = vmath.vector4(1, 1, 1, 1),
	ink = vmath.vector4(0.13, 0.10, 0.07, 1),
	badge = vmath.vector4(0.07, 0.06, 0.10, 0.88),
	fury = vmath.vector4(0.55, 0.10, 0.10, 0.94),
	dim = vmath.vector4(0.80, 0.76, 0.66, 1),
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

local function new_panel(parent, x, y, w, h, color)
	local n = new_sprite(parent, "ui", "panel", x, y, w, h)
	gui.set_slice9(n, vmath.vector4(18, 18, 18, 18))
	gui.set_color(n, color or C.badge)
	return n
end

local function show(node, visible)
	gui.set_visible(node, visible and true or false)
end

local function set_frame(u, image)
	if u.frame_img ~= image then
		gui.play_flipbook(u.frame, image)
		u.frame_img = image
	end
end

local function set_portrait(u, image)
	if u.portrait_img ~= image then
		gui.play_flipbook(u.portrait, image)
		u.portrait_img = image
	end
end

local function team_name(side)
	return side == "A" and "ally" or "enemy"
end

local function unit_image(h)
	return h.skin or h.def
end

-- ---------------------------------------------------------------- build
local function build_status(root, cx, cy, image, offset)
	local icon = new_sprite(root, "ui", image, cx + offset, cy, 24, 24)
	local text = new_text(root, cx + offset, cy - 16, "", 0.42)
	show(text, false)
	return { icon = icon, text = text }
end

local function build_hero(bv, S, side, index)
	local row = side == "A" and S.ally or S.enemy
	local center = row[index]
	local w, h = S.slot_w, S.slot_h
	local key = side .. index
	local is_ally = side == "A"
	local heart_size = math.floor(h * 0.17)

	local group = new_box(bv.root, center.x, center.y, 1, 1, vmath.vector4(0, 0, 0, 0))
	local frame = new_sprite(group, "ui", is_ally and "slot_ally" or "slot_enemy", 0, 0, w, h)
	local ps = math.min(w - 34, h - 50)
	local portrait = new_sprite(group, "heroes", is_ally and "paladin" or "goblin_brute", 0, 4, ps, ps)
	local role = new_sprite(group, "ui", "role_fighter", -w / 2 + 22, h / 2 - 22, 26, 26)

	local hx = w / 2 - 26
	local hy = -h / 2 + 28
	local heart = new_sprite(group, "ui", is_ally and "heart_green" or "heart_red", hx, hy, heart_size, heart_size)
	local hp = new_text(group, hx, hy, "0", 0.66)

	local sx = -w / 2 + 26
	local sy = -h / 2 + 28
	local shield = new_sprite(group, "ui", "shield_chip", sx, sy, heart_size, heart_size)
	local shield_text = new_text(group, sx, sy, "0", 0.6)

	local statuses = {
		poison = build_status(group, -26, h / 2 - 18, "ic_poison", 0),
		ice = build_status(group, 0, h / 2 - 18, "ic_ice", 0),
		fist = build_status(group, 26, h / 2 - 18, "ic_fist", 0),
	}

	local star = new_sprite(group, "ui", "ic_star", 0, -h / 2 + 24, 26, 26)

	bv.slots[key] = {
		key = key, side = side, index = index, group = group,
		frame = frame, portrait = portrait, role = role,
		heart = heart, hp = hp, shield = shield, shield_text = shield_text,
		statuses = statuses, star = star,
		center = center, w = w, h = h, heart_size = heart_size,
		frame_img = is_ally and "slot_ally" or "slot_enemy",
		portrait_img = nil,
	}
end

local function build_commander(bv, S, side)
	local pos = side == "A" and S.commander.ally or S.commander.enemy
	local w, h = pos.w, pos.h
	local key = side .. "0"
	local is_ally = side == "A"
	local group = new_box(bv.root, pos.x, pos.y, 1, 1, vmath.vector4(0, 0, 0, 0))
	local frame = new_sprite(group, "ui", is_ally and "slot_ally" or "slot_enemy", 0, 0, w, h)
	local ps = math.min(w - 30, h - 38)
	local img = is_ally and "cmdr_player" or "cmdr_goblin"
	local portrait = new_sprite(group, "heroes", img, 0, 6, ps, ps)

	local heart_size = math.floor(h * 0.2)
	local hx = w / 2 - 20
	local hy = -h / 2 + 20
	local heart = new_sprite(group, "ui", is_ally and "heart_green" or "heart_red", hx, hy, heart_size, heart_size)
	local hp = new_text(group, hx, hy, "0", 0.62)

	-- Плашка Щита: у врага — отдельная зона из layout (docs/VISUAL.md), у игрока — под портретом.
	local sp = is_ally and { x = pos.x, y = pos.y - h / 2 - 26 } or S.enemy_shield
	local shield = new_sprite(group, "ui", "shield_chip", sp.x - pos.x, sp.y - pos.y, 30, 30)
	local shield_text = new_text(group, sp.x - pos.x, sp.y - pos.y, "0", 0.58)

	local poison = build_status(group, 0, h / 2 - 16, "ic_poison", 0)

	bv.slots[key] = {
		key = key, side = side, index = 0, group = group,
		frame = frame, portrait = portrait,
		heart = heart, hp = hp, shield = shield, shield_text = shield_text,
		statuses = { poison = poison },
		center = pos, w = w, h = h, heart_size = heart_size,
		frame_img = is_ally and "slot_ally" or "slot_enemy",
		portrait_img = img,
		commander = true,
	}
end

local function build_energy(bv, S)
	local e = S.energy
	local crystal = S.energy_crystal or 34
	local step = crystal * 1.18
	local nodes = {}
	for i = 1, T.energy do
		local x = e.x + (i - (T.energy + 1) / 2) * step
		nodes[i] = new_sprite(bv.root, "ui", "crystal_on", x, e.y, crystal, crystal)
	end
	local text = new_text(bv.root, e.x, e.y - crystal * 0.95, "0/0", 0.62)
	bv.energy = { nodes = nodes, text = text, crystal = crystal }
end

local function build_deck(bv, S)
	local d = S.deck
	local back = new_sprite(bv.root, "ui", "card_back", d.x, d.y, d.w, d.h)
	local count = new_text(bv.root, d.x, d.y, "0", 0.7)
	local dd = S.discard
	local discard = new_sprite(bv.root, "ui", "card_back", dd.x, dd.y, math.max(32, d.w * 0.84), math.max(44, d.h * 0.84))
	local discard_count = new_text(bv.root, dd.x, dd.y, "0", 0.58)
	bv.deck = { back = back, count = count, discard = discard, discard_count = discard_count }
end

local function build_turn(bv, S)
	local tb = S.turn_badge
	local panel = new_panel(bv.root, tb.x, tb.y, tb.w, tb.h, C.badge)
	local text = new_text(bv.root, tb.x, tb.y, "0", 0.9)

	local fb = S.fury_badge
	local fury_panel = new_panel(bv.root, fb.x, fb.y, fb.w, fb.h, C.fury)
	local fire = new_sprite(bv.root, "ui", "ic_fire", fb.x - fb.w * 0.22, fb.y, 24, 24)
	local fury_text = new_text(bv.root, fb.x + fb.w * 0.12, fb.y, "+0", 0.72)
	show(fury_panel, false); show(fire, false); show(fury_text, false)

	bv.turn = { panel = panel, text = text, fury_panel = fury_panel, fire = fire, fury_text = fury_text }
end

local function build_buttons(bv, S)
	local e = S.end_turn
	local r = e.r
	local end_btn = new_sprite(bv.root, "ui", "btn_end_turn", e.x, e.y, r * 2, r * 2)
	new_panel(bv.root, e.x, e.y + r + 18, 122, 26, C.badge)
	new_text(bv.root, e.x, e.y + r + 18, i18n.t("end_turn"), 0.55)

	local m = S.mulligan
	local mull = new_sprite(bv.root, "ui", "btn_mulligan", m.x, m.y, m.w, m.h)
	local badge_x = m.x + m.w / 2 - 12
	local badge_y = m.y - m.h / 2 + 12
	new_sprite(bv.root, "ui", "cost_gem", badge_x, badge_y, 26, 26)
	new_text(bv.root, badge_x, badge_y, tostring(T.mulligan_cost), 0.55)
	new_panel(bv.root, m.x, m.y + m.h / 2 + 16, 100, 26, C.badge)
	new_text(bv.root, m.x, m.y + m.h / 2 + 16, i18n.t("mulligan"), 0.55)

	bv.buttons = { end_turn = end_btn, mulligan = mull }
end

function M.build(self, L, state)
	local old = self.bv
	if old and old.root then gui.delete_node(old.root) end
	self.hv = nil
	local bv = { L = L, nodes = {}, slots = {}, token = (old and old.token or 0) + 1 }
	local root = new_box(nil, L.ox, L.oy, L.vw, L.vh)
	gui.set_pivot(root, gui.PIVOT_SW)
	gui.set_scale(root, vmath.vector3(L.scale, L.scale, 1))
	gui.set_color(root, C.white)
	bv.root = root
	self.bv = bv

	local S = require("game.view.layout").slots(L)
	bv.S = S

	local side_px = math.max(L.vw, L.vh) * 1.01
	local bg = new_box(root, L.vw * 0.5, L.vh * 0.5, side_px, side_px, C.white)
	gui.set_texture(bg, "bg")
	bv.background = bg
	new_box(root, L.vw * 0.5, L.vh * 0.5, L.vw, L.vh, vmath.vector4(0, 0, 0, 0.10))

	build_energy(bv, S)
	build_deck(bv, S)
	build_turn(bv, S)

	for i = 1, 4 do
		build_hero(bv, S, "A", i)
		build_hero(bv, S, "B", i)
	end
	build_commander(bv, S, "A")
	build_commander(bv, S, "B")

	build_buttons(bv, S)

	bv.enemy_hand = { nodes = {}, count = -1, x = S.enemy_hand.x, y = S.enemy_hand.y }
	bv.enemy_hand.w = L.orientation == "portrait" and 28 or 34
	bv.enemy_hand.h = L.orientation == "portrait" and 40 or 48

	if state then M.sync(self, state) end
	return bv
end

-- ---------------------------------------------------------------- sync
local function sync_status(entry, active, value, suffix)
	show(entry.icon, active)
	show(entry.text, active)
	if active then gui.set_text(entry.text, tostring(value) .. (suffix or "")) end
end

local function sync_hero(u, h, side)
	if not h then
		set_frame(u, "slot_empty")
		show(u.portrait, false); show(u.heart, false); show(u.hp, false)
		show(u.shield, false); show(u.shield_text, false); show(u.role, false); show(u.star, false)
		for _, s in pairs(u.statuses) do show(s.icon, false); show(s.text, false) end
		return
	end

	if not h.alive then
		set_frame(u, "slot_empty")
		show(u.portrait, false); show(u.heart, false); show(u.hp, false)
		show(u.shield, false); show(u.shield_text, false); show(u.role, false); show(u.star, false)
		for _, s in pairs(u.statuses) do show(s.icon, false); show(s.text, false) end
		return
	end

	local tank = h.role == "tank"
	set_frame(u, (tank and "slot_tank_" or "slot_") .. team_name(side))

	show(u.portrait, true)
	set_portrait(u, unit_image(h))
	gui.set_scale(u.portrait, vmath.vector3(1, 1, 1))
	if tank then
		local ps = math.min(u.w, u.h) * 0.64
		gui.set_size(u.portrait, vmath.vector3(ps, ps, 0))
	end

	show(u.role, true)
	gui.play_flipbook(u.role, "role_" .. tostring(h.role or "fighter"))

	local heart_img = side == "A" and "heart_green" or "heart_red"
	if u.heart_img ~= heart_img then
		gui.play_flipbook(u.heart, heart_img)
		u.heart_img = heart_img
	end
	show(u.heart, true); show(u.hp, true)
	gui.set_text(u.hp, tostring(math.max(h.hp, 0)))
	gui.set_color(u.hp, h.hp <= 2 and vmath.vector4(1, 0.75, 0.55, 1) or C.white)

	local has_shield = (h.shield or 0) > 0
	show(u.shield, has_shield); show(u.shield_text, has_shield)
	if has_shield then gui.set_text(u.shield_text, tostring(h.shield)) end

	sync_status(u.statuses.poison, h.statuses.poison ~= nil,
		h.statuses.poison and h.statuses.poison.turns or 0)
	sync_status(u.statuses.ice, h.statuses.atk_mod ~= nil,
		h.statuses.atk_mod and h.statuses.atk_mod.v or 0)
	sync_status(u.statuses.fist, h.statuses.strike_bonus ~= nil,
		h.statuses.strike_bonus or 0)

	show(u.star, h.golden == true)
end

local function sync_commander(u, c, side)
	if not c then return end
	show(u.portrait, true); show(u.heart, true); show(u.hp, true)
	gui.set_text(u.hp, tostring(math.max(c.hp, 0)))
	local heart_img = side == "A" and "heart_green" or "heart_red"
	if u.heart_img ~= heart_img then
		gui.play_flipbook(u.heart, heart_img)
		u.heart_img = heart_img
	end
	local has_shield = (c.shield or 0) > 0
	show(u.shield, has_shield); show(u.shield_text, has_shield)
	if has_shield then gui.set_text(u.shield_text, tostring(c.shield)) end
	sync_status(u.statuses.poison, c.statuses and c.statuses.poison ~= nil,
		c.statuses and c.statuses.poison and c.statuses.poison.turns or 0)
end

-- Поднять/опустить слот (прыжок владельца карты, тряска в T07).
function M.raise_slot(self, key, dy)
	local bv = self.bv
	local u = bv and bv.slots[key]
	if u and u.group then
		gui.set_position(u.group, vmath.vector3(u.center.x, u.center.y + (dy or 0), 0))
	end
end

local SLOT_ORDER = { "A0", "A1", "A2", "A3", "A4", "B0", "B1", "B2", "B3", "B4" }

-- Слот под виртуальной точкой (визуальный слой; порядок фиксирован).
function M.slot_at(self, x, y)
	local bv = self.bv
	if not bv then return nil end
	for _, key in ipairs(SLOT_ORDER) do
		local u = bv.slots[key]
		if u and x >= u.center.x - u.w / 2 and x <= u.center.x + u.w / 2
			and y >= u.center.y - u.h / 2 and y <= u.center.y + u.h / 2 then
			return u
		end
	end
	return nil
end

function M.sync(self, state)	local bv = self.bv
	if not bv or not state then return end

	for i = 1, 4 do
		sync_hero(bv.slots["A" .. i], state.sides.A.heroes[i], "A")
		sync_hero(bv.slots["B" .. i], state.sides.B.heroes[i], "B")
	end
	sync_commander(bv.slots.A0, state.sides.A.commander, "A")
	sync_commander(bv.slots.B0, state.sides.B.commander, "B")

	local side = state.sides[state.active] or state.sides.A
	local energy = side.energy or 0
	for i, node in ipairs(bv.energy.nodes) do
		local img = i <= energy and "crystal_on" or "crystal_off"
		if bv.energy["img" .. i] ~= img then
			gui.play_flipbook(node, img)
			bv.energy["img" .. i] = img
		end
	end
	gui.set_text(bv.energy.text, math.min(energy, 99) .. "/" .. T.energy)

	gui.set_text(bv.deck.count, tostring(#side.deck))
	gui.set_text(bv.deck.discard_count, tostring(#side.discard))

	local eh = bv.enemy_hand
	local n = math.min(#state.sides.B.hand, 5)
	if n ~= eh.count then
		for _, node in ipairs(eh.nodes) do gui.delete_node(node) end
		eh.nodes = {}
		local step = eh.w * 0.55
		local total = (n > 0) and ((n - 1) * step + eh.w) or 0
		for i = 1, n do
			local x = eh.x - total / 2 + eh.w / 2 + (i - 1) * step
			eh.nodes[i] = new_sprite(bv.root, "ui", "card_back", x, eh.y, eh.w, eh.h)
		end
		eh.count = n
	end

	gui.set_text(bv.turn.text, tostring(state.turn))
	local fury = rules.fury(state)
	show(bv.turn.fury_panel, fury > 0)
	show(bv.turn.fire, fury > 0)
	show(bv.turn.fury_text, fury > 0)
	if fury > 0 then gui.set_text(bv.turn.fury_text, "+" .. tostring(fury)) end
end

return M
