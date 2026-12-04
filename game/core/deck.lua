-- Колода, рука, сброс: добор, перетасовка сброса, сжигание карт погибшего героя.

local rng = require("game.core.rng")
local util = require("game.core.util")
local T = require("game.data.tuning")

local M = {}

-- если колода пуста — замешать сброс
function M.refill(ctx, side_id)
	local side = ctx.state.sides[side_id]
	if #side.deck > 0 or #side.discard == 0 then return end
	for i = 1, #side.discard do side.deck[#side.deck + 1] = side.discard[i] end
	side.discard = {}
	rng.shuffle(ctx.state.rng, side.deck)
	util.emit(ctx, { e = "SHUFFLE", side = side_id, count = #side.deck })
end

-- добрать до n карт с учётом лимита руки; возвращает число добранных
function M.draw(ctx, side_id, n)
	local side = ctx.state.sides[side_id]
	local got = 0
	for _ = 1, n do
		if #side.hand >= T.hand_max then break end
		M.refill(ctx, side_id)
		if #side.deck == 0 then break end
		local uid = table.remove(side.deck)
		side.hand[#side.hand + 1] = uid
		got = got + 1
		util.emit(ctx, { e = "DRAW", side = side_id, card_uid = uid })
	end
	return got
end

local function burn_zone(ctx, side_id, zone_name, slot)
	local state = ctx.state
	local zone = state.sides[side_id][zone_name]
	for i = #zone, 1, -1 do
		local card = state.cards[zone[i]]
		if card.owner == slot then
			table.remove(zone, i)
			card.burned = true
			util.emit(ctx, { e = "BURN", side = side_id, card_uid = card.uid, zone = zone_name })
		end
	end
end

-- гибель героя: все его карты сгорают в руке, колоде и сбросе
function M.burn_hero(ctx, side_id, slot)
	burn_zone(ctx, side_id, "hand", slot)
	burn_zone(ctx, side_id, "deck", slot)
	burn_zone(ctx, side_id, "discard", slot)
end

return M
