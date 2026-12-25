-- Пассивки героев и события хода: начало боя, начало/конец хода, получение урона.

local util = require("game.core.util")
local cards = require("game.core.cards")
local links = require("game.core.links")
local traits_db = require("game.data.traits_db")

local M = {}

-- effects/rules регистрируются в links (разрыв циклического require для сборщика Defold).
local function get_effects() return links.effects end

local function run_passives(ctx, side_id, trigger)
	for _, ref in ipairs(util.alive_heroes(ctx.state, side_id)) do
		local h = util.unit(ctx.state, ref)
		local p = cards.passive(h.def)
		if p and p.trigger == trigger then
			util.emit(ctx, { e = "PASSIVE", target = ref, hero = h.def, trigger = trigger })
			get_effects().run_ops(ctx, ref, p.ops, nil, nil, 1)
		end
		if ctx.state.phase == "over" then return end
	end
end

-- Черта Командира (game/data/traits_db.lua): те же операции, источник — Командир (слот 0).
local function run_trait(ctx, side_id, trigger)
	local state = ctx.state
	if state.phase == "over" then return end
	local trait = traits_db.traits[state.sides[side_id].trait or ""]
	if not trait or trait.trigger ~= trigger then return end
	local ref = util.ref(side_id, 0)
	util.emit(ctx, { e = "TRAIT", target = ref, trait = state.sides[side_id].trait })
	get_effects().run_ops(ctx, ref, trait.ops, nil, nil, 1)
end

-- погиб герой стороны side_id
function M.on_hero_death(ctx, side_id)
	run_trait(ctx, side_id, "on_ally_death")
end

function M.battle_start(ctx)
	run_passives(ctx, "A", "on_battle_start")
	run_passives(ctx, "B", "on_battle_start")
end

-- яд срабатывает в начале хода отравленной стороны, игнорирует Щит
function M.turn_start(ctx, side_id)
	local state = ctx.state
	local units = util.alive_heroes(state, side_id)
	units[#units + 1] = util.ref(side_id, 0)
	for _, ref in ipairs(units) do
		if state.phase == "over" then return end
		local u = util.unit(state, ref)
		local p = u.statuses.poison
		if p and util.alive(state, ref) then
			p.turns = p.turns - 1
			if p.turns <= 0 then u.statuses.poison = nil end
			links.rules.deal_damage(ctx, nil, ref, p.dmg, { kind = "poison" })
		end
	end
end

function M.turn_end(ctx, side_id)
	local state = ctx.state
	run_passives(ctx, side_id, "on_turn_end")
	run_trait(ctx, side_id, "on_turn_end")
	if state.phase == "over" then return end
	for _, h in ipairs(state.sides[side_id].heroes) do
		local m = h.statuses.atk_mod
		if m then
			m.turns = m.turns - 1
			if m.turns <= 0 then h.statuses.atk_mod = nil end
		end
	end
end

function M.on_damaged(ctx, ref)
	local h = util.unit(ctx.state, ref)
	local p = cards.passive(h.def)
	if p and p.trigger == "on_damaged" then
		util.emit(ctx, { e = "PASSIVE", target = ref, hero = h.def, trigger = "on_damaged" })
		get_effects().run_ops(ctx, ref, p.ops, nil, nil, 1)
	end
end

links.triggers = M

return M
