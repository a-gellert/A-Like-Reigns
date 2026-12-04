-- Общие помощники ядра. Без Defold API.
-- Ссылка на юнит: { side = "A"|"B", slot = 0..4 }, slot 0 — Командир.

local M = {}

function M.other(side)
	return side == "A" and "B" or "A"
end

function M.copy(t)
	if type(t) ~= "table" then return t end
	local r = {}
	for k, v in pairs(t) do
		r[k] = type(v) == "table" and M.copy(v) or v
	end
	return r
end

function M.unit(state, ref)
	local side = state.sides[ref.side]
	if ref.slot == 0 then return side.commander end
	return side.heroes[ref.slot]
end

function M.alive(state, ref)
	local u = M.unit(state, ref)
	if not u then return false end
	if ref.slot == 0 then return u.hp > 0 end
	return u.alive
end

function M.ref(side, slot)
	return { side = side, slot = slot }
end

function M.alive_heroes(state, side)
	local r = {}
	for i, h in ipairs(state.sides[side].heroes) do
		if h.alive then r[#r + 1] = M.ref(side, i) end
	end
	return r
end

function M.emit(ctx, ev)
	ev.n = #ctx.events + 1
	ctx.events[#ctx.events + 1] = ev
end

function M.index_of(t, v)
	for i = 1, #t do
		if t[i] == v then return i end
	end
	return nil
end

-- значение по уровню: число или таблица { lvl1, lvl2, ... }
function M.level_value(v, lvl)
	if type(v) ~= "table" then return v end
	lvl = math.max(1, math.min(lvl or 1, #v))
	return v[lvl]
end

return M
