-- Таблица рекордов: сколько этапов пройдено. Гость видит таблицу, но свой результат
-- отправит только после входа — так устроены таблицы Яндекс Игр.
local bridge_api = require("game.platform.bridge")

local M = {}

M.ID = "stages" -- имя таблицы в консоли площадки и id в playgama-bridge-config.json

local sent = 0

function M.available()
	local ok, kind = bridge_api.call("leaderboards", "type")
	return ok and kind == "in_game"
end

function M.is_authorized() return bridge_api.is("player", "is_authorized") end
function M.can_authorize() return bridge_api.is("player", "is_authorization_supported") and not M.is_authorized() end

function M.player_id()
	local ok, id = bridge_api.call("player", "id")
	return ok and id ~= nil and tostring(id) or nil
end

local function once(fn)
	local called = false
	return function(v)
		if called then return end
		called = true
		if fn then fn(v) end
	end
end

function M.authorize(on_done)
	local done = once(on_done)
	local ok = bridge_api.call("player", "authorize", {}, function() done(true) end, function() done(false) end)
	if not ok then done(false) end
end

function M.submit(score)
	score = math.max(0, math.floor(score or 0))
	if score <= sent or not M.available() or not M.is_authorized() then return false end
	local ok = bridge_api.call("leaderboards", "set_score", M.ID, score, function() sent = math.max(sent, score) end, function() end)
	return ok
end

-- on_done(список|nil): { { rank, name, score, me }, ... }
function M.fetch(on_done)
	local done = once(on_done)
	if not M.available() then done(nil); return end
	local me = M.player_id()
	local ok = bridge_api.call("leaderboards", "get_entries", M.ID, function(_, data)
		if type(data) ~= "table" then done(nil); return end
		local r = {}
		for i, e in ipairs(data) do
			r[#r + 1] = { rank = tonumber(e.rank) or i, name = e.name, score = tonumber(e.score) or 0,
				me = me ~= nil and tostring(e.id) == me }
		end
		done(r)
	end, function() done(nil) end)
	if not ok then done(nil) end
end

return M
