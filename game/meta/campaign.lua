-- Кампания: прогресс, награды, разблокировки, сборка setup для match.new.
-- Чистый Lua: без Defold API, проверяется tools/test_meta.lua.
local heroes_db = require("game.data.heroes_db")
local spells_db = require("game.data.spells_db")
local stages_db = require("game.data.stages_db")
local T = require("game.data.tuning")

local M = {}

local START_HEROES = 4
local MAX_SPELL_LVL = 5

function M.new_progress()
	local unlocked = {}
	for _, id in ipairs(heroes_db.order) do
		if (heroes_db.heroes[id].unlock_stage or 0) == 0 then
			unlocked[#unlocked + 1] = id
		end
	end
	return {
		v = 1,
		stage = 1,
		gold = 0,
		unlocked = unlocked,
		spells = { lightning = 1, aegis = 1, battle_cry = 1 },
		slots = { "lightning", "aegis", "battle_cry" },
		ftue_done = false,
		draft_seed = 1,
		team = nil,
		settings = { sound = true, motion = true }, -- звук, анимации; lang — после выбора
	}
end

function M.unlocked_list(progress)
	local r = {}
	for _, id in ipairs(heroes_db.order) do
		for _, u in ipairs(progress.unlocked or {}) do
			if u == id then r[#r + 1] = id; break end
		end
	end
	return r
end

function M.spell_slots(progress)
	local r = {}
	for _, id in ipairs(progress.slots or {}) do
		if spells_db.spells[id] and progress.spells[id] then
			r[#r + 1] = { id = id, lvl = progress.spells[id] }
		end
	end
	return r
end

-- setup для match.new; picked_heroes — выбор драфта (для этапа 1 — фиксированный отряд).
function M.setup_for_stage(progress, picked_heroes, golden_slot)
	local stage_no = progress.stage or 1
	local stage = stages_db.stages[stage_no] or stages_db.stages[1]
	local heroes = stage.player_heroes or picked_heroes or progress.team
	if not heroes or #heroes < START_HEROES then
		heroes = { "paladin", "warrior", "pyromancer", "priestess" }
	end

	local spells = M.spell_slots(progress)
	if #spells == 0 then
		for _, id in ipairs(spells_db.base) do spells[#spells + 1] = { id = id, lvl = 1 } end
	end

	local seed = stage.seed or (((progress.draft_seed or 1) * 1000 + stage_no) % 1000000)
	local setup = {
		seed = seed,
		first = "A",
		sides = {
			A = {
				heroes = heroes,
				spells = spells,
				commander_hp = stage.player_commander_hp or T.commander_hp,
				golden_slot = golden_slot,
			},
			B = {
				heroes = stage.enemy.heroes,
				spells = stage.enemy.spells,
				commander_hp = stage.enemy.commander_hp,
			},
		},
	}
	return setup, stage
end

-- Победа: золото, следующий этап, разблокировки, новый seed драфта.
function M.on_win(progress, stage_no)
	stage_no = stage_no or progress.stage or 1
	local stage = stages_db.stages[stage_no]
	progress.gold = (progress.gold or 0) + ((stage and stage.gold) or 0)
	if stage_no <= 1 then progress.ftue_done = true end

	local new_stage = math.min(stage_no + 1, stages_db.MAX_STAGE or 10)
	progress.stage = new_stage

	local known = {}
	for _, id in ipairs(progress.unlocked or {}) do known[id] = true end
	for _, id in ipairs(heroes_db.order) do
		local h = heroes_db.heroes[id]
		local need = h.unlock_stage or 0
		if need > 0 and need <= new_stage and not known[id] then
			progress.unlocked[#progress.unlocked + 1] = id
			known[id] = true
		end
	end

	for _, id in ipairs(spells_db.order) do
		local s = spells_db.spells[id]
		local need = s.unlock_stage or 0
		if need > 0 and need <= new_stage and not progress.spells[id] then
			progress.spells[id] = 1
		end
	end

	progress.draft_seed = (progress.draft_seed or 1) + 1
	progress.v = 1
	return progress
end

-- Формула цены апгрейда — TODO(owner): временно 20 * уровень.
function M.upgrade_cost(spell_id, lvl)
	return 20 * (lvl or 1)
end

function M.upgrade(progress, spell_id)
	local lvl = progress.spells and progress.spells[spell_id]
	if not lvl then return false, "not_unlocked" end
	if lvl >= MAX_SPELL_LVL then return false, "max_level" end
	local cost = M.upgrade_cost(spell_id, lvl)
	if (progress.gold or 0) < cost then return false, "no_gold" end
	progress.gold = progress.gold - cost
	progress.spells[spell_id] = lvl + 1
	return true, cost
end

return M
