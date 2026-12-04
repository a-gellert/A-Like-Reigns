-- Проверка команд. Возвращает true или false, reason.
-- Команды одинаковы для игрока, бота и P2P:
--   { t = "PLAY_CARD", side = "A", card_uid = 12, target = { side = "B", slot = 2 } }  -- slot 0 = Командир
--   { t = "MULLIGAN",  side = "A", hand_uids = { 14, 17 } }
--   { t = "END_TURN",  side = "A" }

local util = require("game.core.util")
local cards = require("game.core.cards")
local rules = require("game.core.rules")
local T = require("game.data.tuning")

local M = {}

function M.card_playable(state, card)
	local side = state.sides[card.side]
	if not util.index_of(side.hand, card.uid) then return false, "not_in_hand" end
	if card.owner and not side.heroes[card.owner].alive then return false, "owner_dead" end
	if side.energy < cards.get(card.def).cost then return false, "no_energy" end
	return true
end

function M.validate(state, cmd)
	if state.phase == "over" then return false, "game_over" end
	if type(cmd) ~= "table" then return false, "bad_command" end
	if cmd.side ~= state.active then return false, "not_your_turn" end
	local side = state.sides[cmd.side]

	if cmd.t == "PLAY_CARD" then
		local card = state.cards[cmd.card_uid]
		if not card or card.side ~= cmd.side then return false, "no_card" end
		local ok, reason = M.card_playable(state, card)
		if not ok then return false, reason end
		if not rules.is_legal_target(state, card, cmd.target) then return false, "bad_target" end
		return true

	elseif cmd.t == "MULLIGAN" then
		if side.mulligan_used then return false, "mulligan_used" end
		if side.cards_played > 0 then return false, "mulligan_after_play" end
		if side.energy < T.mulligan_cost then return false, "no_energy" end
		local uids = cmd.hand_uids or {}
		if #uids == 0 or #uids > T.mulligan_max then return false, "bad_count" end
		local seen = {}
		for _, uid in ipairs(uids) do
			if seen[uid] or not util.index_of(side.hand, uid) then return false, "not_in_hand" end
			seen[uid] = true
		end
		return true

	elseif cmd.t == "END_TURN" then
		return true
	end
	return false, "bad_command"
end

return M
