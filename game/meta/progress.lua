-- Модель сохранения: миграция по версии, загрузка и запись через platform/save.lua.
-- Загрузка асинхронная: облако площадки отвечает не сразу.
local save = require("game.platform.save")
local campaign = require("game.meta.campaign")
local economy = require("game.meta.economy")
local heroes_db = require("game.data.heroes_db")
local spells_db = require("game.data.spells_db")
local growth = require("game.data.growth")
local E = require("game.data.economy")

local M = {}

M.VERSION = 2

local function int(v, lo, hi, def)
	v = tonumber(v)
	if not v or v ~= v then return def end
	return math.max(lo, math.min(hi, math.floor(v)))
end

-- Приводит сохранение к текущей версии и чинит битые поля. nil — данные новее игры или не таблица.
function M.migrate(data)
	if type(data) ~= "table" then return nil end
	if (tonumber(data.v) or 0) > M.VERSION then return nil end
	local base = campaign.new_progress()
	for k, v in pairs(base) do
		if data[k] == nil or type(data[k]) ~= type(v) then data[k] = v end
	end
	data.stage = int(data.stage, 1, 9999, 1)
	data.gold = int(data.gold, 0, 1e9, 0)
	data.cmd_lvl = int(data.cmd_lvl, 1, E.CMD_MAX, 1)
	data.draft_seed = int(data.draft_seed, 1, 1e9, 1)
	data.fails = int(data.fails, 0, 99, 0)
	data.rng = int(data.rng, 1, 2147483646, 7919)

	-- открытые герои: только известные, без повторов; v1 не хранил уровни
	local list, seen = {}, {}
	for _, id in ipairs(data.unlocked) do
		if heroes_db.heroes[id] and not seen[id] then seen[id] = true; list[#list + 1] = id end
	end
	for _, id in ipairs(base.unlocked) do
		if not seen[id] then seen[id] = true; list[#list + 1] = id end
	end
	data.unlocked = list
	local heroes = {}
	for id in pairs(heroes_db.heroes) do
		local h = type(data.heroes[id]) == "table" and data.heroes[id] or nil
		if h or seen[id] then
			heroes[id] = { lvl = int(h and h.lvl, 1, growth.MAX, 1), cards = int(h and h.cards, 0, 1e6, 0) }
		end
	end
	data.heroes = heroes

	for id, lvl in pairs(data.spells) do
		data.spells[id] = spells_db.spells[id] and int(lvl, 1, E.SPELL_MAX, 1) or nil
	end
	for _, id in ipairs(spells_db.base) do data.spells[id] = data.spells[id] or 1 end
	local slots, used = {}, {}
	for i = 1, 3 do
		local id = data.slots[i]
		if data.spells[id or ""] and not used[id] then slots[#slots + 1] = id; used[id] = true end
	end
	for _, id in ipairs(spells_db.base) do
		if #slots < 3 and not used[id] then slots[#slots + 1] = id; used[id] = true end
	end
	data.slots = slots

	if type(data.team) ~= "table" or #data.team ~= 4 then data.team = nil end
	for _, id in ipairs(data.team or {}) do
		if not seen[id] then data.team = nil; break end
	end
	if type(data.daily) ~= "table" or type(data.daily.quests) ~= "table" or type(data.daily.offers) ~= "table" then
		data.daily = nil
	else
		for _, q in ipairs(data.daily.quests) do
			if type(q) ~= "table" or not economy.quest_def(q.q) then data.daily = nil; break end
		end
	end
	if data.settings.music == nil then data.settings.music = true end
	data.v = M.VERSION
	return data
end

-- Какое из двух сохранений дальше: по этапу, затем по звёздам, затем по записи с большим номером.
function M.further(a, b)
	if not a then return b end
	if not b then return a end
	if a.stage ~= b.stage then return a.stage > b.stage and a or b end
	local sa, sb = campaign.total_stars(a), campaign.total_stars(b)
	if sa ~= sb then return sa > sb and a or b end
	return (a.rev or 0) >= (b.rev or 0) and a or b
end

-- Слить прогресс гостя и облака после входа: берём дальний, покупки складываем.
function M.merge(a, b)
	local best = M.further(a, b)
	local other = best == a and b or a
	for id, on in pairs((other and other.iap) or {}) do
		if on then best.iap[id] = true end
	end
	if other then
		for _, id in ipairs(other.unlocked or {}) do economy.unlock_hero(best, id) end
	end
	return best
end

-- on_done(progress|nil, status): "ok" | "empty" (сохранения нет) | "error" (не прочитали — не перезаписывать)
function M.load(on_done)
	save.load(function(data, status)
		if status ~= "ok" then on_done(nil, status); return end
		local p = M.migrate(data)
		on_done(p, p and "ok" or "error")
	end)
end

function M.save(progress)
	if type(progress) ~= "table" then return false end
	progress.v = M.VERSION
	progress.rev = (progress.rev or 0) + 1
	return save.save(progress)
end

return M
