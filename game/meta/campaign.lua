-- Кампания: прогресс, награды за бой, разблокировки, сборка setup для match.new.
-- Чистый Lua: без Defold API, проверяется tools/test_meta.lua и tools/test_economy.lua.
local heroes_db = require("game.data.heroes_db")
local spells_db = require("game.data.spells_db")
local stages_db = require("game.data.stages_db")
local economy = require("game.meta.economy")
local E = require("game.data.economy")
local T = require("game.data.tuning")

local M = {}

local TEAM_SIZE = 4
M.DEFAULT_TEAM = { "paladin", "warrior", "pyromancer", "priestess" }

function M.new_progress()
	local unlocked, heroes = {}, {}
	for _, id in ipairs(heroes_db.order) do
		if (heroes_db.heroes[id].unlock_stage or 0) == 0 then
			unlocked[#unlocked + 1] = id
			heroes[id] = { lvl = 1, cards = 0 }
		end
	end
	return {
		v = 2,
		stage = 1,          -- следующий непройденный этап; пройдены все до него
		gold = 0,
		unlocked = unlocked,
		heroes = heroes,    -- { [id] = { lvl, cards } }
		spells = { lightning = 1, aegis = 1, battle_cry = 1 },
		slots = { "lightning", "aegis", "battle_cry" },
		cmd_lvl = 1,
		stars = {},         -- { s1 = 3, ... } — строковые ключи: JSON портит разреженные массивы
		ftue_done = false,
		draft_seed = 1,
		fails = 0,          -- поражений подряд на текущем этапе
		team = nil,         -- последний отряд: подставляется в драфт
		rng = 7919,
		iap = {},
		settings = { sound = true, music = true, motion = true }, -- lang появляется после выбора
	}
end

function M.unlocked_list(progress)
	local r = {}
	for _, id in ipairs(heroes_db.order) do
		if economy.is_unlocked(progress, id) then r[#r + 1] = id end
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

function M.stars(progress, stage_no) return (progress.stars or {})["s" .. stage_no] or 0 end

function M.total_stars(progress)
	local n = 0
	for _, v in pairs(progress.stars or {}) do n = n + v end
	return n
end

-- пройдено этапов — счёт таблицы рекордов
function M.cleared(progress) return math.max(0, (progress.stage or 1) - 1) end

-- Поблажка: со второго поражения подряд на новом этапе у вражеского Командира меньше здоровья,
-- с третьего — ещё и герои на уровень ниже. Экран отряда показывает это игроку.
-- Возвращает { commander_hp, heroes, eased = сколько здоровья снято }.
function M.enemy_for(progress, stage_no)
	local stage = stages_db.get(stage_no)
	local enemy = stage.enemy
	local fails = stage_no == progress.stage and not stage.ftue and (progress.fails or 0) or 0
	if fails < 2 then return { commander_hp = enemy.commander_hp, heroes = enemy.heroes, eased = 0 } end
	local hp = math.floor(enemy.commander_hp * (1 - E.EASE_HP * math.min(fails - 1, E.EASE_MAX)) + 0.5)
	local heroes = {}
	for i, h in ipairs(enemy.heroes) do
		heroes[i] = { id = h.id, hp = h.hp, skin = h.skin, lvl = math.max(1, (h.lvl or 1) - math.floor(fails / 3)) }
	end
	return { commander_hp = hp, heroes = heroes, eased = enemy.commander_hp - hp }
end

-- setup для match.new; picked — выбор драфта (для этапа 1 — фиксированный отряд).
function M.setup_for_stage(progress, picked, golden_slot, stage_no)
	stage_no = stage_no or progress.stage or 1
	local stage = stages_db.get(stage_no)
	local ids = stage.player_heroes or picked or progress.team
	if not ids or #ids < TEAM_SIZE then ids = M.DEFAULT_TEAM end
	local heroes = {}
	for i, id in ipairs(ids) do heroes[i] = { id = id, lvl = economy.hero(progress, id).lvl } end

	local spells = M.spell_slots(progress)
	if #spells == 0 then
		for _, id in ipairs(spells_db.base) do spells[#spells + 1] = { id = id, lvl = 1 } end
	end

	local foe = M.enemy_for(progress, stage_no)
	local seed = stage.seed or (((progress.draft_seed or 1) * 1000 + stage_no) % 1000000)
	local setup = {
		seed = seed,
		first = "A",
		sides = {
			A = {
				heroes = heroes,
				spells = spells,
				commander_hp = stage.player_commander_hp or economy.commander_hp(progress, T.commander_hp),
				golden_slot = golden_slot,
			},
			B = {
				heroes = foe.heroes,
				spells = stage.enemy.spells,
				commander_hp = foe.commander_hp,
				trait = stage.enemy.trait,
			},
		},
	}
	return setup, stage
end

-- открыть всё, что положено по этапу; возвращает новое
function M.unlock_new(progress)
	local got = {}
	for _, id in ipairs(heroes_db.order) do
		local need = heroes_db.heroes[id].unlock_stage or 0
		if need > 0 and need < progress.stage and economy.unlock_hero(progress, id) then
			got[#got + 1] = { hero = id }
		end
	end
	for _, id in ipairs(spells_db.order) do
		local need = spells_db.spells[id].unlock_stage or 0
		if need > 0 and need < progress.stage and not progress.spells[id] then
			progress.spells[id] = 1
			got[#got + 1] = { spell = id }
		end
	end
	return got
end

-- Победа. hp_share — доля оставшегося здоровья своего Командира (0..1). Возвращает отчёт для экрана результата:
-- { gold, star_gold, stars, new_stars, first, unlocked = { {hero=}|{spell=} }, chest = "common"|"big"|nil }
function M.on_win(progress, stage_no, hp_share)
	stage_no = stage_no or progress.stage or 1
	local stage = stages_db.get(stage_no)
	local first = stage_no >= (progress.stage or 1)
	local r = { first = first, stars = E.stars(hp_share or 0), unlocked = {} }
	r.gold = first and stage.gold or math.floor(stage.gold * E.REPLAY)

	local had = M.stars(progress, stage_no)
	r.new_stars = math.max(0, r.stars - had)
	r.star_gold = r.new_stars * E.STAR_GOLD
	progress.stars = progress.stars or {}
	progress.stars["s" .. stage_no] = math.max(had, r.stars)
	economy.add_gold(progress, r.gold + r.star_gold)

	if first then
		if stage_no <= 1 then progress.ftue_done = true end
		progress.stage = stage_no + 1
		progress.fails = 0
		r.unlocked = M.unlock_new(progress)
		-- первый сундук даём после второго боя: в первом игрок ещё не видел героев
		if stage_no >= 2 then r.chest = stage.boss and "big" or "common" end
	end
	progress.draft_seed = (progress.draft_seed or 1) + 1
	economy.track(progress, "win", 1)
	economy.track(progress, "stars", r.new_stars)
	return r
end

-- Поражение: утешительное золото — доля награды по урону врагу.
-- dealt — 0..1: какая часть HP вражеского Командира снята, killed — сколько героев врага погибло (0..4).
function M.on_lose(progress, stage_no, dealt, killed)
	local stage = stages_db.get(stage_no or progress.stage or 1)
	local k = 0.6 * math.max(0, math.min(1, dealt or 0)) + 0.4 * math.min(1, (killed or 0) / 4)
	local gold = math.floor(stage.gold * E.CONSOLATION * k + 0.5)
	economy.add_gold(progress, gold)
	if stage_no == progress.stage then progress.fails = (progress.fails or 0) + 1 end
	progress.draft_seed = (progress.draft_seed or 1) + 1
	return { gold = gold, stars = 0, unlocked = {} }
end

return M
