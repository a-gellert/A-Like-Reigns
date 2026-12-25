-- Интерпретатор операций карт и пассивок. Каждая операция — запись из heroes_db / spells_db.

local util = require("game.core.util")
local rules = require("game.core.rules")
local deck = require("game.core.deck")
local rng = require("game.core.rng")
local links = require("game.core.links")

local M = {}

-- owner = ref источника ({ side, slot }, slot 0 — Командир)
function M.resolve_targets(ctx, owner, to, target)
	local state = ctx.state
	local me, foe = owner.side, util.other(owner.side)
	to = to or "target"
	if to == "target" then
		return target and { target } or {}
	elseif to == "self" then
		return { owner }
	elseif to == "all_allies" then
		return util.alive_heroes(state, me)
	elseif to == "all_allies_and_commander" then
		local r = util.alive_heroes(state, me)
		r[#r + 1] = util.ref(me, 0)
		return r
	elseif to == "all_enemy_heroes" then
		return util.alive_heroes(state, foe)
	elseif to == "all_enemies" then
		local r = util.alive_heroes(state, foe)
		r[#r + 1] = util.ref(foe, 0)
		return r
	elseif to == "random_enemy" then
		local list = util.alive_heroes(state, foe)
		if #list == 0 then return { util.ref(foe, 0) } end
		return { rng.pick(state.rng, list) }
	elseif to == "random_other_ally" then
		local list = {}
		for _, r in ipairs(util.alive_heroes(state, me)) do
			if r.slot ~= owner.slot then list[#list + 1] = r end
		end
		if #list == 0 then return {} end
		return { rng.pick(state.rng, list) }
	elseif to == "most_wounded_ally" then
		local best, best_missing = nil, 0
		for _, r in ipairs(util.alive_heroes(state, me)) do
			local h = util.unit(state, r)
			local missing = h.max_hp - h.hp
			if missing > best_missing then best, best_missing = r, missing end
		end
		return best and { best } or {}
	end
	error("unknown op.to: " .. tostring(to))
end

local function spell_bonus(ctx, src)
	if src and src.card and src.card.owner_kind == "commander" then
		return rules.side_passive_sum(ctx.state, src.side, "spell_power")
	end
	return 0
end

-- Операция, которую усиливает уровень героя: первая с уроном, щитом или лечением, иначе бонус хода.
-- Второй возврат — индекс: им же пользуется цифра на карте (rules.card_display_value).
local GROWS = { damage = true, shield = true, heal = true }
function M.primary_op(ops)
	for i, op in ipairs(ops) do
		if GROWS[op.op] then return op, i end
	end
	for i, op in ipairs(ops) do
		if op.op == "turn_bonus" or op.op == "next_card_bonus" then return op, i end
	end
	return nil, 0
end

-- прибавка от уровня героя для этой операции карты
local function plus_for(op, src)
	if not src or not src.plus or src.plus_op ~= op then return 0 end
	return src.plus
end

local OPS = {}

function OPS.damage(ctx, op, ref, owner, src, lvl)
	local state = ctx.state
	local base = util.level_value(op.amount, lvl)
	if op.below_pct then
		local u = util.unit(state, ref)
		if u.hp * 100 < u.max_hp * op.below_pct then base = op.alt_amount end
	end
	base = base + plus_for(op, src)
	local pierce = rules.hero_passive(state, owner.side, owner.slot, "pierce") and true or false
	rules.deal_damage(ctx, src, ref, base, { kind = src and "card" or "effect", pierce = pierce })
end

function OPS.self_damage(ctx, op, ref, owner)
	rules.deal_damage(ctx, nil, owner, util.level_value(op.amount), { kind = "self" })
end

function OPS.shield(ctx, op, ref, owner, src, lvl)
	rules.add_shield(ctx, ref, util.level_value(op.amount, lvl) + spell_bonus(ctx, src) + plus_for(op, src))
end

function OPS.heal(ctx, op, ref, owner, src, lvl)
	rules.heal(ctx, ref, util.level_value(op.amount, lvl) + spell_bonus(ctx, src) + plus_for(op, src))
end

function OPS.poison(ctx, op, ref)
	local u = util.unit(ctx.state, ref)
	local old = u.statuses.poison
	u.statuses.poison = {
		dmg = math.max(old and old.dmg or 0, op.amount),
		turns = math.max(old and old.turns or 0, op.turns),
	}
	util.emit(ctx, { e = "STATUS", target = ref, status = "poison", value = u.statuses.poison.dmg, turns = u.statuses.poison.turns })
end

function OPS.strip_shield(ctx, op, ref)
	local u = util.unit(ctx.state, ref)
	if u.shield > 0 then
		local old = u.shield
		u.shield = 0
		util.emit(ctx, { e = "SHIELD", target = ref, amount = -old, shield = 0 })
	end
end

function OPS.atk_mod(ctx, op, ref)
	if ref.slot == 0 then return end
	local u = util.unit(ctx.state, ref)
	u.statuses.atk_mod = { v = op.amount, turns = op.turns }
	util.emit(ctx, { e = "STATUS", target = ref, status = "atk_mod", value = op.amount, turns = op.turns })
end

function OPS.strike_bonus(ctx, op, ref, owner, src, lvl)
	if ref.slot == 0 then return end
	local u = util.unit(ctx.state, ref)
	u.statuses.strike_bonus = (u.statuses.strike_bonus or 0) + util.level_value(op.amount, lvl)
	util.emit(ctx, { e = "STATUS", target = ref, status = "strike_bonus", value = u.statuses.strike_bonus })
end

-- операции стороны (цель не нужна)
function OPS.draw(ctx, op, ref, owner, src, lvl)
	deck.draw(ctx, owner.side, util.level_value(op.amount, lvl))
end

function OPS.energy(ctx, op, ref, owner, src, lvl)
	local side = ctx.state.sides[owner.side]
	side.energy = side.energy + util.level_value(op.amount, lvl)
	util.emit(ctx, { e = "ENERGY", side = owner.side, energy = side.energy })
end

function OPS.turn_bonus(ctx, op, ref, owner, src, lvl)
	local side = ctx.state.sides[owner.side]
	side.turn_bonus = side.turn_bonus + util.level_value(op.amount, lvl) + plus_for(op, src)
	util.emit(ctx, { e = "SIDE_BUFF", side = owner.side, buff = "turn_bonus", value = side.turn_bonus })
end

function OPS.next_card_bonus(ctx, op, ref, owner, src, lvl)
	local side = ctx.state.sides[owner.side]
	side.next_card_bonus = side.next_card_bonus + util.level_value(op.amount, lvl)
	util.emit(ctx, { e = "SIDE_BUFF", side = owner.side, buff = "next_card_bonus", value = side.next_card_bonus })
end

local SIDE_OPS = { draw = true, energy = true, turn_bonus = true, next_card_bonus = true, self_damage = true }

-- выполнить список операций
-- owner — ref источника, target — выбранная цель (или nil), src — источник урона карты (или nil), lvl — уровень заклинания
function M.run_ops(ctx, owner, ops, target, src, lvl)
	if src and src.plus then src.plus_op = M.primary_op(ops) end
	for _, op in ipairs(ops) do
		if ctx.state.phase == "over" then return end
		local fn = OPS[op.op]
		if not fn then error("unknown op: " .. tostring(op.op)) end
		if op.amount and util.level_value(op.amount, lvl) == 0 then
			-- на этом уровне заклинания операции ещё нет
		elseif SIDE_OPS[op.op] then
			fn(ctx, op, nil, owner, src, lvl)
		else
			for _, ref in ipairs(M.resolve_targets(ctx, owner, op.to, target)) do
				if ctx.state.phase == "over" then return end
				if util.alive(ctx.state, ref) then fn(ctx, op, ref, owner, src, lvl) end
			end
		end
	end
end

function M.has_damage(ops)
	for _, op in ipairs(ops) do
		if op.op == "damage" then return true end
	end
	return false
end

links.effects = M

return M
