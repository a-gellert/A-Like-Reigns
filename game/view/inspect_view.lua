-- Просмотр без текста: что делает карта / кто этот герой.
--   карта: крупная карта + строки «значок эффекта · число · значок цели»;
--   герой: портрет, роль, HP, пассивка значками и две его карты.
-- Показывается по задержке курсора или долгому нажатию (логика вызова — hand_view.update).
-- Панель встаёт в половину экрана напротив того, на что смотрят.
local cards = require("game.core.cards")
local heroes_db = require("game.data.heroes_db")
local util = require("game.core.util")

local M = {}

local C = {
	white = vmath.vector4(1, 1, 1, 1),
	clear = vmath.vector4(0, 0, 0, 0),
	panel = vmath.vector4(0.10, 0.09, 0.14, 0.95),
	row = vmath.vector4(0.18, 0.16, 0.24, 0.9),
}

local OP_ICON = {
	damage = "ic_sword", self_damage = "ic_burn", shield = "ic_shield", heal = "ic_heart", poison = "ic_poison",
	strip_shield = "ic_break", atk_mod = "ic_ice", draw = "ic_draw", energy = "ic_energy",
	turn_bonus = "ic_fist", next_card_bonus = "ic_fist", strike_bonus = "ic_fist",
}
local SPELL_ICON = {
	lightning = "ic_energy", aegis = "ic_shield", battle_cry = "ic_fist", meteor = "ic_fire",
	light_of_life = "ic_heart", shield_break = "ic_break", mana_surge = "ic_energy",
}
local CATEGORY_ICON = { strike = "ic_sword", magic = "ic_fire", support = "ic_heart", spell = "ic_star" }
local TRIGGER_ICON = { on_turn_end = "ic_hourglass", on_battle_start = "ic_flag", on_damaged = "heart_red" }
local FLAG_ICON = {
	armor = "ic_shield", bypass_taunt = "ic_pierce", pierce = "ic_pierce", aura_damage = "ic_fist",
	draw_bonus = "ic_draw", spell_power = "ic_star",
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
local function text(parent, x, y, value, scale, color)
	local n = gui.new_text_node(vmath.vector3(x, y, 0), tostring(value))
	gui.set_font(n, "main")
	gui.set_pivot(n, gui.PIVOT_CENTER)
	gui.set_scale(n, vmath.vector3(scale or 1, scale or 1, 1))
	gui.set_size(n, vmath.vector3(400, 80, 0))
	gui.set_color(n, color or C.white)
	gui.set_parent(n, parent)
	return n
end
local function panel(parent, x, y, w, h, color)
	local n = sprite(parent, "ui", "panel", x, y, w, h)
	gui.set_slice9(n, vmath.vector4(18, 18, 18, 18))
	gui.set_color(n, color or C.panel)
	return n
end

-- значок цели операции
local function target_icon(op, card_target)
	local to = op.to or "target"
	if to == "self" then return "ic_self" end
	if to == "all_enemy_heroes" or to == "all_enemies" then return "ic_aoe" end
	if to == "all_allies" or to == "all_allies_and_commander" then return "ic_aoe" end
	if to == "random_enemy" or to == "random_other_ally" then return "ic_dice" end
	if to == "most_wounded_ally" then return "ic_target_ally" end
	if op.op == "draw" or op.op == "energy" or op.op == "turn_bonus" or op.op == "next_card_bonus" then return nil end
	if card_target == "ally" or card_target == "ally_hero" then return "ic_target_ally" end
	if card_target == "enemy" then return "ic_target" end
	return nil
end

-- строки эффектов: { icon, amount, target, tint }
local function rows_for(def, lvl)
	local r = {}
	for _, op in ipairs(def.ops or {}) do
		local amount = util.level_value(op.amount, lvl or 1)
		if op.op == "damage" and op.below_pct then amount = tostring(amount) .. "/" .. tostring(op.alt_amount) end
		if op.op == "poison" then amount = tostring(amount) .. "x" .. tostring(op.turns) end
		r[#r + 1] = { icon = OP_ICON[op.op] or "ic_star", amount = amount, target = target_icon(op, def.target) }
	end
	return r
end

local function main_icon(def)
	if def.owner_kind == "commander" then return SPELL_ICON[def.id] or "ic_star" end
	return CATEGORY_ICON[def.category] or "ic_star"
end

-- крупная карта (рисунок без руки): рамка, значок, число, цена, владелец
local function card_face(parent, def, x, y, w, h, value, owner_img)
	local root = box(parent, x, y, 1, 1, C.clear)
	sprite(root, "ui", "card_" .. tostring(def.category), 0, 0, w, h)
	sprite(root, "ui", main_icon(def), 0, h * 0.08, w * 0.54, w * 0.54)
	panel(root, 0, h * 0.05, w * 0.34, h * 0.2, vmath.vector4(0.06, 0.05, 0.09, 0.62))
	if value then text(root, 0, h * 0.05, value, w / 150, C.white) end
	sprite(root, "ui", "cost_gem", -w / 2 + w * 0.16, h / 2 - w * 0.16, w * 0.22, w * 0.22)
	text(root, -w / 2 + w * 0.16, h / 2 - w * 0.16, def.cost, w / 300)
	if owner_img then sprite(root, "heroes", owner_img, w / 2 - w * 0.17, h / 2 - w * 0.17, w * 0.24, w * 0.24) end
	return root
end

local function legend(parent, rows, x, y, row_h)
	for i, r in ipairs(rows) do
		local ry = y - (i - 1) * row_h
		panel(parent, x + 90, ry, 220, row_h - 10, C.row)
		sprite(parent, "ui", r.icon, x + 10, ry, 46, 46)
		text(parent, x + 80, ry, r.amount or "", 0.85)
		if r.target then sprite(parent, "ui", r.target, x + 160, ry, 44, 44) end
	end
end

local function place(self, w, h, anchor_y)
	local L = self.bv.L
	local top_half = (anchor_y or 0) < L.vh * 0.5
	local cy = top_half and (L.vh * 0.64) or (L.vh * 0.34)
	if L.orientation == "landscape" then cy = top_half and (L.vh * 0.62) or (L.vh * 0.38) end
	return L.vw * 0.5, cy
end

local function open(self, key, w, h, anchor_y)
	M.hide(self)
	local iv = { key = key }
	local cx, cy = place(self, w, h, anchor_y)
	iv.root = box(self.bv.root, cx, cy, 1, 1, C.clear)
	gui.set_scale(iv.root, vmath.vector3(0.85, 0.85, 1))
	gui.animate(iv.root, "scale", vmath.vector3(1, 1, 1), gui.EASING_OUTBACK, 0.22)
	panel(iv.root, 0, 0, w, h)
	self.iv = iv
	return iv
end

function M.shown(self, key)
	return self.iv and self.iv.key == key
end

function M.hide(self)
	if self.iv and self.iv.root then gui.delete_node(self.iv.root) end
	self.iv = nil
end

-- card — экземпляр из state (value — итоговая цифра с бонусами, если известна)
function M.show_card(self, state, card, value, anchor_y)
	local key = "card" .. tostring(card.uid)
	if M.shown(self, key) then return end
	local def = cards.get(card.def)
	local rows = rows_for(def, card.lvl)
	local h = math.max(360, 70 + #rows * 74)
	local iv = open(self, key, 580, h, anchor_y)
	local owner_img
	if card.owner then
		local hero = state.sides[card.side].heroes[card.owner]
		owner_img = hero and (hero.skin or hero.def)
	else
		owner_img = card.side == "A" and "cmdr_player" or "cmdr_goblin"
	end
	card_face(iv.root, def, -150, 0, 220, 305, value, owner_img)
	legend(iv.root, rows, 20, (#rows - 1) * 37, 74)
end

-- герой на столе (любой стороны)
function M.show_unit(self, state, side, slot, anchor_y)
	local key = "unit" .. side .. tostring(slot)
	if M.shown(self, key) then return end
	local h = state.sides[side].heroes[slot]
	if not h then return end
	local def = heroes_db.heroes[h.def]
	local iv = open(self, key, 620, 380, anchor_y)
	-- слева: портрет, роль, HP
	sprite(iv.root, "heroes", h.skin or h.def, -205, 50, 170, 170)
	sprite(iv.root, "ui", "role_" .. tostring(h.role), -275, 120, 44, 44)
	sprite(iv.root, "ui", side == "A" and "heart_green" or "heart_red", -140, -20, 60, 60)
	text(iv.root, -140, -20, h.hp .. "/" .. h.max_hp, 0.62)
	-- пассивка: значок условия → значки эффекта
	local p = def.passive
	local py = -110
	if p then
		local x = -270
		if p.trigger then
			sprite(iv.root, "ui", TRIGGER_ICON[p.trigger] or "ic_star", x, py, 46, 46)
			sprite(iv.root, "ui", "ic_next", x + 44, py, 30, 30)
			x = x + 86
			for _, op in ipairs(p.ops or {}) do
				sprite(iv.root, "ui", OP_ICON[op.op] or "ic_star", x, py, 42, 42)
				text(iv.root, x + 32, py, util.level_value(op.amount, 1) or "", 0.7)
				local ti = target_icon(op, nil)
				if ti then sprite(iv.root, "ui", ti, x + 66, py, 36, 36) end
				x = x + 100
			end
		else
			for flag, v in pairs(p) do
				if FLAG_ICON[flag] then
					sprite(iv.root, "ui", FLAG_ICON[flag], x, py, 46, 46)
					if type(v) == "number" then text(iv.root, x + 34, py, (flag == "armor" and "-" or "+") .. v, 0.7) end
					x = x + 80
				end
			end
		end
	end
	-- справа: две карты героя
	for i, c in ipairs(def.cards) do
		local cdef = cards.get(c.id)
		local first = c.ops[1] and util.level_value(c.ops[1].amount, 1)
		card_face(iv.root, cdef, 40 + (i - 1) * 150, 30, 130, 180, first, nil)
		local rows = rows_for(cdef, 1)
		for k, r in ipairs(rows) do
			local ry = -90 - (k - 1) * 40
			local rx = 40 + (i - 1) * 150
			sprite(iv.root, "ui", r.icon, rx - 40, ry, 32, 32)
			text(iv.root, rx, ry, r.amount or "", 0.55)
			if r.target then sprite(iv.root, "ui", r.target, rx + 40, ry, 30, 30) end
		end
	end
end

return M
