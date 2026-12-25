-- Правила боя: цели и Провокация, единый конвейер урона, лечение, щит, смерть, победа.
--
-- Конвейер урона (docs/ARCHITECTURE.md, 3.3; решения 11):
--   база (alt при below_pct)
--   + для карт: аура (Знаменосец) + turn_bonus (Бард) + захваченный бонус (Боевой клич / strike_bonus)
--               + Золотой герой + atk_mod атакующего (Маг Льда) + spell_power для заклинаний (Алхимик)
--   + Ярость (для любого урона, включая яд и самоурон)
--   → не ниже 0 → броня цели (Голем, не ниже 1) → Щит (кроме pierce и яда) → HP

local util = require("game.core.util")
local cards = require("game.core.cards")
local deck = require("game.core.deck")
local links = require("game.core.links")
local T = require("game.data.tuning")

local M = {}

-- triggers регистрируется в links при загрузке (см. game/core/links.lua):
-- прямой require("game.core.triggers") здесь создаёт цикл, который не проходит сборку Defold.
local function get_triggers()
	return links.triggers
end

-- суммарное значение флага пассивок живых героев стороны
function M.side_passive_sum(state, side_id, flag)
	local sum = 0
	for _, h in ipairs(state.sides[side_id].heroes) do
		if h.alive then
			local p = cards.passive(h.def)
			if p and p[flag] then sum = sum + (p[flag] == true and 1 or p[flag]) end
		end
	end
	return sum
end

function M.hero_passive(state, side_id, slot, flag)
	if not slot or slot == 0 then return nil end
	local h = state.sides[side_id].heroes[slot]
	local p = h and cards.passive(h.def)
	return p and p[flag] or nil
end

function M.has_taunt(state, side_id)
	for _, h in ipairs(state.sides[side_id].heroes) do
		if h.alive and h.role == "tank" then return true end
	end
	return false
end

function M.fury(state)
	-- считаем по раундам (пара ходов), чтобы урон рос одинаково для обеих сторон
	local round = math.ceil(state.turn / 2)
	if round < T.fury_start_round then return 0 end
	return (round - T.fury_start_round + 1) * T.fury_step
end

-- Цифра на карте в руке: итог первого основного эффекта с аурами/бонусами/Яростью.
-- Для урона не учитывает броню и Щит конкретной цели — это делает match.preview.
function M.card_display_value(state, card)
	local def = cards.get(card.def)
	if not def then return 0, nil, 0, 0 end
	local side = state.sides[card.side]
	local lvl = card.lvl or 1

	local bonus = 0
	for _, op in ipairs(def.ops) do
		if op.op == "damage" then
			bonus = side.next_card_bonus or 0
			if card.owner then
				local h = side.heroes[card.owner]
				if h and h.alive then bonus = bonus + (h.statuses.strike_bonus or 0) end
			end
			break
		end
	end

	local primary, index = nil, 0
	for i, op in ipairs(def.ops) do
		if op.amount ~= nil then primary, index = op, i; break end
	end
	if not primary then
		for i, op in ipairs(def.ops) do
			if op.op == "strip_shield" then primary, index = op, i; break end
		end
	end
	if not primary then return 0, nil, 0, 0 end

	local base = util.level_value(primary.amount, lvl) or 0
	if card.plus and links.effects.primary_op(def.ops) == primary then base = base + card.plus end
	local value = base
	if primary.op == "damage" then
		value = base + M.side_passive_sum(state, card.side, "aura_damage")
			+ (side.turn_bonus or 0) + bonus
		if card.owner and side.heroes[card.owner] then
			local h = side.heroes[card.owner]
			if h.golden then value = value + T.golden_dmg end
			if h.statuses.atk_mod then value = value + h.statuses.atk_mod.v end
		end
		if def.owner_kind == "commander" then
			value = value + M.side_passive_sum(state, card.side, "spell_power")
		end
		value = value + M.fury(state)
		if value < 0 then value = 0 end
	elseif primary.op == "heal" or primary.op == "shield" then
		if def.owner_kind == "commander" then
			value = value + M.side_passive_sum(state, card.side, "spell_power")
		end
	end
	return value, primary.op, base, index
end

-- легальные цели для экземпляра карты; nil — карта без цели
function M.legal_targets(state, card)
	local def = cards.get(card.def)
	local me, foe = card.side, util.other(card.side)
	local r = {}
	if def.target == "none" then return nil end
	if def.target == "enemy" then
		r = util.alive_heroes(state, foe)
		local bypass = M.hero_passive(state, me, card.owner, "bypass_taunt")
		if bypass or not M.has_taunt(state, foe) then r[#r + 1] = util.ref(foe, 0) end
	elseif def.target == "ally" then
		r = util.alive_heroes(state, me)
		r[#r + 1] = util.ref(me, 0)
	elseif def.target == "ally_hero" then
		r = util.alive_heroes(state, me)
	end
	return r
end

function M.is_legal_target(state, card, ref)
	local list = M.legal_targets(state, card)
	if list == nil then return ref == nil end
	if not ref then return false end
	for _, t in ipairs(list) do
		if t.side == ref.side and t.slot == ref.slot then return true end
	end
	return false
end

-- src = { side, slot (герой; 0 — Командир; nil — нет источника), card = def|nil, bonus = n }
-- opts = { kind = "card"|"poison"|"self", pierce = bool }
function M.calc_damage(state, src, ref, base, opts)
	local amount = base
	if opts.kind == "card" and src then
		local side = state.sides[src.side]
		amount = amount + M.side_passive_sum(state, src.side, "aura_damage") + side.turn_bonus + (src.bonus or 0)
		if src.slot and src.slot > 0 then
			local h = side.heroes[src.slot]
			if h.golden then amount = amount + T.golden_dmg end
			if h.statuses.atk_mod then amount = amount + h.statuses.atk_mod.v end
		end
		if src.card and src.card.owner_kind == "commander" then
			amount = amount + M.side_passive_sum(state, src.side, "spell_power")
		end
	end
	-- урон черты Командира (kind = "effect") Ярость не усиливает: игроку обещано точное число
	if opts.kind ~= "effect" then amount = amount + M.fury(state) end
	if amount < 0 then amount = 0 end

	local unit = util.unit(state, ref)
	if amount > 0 and ref.slot > 0 then
		local armor = M.hero_passive(state, ref.side, ref.slot, "armor") or 0
		if armor > 0 and amount >= (T.armor_threshold or 1) then amount = math.max(T.armor_min_damage, amount - armor) end
	end

	local absorbed = 0
	if not opts.pierce and opts.kind ~= "poison" then
		absorbed = math.min(unit.shield, amount)
	end
	return amount, absorbed, amount - absorbed
end

local function set_winner(ctx, loser_side)
	local state = ctx.state
	if state.phase == "over" then return end
	state.phase = "over"
	state.winner = util.other(loser_side)
	util.emit(ctx, { e = "WIN", side = state.winner })
end

function M.kill(ctx, ref)
	local h = util.unit(ctx.state, ref)
	h.alive = false
	h.hp = 0
	h.shield = 0
	h.statuses = {}
	util.emit(ctx, { e = "DEATH", target = ref })
	deck.burn_hero(ctx, ref.side, ref.slot)
	local t = get_triggers()
	if t and t.on_hero_death then t.on_hero_death(ctx, ref.side) end
end

function M.deal_damage(ctx, src, ref, base, opts)
	local state = ctx.state
	if state.phase == "over" or not util.alive(state, ref) then return 0 end
	local unit = util.unit(state, ref)
	local amount, absorbed, loss = M.calc_damage(state, src, ref, base, opts)
	unit.shield = unit.shield - absorbed
	unit.hp = unit.hp - loss
	util.emit(ctx, { e = "DAMAGE", target = ref, amount = amount, absorbed = absorbed,
		hp = math.max(unit.hp, 0), shield = unit.shield, kind = opts.kind })
	if ref.slot == 0 then
		if unit.hp <= 0 then
			unit.hp = 0
			set_winner(ctx, ref.side)
		end
	elseif unit.hp <= 0 then
		M.kill(ctx, ref)
	elseif amount > 0 then
		local t = get_triggers()
		if t and t.on_damaged then t.on_damaged(ctx, ref) end
	end
	return amount
end

function M.heal(ctx, ref, amount)
	if ctx.state.phase == "over" or not util.alive(ctx.state, ref) then return end
	local u = util.unit(ctx.state, ref)
	local before = u.hp
	u.hp = math.min(u.max_hp, u.hp + amount)
	util.emit(ctx, { e = "HEAL", target = ref, amount = u.hp - before, hp = u.hp })
end

function M.add_shield(ctx, ref, amount)
	if ctx.state.phase == "over" or not util.alive(ctx.state, ref) then return end
	local u = util.unit(ctx.state, ref)
	u.shield = u.shield + amount
	util.emit(ctx, { e = "SHIELD", target = ref, amount = amount, shield = u.shield })
end

links.rules = M

return M
