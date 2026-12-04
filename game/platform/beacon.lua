-- Маяк для headless-smoke: window.__game = {...} в координатах окна (сверху вниз).
-- Работает только в HTML5-сборке; вне неё — no-op.
local layout = require("game.view.layout")
local commands = require("game.core.commands")
local app_state = require("game.app_state")

local M = {}

local function point(L, vx, vy)
	local sx, sy = layout.to_screen(L, vx, vy)
	return math.floor(sx + 0.5), math.floor(L.window_h - sy + 0.5)
end

local function send(snap)
	if not html5 or not json then return end
	local ok = pcall(function()
		html5.run("window.__game = " .. json.encode(snap))
	end)
	if not ok then return end
end

function M.battle(self, state)
	if not self.bv or not state then return end
	local bv = self.bv
	local L = bv.L
	local snap = {
		screen = "battle",
		stage = app_state.stage_no,
		turn = state.turn,
		active = state.active,
		winner = state.winner,
		hand = {},
		slots = {},
		buttons = {},
	}

	if self.hv and self.hv.order then
		for _, uid in ipairs(self.hv.order) do
			local c = self.hv.cards[uid]
			local card = state.cards[uid]
			if c and card then
				local x, y = point(L, c.x, c.y)
				snap.hand[#snap.hand + 1] = {
					uid = uid, def = card.def, x = x, y = y,
					playable = commands.card_playable(state, card) and true or false,
				}
			end
		end
	end

	for key, u in pairs(bv.slots) do
		local side = key:sub(1, 1)
		local slot = tonumber(key:sub(2)) or 0
		local unit = slot == 0 and state.sides[side].commander or state.sides[side].heroes[slot]
		if unit then
			local x, y = point(L, u.center.x, u.center.y)
			snap.slots[key] = {
				x = x, y = y,
				hp = slot == 0 and unit.hp or math.max(unit.hp, 0),
				alive = slot == 0 and (unit.hp > 0) or (unit.alive == true),
			}
		end
	end

	local e = bv.S.end_turn
	local ex, ey = point(L, e.x, e.y)
	snap.buttons.end_turn = { x = ex, y = ey }
	local m = bv.S.mulligan
	local mx, my = point(L, m.x, m.y)
	snap.buttons.mulligan = { x = mx, y = my }

	send(snap)
end

function M.screen(name, extra)
	local snap = { screen = name }
	if extra then
		for k, v in pairs(extra) do snap[k] = v end
	end
	send(snap)
end

return M
