-- Общее для симуляторов кампании: бот-игрок с настоящей экономикой, без рекламы и покупок.
package.path = "./?.lua;" .. package.path
local match = require("game.core.match")
local bot = require("game.ai.bot")
local rng = require("game.core.rng")
local heroes_db = require("game.data.heroes_db")
local stages_db = require("game.data.stages_db")
local campaign = require("game.meta.campaign")
local economy = require("game.meta.economy")
local draft = require("game.meta.draft")

local M = { SKILL = "normal", BATTLES_PER_DAY = 14 }

-- сильный отряд: танк, поддержка по возможности, остальное — по уровню
local POWER = { paladin = 3, golem = 2, berserker = 2, warrior = 3, rogue = 2, bannerman = 4, pyromancer = 3,
	archer = 3, ice_mage = 3, priestess = 1, bard = 3, alchemist = 2 }
function M.pick_team(p, r)
	local pool = draft.pool(campaign.unlocked_list(p), (p.draft_seed or 1), 8)
	local score = {}
	for _, id in ipairs(pool) do score[id] = economy.hero(p, id).lvl * 2 + POWER[id] * 0.6 + rng.float(r) end
	table.sort(pool, function(a, b) return score[a] > score[b] end)
	local team, tank = {}, false
	for _, id in ipairs(pool) do
		if heroes_db.heroes[id].role == "tank" and not tank then team[1] = id; tank = true end
	end
	for _, id in ipairs(pool) do
		if #team < 4 and id ~= team[1] and not (heroes_db.heroes[id].role == "tank" and #team < 3) then team[#team + 1] = id end
	end
	return team
end

-- тратит золото как обычный игрок: сначала герои, затем самое дешёвое из остального
function M.spend(p)
	for _ = 1, 40 do
		local best, fn
		for _, id in ipairs(p.unlocked) do
			local i = economy.hero_upgrade_info(p, id)
			if i.ok and (not best or i.gold < best) then best, fn = i.gold, function() economy.upgrade_hero(p, id) end end
		end
		if not fn then
			local c = economy.commander_info(p)
			if c.ok then best, fn = c.gold, function() economy.upgrade_commander(p) end end
			for _, id in ipairs(p.slots) do
				local i = economy.spell_upgrade_info(p, id)
				if i.ok and (not best or i.gold < best) then best, fn = i.gold, function() economy.upgrade_spell(p, id) end end
			end
		end
		if not fn then
			if p.gold < 320 then return end
			fn = function() economy.buy_chest(p, "common") end -- улучшать нечего: покупаем карты
		end
		fn()
	end
end

function M.fight(p, stage_no, team, seed)
	local setup = campaign.setup_for_stage(p, team, nil, stage_no)
	if stage_no > 1 then setup.seed = seed end
	local s = match.new(setup)
	local brains = { A = bot.new_brain(seed + 1, M.SKILL), B = bot.new_brain(seed + 2, stages_db.get(stage_no).bot) }
	local guard = 0
	while s.phase ~= "over" and guard < 120 do
		bot.play_turn(s, brains[s.active])
		guard = guard + 1
	end
	local dead, killed = 0, 0
	for _, h in ipairs(s.sides.A.heroes) do if not h.alive then dead = dead + 1 end end
	for _, h in ipairs(s.sides.B.heroes) do if not h.alive then killed = killed + 1 end end
	local c, mine = s.sides.B.commander, s.sides.A.commander
	return s.winner == "A", dead, killed, 1 - c.hp / c.max_hp, s.turn, mine.hp / mine.max_hp
end

function M.team_level(p, team)
	local n = 0
	for _, id in ipairs(team) do n = n + economy.hero(p, id).lvl end
	return n / #team
end

function M.new_player(seed)
	local r = rng.new(seed)
	local p = campaign.new_progress()
	p.rng = rng.next(r)
	local pl = { p = p, r = r, now = 1798200000, battles = 0 }
	economy.refresh_day(p, pl.now)
	return pl
end

-- после каждого боя: дважды в день забрать подарки и задания, потратить золото
function M.after_battle(pl)
	local p = pl.p
	pl.battles = pl.battles + 1
	if pl.battles % (M.BATTLES_PER_DAY / 2) == 0 then
		pl.now = pl.now + 43200
		economy.refresh_day(p, pl.now)
		economy.claim_calendar(p, pl.now)
		economy.take_free_chest(p, pl.now)
		economy.buy_offer(p, 1)
		for i = 1, 3 do economy.claim_quest(p, i) end
		economy.claim_quest_bonus(p)
	end
	M.spend(p)
end

function M.track(p, killed, turns)
	economy.track(p, "kill_heroes", killed)
	economy.track(p, "play_cards", math.floor(turns * 1.5))
end

-- засчитать этап без боя (калибровка): типичный исход — 2 звезды и одна неудача на босса
function M.clear_stage(pl, no)
	local p = pl.p
	if stages_db.get(no).boss then campaign.on_lose(p, no, 0.6, 3); M.track(p, 3, 16); M.after_battle(pl) end
	local rep = campaign.on_win(p, no, 0.5)
	if rep.chest then economy.open_chest(p, rep.chest) end
	M.track(p, 4, 16)
	M.after_battle(pl)
end

return M
