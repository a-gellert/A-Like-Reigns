-- Подбор силы врагов: для каждого этапа ищет HP Командира (и уровень героев), при которых боты-игроки
-- с честно накопленным прогрессом побеждают с первой попытки в нужной доле боёв.
--   luajit tools/calibrate.lua [seed=1] [игроков=24] ["5,10,25" — только эти этапы] > строки TUNE для stages_db.lua
package.path = "./?.lua;" .. package.path
local lib = dofile("tools/sim_lib.lua")
local stages_db = require("game.data.stages_db")
local rng = require("game.core.rng")

local SEED, N = tonumber(arg[1]) or 1, tonumber(arg[2]) or 24
local ONLY
if arg[3] then
	ONLY = {}
	for n in arg[3]:gmatch("%d+") do ONLY[tonumber(n)] = true end
end
local players = {}
for i = 1, N do players[i] = lib.new_player(SEED * 1000 + i) end

local function rate(no, tag)
	local wins = 0
	for i, pl in ipairs(players) do
		for k = 1, 2 do
			local team = lib.pick_team(pl.p, pl.r)
			if lib.fight(pl.p, no, team, SEED * 77777 + i * 131 + k * 17 + no * 7 + tag) then wins = wins + 1 end
		end
	end
	return wins / (N * 2)
end

local function avg_lvl()
	local s = 0
	for _, pl in ipairs(players) do s = s + lib.team_level(pl.p, lib.pick_team(pl.p, pl.r)) end
	return s / N
end

for no = 1, stages_db.MAX_STAGE do
	local st = stages_db.get(no)
	if no >= 2 and (not ONLY or ONLY[no]) then
		local target = st.boss and 0.5 or (st.enemy.trait and 0.72 or 0.85)
		if no <= 4 then target = 0.92 end
		local lo_hp, hi_hp = 13 + math.floor(no / 5), (st.boss and 30 or 24) + math.floor(no / 3)
		local want = math.floor(lo_hp + (hi_hp - lo_hp) * (st.boss and 0.75 or 0.55))
		-- уровень: тот, при котором доля побед ближе всего к цели с «обычным» здоровьем
		local base = math.max(1, math.floor(avg_lvl() + 0.5))
		local best_lvl, best_d = base, 9
		for lvl = math.max(1, base - 2), math.min(7, base + 2) do
			stages_db.tune(no, want, lvl)
			local d = math.abs(rate(no, lvl) - target)
			if d < best_d - 0.02 then best_lvl, best_d = lvl, d end
		end
		-- здоровье: деление отрезка
		local lo, hi, hp, got = lo_hp, hi_hp, want, nil
		for _ = 1, 4 do
			hp = math.floor((lo + hi) / 2 + 0.5)
			stages_db.tune(no, hp, best_lvl)
			got = rate(no, 50)
			if math.abs(got - target) < 0.04 then break end
			if got > target then lo = hp else hi = hp end
			if hi - lo <= 1 then break end
		end
		print(string.format("\t[%d] = { %d, %d }, -- %d %%", no, hp, best_lvl, got * 100 + 0.5))
		io.stdout:flush()
	end
	for _, pl in ipairs(players) do lib.clear_stage(pl, no) end
end
