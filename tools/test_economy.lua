-- Юнит-тесты экономики, сохранений, покупок и обёртки площадки (на поддельном Bridge).
--   luajit tools/test_economy.lua
package.path = "./?.lua;" .. package.path

local E = require("game.data.economy")
local growth = require("game.data.growth")
local economy = require("game.meta.economy")
local campaign = require("game.meta.campaign")
local progress = require("game.meta.progress")
local bridge = require("game.platform.bridge")
local save = require("game.platform.save")
local portal = require("game.platform.portal")
local iap = require("game.platform.iap")
local leaderboard = require("game.platform.leaderboard")
local match = require("game.core.match")
local rules = require("game.core.rules")
local cards = require("game.core.cards")
local describe = require("game.view.describe")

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

local NOW = 1798200000 -- 25.12.2026
local DAY = 86400

------------------------------------------------------------------ улучшения
test("улучшение героя: карты, золото, причина отказа, максимум", function()
	local p = campaign.new_progress()
	eq(economy.hero_upgrade_info(p, "warrior").reason, "cards")
	p.heroes.warrior.cards = 5
	eq(economy.hero_upgrade_info(p, "warrior").reason, "gold")
	p.gold = 100
	truthy(economy.upgrade_hero(p, "warrior"))
	eq(p.heroes.warrior.lvl, 2); eq(p.heroes.warrior.cards, 1); eq(p.gold, 60)
	p.heroes.warrior.lvl = growth.MAX
	eq(select(2, economy.upgrade_hero(p, "warrior")), "max")
	eq(economy.hero_upgrade_info(p, "alchemist").reason, "locked")
end)

test("заклинания и Командир: цена растёт, максимум держится", function()
	local p = campaign.new_progress()
	p.gold = 100000
	for _ = 1, 4 do truthy(economy.upgrade_spell(p, "aegis")) end
	eq(select(2, economy.upgrade_spell(p, "aegis")), "max")
	for _ = 1, 9 do truthy(economy.upgrade_commander(p)) end
	eq(select(2, economy.upgrade_commander(p)), "max")
	eq(economy.commander_hp(p, 16), 34)
	for _, t in ipairs({ E.HERO_GOLD, E.HERO_CARDS, E.SPELL_GOLD, E.CMD_GOLD }) do
		for i = 3, 10 do if t[i] then truthy(t[i] > t[i - 1]) end end
	end
end)

test("слоты заклинаний: замена и обмен местами, без дублей", function()
	local p = campaign.new_progress()
	p.spells.meteor = 1
	truthy(economy.equip_spell(p, 2, "meteor"))
	eq(table.concat(p.slots, ","), "lightning,meteor,battle_cry")
	truthy(economy.equip_spell(p, 1, "battle_cry"))
	eq(table.concat(p.slots, ","), "battle_cry,meteor,lightning")
	eq(economy.equip_spell(p, 1, "mana_surge"), false)
end)

test("уровень героя работает в бою и на цифре карты", function()
	local function dmg(lvl)
		local s = match.new({ seed = 3, first = "A", sides = {
			A = { heroes = { { id = "warrior", lvl = lvl } }, spells = {} },
			B = { heroes = { "golem", "paladin" }, spells = {} } } })
		local uid
		for id, c in pairs(s.cards) do if c.def == "warrior_2" then uid = id end end
		s.sides.A.hand, s.sides.A.deck = { uid }, {}
		s.sides.A.energy = 9
		local shown = rules.card_display_value(s, s.cards[uid])
		local ok, ev = match.apply(s, { t = "PLAY_CARD", side = "A", card_uid = uid, target = { side = "B", slot = 2 } })
		truthy(ok, ev)
		for _, e in ipairs(ev) do
			if e.e == "DAMAGE" then return e.amount, shown, s.sides.A.heroes[1].max_hp end
		end
	end
	local a, sa, ha = dmg(1)
	local b, sb, hb = dmg(7)
	eq(b, a + 2); eq(sa, a); eq(sb, b); eq(hb, ha + growth.at(7).hp)
end)

test("черты Командиров срабатывают и не ломают бой", function()
	for id in pairs(require("game.data.traits_db").traits) do
		local s = match.new({ seed = 5, first = "B", sides = {
			A = { heroes = { "warrior", "archer" }, spells = {} },
			B = { heroes = { "warrior", "bard" }, spells = {}, trait = id } } })
		s.sides.B.commander.hp = 5
		local _, ev = match.apply(s, { t = "END_TURN", side = "B" })
		local seen = false
		for _, e in ipairs(ev) do if e.e == "TRAIT" and e.trait == id then seen = true end end
		if id == "necro" then
			rules.kill({ state = s, events = {} }, { side = "B", slot = 1 })
			eq(s.sides.B.commander.hp, 9)
		else
			truthy(seen, id)
		end
	end
end)

------------------------------------------------------------------ сундуки
test("сундук: состав совпадает с обещанным", function()
	local p = campaign.new_progress()
	for _, kind in ipairs({ "common", "big" }) do
		local def = E.CHESTS[kind]
		for _ = 1, 10 do
			local gold = p.gold
			local r = economy.open_chest(p, kind)
			eq(r.gold, def.gold); eq(p.gold, gold + def.gold)
			local n = 0
			for _, c in ipairs(r.cards) do n = n + c.cards; truthy(economy.is_unlocked(p, c.hero)) end
			eq(n, def.cards); eq(#r.cards, def.heroes)
		end
	end
end)

test("сундук: всё прокачано — карты превращаются в золото", function()
	local p = campaign.new_progress()
	for _, h in pairs(p.heroes) do h.lvl = growth.MAX end
	local r = economy.open_chest(p, "common")
	eq(#r.cards, 0); eq(r.gold, E.CHESTS.common.gold + E.CHESTS.common.cards * 5)
end)

test("бесплатный сундук раз в 4 часа, за ролик — 3 в день", function()
	local p = campaign.new_progress()
	economy.refresh_day(p, NOW)
	truthy(economy.take_free_chest(p, NOW))
	eq(economy.take_free_chest(p, NOW + 60), nil)
	truthy(economy.take_free_chest(p, NOW + E.FREE_CHEST_SEC))
	for _ = 1, 3 do truthy(economy.take_ad_chest(p)) end
	eq(economy.take_ad_chest(p), nil)
	economy.refresh_day(p, NOW + DAY)
	truthy(economy.take_ad_chest(p))
end)

------------------------------------------------------------------ день
test("задания: новый набор раз в день, часы назад не помогают", function()
	local p = campaign.new_progress()
	truthy(economy.refresh_day(p, NOW))
	eq(#p.daily.quests, 3)
	eq(economy.refresh_day(p, NOW + 60), false)
	eq(economy.refresh_day(p, NOW - 5 * DAY), false)
	truthy(economy.refresh_day(p, NOW + DAY))
end)

test("задания: прогресс, награда один раз, бонус за все три", function()
	local p = campaign.new_progress()
	economy.refresh_day(p, NOW)
	eq(economy.claim_quest(p, 1), false)
	for i, q in ipairs(p.daily.quests) do
		economy.track(p, q.q, 9999)
		eq(q.have, economy.quest_def(q.q).goal)
		eq(economy.claim_quest_bonus(p), nil)
		truthy(economy.claim_quest(p, i))
		eq(economy.claim_quest(p, i), false)
	end
	eq(economy.claim_quest_bonus(p).kind, "big")
	eq(economy.claim_quest_bonus(p), nil)
end)

test("карты дня: подарок бесплатный, повторно не купить", function()
	local p = campaign.new_progress()
	economy.refresh_day(p, NOW)
	eq(#p.daily.offers, 3)
	local ok, r = economy.buy_offer(p, 1)
	truthy(ok); eq(p.heroes[r.hero].cards, E.OFFERS[1].cards)
	eq(select(2, economy.buy_offer(p, 1)), "sold")
	eq(select(2, economy.buy_offer(p, 2)), "gold")
	p.gold = 90
	truthy(economy.buy_offer(p, 2)); eq(p.gold, 0)
end)

test("календарь: раз в день, пропуск не сбрасывает, 8-й день — по кругу", function()
	local p = campaign.new_progress()
	truthy(economy.claim_calendar(p, NOW)); eq(p.gold, 50)
	eq(economy.claim_calendar(p, NOW + 3600), nil)
	eq(economy.calendar_index(p), 2)
	truthy(economy.claim_calendar(p, NOW + 4 * DAY))
	eq(economy.calendar_index(p), 3)
	for i = 5, 9 do truthy(economy.claim_calendar(p, NOW + i * DAY)) end
	eq(economy.calendar_index(p), 1)
end)

------------------------------------------------------------------ сохранение
test("миграция: версия 1, мусор, версия из будущего", function()
	local p = progress.migrate({ v = 1, stage = 7, gold = 55, unlocked = { "paladin", "berserker", "berserker", "нет такого" },
		spells = { lightning = 3, meteor = 1 }, slots = { "lightning", "lightning" }, ftue_done = true })
	eq(p.v, 2); eq(p.stage, 7); eq(p.gold, 55); eq(p.heroes.berserker.lvl, 1)
	eq(#p.unlocked, 9); eq(#p.slots, 3); eq(p.spells.lightning, 3)
	local q = progress.migrate({ v = 2, stage = "x", gold = -5, heroes = 3, stars = false,
		daily = { quests = { { q = "?" } }, offers = {} }, team = { "paladin", "x", "bard", "golem" } })
	eq(q.stage, 1); eq(q.gold, 0); eq(q.heroes.paladin.lvl, 1); eq(q.daily, nil); eq(q.team, nil)
	eq(progress.migrate({ v = 99 }), nil)
	eq(progress.migrate("текст"), nil)
end)

test("слияние гостя и облака: дальний прогресс, покупки складываются", function()
	local a, b = campaign.new_progress(), campaign.new_progress()
	a.stage, b.stage = 4, 12
	a.iap.no_ads = true
	local m = progress.merge(a, b)
	eq(m.stage, 12); eq(m.iap.no_ads, true)
end)

-- поддельный Bridge
local function mock(opt)
	opt = opt or {}
	local m = { log = {}, stored = opt.stored, on = {}, consumed = {}, bought = opt.bought or {} }
	local function on(name, fn) m.on[name] = fn end
	bridge.override({
		EVENT_NAME = { INTERSTITIAL_STATE_CHANGED = "i", REWARDED_STATE_CHANGED = "r",
			PAUSE_STATE_CHANGED = "p", AUDIO_STATE_CHANGED = "a" },
		PLATFORM_MESSAGE = { LEVEL_STARTED = "started", LEVEL_PAUSED = "paused", LEVEL_RESUMED = "resumed",
			LEVEL_COMPLETED = "completed", LEVEL_FAILED = "failed", GAME_READY = "ready" },
		platform = { on = on, send_message = function(x) m.log[#m.log + 1] = x end,
			is_audio_enabled = function() return opt.audio ~= false end },
		advertisement = {
			on = on,
			is_interstitial_supported = function() return true end, is_rewarded_supported = function() return true end,
			show_interstitial = function() m.shown = "i" end, show_rewarded = function() m.shown = "r" end,
		},
		storage = {
			get = function(keys, ok, err)
				if opt.read_error then err() else ok(nil, { [keys[1]] = m.stored }) end
			end,
			set = function(t, ok) m.stored = t.progress; ok() end,
		},
		payments = {
			is_supported = function() return true end,
			get_catalog = function(ok)
				ok(nil, { { id = "gold_s", price = "49 YAN" }, { id = "no_ads", priceValue = 199, priceCurrencyCode = "YAN" },
					{ id = "starter", price = "free" }, { id = "чужой", price = "1 YAN" } })
			end,
			purchase = function(id, _, ok, err) if opt.cancel then err() else ok(nil, { id = id }) end end,
			consume_purchase = function(id, ok) m.consumed[#m.consumed + 1] = id; ok() end,
			get_purchases = function(ok) ok(nil, m.bought) end,
		},
		leaderboards = { type = function() return "in_game" end, set_score = function(_, s, ok) m.score = s; ok() end },
		player = { is_authorized = function() return opt.auth == true end },
	})
	save._reset(); portal._reset()
	return m
end

test("не прочитали облако — ничего не пишем поверх", function()
	local m = mock({ read_error = true })
	m.stored = { v = 2, stage = 20 }
	local st
	progress.load(function(p, s) st = s; eq(p, nil) end)
	eq(st, "error"); eq(save.is_blocked(), true)
	eq(progress.save(campaign.new_progress()), false); eq(save.flush(), false)
	eq(m.stored.stage, 20)
end)

test("бой → площадка: старт, пауза, возврат, конец без повторов", function()
	local m = mock()
	portal.init()
	portal.level_start(); portal.level_start()
	portal.level_pause(); portal.level_pause()
	portal.level_resume(); portal.level_resume()
	portal.level_end(true); portal.level_end(true); portal.level_resume()
	eq(table.concat(m.log, ","), "started,paused,resumed,completed")
	portal.game_ready(); portal.game_ready()
	eq(m.log[5], "ready"); eq(#m.log, 5)
end)

test("ролик за награду: награда только после rewarded, один раз", function()
	local m = mock()
	local pauses, got = {}, {}
	portal.set_handlers(function(r, on) pauses[#pauses + 1] = r .. tostring(on) end)
	portal.init()
	portal.rewarded("x", function(ok) got[#got + 1] = ok end)
	eq(m.shown, "r")
	m.on.r(nil, "opened"); m.on.r(nil, "closed"); m.on.r(nil, "closed")
	eq(#got, 1); eq(got[1], false)
	portal.rewarded("x", function(ok) got[#got + 1] = ok end)
	portal.rewarded("x", function(ok) got[#got + 1] = ok end) -- второй запрос поверх первого
	m.on.r(nil, "opened"); m.on.r(nil, "rewarded"); m.on.r(nil, "closed")
	eq(#got, 3); eq(got[2], false); eq(got[3], true)
	eq(table.concat(pauses, ","), "adtrue,adfalse,adtrue,adfalse")
end)

test("межстраничная: не на первых этапах, не при no_ads, не чаще интервала", function()
	local m = mock()
	portal.init()
	local n = 0
	local function done() n = n + 1 end
	portal.interstitial(2, false, done); eq(m.shown, nil)
	portal.interstitial(9, true, done); eq(m.shown, nil)
	portal.interstitial(9, false, done); eq(m.shown, "i"); eq(n, 2)
	m.on.i(nil, "opened"); m.on.i(nil, "closed"); eq(n, 3)
	m.shown = nil
	portal.interstitial(9, false, done); eq(m.shown, nil); eq(n, 4)
end)

test("покупки: каталог, выдача → запись → списание, отмена", function()
	local m = mock()
	local p = campaign.new_progress()
	save.load(function() end)
	iap.load_catalog()
	eq(iap.item("gold_s").price, "49 YAN"); eq(iap.item("no_ads").price, "199 YAN")
	eq(iap.item("starter"), nil, "без цены с цифрами не показываем")
	local function persist() progress.save(p) end
	local st
	iap.buy(p, "gold_s", persist, function(s) st = s end)
	eq(st, "ok"); eq(p.gold, 600); eq(m.stored.gold, 600); eq(m.consumed[1], "gold_s")
	iap.buy(p, "no_ads", persist, function(s) st = s end)
	eq(p.iap.no_ads, true); eq(#m.consumed, 1, "вечная покупка не списывается")
	iap.buy(p, "no_ads", persist, function(s) st = s end)
	eq(st, "unavailable")
	mock({ cancel = true })
	save.load(function() end)
	iap.buy(p, "gold_s", persist, function(s) st = s end)
	eq(st, "cancel"); eq(p.gold, 600)
end)

test("покупки: восстановление при запуске не выдаёт дважды", function()
	local m = mock({ bought = { { id = "heroes_pack" }, { id = "gold_m" } } })
	local p = campaign.new_progress()
	save.load(function() end)
	local got
	iap.restore(p, function() progress.save(p) end, function(list) got = list end)
	eq(#got, 2); eq(#p.unlocked, 12); eq(p.gold, 2000)
	m.bought = { { id = "heroes_pack" } }
	iap.restore(p, function() progress.save(p) end, function(list) got = list end)
	eq(#got, 0); eq(p.gold, 2000)
end)

test("рекорд: гость не отправляет, вошедший — только рост", function()
	local m = mock()
	eq(leaderboard.submit(5), false)
	m = mock({ auth = true })
	leaderboard.submit(5); eq(m.score, 5)
	m.score = nil
	leaderboard.submit(5); eq(m.score, nil)
end)
bridge.override(nil)

------------------------------------------------------------------ тексты
test("описания: есть у каждой карты на каждом языке, без дыр", function()
	local i18n = require("game.platform.i18n")
	local function has(key) truthy(i18n.t(key) ~= key, i18n.get_language() .. ": нет строки " .. key) end
	for _, lang in ipairs(i18n.LANGS) do
		i18n.set_language(lang)
		for id, def in pairs(cards.by_id) do
			local t = describe.card(def, 1, 1)
			truthy(#t > 0 and not t:find("[{}]") and not t:find("fx_"), lang .. " " .. id .. ": " .. t)
			has("card_" .. id)
		end
		for id, h in pairs(require("game.data.heroes_db").heroes) do
			has("hero_" .. id)
			if h.passive then has("passive_" .. id) end
		end
		for id in pairs(require("game.data.traits_db").traits) do has("trait_" .. id); has("trait_" .. id .. "_text") end
		for _, c in ipairs(require("game.data.stages_db").chapters) do has("chapter_" .. c.id) end
		for _, q in ipairs(E.QUESTS) do has("quest_" .. q.id) end
	end
	i18n.set_language("en")
end)

test("покупки и таблица рекордов: одни и те же имена в игре и в настройках площадки", function()
	local f = assert(io.open("res/web/playgama-bridge-config.json", "rb"))
	local cfg = f:read("*a")
	f:close()
	local pay = assert(cfg:match('"payments"%s*:%s*(%b[])'), "нет payments")
	local count = 0
	for id in pay:gmatch('"id"%s*:%s*"([%w_]+)"%s*,') do
		count = count + 1
		assert(E.iap(id), "в настройках лишний товар " .. id)
	end
	for _, item in ipairs(E.IAP) do
		assert(select(2, pay:gsub('"id"%s*:%s*"' .. item.id .. '"', "")) == 2, "товар " .. item.id .. " не описан для площадки")
	end
	assert(count == #E.IAP, "товаров " .. count .. ", а в игре " .. #E.IAP)
	local board = assert(io.open("game/platform/leaderboard.lua", "rb"))
	local id = board:read("*a"):match('M%.ID = "([%w_]+)"')
	board:close()
	assert(cfg:match('"leaderboards"%s*:%s*(%b[])'):find('"yandex"%s*:%s*"' .. id .. '"'), "таблица " .. id .. " не описана")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
