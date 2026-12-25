-- Маяк для проверок в браузере: window.__game = {...} в координатах окна (сверху вниз).
-- Включается, только если страница заранее выставила window.__smoke; у игроков ничего не делает.
local layout = require("game.view.layout")
local commands = require("game.core.commands")
local app_state = require("game.app_state")

local M = {}

local on
local function enabled()
	if on == nil then
		on = false
		if html5 and json then
			local ok, v = pcall(html5.run, "window.__smoke ? '1' : '0'")
			on = ok and v == "1"
		end
	end
	return on
end

local function point(L, vx, vy)
	local sx, sy = layout.to_screen(L, vx, vy)
	return math.floor(sx + 0.5), math.floor(L.window_h - sy + 0.5)
end

local function send(snap)
	pcall(function() html5.run("window.__game = " .. json.encode(snap)) end)
end

-- кнопки верхнего слоя: { id = { x, y, on } }
local function buttons(self, L)
	local W = require("game.view.widgets")
	local r = {}
	for _, b in ipairs(self.ui and self.ui.list or {}) do
		if b.layer == self.ui.layer and b.on then
			local x, y = point(L, W.center(b.node))
			r[b.id] = { x = x, y = y, on = b.enabled and true or false }
		end
	end
	return r
end

local function common(self, L, name)
	local p = app_state.progress or {}
	return { screen = name, layer = self.ui and self.ui.layer or 0, buttons = buttons(self, L), hand = {}, slots = {},
		progress = { stage = p.stage, gold = p.gold }, paused = app_state.paused, w = L.window_w, h = L.window_h }
end

-- каждый кадр из update экрана: снимок раз в 0,15 с
function M.tick(self, dt, fn)
	if not enabled() then return end
	self.beacon_t = (self.beacon_t or 0) + dt
	if self.beacon_t >= 0.15 then self.beacon_t = 0; fn(self) end
end

function M.battle(self, state)
	if not enabled() or not self.bv or not state then return end
	local L = self.bv.L
	local snap = common(self, L, "battle")
	snap.stage, snap.turn, snap.active, snap.winner = app_state.stage_no, state.turn, state.active, state.winner
	snap.energy = state.sides.A.energy
	snap.result = self.result ~= nil
	snap.busy = self.fx ~= nil or self.input_locked == true
	local n = self.hv and #self.hv.order or 0
	for i, uid in ipairs(self.hv and self.hv.order or {}) do
		local c, card = self.hv.cards[uid], state.cards[uid]
		if c and card then
			-- карты лежат внахлёст: нажимать надо на видимый левый край
			local x, y = point(L, c.x - (i < n and self.bv.S.hand.card_w * 0.32 or 0), c.y)
			snap.hand[#snap.hand + 1] = { uid = uid, def = card.def, x = x, y = y, playable = commands.card_playable(state, card) and true or false }
		end
	end
	for key, u in pairs(self.bv.slots) do
		local side, index = key:sub(1, 1), tonumber(key:sub(2)) or 0
		local unit = index == 0 and state.sides[side].commander or state.sides[side].heroes[index]
		if unit then
			local x, y = point(L, u.center.x, u.center.y)
			snap.slots[key] = { x = x, y = y, hp = math.max(0, unit.hp), alive = index == 0 and unit.hp > 0 or unit.alive == true }
		end
	end
	send(snap)
end

function M.screen(self, name, extra)
	if not enabled() or not self.L then return end
	local snap = common(self, self.L, name)
	for k, v in pairs(extra or {}) do snap[k] = v end
	send(snap)
end

return M
