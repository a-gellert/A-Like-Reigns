-- Park-Miller (minimal standard). Детерминирован в Lua 5.1 (HTML5) и LuaJIT:
-- 16807 * (2^31 - 2) < 2^53, поэтому умножение точное в double.
-- Состояние — таблица { s = <int> }, её можно хранить в state матча и сериализовать.

local M = {}

local MOD = 2147483647
local MUL = 16807

function M.new(seed)
	local s = math.floor(tonumber(seed) or 1) % MOD
	if s <= 0 then s = s + MOD - 1 end
	return { s = s }
end

function M.next(r)
	r.s = (r.s * MUL) % MOD
	return r.s
end

-- целое в [a, b]
function M.range(r, a, b)
	local n = b - a + 1
	if n <= 1 then return a end
	return a + math.floor((M.next(r) - 1) / (MOD - 1) * n)
end

-- [0, 1)
function M.float(r)
	return (M.next(r) - 1) / (MOD - 1)
end

function M.shuffle(r, t)
	for i = #t, 2, -1 do
		local j = M.range(r, 1, i)
		t[i], t[j] = t[j], t[i]
	end
	return t
end

function M.pick(r, t)
	if #t == 0 then return nil end
	return t[M.range(r, 1, #t)]
end

return M
