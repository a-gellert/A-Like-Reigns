-- Отрисовка стола боя из состояния матча. Все позиции — из layout.slots(L).
-- build создаёт ноды один раз, sync обновляет цифры/состояния без пересоздания.
-- Ключи нод: "A1".."A4", "B1".."B4" (герои), "A0"/"B0" (Командиры).
-- Слот: group (позиция; её анимирует fx_player — рывок, тряска) → body (реакция на курсор:
-- подъём, масштаб, наклон, встряска) → рамка, портрет, сердце и т. д.
local rules = require("game.core.rules")
local motion = require("game.view.motion")
local T = require("game.data.tuning")
local i18n = require("game.platform.i18n")
local app_state = require("game.app_state")

local M = {}

local C = {
	white = vmath.vector4(1, 1, 1, 1),
	ink = vmath.vector4(0.13, 0.10, 0.07, 1),
	badge = vmath.vector4(0.07, 0.06, 0.10, 0.88),
	fury = vmath.vector4(0.55, 0.10, 0.10, 0.94),
	dim = vmath.vector4(0.80, 0.76, 0.66, 1),
	gold = vmath.vector4(1.0, 0.82, 0.30, 1),
	cream = vmath.vector4(0.98, 0.93, 0.82, 1),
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

	local outer = new_box(bv.root, center.x, center.y, 1, 1, vmath.vector4(0, 0, 0, 0))
	local shadow = new_sprite(outer, "ui", "card_shadow", 3, -8, w * 1.24, h * 1.2)
	gui.set_color(shadow, vmath.vector4(1, 1, 1, 0.35))
	local group = new_box(outer, 0, 0, 1, 1, vmath.vector4(0, 0, 0, 0))
	local frame = new_sprite(group, "ui", is_ally and "slot_ally" or "slot_enemy", 0, 0, w, h)
	local ps = math.min(w - 42, h - 56)
	local portrait = new_sprite(group, "heroes", is_ally and "paladin" or "goblin_brute", 0, 2, ps, ps)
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
		key = key, side = side, index = index, group = outer, body = group, shadow = shadow,
		hs = motion.preset("ui", 0), ks = motion.preset("kick_s", 0), kr = motion.preset("kick_r", 0),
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
	local outer = new_box(bv.root, pos.x, pos.y, 1, 1, vmath.vector4(0, 0, 0, 0))
	local shadow = new_sprite(outer, "ui", "card_shadow", 3, -8, w * 1.24, h * 1.2)
	gui.set_color(shadow, vmath.vector4(1, 1, 1, 0.35))
	local group = new_box(outer, 0, 0, 1, 1, vmath.vector4(0, 0, 0, 0))
	local frame = new_sprite(group, "ui", is_ally and "slot_ally" or "slot_enemy", 0, 0, w, h)
	local ps = math.min(w - 38, h - 46)
	local img = is_ally and "cmdr_player" or "cmdr_goblin"
	local portrait = new_sprite(group, "heroes", img, 0, 4, ps, ps)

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
		key = key, side = side, index = 0, group = outer, body = group, shadow = shadow,
		hs = motion.preset("ui", 0), ks = motion.preset("kick_s", 0), kr = motion.preset("kick_r", 0),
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
	-- текст только при избытке энергии (Прилив маны): «+1»
	local text = new_text(bv.root, e.x + (T.energy + 1) / 2 * step, e.y, "", 0.62)
	local count = new_text(bv.root, e.x, e.y - crystal * 0.95, "0/" .. tostring(T.energy), 0.5, C.cream)
	bv.energy = { nodes = nodes, text = text, count = count, crystal = crystal }
end

local function build_deck(bv, S)
	local d = S.deck
	-- стопка из трёх рубашек: видно, что это колода
	new_sprite(bv.root, "ui", "card_back", d.x + 5, d.y - 5, d.w, d.h)
	new_sprite(bv.root, "ui", "card_back", d.x + 2.5, d.y - 2.5, d.w, d.h)
	local back = new_sprite(bv.root, "ui", "card_back", d.x, d.y, d.w, d.h)
	local badge = new_sprite(bv.root, "ui", "badge_round", d.x + d.w * 0.38, d.y - d.h * 0.38, 30, 30)
	local count = new_text(bv.root, d.x + d.w * 0.38, d.y - d.h * 0.38, "0", 0.52)
	local dd = S.discard
	local discard = new_sprite(bv.root, "ui", "card_back", dd.x, dd.y, math.max(32, d.w * 0.84), math.max(44, d.h * 0.84))
	gui.set_color(discard, vmath.vector4(0.62, 0.60, 0.70, 1))
	local discard_count = new_text(bv.root, dd.x, dd.y, "0", 0.5)
	bv.deck = { back = back, count = count, badge = badge, discard = discard, discard_count = discard_count }
end

-- Колода врага в верхнем правом углу (как в референсе).
local function build_enemy_deck(bv, S)
	local ed = S.enemy_deck
	if not ed then return end
	new_sprite(bv.root, "ui", "card_back_enemy", ed.x + 5, ed.y - 5, ed.w, ed.h)
	new_sprite(bv.root, "ui", "card_back_enemy", ed.x + 2.5, ed.y - 2.5, ed.w, ed.h)
	local back = new_sprite(bv.root, "ui", "card_back_enemy", ed.x, ed.y, ed.w, ed.h)
	local badge = new_sprite(bv.root, "ui", "badge_round", ed.x + ed.w * 0.38, ed.y - ed.h * 0.38, 28, 28)
	local count = new_text(bv.root, ed.x + ed.w * 0.38, ed.y - ed.h * 0.38, "0", 0.5)
	bv.enemy_deck = { back = back, count = count, badge = badge }
end

-- Этапы, золото и декор стола.
local function build_hud(bv, S, L)
	local sb = S.stage_bar
	local stage = (app_state.progress and app_state.progress.stage) or app_state.stage_no or 1
	local first = math.max(1, math.min(stage - 2, 6))
	new_sprite(bv.root, "ui", "hud_ribbon", sb.x, sb.y, sb.w, sb.h)
	bv.stage_nums = {}
	for i = 1, 5 do
		local n = first + i - 1
		local x = sb.x - sb.w * 0.335 + (i - 1) * sb.w * 0.168
		if n == stage then
			new_sprite(bv.root, "ui", "hud_stage_gem", x, sb.y, 42, 42)
		end
		local t = new_text(bv.root, x, sb.y, tostring(n), n == stage and 0.64 or 0.52,
			n == stage and C.gold or vmath.vector4(0.85, 0.80, 0.70, 1))
		bv.stage_nums[i] = t
	end
	new_sprite(bv.root, "ui", "skull", sb.x + sb.w * 0.43, sb.y, 30, 30)

	local gp = S.gold
	new_sprite(bv.root, "ui", "hud_pill", gp.x, gp.y, gp.w, gp.h)
	new_sprite(bv.root, "ui", "ic_coin", gp.x - gp.w * 0.32, gp.y, 34, 34)
	bv.gold_text = new_text(bv.root, gp.x + gp.w * 0.05, gp.y, "0", 0.7, C.gold)

	local deco = {
		landscape = {
			{ img = "deco_barrel", x = 72, y = 646, w = 148, h = 162 },
			{ img = "deco_coins", x = 96, y = 430, w = 160, h = 116 },
			{ img = "deco_rune", x = 68, y = 320, w = 122, h = 140 },
			{ img = "deco_rune", x = 1524, y = 512, w = 118, h = 135 },
		},
		portrait = {},
	}
	for _, d in ipairs(deco[L.orientation] or {}) do
		local n = new_sprite(bv.root, "ui", d.img, d.x, d.y, d.w, d.h)
		gui.set_color(n, vmath.vector4(1, 1, 1, 0.96))
	end
end

local function build_turn(bv, S)
	local tb = S.turn_badge
	new_sprite(bv.root, "ui", "hud_pill", tb.x, tb.y, tb.w, tb.h)
	local text = new_text(bv.root, tb.x, tb.y, "0", 0.78, C.cream)

	local fb = S.fury_badge
	local fury_panel = new_panel(bv.root, fb.x, fb.y, fb.w, fb.h, C.fury)
	local fire = new_sprite(bv.root, "ui", "ic_fire", fb.x - fb.w * 0.22, fb.y, 26, 26)
	local fury_text = new_text(bv.root, fb.x + fb.w * 0.12, fb.y, "+0", 0.7)
	show(fury_panel, false); show(fire, false); show(fury_text, false)

	bv.turn = { text = text, fury_panel = fury_panel, fire = fire, fury_text = fury_text }
end

-- Кнопки без подписей: значок говорит сам. Каждая — узел-кнопка внутри узла-пружины.
local function make_button(bv, image, x, y, w, h)
	local holder = new_box(bv.root, x, y, 1, 1, vmath.vector4(0, 0, 0, 0))
	local halo = new_sprite(holder, "ui", "fx_halo", 0, 0, w * 1.55, h * 1.55)
	gui.set_color(halo, vmath.vector4(0, 0, 0, 0))
	local node = new_sprite(holder, "ui", image, 0, 0, w, h)
	return {
		holder = holder, node = node, halo = halo, w = w, h = h, x = x, y = y,
		s = motion.preset("ui", 1), ks = motion.preset("kick_s", 0), enabled = true, halo_a = 0,
	}
end

local function build_buttons(bv, S)
	local e = S.end_turn
	local r = e.r
	local end_btn = make_button(bv, "btn_end_turn", e.x, e.y, r * 2, r * 2)
	-- надпись на кнопке (у Poki допустимо: это основное действие)
	local label = new_text(end_btn.holder, 0, -r * 0.40, string.upper(i18n.t("end_turn")), 0.46, C.white)
	end_btn.label = label

	local m = S.mulligan
	local mull = make_button(bv, "btn_mulligan", m.x, m.y, m.w, m.h)
	local badge_x = m.w / 2 - 12
	local badge_y = -m.h / 2 + 12
	new_sprite(mull.holder, "ui", "cost_gem", badge_x, badge_y, 28, 28)
	new_text(mull.holder, badge_x, badge_y, tostring(T.mulligan_cost), 0.55)

	bv.btn = { end_turn = end_btn, mulligan = mull }
	-- совместимость: маяк и старый код читают bv.buttons.*
	bv.buttons = { end_turn = end_btn.node, mulligan = mull.node }
end

function M.build(self, L, state)
	local old = self.bv
	-- Пока новый стол не построен, self.bv = nil: удаление в GUI отложено до конца
	-- кадра, и если ноды кончатся, update не должен трогать уже удалённые узлы.
	self.bv = nil
	self.hv = nil
	if old and old.root then gui.delete_node(old.root) end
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

	-- пергамент-поле: отдельный 9-slice, чтобы совпадал с любой ориентацией
	local f = S.field
	local fshadow = new_sprite(root, "ui", "card_shadow", f.x + 10, f.y - 14, f.w * 1.02, f.h * 1.06)
	gui.set_color(fshadow, vmath.vector4(1, 1, 1, 0.55))
	local parch = new_sprite(root, "ui", "parchment", f.x, f.y, f.w, f.h)
	gui.set_slice9(parch, vmath.vector4(96, 96, 96, 96))
	bv.parchment = parch

	build_energy(bv, S)
	build_deck(bv, S)
	build_enemy_deck(bv, S)
	build_turn(bv, S)
	build_hud(bv, S, L)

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
		local ps = math.min(u.w - 42, u.h - 56)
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

-- Поднять/опустить слот (владелец выбранной карты «готовится»): через пружину body.
function M.raise_slot(self, key, dy)
	local bv = self.bv
	local u = bv and bv.slots[key]
	if not u then return end
	local was = u.raise or 0
	u.raise = dy or 0
	if u.raise > was then M.kick_slot(self, key) end
end

-- встряска слота: щелчок масштаба и покачивание
function M.kick_slot(self, key, strength)
	local bv = self.bv
	local u = bv and bv.slots[key]
	if not u or not u.ks or motion.reduced then return end
	motion.kick(u.ks, -(strength or 0.05) * 22)
	motion.kick(u.kr, ((u.index or 0) % 2 == 0 and 1 or -1) * 3 * 20)
end

-- слот под стрелкой прицела (сильнее реагирует)
function M.set_focus(self, key)
	local bv = self.bv
	if not bv then return end
	if bv.focus ~= key and key then M.kick_slot(self, key, 0.04) end
	bv.focus = key
end

-- ---------------------------------------------------------------- кнопки
function M.set_buttons(self, flags)
	local bv = self.bv
	if not bv or not bv.btn then return end
	for name, b in pairs(bv.btn) do
		local on = flags[name] and true or false
		if b.enabled ~= on then
			b.enabled = on
			gui.set_color(b.node, on and C.white or vmath.vector4(0.55, 0.55, 0.6, 1))
		end
	end
	bv.hint_end = flags.hint_end and true or false
end

function M.button_hit(self, name, x, y)
	local bv = self.bv
	local b = bv and bv.btn and bv.btn[name]
	return b and gui.pick_node(b.node, x, y) or false
end

function M.kick_button(self, name)
	local bv = self.bv
	local b = bv and bv.btn and bv.btn[name]
	if b then motion.kick(b.ks, -0.09 * 22) end
end

-- ---------------------------------------------------------------- тряска экрана
-- Копится от ударов (каждый добавляет порцию) и быстро затухает; амплитуда ограничена.
-- В режиме «меньше анимаций» тряски нет.
function M.add_shake(self, amount)
	local bv = self.bv
	if not bv or motion.reduced then return end
	bv.shake = math.min(14, (bv.shake or 0) + (amount or 4))
end

local function apply_shake(bv, dt)
	local s = bv.shake or 0
	if s <= 0.05 then
		if bv.shaking then
			bv.shaking = false
			gui.set_position(bv.root, vmath.vector3(bv.L.ox, bv.L.oy, 0))
		end
		bv.shake = 0
		return
	end
	bv.shaking = true
	bv.shake = s * math.exp(-dt * 11)
	local k = s * bv.L.scale
	-- случайность только визуальная
	gui.set_position(bv.root, vmath.vector3(bv.L.ox + (math.random() * 2 - 1) * k, bv.L.oy + (math.random() * 2 - 1) * k, 0))
end

-- ---------------------------------------------------------------- реакция на курсор
local function slot_alive(state, u)
	if not state then return false end
	local side = state.sides[u.side]
	if u.index == 0 then return side.commander.hp > 0 end
	local h = side.heroes[u.index]
	return h and h.alive or false
end

function M.update(self, dt, state)
	local bv = self.bv
	if not bv then return end
	bv.t = (bv.t or 0) + dt
	apply_shake(bv, dt)
	local p = self.hv and self.hv.pointer
	local live = p and p.live
	local under = live and M.slot_at(self, p.x, p.y)

	for _, u in pairs(bv.slots) do
		if u.body and u.hs then
			local alive = slot_alive(state, u)
			local target = 0
			if alive and under == u then target = 1 end
			if alive and bv.focus == u.key then target = 1.7 end
			local hs = motion.step(u.hs, target + (u.raise or 0) / 20, dt)
			local ks = motion.step(u.ks, 0, dt)
			local kr = motion.step(u.kr, 0, dt)
			local tilt = 0
			if live and under == u then tilt = motion.clamp((p.x - u.center.x) / (u.w * 0.5), -1, 1) end
			u.tilt = (u.tilt or 0) + (tilt - (u.tilt or 0)) * math.min(1, dt * 10)
			local s = 1 + 0.045 * hs + ks
			gui.set_scale(u.body, vmath.vector3(s * (1 - 0.03 * math.abs(u.tilt)), s, 1))
			gui.set_position(u.body, vmath.vector3(0, 6 * hs, 0))
			gui.set_rotation(u.body, vmath.vector3(0, 0, -u.tilt * 2.5 + kr))
			if u.shadow then
				gui.set_position(u.shadow, vmath.vector3(3 - u.tilt * 6, -8 - 5 * hs, 0))
				gui.set_color(u.shadow, vmath.vector4(1, 1, 1, alive and 0.35 or 0.15))
			end
		end
	end

	for name, b in pairs(bv.btn or {}) do
		-- наведение — по прямоугольнику в виртуальных координатах (кнопка не повёрнута)
		local hover = live and math.abs(p.x - b.x) <= b.w * 0.5 and math.abs(p.y - b.y) <= b.h * 0.5 or false
		local target = b.enabled and (hover and 1.08 or 1) or 0.95
		local halo_target = 0
		if name == "end_turn" and bv.hint_end then
			target = target + 0.05 * math.sin(bv.t * 4.5)
			halo_target = 0.45 + 0.25 * math.sin(bv.t * 4.5)
		end
		local s = motion.step(b.s, target, dt) + motion.step(b.ks, 0, dt)
		gui.set_scale(b.holder, vmath.vector3(s, s, 1))
		b.halo_a = b.halo_a + (halo_target - b.halo_a) * math.min(1, dt * 6)
		gui.set_color(b.halo, vmath.vector4(0.55, 1, 0.6, b.halo_a))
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

	-- энергия и колода у портрета игрока — всегда игрока (в ход бота кристаллы гаснут)
	local side = state.sides.A
	local energy = (state.active == "A") and (side.energy or 0) or 0
	for i, node in ipairs(bv.energy.nodes) do
		local img = i <= energy and "crystal_on" or "crystal_off"
		if bv.energy["img" .. i] ~= img then
			gui.play_flipbook(node, img)
			bv.energy["img" .. i] = img
			if img == "crystal_off" then
				gui.set_scale(node, vmath.vector3(1.35, 1.35, 1))
				gui.animate(node, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.25)
			end
		end
	end
	local extra = energy - T.energy
	gui.set_text(bv.energy.text, extra > 0 and ("+" .. tostring(extra)) or "")
	gui.set_text(bv.energy.count, tostring(energy) .. "/" .. tostring(math.max(T.energy, energy)))

	gui.set_text(bv.deck.count, tostring(#side.deck))
	gui.set_text(bv.deck.discard_count, tostring(#side.discard))
	if bv.enemy_deck then gui.set_text(bv.enemy_deck.count, tostring(#state.sides.B.deck)) end
	if bv.gold_text then
		gui.set_text(bv.gold_text, tostring((app_state.progress and app_state.progress.gold) or 0))
	end

	local eh = bv.enemy_hand
	local n = math.min(#state.sides.B.hand, 5)
	if n ~= eh.count then
		for _, node in ipairs(eh.nodes) do gui.delete_node(node) end
		eh.nodes = {}
		local step = eh.w * 0.55
		local total = (n > 0) and ((n - 1) * step + eh.w) or 0
		for i = 1, n do
			local x = eh.x - total / 2 + eh.w / 2 + (i - 1) * step
			eh.nodes[i] = new_sprite(bv.root, "ui", "card_back_enemy", x, eh.y, eh.w, eh.h)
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
