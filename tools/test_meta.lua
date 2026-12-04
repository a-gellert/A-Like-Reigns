-- Юнит-тесты меты: драфт, кампания, сохранение, все этапы бот-против-бота.
--   luajit tools/test_meta.lua
package.path = "./?.lua;" .. package.path

local match = require("game.core.match")
local bot = require("game.ai.bot")
local draft = require("game.meta.draft")
local campaign = require("game.meta.campaign")
local stages_db = require("game.data.stages_db")
local heroes_db = require("game.data.heroes_db")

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

test("on_win: этап 4 → 5, золото, Берсерк, новый seed", function()
	local p = campaign.new_progress()
	p.stage = 4
	local seed = p.draft_seed
	campaign.on_win(p, 4)
	eq(p.stage, 5)
	eq(p.gold, stages_db.stages[4].gold)
	truthy(has(p.unlocked, "berserker"), "Берсерк открыт на этапе 5")
	eq(p.draft_seed, seed + 1)
end)

test("on_win: заклинание Метеор открывается на этапе 4", function()
	local p = campaign.new_progress()
	p.stage = 3
	campaign.on_win(p, 3)
	eq(p.stage, 4)
	eq(p.spells.meteor, 1)
end)

test("upgrade: цена, уровень, максимум и нехватка золота", function()
	local p = campaign.new_progress()
	p.gold = 100
	local cost = campaign.upgrade_cost("lightning", 1)
	eq(cost, 20)
	truthy(campaign.upgrade(p, "lightning"))
	eq(p.spells.lightning, 2)
	eq(p.gold, 80)
	p.spells.lightning = 5
	local ok, why = campaign.upgrade(p, "lightning")
	eq(ok, false); eq(why, "max_level")
	p.gold = 0
	ok, why = campaign.upgrade(p, "aegis")
	eq(ok, false); eq(why, "no_gold")
end)

test("сохранение → загрузка возвращает тот же прогресс", function()
	local stored
	_G.sys = {
		get_save_file = function(app, file) return app .. "/" .. file end,
		save = function(path, tbl) stored = tbl; return true end,
		load = function(path) return stored end,
	}
	local progress = require("game.meta.progress")
	local p = campaign.new_progress()
	p.stage = 3; p.gold = 42; p.draft_seed = 7
	p.unlocked[#p.unlocked + 1] = "berserker"
	truthy(progress.save(p))
	local q = progress.load()
	eq(q.stage, 3); eq(q.gold, 42); eq(q.draft_seed, 7)
	eq(#q.unlocked, #p.unlocked)
	truthy(has(q.unlocked, "berserker"))
	eq(q.spells.lightning, 1)
	_G.sys = nil
end)

test("все этапы 1–10 собираются и доигрываются ботами", function()
	local p = campaign.new_progress()
	for stage_no = 1, 10 do
		truthy(stages_db.stages[stage_no], "stage " .. stage_no)
		p.stage = stage_no
		local stage = stages_db.stages[stage_no]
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

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
