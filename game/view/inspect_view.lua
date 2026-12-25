-- Просмотр по долгому нажатию: крупная карта с текстом или герой с умением и его карты.
-- Панель встаёт в ту половину экрана, где нет пальца.
local heroes_db = require("game.data.heroes_db")
local cards = require("game.core.cards")
local card_face = require("game.view.card_face")
local describe = require("game.view.describe")
local growth = require("game.data.growth")
local board_view = require("game.view.board_view")
local W = require("game.view.widgets")
local i18n = require("game.platform.i18n")

local M = {}
local C = W.C
local V3 = vmath.vector3

local function open(self, key, x, y)
	M.hide(self)
	local g = W.group(self.bv.root, x, y)
	gui.set_scale(g, V3(0.8, 0.8, 1))
	gui.animate(g, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.2)
	self.iv = { key = key, root = g }
	return g
end

function M.hide(self)
	if self.iv then gui.delete_node(self.iv.root) end
	self.iv = nil
end

function M.show_card(self, state, card)
	local key = "card" .. card.uid
	if self.iv and self.iv.key == key then return end
	local L = self.bv.L
	local def = cards.get(card.def)
	local w, h = 330, 462
	local g = open(self, key, L.vw / 2, L.landscape and L.vh * 0.60 or L.vh * 0.62)
	W.sprite(g, "ui", "card_shadow", 8, -14, w * 1.3, h * 1.24)
	local hero = card.owner and state.sides[card.side].heroes[card.owner]
	local v, col = card_face.battle_value(state, card)
	card_face.build(g, def, w, h, { root = g, value = v, value_color = col, lvl = hero and hero.lvl or card.lvl,
		owner = hero and (hero.skin or hero.def) or board_view.commander_image(card.side),
		desc = describe.card(def, card.lvl, card.plus, v) })
end

-- блок «герой»: портрет, роль, умение, две карты. Нужен бою и экрану выбора.
-- info: { id, image, lvl, hp ("7/10"), side }
function M.hero_panel(g, info, w)
	local def = heroes_db.heroes[info.id]
	local h = 520
	W.slice(g, "panel_dark", 0, 0, w, h)
	local top = h / 2
	local lx = -w / 2
	W.sprite(g, "heroes", info.image or info.id, lx + 84, top - 86, 124, 124)
	W.text(g, lx + 162, top - 50, describe.hero_name(info.id), 34, { align = "left", w = w - 190, color = C.gold })
	W.icon(g, "role_" .. def.role, lx + 178, top - 94, 34)
	W.text(g, lx + 202, top - 94, i18n.t("role_" .. def.role) .. ", " .. i18n.t("level", { n = info.lvl }), 22,
		{ align = "left", w = w - 320, color = C.soft })
	W.icon_text(g, info.side == "B" and "heart_red" or "heart_green", lx + w - 24, top - 94, info.hp, 26, { align = "right" })
	local text = describe.hero_text(info.id)
	if text ~= "" then
		W.text(g, lx + 162 + (w - 186) / 2, top - 140, text, 20, { w = w - 190, h = 54, wrap = true, color = C.cream, outline = false })
	end
	local cw = math.min(190, (w - 70) / 2)
	local plus = growth.at(info.lvl).plus
	for i, c in ipairs(def.cards) do
		local cg = W.group(g, (i - 1.5) * (cw + 24), -h / 2 + cw * 0.70 + 26)
		local cd = cards.get(c.id)
		card_face.build(cg, cd, cw, cw * 1.4, { root = cg, value = card_face.base_value(cd, 1, plus[i]), lvl = info.lvl,
			desc = describe.card(cd, 1, plus[i]) })
	end
	return h
end

function M.show_unit(self, state, side, slot, anchor_y)
	local key = "unit" .. side .. slot
	if self.iv and self.iv.key == key then return end
	local h = state.sides[side].heroes[slot]
	if not h then return end
	local L = self.bv.L
	local y = L.landscape and L.vh / 2 or ((anchor_y or 0) > L.vh * 0.5 and L.vh * 0.36 or L.vh * 0.68)
	local x = L.vw / 2
	if L.landscape then x = self.bv.slots[side .. slot].center.x < L.vw / 2 and L.vw * 0.72 or L.vw * 0.28 end
	local g = open(self, key, x, y)
	M.hero_panel(g, { id = h.def, image = h.skin or h.def, lvl = h.lvl or 1, hp = h.hp .. "/" .. h.max_hp, side = side }, 560)
end

return M
