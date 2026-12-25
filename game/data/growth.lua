-- Рост героя по уровням 1..7. Одна таблица для игрока и для врагов (враги получают lvl из этапа).
-- hp — прибавка к здоровью, plus[i] — прибавка к главному числу карты i (урон, щит или лечение).
local M = {}

M.MAX = 7

-- шаг уровня: что даёт переход с n-1 на n
M.STEPS = {
	[2] = { hp = 1 },
	[3] = { c1 = 1 },
	[4] = { hp = 1 },
	[5] = { c2 = 1 },
	[6] = { hp = 2 },
	[7] = { c1 = 1, c2 = 1 },
}

local CACHE = {}
for lvl = 1, M.MAX do
	local r = { hp = 0, plus = { 0, 0 } }
	for n = 2, lvl do
		local s = M.STEPS[n]
		r.hp = r.hp + (s.hp or 0)
		r.plus[1] = r.plus[1] + (s.c1 or 0)
		r.plus[2] = r.plus[2] + (s.c2 or 0)
	end
	CACHE[lvl] = r
end

function M.at(lvl)
	lvl = math.floor(tonumber(lvl) or 1)
	if lvl < 1 then lvl = 1 elseif lvl > M.MAX then lvl = M.MAX end
	return CACHE[lvl]
end

return M
