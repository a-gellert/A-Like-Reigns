-- Индекс всех карт: карты героев + заклинания Командира, по id.
-- Каждая карта: { id, cost, target, ops, category, owner_kind = "hero"|"commander", hero = <hero id>|nil }

local heroes_db = require("game.data.heroes_db")
local spells_db = require("game.data.spells_db")

local M = {}

M.by_id = {}

for _, hero_id in ipairs(heroes_db.order) do
	local h = heroes_db.heroes[hero_id]
	for _, c in ipairs(h.cards) do
		M.by_id[c.id] = {
			id = c.id, cost = c.cost, target = c.target, ops = c.ops,
			category = c.category, owner_kind = "hero", hero = hero_id,
		}
	end
end

for _, spell_id in ipairs(spells_db.order) do
	local s = spells_db.spells[spell_id]
	M.by_id[spell_id] = {
		id = spell_id, cost = s.cost, target = s.target, ops = s.ops,
		category = "spell", owner_kind = "commander",
	}
end

function M.get(id)
	return M.by_id[id]
end

function M.hero(id)
	return heroes_db.heroes[id]
end

function M.passive(id)
	local h = heroes_db.heroes[id]
	return h and h.passive or nil
end

return M
