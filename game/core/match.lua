-- Публичный API боя. Чистый Lua, без Defold API.
--
--   local state, events = match.new(setup)
--   local ok, events_or_reason = match.apply(state, cmd)
--
-- setup = {
--   seed = 123, first = "A",
--   sides = {
--     A = { heroes = { "paladin", { id = "warrior", lvl = 3, hp = 5, skin = "..." }, ... },
--           spells = { { id = "lightning", lvl = 1 }, ... }, commander_hp = 20, golden_slot = nil,
--           trait = "regen" (черта Командира, game/data/traits_db.lua) },
--     B = { ... },
--   },
-- }
-- Состояние — простые таблицы без функций: копируется, сериализуется, хешируется (checksum.lua).

local util = require("game.core.util")
local rng = require("game.core.rng")
local cards = require("game.core.cards")
local deck = require("game.core.deck")
local rules = require("game.core.rules")
local effects = require("game.core.effects")
local triggers = require("game.core.triggers")
local commands = require("game.core.commands")
local T = require("game.data.tuning")
local growth = require("game.data.growth")

local M = {}

local function new_side(state, side_id, cfg)
	local side = {
		commander = { hp = cfg.commander_hp or T.commander_hp, max_hp = cfg.commander_hp or T.commander_hp,
			shield = 0, statuses = {} },
		heroes = {}, deck = {}, hand = {}, discard = {},
		energy = 0, mulligan_used = false, cards_played = 0, turn_bonus = 0, next_card_bonus = 0,
		turns_taken = 0, trait = cfg.trait,
	}
	for i, entry in ipairs(cfg.heroes or {}) do
		local id = type(entry) == "table" and entry.id or entry
		local def = cards.hero(id)
		assert(def, "unknown hero: " .. tostring(id))
		local lvl = type(entry) == "table" and entry.lvl or 1
		local grow = growth.at(lvl)
		local hp = (type(entry) == "table" and entry.hp or def.hp) + grow.hp
		local golden = cfg.golden_slot == i
		if golden then hp = hp + T.golden_hp end
		side.heroes[i] = {
			slot = i, def = id, role = def.role, hp = hp, max_hp = hp, shield = 0,
			statuses = {}, alive = true, golden = golden or nil,
			skin = type(entry) == "table" and entry.skin or nil, lvl = lvl > 1 and lvl or nil,
		}
		for ci, c in ipairs(def.cards) do
			local uid = state.next_uid
			state.next_uid = uid + 1
			local plus = grow.plus[ci] or 0
			state.cards[uid] = { uid = uid, def = c.id, side = side_id, owner = i, plus = plus > 0 and plus or nil }
			side.deck[#side.deck + 1] = uid
		end
	end
	for _, sp in ipairs(cfg.spells or {}) do
		assert(cards.get(sp.id), "unknown spell: " .. tostring(sp.id))
		local uid = state.next_uid
		state.next_uid = uid + 1
		state.cards[uid] = { uid = uid, def = sp.id, side = side_id, owner = nil, lvl = sp.lvl or 1 }
		side.deck[#side.deck + 1] = uid
	end
	return side
end

local function start_turn(ctx, side_id)
	local state = ctx.state
	local side = state.sides[side_id]
	state.turn = state.turn + 1
	state.active = side_id
	side.turns_taken = side.turns_taken + 1
	side.energy = T.energy
	if state.turn == 1 and T.first_turn_energy then side.energy = T.first_turn_energy end -- первый ход партии слабее
	side.mulligan_used = false
	side.cards_played = 0
	util.emit(ctx, { e = "TURN", side = side_id, turn = state.turn, fury = rules.fury(state) })

	triggers.turn_start(ctx, side_id)
	if state.phase == "over" then return end

	if not (T.skip_first_draw and side.turns_taken == 1) then
		local n = (#side.hand == 0) and T.draw_if_empty or T.draw_per_turn
		n = n + rules.side_passive_sum(state, side_id, "draw_bonus")
		deck.draw(ctx, side_id, n)
	end
	util.emit(ctx, { e = "ENERGY", side = side_id, energy = side.energy })
end

function M.new(setup)
	local state = {
		seed = setup.seed or 1,
		rng = rng.new(setup.seed or 1),
		turn = 0,
		active = setup.first or "A",
		phase = "main",
		winner = nil,
		sides = {},
		cards = {},
		next_uid = 1,
	}
	state.sides.A = new_side(state, "A", setup.sides.A)
	state.sides.B = new_side(state, "B", setup.sides.B)

	local ctx = { state = state, events = {} }
	rng.shuffle(state.rng, state.sides.A.deck)
	rng.shuffle(state.rng, state.sides.B.deck)
	deck.draw(ctx, "A", T.start_hand)
	deck.draw(ctx, "B", T.start_hand)

	local second = util.other(state.active)
	rules.add_shield(ctx, util.ref(second, 0), T.second_player_shield)
	triggers.battle_start(ctx)
	start_turn(ctx, state.active)
	return state, ctx.events
end

local function play_card(ctx, cmd)
	local state = ctx.state
	local card = state.cards[cmd.card_uid]
	local def = cards.get(card.def)
	local side = state.sides[card.side]

	side.energy = side.energy - def.cost
	table.remove(side.hand, util.index_of(side.hand, card.uid))
	side.cards_played = side.cards_played + 1

	local owner = util.ref(card.side, card.owner or 0)
	util.emit(ctx, { e = "PLAY", side = card.side, card_uid = card.uid, def = card.def,
		owner = owner, target = cmd.target, energy = side.energy })

	-- одноразовые бонусы забирает первая карта с уроном
	local bonus = 0
	if effects.has_damage(def.ops) then
		bonus = side.next_card_bonus
		side.next_card_bonus = 0
		if card.owner then
			local h = side.heroes[card.owner]
			bonus = bonus + (h.statuses.strike_bonus or 0)
			h.statuses.strike_bonus = nil
		end
	end

	local src = { side = card.side, slot = card.owner or 0, card = def, bonus = bonus, plus = card.plus }
	effects.run_ops(ctx, owner, def.ops, cmd.target, src, card.lvl)

	if card.owner and not side.heroes[card.owner].alive then
		card.burned = true
		util.emit(ctx, { e = "BURN", side = card.side, card_uid = card.uid, zone = "play" })
	else
		side.discard[#side.discard + 1] = card.uid
	end
end

local function mulligan(ctx, cmd)
	local state = ctx.state
	local side = state.sides[cmd.side]
	side.energy = side.energy - T.mulligan_cost
	side.mulligan_used = true
	for _, uid in ipairs(cmd.hand_uids) do
		table.remove(side.hand, util.index_of(side.hand, uid))
		side.deck[#side.deck + 1] = uid
	end
	rng.shuffle(state.rng, side.deck)
	util.emit(ctx, { e = "MULLIGAN", side = cmd.side, card_uids = cmd.hand_uids, energy = side.energy })
	deck.draw(ctx, cmd.side, #cmd.hand_uids)
end

local function end_turn(ctx, cmd)
	local state = ctx.state
	triggers.turn_end(ctx, cmd.side)
	state.sides[cmd.side].turn_bonus = 0
	if state.phase == "over" then return end
	start_turn(ctx, util.other(cmd.side))
end

function M.apply(state, cmd)
	local ok, reason = commands.validate(state, cmd)
	if not ok then return false, reason end
	local ctx = { state = state, events = {} }
	if cmd.t == "PLAY_CARD" then
		play_card(ctx, cmd)
	elseif cmd.t == "MULLIGAN" then
		mulligan(ctx, cmd)
	elseif cmd.t == "END_TURN" then
		end_turn(ctx, cmd)
	end
	return true, ctx.events
end

-- все легальные розыгрыши карт активной стороны: { { card_uid, target }, ... }
function M.legal_plays(state)
	local r = {}
	if state.phase == "over" then return r end
	local side = state.sides[state.active]
	for _, uid in ipairs(side.hand) do
		local card = state.cards[uid]
		if commands.card_playable(state, card) then
			local targets = rules.legal_targets(state, card)
			if targets == nil then
				r[#r + 1] = { card_uid = uid }
			else
				for _, t in ipairs(targets) do r[#r + 1] = { card_uid = uid, target = t } end
			end
		end
	end
	return r
end

-- «сухой» розыгрыш на копии: для превью урона и черепа (docs/VISUAL.md, раздел 2)
-- ── Для одиночной игры: «Второе дыхание» (rewarded). Не команда и не часть P2P-протокола.
-- Снимает результат боя, возвращает Командира стороны к hp (6), ход переходит к ней.
function M.revive(state, side, hp)
	if not state or not state.sides or not state.sides[side] then return false end
	if state.phase ~= "over" then return false end
	local c = state.sides[side].commander
	if not c then return false end
	state.phase = "main"
	state.winner = nil
	c.hp = math.min(hp or 6, c.max_hp or (hp or 6))
	c.shield = 0
	c.statuses = {}
	-- Командир погиб посреди чужого хода: тот ход честно завершается (пассивки конца хода,
	-- истечение статусов, сброс бонуса хода), затем у возрождённой стороны начинается
	-- обычный ход — новый номер, энергия, сброс счётчиков Обмена, добор.
	local ctx = { state = state, events = {} }
	local other = util.other(side)
	if state.active == other then
		triggers.turn_end(ctx, other)
		state.sides[other].turn_bonus = 0
	end
	state.sides[side].turn_bonus = 0
	if state.phase == "over" then return true, ctx.events end
	start_turn(ctx, side)
	return true, ctx.events
end

function M.preview(state, cmd)
	local copy = util.copy(state)
	local ok, events = M.apply(copy, cmd)
	if not ok then return nil end
	local lethal = false
	if cmd.target then
		lethal = not util.alive(copy, cmd.target)
	end
	return { events = events, state = copy, lethal = lethal }
end

return M
