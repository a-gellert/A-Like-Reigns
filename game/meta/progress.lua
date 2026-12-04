-- Модель сохранения: загрузка/запись через platform/save.lua + миграция по v.
local save = require("game.platform.save")
local campaign = require("game.meta.campaign")

local M = {}

M.VERSION = 1

function M.migrate(data)
	if type(data) ~= "table" then return nil end
	if (data.v or 0) > M.VERSION then return nil end
	local base = campaign.new_progress()
	for k, v in pairs(base) do
		if data[k] == nil then data[k] = v end
	end
	if type(data.stage) ~= "number" then data.stage = 1 end
	if type(data.gold) ~= "number" then data.gold = 0 end
	if type(data.unlocked) ~= "table" then data.unlocked = base.unlocked end
	if type(data.spells) ~= "table" then data.spells = base.spells end
	if type(data.slots) ~= "table" then data.slots = base.slots end
	data.v = M.VERSION
	return data
end

function M.load()
	local data = save.load()
	if type(data) ~= "table" then return nil end
	return M.migrate(data)
end

function M.save(progress)
	if type(progress) ~= "table" then return false end
	progress.v = M.VERSION
	return save.save(progress)
end

function M.clear()
	save.clear()
end

return M
