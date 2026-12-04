-- Бот: жадный перебор «карта × цель» на копиях состояния, по одной команде за вызов.
-- main.script вызывает next_command с паузой 0,5–0,7 с, пока бот не вернёт END_TURN.
-- Случайность бота — свой RNG (brain.rng), RNG матча бот не трогает (иначе P2P/реплей разойдутся).

local util = require("game.core.util")
local rng = require("game.core.rng")
local match = require("game.core.match")

local M = {}

local NOISE = { easy = 5.0, normal = 1.0, hard = 0.0 }

M.W = {
	commander_hp = 1.6, commander_shield = 0.6,
	hero_alive = 7.0, hero_hp = 1.0, hero_shield = 0.5, tank_alive = 3.0,
	poison = 0.8, strike_bonus = 0.8, atk_mod = 1.0, hand_card = 0.3,
	win = 1000000,
}

function M.new_brain(seed, difficulty)
	return { rng = rng.new(seed or 7), difficulty = difficulty or "normal" }
end

local function side_value(state, side_id, W)
	local side = state.sides[side_id]
	local c = side.commander
	local v = c.hp * W.commander_hp + c.shield * W.commander_shield
	if c.statuses.poison then v = v - c.statuses.poison.dmg * c.statuses.poison.turns * W.poison end
	for _, h in ipairs(side.heroes) do
		if h.alive then
			v = v + W.hero_alive + h.hp * W.hero_hp + h.shield * W.hero_shield
			if h.role == "tank" then v = v + W.tank_alive end
			local s = h.statuses
			if s.poison then v = v - s.poison.dmg * s.poison.turns * W.poison end
			if s.strike_bonus then v = v + s.strike_bonus * W.strike_bonus end
			if s.atk_mod then v = v + s.atk_mod.v * W.atk_mod end
		end
	end
	v = v + #side.hand * W.hand_card
	return v
end

function M.evaluate(state, side_id, W)
	W = W or M.W
	if state.winner then
		return state.winner == side_id and W.win or -W.win
	end
	return side_value(state, side_id, W) - side_value(state, util.other(side_id), W)
end

function M.next_command(state, brain)
	local side_id = state.active
	local noise = NOISE[brain.difficulty] or 0
	local best_cmd = nil
	local best_score = M.evaluate(state, side_id) + 0.01
	for _, play in ipairs(match.legal_plays(state)) do
		local cmd = { t = "PLAY_CARD", side = side_id, card_uid = play.card_uid, target = play.target }
		local p = match.preview(state, cmd)
		if p then
			local score = M.evaluate(p.state, side_id)
			if noise > 0 then score = score + rng.float(brain.rng) * noise end
			if score > best_score then best_cmd, best_score = cmd, score end
		end
	end
	return best_cmd or { t = "END_TURN", side = side_id }
end

-- весь ход бота разом (для симулятора)
function M.play_turn(state, brain, max_actions)
	local log = {}
	for _ = 1, max_actions or 12 do
		if state.phase == "over" then break end
		local cmd = M.next_command(state, brain)
		local ok, ev = match.apply(state, cmd)
		assert(ok, "bot made illegal command: " .. tostring(ev))
		log[#log + 1] = cmd
		if cmd.t == "END_TURN" then return log end
	end
	if state.phase ~= "over" then
		match.apply(state, { t = "END_TURN", side = state.active })
		log[#log + 1] = { t = "END_TURN" }
	end
	return log
end

return M
