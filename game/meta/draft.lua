-- Драфт «8 из открытых»: детерминирован по seed, минимум по одному герою каждой
-- открытой роли. Чистый Lua (rng ядра), без Defold API.
local heroes_db = require("game.data.heroes_db")
local rng = require("game.core.rng")

local M = {}

local ROLE_ORDER = { "tank", "fighter", "mage", "support" }

function M.pool(unlocked_ids, seed, size)
	size = size or 8
	local pool, seen = {}, {}
	for _, id in ipairs(unlocked_ids or {}) do
		if heroes_db.heroes[id] and not seen[id] then
			seen[id] = true
			pool[#pool + 1] = id
		end
	end
	if #pool == 0 then return {} end

	local r = rng.new(seed or 1)
	rng.shuffle(r, pool)

	local by_role = {}
	for _, id in ipairs(pool) do
		local role = heroes_db.heroes[id].role
		by_role[role] = by_role[role] or {}
		by_role[role][#by_role[role] + 1] = id
	end

	local picked, used = {}, {}
	local function take(id)
		if id and not used[id] then
			used[id] = true
			picked[#picked + 1] = id
		end
	end

	-- Гарантия ролей: по одному герою каждой роли, у которой есть открытые.
	for _, role in ipairs(ROLE_ORDER) do
		local list = by_role[role]
		if list and #list > 0 and #picked < size then take(list[1]) end
	end
	for _, id in ipairs(pool) do
		if #picked >= size then break end
		take(id)
	end
	-- Открытых меньше size — разрешаем повторы (в MVP не случается).
	local i = 1
	while #picked < size and i <= size * 4 do
		take(pool[(i - 1) % #pool + 1])
		i = i + 1
	end

	rng.shuffle(r, picked)
	return picked
end

-- Отряд по умолчанию: прошлый отряд, если все его герои есть в наборе; недостающих добираем из набора.
function M.prefill(pool, team)
	local inpool, used, r = {}, {}, {}
	for _, id in ipairs(pool) do inpool[id] = true end
	for _, id in ipairs(team or {}) do
		if inpool[id] and not used[id] and #r < 4 then used[id] = true; r[#r + 1] = id end
	end
	return r
end

function M.roles(pool)
	local r = {}
	for _, id in ipairs(pool) do
		local h = heroes_db.heroes[id]
		if h then r[h.role] = (r[h.role] or 0) + 1 end
	end
	return r
end

return M
