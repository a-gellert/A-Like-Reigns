-- Состояние экономики: золото, карты героев, улучшения, сундуки, задания, календарь, лавка, покупки.
-- Чистый Lua: время приходит аргументом (now — секунды UTC), случайность — свой RNG в сохранении.
-- Числа — game/data/economy.lua, проверка — tools/test_economy.lua.
local E = require("game.data.economy")
local growth = require("game.data.growth")
local heroes_db = require("game.data.heroes_db")
local spells_db = require("game.data.spells_db")
local rng = require("game.core.rng")

local M = {}

local DAY = 86400
local DAY_SHIFT = 3 * 3600 -- сутки считаем по Москве: смена в 00:00 МСК

function M.day(now) return math.floor(((now or 0) + DAY_SHIFT) / DAY) end
function M.seconds_to_new_day(now) return DAY - ((now or 0) + DAY_SHIFT) % DAY end

-- ---------------------------------------------------------------- герои
function M.is_unlocked(p, id)
	for _, u in ipairs(p.unlocked or {}) do if u == id then return true end end
	return false
end

function M.hero(p, id)
	p.heroes = p.heroes or {}
	local h = p.heroes[id]
	if not h then h = { lvl = 1, cards = 0 }; p.heroes[id] = h end
	return h
end

function M.unlock_hero(p, id)
	if not heroes_db.heroes[id] or M.is_unlocked(p, id) then return false end
	p.unlocked[#p.unlocked + 1] = id
	M.hero(p, id)
	return true
end

function M.add_gold(p, n) p.gold = math.max(0, (p.gold or 0) + math.floor(n or 0)) end

function M.add_cards(p, id, n)
	local h = M.hero(p, id)
	h.cards = h.cards + n
end

-- { lvl, cards, need, gold, max, ok, reason } — всё, что нужно кнопке улучшения
function M.hero_upgrade_info(p, id)
	local h = M.hero(p, id)
	local r = { lvl = h.lvl, cards = h.cards, max = h.lvl >= growth.MAX }
	if r.max then return r end
	r.need, r.gold = E.HERO_CARDS[h.lvl + 1], E.HERO_GOLD[h.lvl + 1]
	if not M.is_unlocked(p, id) then r.reason = "locked"
	elseif h.cards < r.need then r.reason = "cards"
	elseif (p.gold or 0) < r.gold then r.reason = "gold"
	else r.ok = true end
	return r
end

function M.upgrade_hero(p, id)
	local i = M.hero_upgrade_info(p, id)
	if not i.ok then return false, i.max and "max" or i.reason end
	local h = M.hero(p, id)
	h.cards = h.cards - i.need
	h.lvl = h.lvl + 1
	M.add_gold(p, -i.gold)
	M.track(p, "upgrade", 1)
	return true, h.lvl
end

function M.spell_upgrade_info(p, id)
	local lvl = p.spells and p.spells[id]
	if not lvl then return { reason = "locked" } end
	local r = { lvl = lvl, max = lvl >= E.SPELL_MAX }
	if r.max then return r end
	r.gold = E.SPELL_GOLD[lvl + 1]
	if (p.gold or 0) < r.gold then r.reason = "gold" else r.ok = true end
	return r
end

function M.upgrade_spell(p, id)
	local i = M.spell_upgrade_info(p, id)
	if not i.ok then return false, i.max and "max" or i.reason end
	p.spells[id] = i.lvl + 1
	M.add_gold(p, -i.gold)
	M.track(p, "upgrade", 1)
	return true, p.spells[id]
end

function M.commander_info(p)
	local lvl = p.cmd_lvl or 1
	local r = { lvl = lvl, max = lvl >= E.CMD_MAX }
	if r.max then return r end
	r.gold = E.CMD_GOLD[lvl + 1]
	if (p.gold or 0) < r.gold then r.reason = "gold" else r.ok = true end
	return r
end

function M.upgrade_commander(p)
	local i = M.commander_info(p)
	if not i.ok then return false, i.max and "max" or i.reason end
	p.cmd_lvl = i.lvl + 1
	M.add_gold(p, -i.gold)
	M.track(p, "upgrade", 1)
	return true, p.cmd_lvl
end

function M.commander_hp(p, base) return base + ((p.cmd_lvl or 1) - 1) * E.CMD_HP end

-- заклинание в слот; если оно уже стоит в другом слоте — слоты меняются местами
function M.equip_spell(p, slot, id)
	if not p.spells[id] or slot < 1 or slot > 3 then return false end
	for i, cur in ipairs(p.slots) do
		if cur == id then p.slots[i] = p.slots[slot] end
	end
	p.slots[slot] = id
	return true
end

-- сколько улучшений доступно прямо сейчас (точка на вкладке)
function M.upgrades_ready(p)
	local n = 0
	for _, id in ipairs(p.unlocked or {}) do if M.hero_upgrade_info(p, id).ok then n = n + 1 end end
	return n
end

-- ---------------------------------------------------------------- сундуки и карты
local function next_rng(p)
	local r = { s = p.rng or 7919 }
	return r, function() p.rng = r.s end
end

-- кому выдать карты: открытые герои, которым они ещё нужны; у кого уровень ниже — тому чаще
local function card_takers(p, r, count)
	local pool = {}
	for _, id in ipairs(heroes_db.order) do
		if M.is_unlocked(p, id) then
			local h = M.hero(p, id)
			local missing = -h.cards
			for l = h.lvl + 1, growth.MAX do missing = missing + E.HERO_CARDS[l] end
			if missing > 0 then pool[#pool + 1] = { id = id, w = growth.MAX + 1 - h.lvl } end
		end
	end
	local out = {}
	while #out < count and #pool > 0 do
		local sum = 0
		for _, e in ipairs(pool) do sum = sum + e.w end
		local x = rng.float(r) * sum
		local k = #pool
		for i, e in ipairs(pool) do
			x = x - e.w
			if x < 0 then k = i; break end
		end
		out[#out + 1] = table.remove(pool, k).id
	end
	return out
end

-- раздать n карт по count героям; возвращает { {hero, cards}, ... }. Все герои на максимуме — золото.
function M.give_cards(p, n, count)
	local r, commit = next_rng(p)
	local ids = card_takers(p, r, count)
	commit()
	if #ids == 0 then
		M.add_gold(p, n * 5)
		return {}, n * 5
	end
	local list, left = {}, n
	for i, id in ipairs(ids) do
		local part = i == #ids and left or math.floor(n / #ids)
		left = left - part
		M.add_cards(p, id, part)
		list[i] = { hero = id, cards = part }
	end
	return list, 0
end

-- открыть сундук: сразу зачислить и вернуть состав для показа
function M.open_chest(p, kind)
	local c = E.CHESTS[kind]
	M.add_gold(p, c.gold)
	local list, extra = M.give_cards(p, c.cards, c.heroes)
	M.track(p, "open_chest", 1)
	return { kind = kind, gold = c.gold + extra, cards = list }
end

function M.buy_chest(p, kind)
	local c = E.CHESTS[kind]
	if (p.gold or 0) < c.price then return nil, "gold" end
	M.add_gold(p, -c.price)
	return M.open_chest(p, kind)
end

function M.free_chest_left(p, now)
	return math.max(0, (p.free_chest_at or 0) - (now or 0))
end

function M.take_free_chest(p, now)
	if M.free_chest_left(p, now) > 0 then return nil, "wait" end
	p.free_chest_at = now + E.FREE_CHEST_SEC
	return M.open_chest(p, "common")
end

function M.ad_chests_left(p) return math.max(0, E.AD_CHESTS_PER_DAY - ((p.daily and p.daily.ad_chests) or 0)) end

function M.take_ad_chest(p)
	if M.ad_chests_left(p) <= 0 then return nil, "limit" end
	p.daily.ad_chests = (p.daily.ad_chests or 0) + 1
	return M.open_chest(p, "common")
end

-- ---------------------------------------------------------------- день: задания, лавка, лимиты
-- Обновляет дневное состояние, если наступил новый день. true — день сменился.
-- Часы назад (сменили время на устройстве) ничего не выдают повторно: день только растёт.
function M.refresh_day(p, now)
	local today = M.day(now)
	if p.daily and (p.daily.day or 0) >= today then return false end
	local r, commit = next_rng(p)
	local pool = {}
	for i = 1, #E.QUESTS do pool[i] = i end
	rng.shuffle(r, pool)
	local quests = {}
	for i = 1, E.QUESTS_PER_DAY do quests[i] = { q = E.QUESTS[pool[i]].id, have = 0 } end
	local offers = {}
	local ids = card_takers(p, r, #E.OFFERS)
	for i, id in ipairs(ids) do offers[i] = { hero = id } end
	commit()
	p.daily = { day = today, quests = quests, bonus = false, offers = offers, ad_chests = 0 }
	return true
end

local function quest_def(id)
	for _, q in ipairs(E.QUESTS) do if q.id == id then return q end end
	return nil
end
M.quest_def = quest_def

-- действие игрока двигает задания дня
function M.track(p, id, n)
	for _, q in ipairs((p.daily and p.daily.quests) or {}) do
		if q.q == id then q.have = math.min(quest_def(id).goal, q.have + (n or 1)) end
	end
end

function M.claim_quest(p, index)
	local q = p.daily and p.daily.quests[index]
	local def = q and quest_def(q.q)
	if not def or q.done or q.have < def.goal then return false end
	q.done = true
	M.add_gold(p, def.gold)
	return true, def.gold
end

function M.quest_bonus_ready(p)
	if not p.daily or p.daily.bonus then return false end
	for _, q in ipairs(p.daily.quests) do if not q.done then return false end end
	return true
end

function M.claim_quest_bonus(p)
	if not M.quest_bonus_ready(p) then return nil end
	p.daily.bonus = true
	return M.open_chest(p, E.QUEST_BONUS)
end

-- карты дня: первая бесплатная
function M.buy_offer(p, index)
	local o = p.daily and p.daily.offers[index]
	local def = E.OFFERS[index]
	if not o or not def or o.sold then return false, "sold" end
	if (p.gold or 0) < def.price then return false, "gold" end
	M.add_gold(p, -def.price)
	M.add_cards(p, o.hero, def.cards)
	o.sold = true
	return true, { hero = o.hero, cards = def.cards }
end

-- ---------------------------------------------------------------- календарь
-- пропущенный день не сбрасывает счёт: следующая награда просто ждёт
function M.calendar_ready(p, now) return M.day(now) > (p.cal_day or 0) end
function M.calendar_index(p) return (p.cal_n or 0) % #E.CALENDAR + 1 end

function M.claim_calendar(p, now)
	if not M.calendar_ready(p, now) then return nil end
	local item = E.CALENDAR[M.calendar_index(p)]
	p.cal_day = M.day(now)
	p.cal_n = (p.cal_n or 0) + 1
	if item.chest then return M.open_chest(p, item.chest) end
	if item.cards then
		local list, extra = M.give_cards(p, item.cards, 1)
		return { gold = extra, cards = list }
	end
	M.add_gold(p, item.gold)
	return { gold = item.gold, cards = {} }
end

-- ---------------------------------------------------------------- точки на вкладках
function M.badges(p, now)
	local quests = M.quest_bonus_ready(p) and 1 or 0
	for _, q in ipairs((p.daily and p.daily.quests) or {}) do
		if not q.done and q.have >= quest_def(q.q).goal then quests = quests + 1 end
	end
	if M.calendar_ready(p, now) then quests = quests + 1 end
	local shop = M.free_chest_left(p, now) <= 0 and 1 or 0
	local gift = p.daily and p.daily.offers[1]
	if gift and not gift.sold then shop = shop + 1 end
	return { heroes = M.upgrades_ready(p), quests = quests, shop = shop }
end

-- ---------------------------------------------------------------- покупки за валюту площадки
function M.owns(p, id) return p.iap and p.iap[id] == true or false end

-- Выдать купленное. Повторный вызов для разовых покупок ничего не добавляет (восстановление при запуске).
function M.grant_iap(p, id)
	local def = E.iap(id)
	if not def then return false end
	p.iap = p.iap or {}
	if def.kind ~= "use" then
		if p.iap[id] then return false end
		p.iap[id] = true
	end
	if def.gold then M.add_gold(p, def.gold) end
	for hero, n in pairs(def.cards or {}) do M.add_cards(p, hero, n) end
	for _, hero in ipairs(def.heroes or {}) do M.unlock_hero(p, hero) end
	return true
end

-- после «начать заново»: герои из купленных наборов снова открыты (золото и карты повторно не выдаются)
function M.restore_owned(p)
	for _, def in ipairs(E.IAP) do
		if M.owns(p, def.id) then for _, hero in ipairs(def.heroes or {}) do M.unlock_hero(p, hero) end end
	end
end

return M
