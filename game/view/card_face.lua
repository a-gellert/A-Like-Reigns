-- Лицо карты: одно на всю игру — рука, просмотр, экран героев, сундук.
-- Слои снизу вверх: рисунок → рамка (с окном под рисунок) → кант уровня → название, эффекты →
-- цена, число, портрет владельца → блик (материал foil, маска — форма карты).
--
-- Кант показывает прокачку: с 4-го уровня золотой, на максимуме — радужный с фольгой.
local W = require("game.view.widgets")
local cards = require("game.core.cards")
local rules = require("game.core.rules")
local effects = require("game.core.effects")
local util = require("game.core.util")
local describe = require("game.view.describe")
local growth = require("game.data.growth")
local E = require("game.data.economy")

local M = {}
local C = W.C
local V4 = vmath.vector4

local OP_ICON = {
	damage = "ic_sword", self_damage = "ic_burn", shield = "ic_shield", heal = "ic_heart", poison = "ic_poison",
	strip_shield = "ic_break", atk_mod = "ic_ice", draw = "ic_draw", energy = "ic_energy",
	turn_bonus = "ic_fist", next_card_bonus = "ic_fist", strike_bonus = "ic_fist",
}

function M.op_icon(op)
	if op.op == "damage" and op.to and op.to ~= "target" then
		return op.to == "random_enemy" and "ic_dice" or "ic_aoe"
	end
	return OP_ICON[op.op] or "ic_star"
end

-- 0 — обычная, 1 — золотой кант, 2 — фольга
function M.finish(def, lvl)
	local max = def.hero and growth.MAX or E.SPELL_MAX
	if (lvl or 1) >= max then return 2 end
	return (lvl or 1) >= max - (def.hero and 3 or 2) and 1 or 0
end

-- число на карте вне боя: из данных и уровня
function M.base_value(def, lvl, plus)
	local op = effects.primary_op(def.ops)
	return op and (util.level_value(op.amount, lvl or 1) or 0) + (plus or 0) or nil
end

-- opts: value, value_color, lvl (уровень героя или заклинания), owner (картинка портрета), desc (текст вместо значков)
function M.build(parent, def, w, h, opts)
	opts = opts or {}
	local f = { def = def, w = w, h = h }
	local root = opts.root or W.group(parent, 0, 0)
	f.root = root

	-- рисунок чуть больше окна: при наклоне он смещается, и край не должен открыться
	local art_y = h / 2 - h * 0.35
	local side = math.max(w * 0.84, h * 0.6) * 1.10
	f.art_y = art_y
	f.art = W.sprite(root, "cards", "art_" .. def.id, 0, art_y, side, side)
	f.frame = W.sprite(root, "ui", "card_" .. tostring(def.category), 0, 0, w, h)

	local fin = M.finish(def, opts.lvl)
	f.finish = fin
	if fin > 0 then f.trim = W.sprite(root, "ui", fin == 2 and "card_trim_holo" or "card_trim_gold", 0, 0, w, h) end

	f.name = W.text(root, 0, h / 2 - h * 0.713, describe.card_name(def.id), h * 0.068, { w = w * 0.76, color = C.cream })

	-- нижнее поле: эффекты значками или словами
	local fy = h / 2 - h * 0.868
	if opts.desc then
		f.desc = W.text(root, 0, fy, opts.desc, h * 0.056, { w = w * 0.80, h = h * 0.16, wrap = true, color = C.cream, outline = false })
	else
		local list = {}
		for _, op in ipairs(def.ops) do
			local n = util.level_value(op.amount, def.hero and 1 or opts.lvl or 1)
			if (not op.amount or n ~= 0) and #list < 3 then list[#list + 1] = { op = op, n = n } end
		end
		local primary = effects.primary_op(def.ops)
		local step = w * (#list == 3 and 0.27 or 0.34)
		for i, it in ipairs(list) do
			local x = (i - (#list + 1) / 2) * step
			local size = h * 0.105
			local n = it.op == primary and opts.value or it.n
			local num = it.op.op ~= "strip_shield" and n and math.abs(n) or nil
			W.icon(root, M.op_icon(it.op), num and x - size * 0.42 or x, fy, size)
			if num then
				local t = W.text(root, x + size * 0.42, fy, num, h * 0.088, { color = C.cream })
				if it.op == primary then f.chip_value = t end
			end
		end
	end

	local gem = w * 0.30
	f.gem = W.icon(root, "cost_gem", -w / 2 + gem * 0.40, h / 2 - gem * 0.40, gem)
	f.cost = W.text(root, -w / 2 + gem * 0.40, h / 2 - gem * 0.40, def.cost, gem * 0.60)

	if opts.value then
		local m = w * 0.34
		local mx, my = -w / 2 + m * 0.44, h / 2 - h * 0.545
		f.medal = W.icon(root, "medallion", mx, my, m)
		f.value = W.text(root, mx, my + m * 0.01, opts.value, m * 0.60, { color = opts.value_color, w = m * 0.8 })
	end
	if opts.owner then
		local r = w * 0.27
		local ox, oy = w / 2 - r * 0.44, h / 2 - r * 0.44
		f.owner = W.sprite(root, "heroes", opts.owner, ox, oy, r * 0.76, r * 0.76)
		f.ring = W.icon(root, "portrait_ring", ox, oy, r)
	end

	-- блик и фольга: включаются из motion через M.shine
	f.foil = W.sprite(root, "foil", nil, 0, 0, w * 0.985, h * 0.985, V4(0.5, 0.5, 0, 0))
	gui.set_material(f.foil, "foil")
	W.show(f.foil, false)
	return f
end

-- наклон tx, ty (-1..1) и сила блика; у карты на максимуме фольга переливается всегда
function M.shine(f, tx, ty, power, t)
	local holo = f.finish == 2
	local a = holo and math.max(power, 0.42) or power
	if a < 0.02 then
		if f.shining then f.shining = false; W.show(f.foil, false) end
		return
	end
	if not f.shining then f.shining = true; W.show(f.foil, true) end
	if holo and power < 0.42 then
		tx = tx + 0.35 * math.sin((t or 0) * 0.9)
		ty = ty + 0.25 * math.sin((t or 0) * 0.7 + 1)
	end
	gui.set_color(f.foil, V4(0.5 + 0.5 * math.max(-1, math.min(1, tx)), 0.5 + 0.5 * math.max(-1, math.min(1, ty)),
		holo and 1 or 0, a))
end

-- доступна сейчас или нет: недоступная темнеет, цена краснеет
local DIM, DIM_ART = V4(0.56, 0.54, 0.62, 1), V4(0.52, 0.50, 0.58, 1)
function M.set_playable(f, on)
	if f.playable == on then return end
	f.playable = on
	gui.set_color(f.frame, on and C.white or DIM)
	gui.set_color(f.art, on and C.white or DIM_ART)
	gui.set_color(f.gem, on and C.white or DIM)
	gui.set_color(f.cost, on and C.white or C.red)
	gui.set_color(f.name, on and C.cream or C.grey)
	if f.medal then gui.set_color(f.medal, on and C.white or DIM) end
	if f.trim then gui.set_color(f.trim, on and C.white or DIM) end
	if f.owner then gui.set_color(f.owner, on and C.white or DIM) end
end

-- значение и цвет числа карты из боя: зелёное — больше обычного, красное — меньше
function M.battle_value(state, card)
	local value, _, base = rules.card_display_value(state, card)
	if not value or value == 0 and base == 0 then return nil end
	return value, value > base and C.green or (value < base and C.red or C.white)
end

function M.set_value(f, value, color)
	if not f.value or not value then return end
	W.set_text(f.value, value)
	gui.set_color(f.value, color or C.white)
	if f.chip_value then W.set_text(f.chip_value, value) end
end

-- сжечь карту: картинки распадаются по шуму, надписи гаснут
function M.burn(f, dur)
	for _, n in pairs(gui.get_tree(f.root)) do
		if gui.get_type(n) == gui.TYPE_TEXT then
			gui.animate(n, "color.w", 0, gui.EASING_OUTQUAD, dur * 0.4)
			gui.animate(n, "outline.w", 0, gui.EASING_OUTQUAD, dur * 0.4)
		elseif n ~= f.foil and gui.get_color(n).w > 0.9 then
			gui.set_material(n, "dissolve")
			gui.animate(n, "color.w", 0, gui.EASING_LINEAR, dur)
		end
	end
	W.show(f.foil, false)
end

-- карта каталога по id, для показа вне боя
function M.def(id) return cards.get(id) end

return M
