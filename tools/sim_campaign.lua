-- Симулятор кампании: боты-игроки идут по этапам с настоящей экономикой, без рекламы и покупок.
--   luajit tools/sim_campaign.lua [игроков=6] [seed=1] [сложность игрока=normal] [до этапа=45]
-- Обычно запускается по частям: powershell -File tools/sim_campaign.ps1
-- Строка на этап: S <этап> <попыток> <побед с первой> <игроков дошло> <золото> <ур. отряда> <ходов> <звёзд> <застряли> <боёв>
package.path = "./?.lua;" .. package.path

local lib = dofile("tools/sim_lib.lua")
local rng = require("game.core.rng")
local campaign = require("game.meta.campaign")
local economy = require("game.meta.economy")

local PLAYERS = tonumber(arg[1]) or 6
local SEED = tonumber(arg[2]) or 1
lib.SKILL = arg[3] or "normal"
local LAST = tonumber(arg[4]) or 45
local MAX_TRIES = 25

local stat = {}
for n = 1, LAST do stat[n] = { tries = 0, first = 0, players = 0, gold = 0, lvl = 0, turns = 0, stars = 0, battles = 0, stuck = 0 } end

for k = 1, PLAYERS do
	local pl = lib.new_player(SEED * 1000 + k)
	local p, tries = pl.p, 0
	while p.stage <= LAST do
		local no = p.stage
		local st = stat[no]
		if tries == 0 then st.players = st.players + 1 end
		tries = tries + 1
		local team = lib.pick_team(p, pl.r)
		local won, _, killed, dealt, turns, hp_left = lib.fight(p, no, team, rng.range(pl.r, 1, 1000000))
		st.battles, st.turns = st.battles + 1, st.turns + turns
		lib.track(p, killed, turns)
		if won then
			st.lvl, st.tries = st.lvl + lib.team_level(p, team), st.tries + tries
			if tries == 1 then st.first = st.first + 1 end
			local rep = campaign.on_win(p, no, hp_left)
			st.stars = st.stars + rep.stars
			if rep.chest then economy.open_chest(p, rep.chest) end
			st.gold = st.gold + p.gold
			tries = 0
		else
			campaign.on_lose(p, no, dealt, killed)
			if tries >= MAX_TRIES then
				st.tries, st.stuck = st.tries + tries, st.stuck + 1
				break
			end
		end
		lib.after_battle(pl)
	end
	print(string.format("P %d %d %d %d %d", k, p.stage, pl.battles, math.ceil(pl.battles / lib.BATTLES_PER_DAY), campaign.total_stars(p)))
end

for n = 1, LAST do
	local s = stat[n]
	if s.players > 0 then
		print(string.format("S %d %d %d %d %d %.2f %d %d %d %d", n, s.tries, s.first, s.players, s.gold, s.lvl, s.turns, s.stars, s.stuck, s.battles))
	end
end
