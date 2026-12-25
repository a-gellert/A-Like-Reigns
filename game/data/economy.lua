-- Экономика: все цены, награды и лимиты. Объяснение чисел — docs/ECONOMY.md.
-- Чистые данные и формулы без состояния; состояние меняет game/meta/economy.lua.
local M = {}

-- ---------------------------------------------------------------- бой
function M.stage_gold(no, boss)
	local g = 20 + 4 * math.min(no, 60)
	return boss and g * 2 or g
end
M.STAR_GOLD = 15        -- за каждую новую звезду этапа
M.REPLAY = 0.35         -- доля награды за уже пройденный этап
-- поблажка после поражений подряд: доля здоровья врага за каждое, начиная со второго, и предел
M.EASE_HP, M.EASE_MAX = 0.08, 6
M.CONSOLATION = 0.40    -- наибольшая доля награды при поражении
-- звёзды по здоровью своего Командира в конце боя (доля от полного)
M.STAR_3, M.STAR_2 = 0.65, 0.35
function M.stars(hp_share)
	if hp_share >= M.STAR_3 then return 3 elseif hp_share >= M.STAR_2 then return 2 end
	return 1
end

-- ---------------------------------------------------------------- улучшения
-- цена перехода на уровень [n]
M.HERO_CARDS = { [2] = 4, [3] = 8, [4] = 16, [5] = 30, [6] = 50, [7] = 80 }
M.HERO_GOLD = { [2] = 40, [3] = 90, [4] = 180, [5] = 340, [6] = 600, [7] = 1000 }
M.SPELL_GOLD = { [2] = 60, [3] = 160, [4] = 380, [5] = 800 }
M.SPELL_MAX = 5
M.CMD_GOLD = { [2] = 50, [3] = 110, [4] = 200, [5] = 320, [6] = 480, [7] = 680, [8] = 920, [9] = 1200, [10] = 1550 }
M.CMD_MAX = 10
M.CMD_HP = 2            -- HP Командира за уровень

-- ---------------------------------------------------------------- сундуки
-- состав известен до открытия; случайно только то, чьи это карты
M.CHESTS = {
	common = { gold = 30, cards = 6, heroes = 2, price = 120 },
	big = { gold = 100, cards = 24, heroes = 3, price = 380 },
}
M.FREE_CHEST_SEC = 4 * 3600
M.AD_CHESTS_PER_DAY = 3

-- ---------------------------------------------------------------- лавка: карты дня
M.OFFERS = {
	{ cards = 4, price = 0 },     -- подарок дня
	{ cards = 10, price = 90 },
	{ cards = 20, price = 160 },
}

-- ---------------------------------------------------------------- задания дня
-- goal растёт только количеством действий, которые и так делаются в бою
M.QUESTS = {
	{ id = "win", goal = 3, gold = 60 },
	{ id = "play_cards", goal = 40, gold = 40 },
	{ id = "kill_heroes", goal = 12, gold = 50 },
	{ id = "deal_damage", goal = 120, gold = 50 },
	{ id = "cast_spells", goal = 10, gold = 40 },
	{ id = "stars", goal = 5, gold = 50 },
	{ id = "upgrade", goal = 1, gold = 40 },
	{ id = "open_chest", goal = 2, gold = 40 },
}
M.QUESTS_PER_DAY = 3
M.QUEST_BONUS = "big"   -- сундук за все три задания

-- ---------------------------------------------------------------- календарь: 7 дней по кругу
M.CALENDAR = {
	{ gold = 50 }, { cards = 8 }, { gold = 80 }, { chest = "common" },
	{ gold = 120 }, { cards = 16 }, { chest = "big" },
}

-- ---------------------------------------------------------------- реклама
M.INTERSTITIAL_FROM_STAGE = 3
M.INTERSTITIAL_GAP = 90 -- с

-- ---------------------------------------------------------------- покупки за валюту площадки
-- kind: "forever" — покупается один раз и не списывается, "once" — один раз с выдачей, "use" — расходуемая
-- состав фиксированный; порядок — порядок в лавке
M.IAP = {
	{ id = "starter", kind = "once", icon = "chest_big", gold = 1000,
		cards = { paladin = 10, warrior = 10, pyromancer = 10, priestess = 10 } },
	{ id = "no_ads", kind = "forever", icon = "ic_no_ads" },
	{ id = "heroes_pack", kind = "forever", icon = "ic_crown", heroes = { "berserker", "bannerman", "ice_mage", "alchemist" } },
	{ id = "gold_s", kind = "use", icon = "ic_coin", gold = 600 },
	{ id = "gold_m", kind = "use", icon = "ic_coins", gold = 2000 },
	{ id = "gold_l", kind = "use", icon = "ic_coins_big", gold = 6000 },
}

function M.iap(id)
	for _, p in ipairs(M.IAP) do if p.id == id then return p end end
	return nil
end

return M
