-- Симулятор баланса: бот против бота, случайные отряды из 12 героев.
--   luajit tools/sim.lua [боёв=2000] [сложность=normal] [seed=1]
-- Выводит: винрейт первого хода, длину боя, долю Ярости и «последнего рубежа», винрейт героев.
package.path = "./?.lua;" .. package.path

local match = require("game.core.match")
local bot = require("game.ai.bot")
local rng = require("game.core.rng")
local heroes_db = require("game.data.heroes_db")
local spells_db = require("game.data.spells_db")
local T = require("game.data.tuning")

local N = tonumber(arg[1]) or 2000
local DIFF = arg[2] or "normal"
local SEED = tonumber(arg[3]) or 1
local SECONDS_PER_TURN = 5 -- грубая оценка: ход человека ~8 с, ход бота ~2 с

local r = rng.new(SEED)
local spells = {}
for _, id in ipairs(spells_db.base) do spells[#spells + 1] = { id = id, lvl = 1 } end

local function random_team()
	local pool = {}
	for i, id in ipairs(heroes_db.order) do pool[i] = id end
	rng.shuffle(r, pool)
	return { pool[1], pool[2], pool[3], pool[4] }
end

local function all_dead(state, side_id)
	for _, h in ipairs(state.sides[side_id].heroes) do
		if h.alive then return false end
	end
	return true
end

local stats = {
	first_wins = 0, turns = {}, fury = 0, last_stand = 0, timeouts = 0,
	hero = {}, cmdr_hp_left = 0,
}
for _, id in ipairs(heroes_db.order) do stats.hero[id] = { games = 0, wins = 0, died = 0 } end

local t0 = os.clock()
for g = 1, N do
	local teams = { A = random_team(), B = random_team() }
	local seed = rng.next(r)
	local s = match.new({
		seed = seed, first = "A",
		sides = { A = { heroes = teams.A, spells = spells }, B = { heroes = teams.B, spells = spells } },
	})
	local brains = { A = bot.new_brain(seed + 1, DIFF), B = bot.new_brain(seed + 2, DIFF) }
	local guard, last_stand = 0, false
	while s.phase ~= "over" and guard < 120 do
		bot.play_turn(s, brains[s.active])
		guard = guard + 1
		if s.phase ~= "over" and (all_dead(s, "A") or all_dead(s, "B")) then last_stand = true end
	end
	if s.phase ~= "over" then
		stats.timeouts = stats.timeouts + 1
	else
		if s.winner == "A" then stats.first_wins = stats.first_wins + 1 end
		stats.turns[#stats.turns + 1] = s.turn
		if require("game.core.rules").fury(s) > 0 then stats.fury = stats.fury + 1 end
		if last_stand then stats.last_stand = stats.last_stand + 1 end
		stats.cmdr_hp_left = stats.cmdr_hp_left + s.sides[s.winner].commander.hp
		for _, side_id in ipairs({ "A", "B" }) do
			for _, h in ipairs(s.sides[side_id].heroes) do
				local hs = stats.hero[h.def]
				hs.games = hs.games + 1
				if s.winner == side_id then hs.wins = hs.wins + 1 end
				if not h.alive then hs.died = hs.died + 1 end
			end
		end
	end
end
local elapsed = os.clock() - t0

local done = #stats.turns
table.sort(stats.turns)
local sum = 0
for _, t in ipairs(stats.turns) do sum = sum + t end
local function pct(a, b) return b > 0 and (100 * a / b) or 0 end
local function q(p) return stats.turns[math.max(1, math.floor(done * p + 0.5))] or 0 end

print(string.format("Боёв: %d (сложность %s, seed %d), %.1f с, %.1f мс/бой", N, DIFF, SEED, elapsed, 1000 * elapsed / N))
print(string.format("Не закончились за 120 ходов: %d", stats.timeouts))
print(string.format("Винрейт первого хода: %.1f%%  (второму +%d Щита)", pct(stats.first_wins, done), T.second_player_shield))
print(string.format("Ходов (обеих сторон): среднее %.1f, медиана %d, p10 %d, p90 %d", sum / done, q(0.5), q(0.1), q(0.9)))
print(string.format("Оценка длины боя: ~%d с (медиана, %d с на ход)", q(0.5) * SECONDS_PER_TURN, SECONDS_PER_TURN))
print(string.format("Дошли до Ярости (раунд %d+): %.1f%%", T.fury_start_round, pct(stats.fury, done)))
print(string.format("Был «последний рубеж»: %.1f%%", pct(stats.last_stand, done)))
print(string.format("HP Командира победителя в среднем: %.1f", stats.cmdr_hp_left / done))
print("\nГерой          роль     игр   винрейт  погиб")
local rows = {}
for _, id in ipairs(heroes_db.order) do rows[#rows + 1] = id end
table.sort(rows, function(a, b)
	return pct(stats.hero[a].wins, stats.hero[a].games) > pct(stats.hero[b].wins, stats.hero[b].games)
end)
for _, id in ipairs(rows) do
	local hs = stats.hero[id]
	print(string.format("%-14s %-8s %5d   %5.1f%%  %5.1f%%", id, heroes_db.heroes[id].role, hs.games,
		pct(hs.wins, hs.games), pct(hs.died, hs.games)))
end
