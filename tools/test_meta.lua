-- Юнит-тесты меты: драфт, кампания, сохранение, все этапы бот-против-бота.
--   luajit tools/test_meta.lua
package.path = "./?.lua;" .. package.path

local match = require("game.core.match")
local bot = require("game.ai.bot")
local draft = require("game.meta.draft")
local campaign = require("game.meta.campaign")
local stages_db = require("game.data.stages_db")
local heroes_db = require("game.data.heroes_db")
local E = require("game.data.economy")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL  " .. name .. "\n      " .. tostring(err))
	end
end
local function eq(a, b, msg)
	if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function has(list, id)
	for _, v in ipairs(list) do if v == id then return true end end
	return false
end

local START_TEAM = { "paladin", "warrior", "pyromancer", "priestess" }

test("new_progress: 8 стартовых героев, 3 заклинания, этап 1", function()
	local p = campaign.new_progress()
	eq(#p.unlocked, 8)
	eq(#p.slots, 3)
	eq(p.stage, 1)
	eq(p.gold, 0)
	eq(p.ftue_done, false)
	eq(p.spells.lightning, 1)
	eq(p.spells.aegis, 1)
	eq(p.spells.battle_cry, 1)
end)

test("draft.pool: 8 героев, все роли, детерминизм, без дублей", function()
	local p = campaign.new_progress()
	local a = draft.pool(p.unlocked, 1234)
	eq(#a, 8)
	local roles = draft.roles(a)
	for _, role in ipairs({ "tank", "fighter", "mage", "support" }) do
		truthy((roles[role] or 0) >= 1, "role " .. role)
	end
	local seen = {}
	for _, id in ipairs(a) do
		truthy(heroes_db.heroes[id], "hero " .. id)
		truthy(not seen[id], "duplicate " .. id)
		seen[id] = true
	end
	local b = draft.pool(p.unlocked, 1234)
	for i = 1, 8 do eq(a[i], b[i], "same seed " .. i) end
	local c = draft.pool(p.unlocked, 1235)
	truthy(table.concat(a, ",") ~= table.concat(c, ","), "другой seed — другой пул")
end)

test("draft после разблокировки берёт только открытых", function()
	local p = campaign.new_progress()
	p.unlocked[#p.unlocked + 1] = "berserker"
	local pool = draft.pool(p.unlocked, 9)
	eq(#pool, 8)
	for _, id in ipairs(pool) do truthy(has(p.unlocked, id), "closed hero " .. id) end
end)

test("on_win: босс 5 → этап 6, золото, звёзды, большой сундук, Берсерк", function()
	local p = campaign.new_progress()
	p.stage = 5
	local seed = p.draft_seed
	local r = campaign.on_win(p, 5, 1)
	eq(p.stage, 6)
	eq(r.first, true); eq(r.stars, 3); eq(r.chest, "big")
	eq(p.gold, stages_db.get(5).gold + 3 * E.STAR_GOLD)
	truthy(has(p.unlocked, "berserker"), "Берсерк открыт после босса")
	eq(r.unlocked[1].hero, "berserker")
	eq(p.draft_seed, seed + 1)
end)

test("on_win: заклинание Метеор открывается после этапа 4", function()
	local p = campaign.new_progress()
	p.stage = 4
	local r = campaign.on_win(p, 4, 0.5)
	eq(p.spells.meteor, 1); eq(r.unlocked[1].spell, "meteor"); eq(r.stars, 2)
end)

test("on_win: повтор даёт долю золота и только новые звёзды", function()
	local p = campaign.new_progress()
	p.stage = 4
	p.stars.s2 = 1
	local r = campaign.on_win(p, 2, 0.4)
	eq(p.stage, 4); eq(r.first, false); eq(r.chest, nil)
	eq(r.new_stars, 1); eq(p.stars.s2, 2)
	eq(p.gold, math.floor(stages_db.get(2).gold * E.REPLAY) + E.STAR_GOLD)
	r = campaign.on_win(p, 2, 0.1)
	eq(r.new_stars, 0); eq(p.stars.s2, 2, "звёзды не убывают")
end)

test("on_lose: утешение растёт с успехом и не больше 40 %", function()
	local p = campaign.new_progress()
	eq(campaign.on_lose(p, 10, 0, 0).gold, 0)
	local a = campaign.on_lose(p, 10, 0.5, 1).gold
	local b = campaign.on_lose(p, 10, 0.9, 4).gold
	truthy(b > a and a > 0)
	truthy(b <= stages_db.get(10).gold * E.CONSOLATION + 1)
end)

test("все герои и заклинания достижимы в кампании", function()
	for id, h in pairs(heroes_db.heroes) do truthy(h.unlock_stage < stages_db.MAX_STAGE, id) end
	local p = campaign.new_progress()
	for n = 1, stages_db.MAX_STAGE do campaign.on_win(p, n, 0) end
	eq(#p.unlocked, 12)
	for _, id in ipairs(require("game.data.spells_db").order) do truthy(p.spells[id], id) end
end)

test("draft.prefill: прошлый отряд, только из набора, без повторов", function()
	local t = draft.prefill({ "paladin", "golem", "bard", "rogue" }, { "bard", "archer", "bard", "golem" })
	eq(table.concat(t, ","), "bard,golem")
end)

test("сохранение → загрузка возвращает тот же прогресс", function()
	local stored
	local bridge = require("game.platform.bridge")
	bridge.override({ storage = {
		get = function(keys, ok) ok(nil, { [keys[1]] = stored }) end,
		set = function(t, ok) stored = t.progress; ok() end,
	} })
	local save = require("game.platform.save")
	save._reset()
	local progress = require("game.meta.progress")
	local p = campaign.new_progress()
	p.stage = 3; p.gold = 42; p.draft_seed = 7
	p.unlocked[#p.unlocked + 1] = "berserker"
	eq(progress.save(p), false, "до чтения писать нельзя")
	local st
	progress.load(function(_, status) st = status end)
	eq(st, "empty")
	truthy(progress.save(p))
	local q
	progress.load(function(d) q = d end)
	eq(q.stage, 3); eq(q.gold, 42); eq(q.draft_seed, 7)
	eq(#q.unlocked, #p.unlocked)
	truthy(has(q.unlocked, "berserker"))
	eq(q.spells.lightning, 1)
	bridge.override(nil)
end)

test("все этапы 1–40 и начало Бездны собираются и доигрываются ботами", function()
	local p = campaign.new_progress()
	for stage_no = 1, 46 do
		truthy(stages_db.get(stage_no), "stage " .. stage_no)
		p.stage = stage_no
		local stage = stages_db.get(stage_no)
		local heroes = stage.player_heroes or START_TEAM
		local setup = campaign.setup_for_stage(p, heroes, stage_no == 5 and 2 or nil)
		local s = match.new(setup)
		eq(s.sides.B.commander.max_hp, stage.enemy.commander_hp, "commander hp " .. stage_no)
		local brains = {
			A = bot.new_brain(1000 + stage_no, "normal"),
			B = bot.new_brain(2000 + stage_no, stage.bot or "normal"),
		}
		local guard = 0
		while s.phase ~= "over" and guard < 400 do
			bot.play_turn(s, brains[s.active])
			guard = guard + 1
		end
		truthy(s.phase == "over", "stage " .. stage_no .. " не завершился за " .. guard .. " ходов")
		truthy(s.winner, "stage " .. stage_no .. " без победителя")
	end
end)

test("поблажка: после двух поражений враг слабее, победа сбрасывает счёт", function()
	local p = campaign.new_progress()
	p.stage = 12
	local full = campaign.enemy_for(p, 12)
	campaign.on_lose(p, 12, 0.5, 2)
	eq(campaign.enemy_for(p, 12).eased, 0)
	campaign.on_lose(p, 12, 0.5, 2)
	truthy(campaign.enemy_for(p, 12).commander_hp < full.commander_hp)
	eq(campaign.setup_for_stage(p, nil, nil, 12).sides.B.commander_hp, campaign.enemy_for(p, 12).commander_hp)
	eq(campaign.enemy_for(p, 5).eased, 0, "повтор пройденного этапа — без поблажки")
	campaign.on_win(p, 12, 1)
	eq(p.fails, 0)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
