-- Юнит-тесты ядра боя. Запуск из корня проекта:
--   luajit tools/test_core.lua        (или powershell -File tools/test.ps1)
package.path = "./?.lua;" .. package.path

local match = require("game.core.match")
local util = require("game.core.util")
local checksum = require("game.core.checksum")
local bot = require("game.ai.bot")
local T = require("game.data.tuning")
-- Тесты механик не зависят от чисел баланса: значения берём из данных.
local HDB = require("game.data.heroes_db").heroes
local function HP(id) return HDB[id].hp end
local function AMT(card_id, op_index)
	for _, h in pairs(HDB) do
		for _, c in ipairs(h.cards) do
			if c.id == card_id then return c.ops[op_index or 1].amount end
		end
	end
end
local FIRST_ENERGY = T.first_turn_energy or T.energy
local FURY_TURN = 2 * T.fury_start_round - 1 -- первый ход стороны A с Яростью
local function rules_fury(s) return require("game.core.rules").fury(s) end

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

local SPELLS = { { id = "lightning", lvl = 1 }, { id = "aegis", lvl = 1 }, { id = "battle_cry", lvl = 1 } }

local function new_match(a_heroes, b_heroes, opts)
	opts = opts or {}
	local state, events = match.new({
		seed = opts.seed or 42, first = "A",
		sides = {
			A = { heroes = a_heroes, spells = opts.a_spells or SPELLS, golden_slot = opts.golden },
			B = { heroes = b_heroes, spells = opts.b_spells or SPELLS },
		},
	})
	return state, events
end

-- найти uid карты по id в любой зоне стороны и положить её в руку
local function to_hand(state, side_id, def)
	local side = state.sides[side_id]
	for _, zone in ipairs({ "hand", "deck", "discard" }) do
		for i, uid in ipairs(side[zone]) do
			if state.cards[uid].def == def then
				table.remove(side[zone], i)
				if #side.hand >= T.hand_max then table.insert(side.deck, table.remove(side.hand, 1)) end
				table.insert(side.hand, uid)
				return uid
			end
		end
	end
	error("card not found: " .. def)
end

local function play(state, side_id, def, target, keep_energy)
	local uid = to_hand(state, side_id, def)
	if not keep_energy then state.sides[side_id].energy = 10 end
	local ok, ev = match.apply(state, { t = "PLAY_CARD", side = side_id, card_uid = uid, target = target })
	truthy(ok, "play " .. def .. " failed: " .. tostring(ev))
	return ev
end

local function hero(state, side_id, slot) return state.sides[side_id].heroes[slot] end
local function cmdr(state, side_id) return state.sides[side_id].commander end
local function R(side, slot) return { side = side, slot = slot } end
local function end_turn(state) assert(match.apply(state, { t = "END_TURN", side = state.active })) end

local BASIC_B = { "warrior", "pyromancer", "priestess", "bard" }

------------------------------------------------------------------ старт боя
test("старт: 7 карт, второму Щит, энергия первого хода, без добора", function()
	local s = new_match({ "paladin", "warrior", "pyromancer", "priestess" }, BASIC_B)
	eq(#s.sides.A.hand, T.start_hand)
	eq(#s.sides.B.hand, T.start_hand)
	eq(cmdr(s, "B").shield, T.second_player_shield)
	eq(cmdr(s, "A").shield, 0)
	eq(s.sides.A.energy, FIRST_ENERGY)
	eq(#s.sides.A.deck + #s.sides.A.hand, 11, "колода 8 + 3")
end)

test("Маг Льда: +2 Щита всем союзникам на старте", function()
	local s = new_match({ "ice_mage", "warrior", "rogue", "bard" }, BASIC_B)
	for i = 1, 4 do eq(hero(s, "A", i).shield, 2) end
end)

test("второй ход: добор 2, Бард +1", function()
	local s = new_match({ "paladin", "warrior", "pyromancer", "priestess" }, BASIC_B)
	end_turn(s)
	eq(#s.sides.B.hand, T.start_hand, "первый ход B без добора")
	end_turn(s)
	eq(#s.sides.A.hand, math.min(T.start_hand + T.draw_per_turn, T.hand_max), "A: 7 + 2, не больше 10")
	local s2 = new_match({ "paladin", "warrior", "pyromancer", "priestess" }, { "bard", "warrior", "rogue", "golem" })
	s2.sides.B.hand = {}
	end_turn(s2) -- ход B, первый — без добора
	end_turn(s2) -- ход A
	end_turn(s2) -- ход B: рука пуста → 3 + Бард 1 = 4
	eq(#s2.sides.B.hand, 4)
end)

------------------------------------------------------------------ урон
test("Голем: броня до Щита (3 → 2, Щит 2 поглощает всё)", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, { "golem", "warrior", "priestess", "bard" })
	hero(s, "B", 1).shield = 2
	play(s, "A", "warrior_1", R("B", 1))
	eq(hero(s, "B", 1).shield, 0)
	eq(hero(s, "B", 1).hp, HP("golem"))
end)

test("Голем: удар слабее порога брони проходит полностью", function()
	local s = new_match({ "bard", "rogue", "pyromancer", "warrior" }, { "golem", "warrior", "priestess", "bard" })
	truthy(AMT("bard_1") < T.armor_threshold, "тест рассчитан на слабый удар")
	play(s, "A", "bard_1", R("B", 1))
	eq(hero(s, "B", 1).hp, HP("golem") - AMT("bard_1"))
end)

test("Лучник пробивает Щит", function()
	local s = new_match({ "archer", "rogue", "pyromancer", "warrior" }, BASIC_B)
	hero(s, "B", 1).shield = 5
	play(s, "A", "archer_1", R("B", 1))
	eq(hero(s, "B", 1).shield, 5)
	eq(hero(s, "B", 1).hp, HP("warrior") - AMT("archer_1"))
end)

test("Знаменосец: +1 ко всем картам стороны", function()
	local s = new_match({ "bannerman", "warrior", "pyromancer", "bard" }, BASIC_B)
	play(s, "A", "warrior_1", R("B", 1))
	eq(hero(s, "B", 1).hp, 8 - 4)
end)

test("Разбойник: <50% HP → 6 урона", function()
	local s = new_match({ "rogue", "warrior", "pyromancer", "bard" }, BASIC_B)
	hero(s, "B", 1).hp = 3
	hero(s, "B", 1).max_hp = 8
	play(s, "A", "rogue_2", R("B", 1))
	eq(hero(s, "B", 1).alive, false)
	local s2 = new_match({ "rogue", "warrior", "pyromancer", "bard" }, { "golem", "warrior", "priestess", "bard" })
	play(s2, "A", "rogue_2", R("B", 1)) -- полное HP → обычный урон, броня −1
	eq(hero(s2, "B", 1).hp, HP("golem") - (AMT("rogue_2") - 1))
end)

test("Алхимик: заклинания Командира +1", function()
	local s = new_match({ "alchemist", "warrior", "pyromancer", "bard" }, BASIC_B)
	play(s, "A", "lightning", R("B", 1))
	eq(hero(s, "B", 1).hp, 8 - 4)
	play(s, "A", "aegis", R("A", 0))
	eq(cmdr(s, "A").shield, 4)
end)

test("Кислота снимает Щит, затем бьёт", function()
	local s = new_match({ "alchemist", "warrior", "pyromancer", "bard" }, BASIC_B)
	hero(s, "B", 2).shield = 7
	play(s, "A", "alchemist_1", R("B", 2))
	eq(hero(s, "B", 2).shield, 0)
	eq(hero(s, "B", 2).hp, 4)
end)

test("Боевой клич: бонус забирает первая карта с уроном", function()
	local s = new_match({ "warrior", "priestess", "pyromancer", "bard" }, BASIC_B)
	play(s, "A", "battle_cry")
	hero(s, "A", 1).hp = 5
	play(s, "A", "priestess_1", R("A", 1)) -- лечение не забирает бонус
	play(s, "A", "warrior_1", R("B", 1))  -- 3 + 2
	eq(hero(s, "B", 1).hp, 3)
	play(s, "A", "pyromancer_1", R("B", 2)) -- бонус уже потрачен
	eq(hero(s, "B", 2).hp, 3)
end)

test("Маг Льда: −1 к атаке цели на её следующий ход", function()
	local s = new_match({ "ice_mage", "warrior", "rogue", "bard" }, { "warrior", "pyromancer", "priestess", "golem" })
	play(s, "A", "ice_mage_1", R("B", 1))
	end_turn(s)
	play(s, "B", "warrior_1", R("A", 2)) -- 3 − 1 = 2, у A-2 Щит 2 от Мага Льда
	eq(hero(s, "A", 2).hp, 8)
	eq(hero(s, "A", 2).shield, 0)
	end_turn(s)
	eq(hero(s, "B", 1).statuses.atk_mod, nil, "истёк в конце хода B")
end)

test("Берсерк: получил урон → случайный союзник +1 к следующему удару", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, { "berserker", "warrior", "priestess", "golem" })
	play(s, "A", "warrior_1", R("B", 1))
	local total = 0
	for i = 2, 4 do total = total + (hero(s, "B", i).statuses.strike_bonus or 0) end
	eq(total, 1)
end)

------------------------------------------------------------------ яд и Ярость
test("Яд: сквозь Щит, в начале хода отравленного, 2 хода", function()
	local s = new_match({ "rogue", "warrior", "pyromancer", "bard" }, BASIC_B)
	play(s, "A", "rogue_1", R("B", 1)) -- 2 урона: 8 → 6
	hero(s, "B", 1).shield = 5
	eq(hero(s, "B", 1).hp, 6)
	end_turn(s)                          -- старт хода B: яд 1
	eq(hero(s, "B", 1).hp, 5)
	eq(hero(s, "B", 1).shield, 5, "Щит не тронут")
	end_turn(s); end_turn(s)             -- снова ход B: яд 1, последний
	eq(hero(s, "B", 1).hp, 4)
	eq(hero(s, "B", 1).statuses.poison, nil)
	end_turn(s); end_turn(s)
	eq(hero(s, "B", 1).hp, 4, "яд закончился")
end)

test("Ярость: по раундам, +1 за раунд к урону, лечение не растёт", function()
	local s = new_match({ "warrior", "priestess", "pyromancer", "bard" }, BASIC_B)
	while s.turn < FURY_TURN - 1 do end_turn(s) end
	eq(rules_fury(s), 0, "раунд до Ярости")
	end_turn(s)
	eq(s.turn, FURY_TURN); eq(s.active, "A")
	local before = hero(s, "B", 1).hp
	play(s, "A", "warrior_1", R("B", 1))
	eq(before - hero(s, "B", 1).hp, AMT("warrior_1") + T.fury_step)
	end_turn(s)
	eq(rules_fury(s), T.fury_step, "ход B в том же раунде — та же Ярость")
	hero(s, "B", 3).hp = 1
	play(s, "B", "priestess_1", R("B", 3))
	eq(hero(s, "B", 3).hp, 1 + AMT("priestess_1"), "лечение без Ярости")
end)

------------------------------------------------------------------ цели
test("Провокация: Командир закрыт, пока жив Танк; Разбойник в обход", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, { "golem", "warrior", "priestess", "bard" })
	cmdr(s, "B").shield = 0
	local uid = to_hand(s, "A", "warrior_1")
	local ok, reason = match.apply(s, { t = "PLAY_CARD", side = "A", card_uid = uid, target = R("B", 0) })
	eq(ok, false); eq(reason, "bad_target")
	play(s, "A", "rogue_1", R("B", 0)) -- обход
	eq(cmdr(s, "B").hp, T.commander_hp - AMT("rogue_1"))
	hero(s, "B", 1).hp = 1
	play(s, "A", "pyromancer_1", R("B", 1))
	eq(hero(s, "B", 1).alive, false)
	play(s, "A", "warrior_1", R("B", 0)) -- Танка нет — Командир открыт
	eq(cmdr(s, "B").hp, T.commander_hp - AMT("rogue_1") - AMT("warrior_1"))
end)

test("AoE Пироманта бьёт только героев, Метеор — и Командира за Танком", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, { "golem", "warrior", "priestess", "bard" },
		{ a_spells = { { id = "meteor", lvl = 1 } } })
	cmdr(s, "B").shield = 0
	play(s, "A", "pyromancer_2")
	eq(cmdr(s, "B").hp, T.commander_hp)
	eq(hero(s, "B", 2).hp, HP("warrior") - AMT("pyromancer_2"))
	play(s, "A", "meteor")
	eq(cmdr(s, "B").hp, T.commander_hp - 2)
end)

------------------------------------------------------------------ сжигание и последний рубеж
test("Смерть героя сжигает ровно 2 его карты во всех зонах", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, { "priestess", "warrior", "pyromancer", "bard" })
	local side = s.sides.B
	-- одна карта Жрицы в руке, вторая в сбросе
	local u1 = to_hand(s, "B", "priestess_1")
	local u2 = to_hand(s, "B", "priestess_2")
	table.remove(side.hand, util.index_of(side.hand, u2))
	table.insert(side.discard, u2)
	local ev = play(s, "A", "warrior_2", R("B", 1)) -- 5 урона, 6 HP
	ev = play(s, "A", "warrior_1", R("B", 1))
	local burns = 0
	for _, e in ipairs(ev) do if e.e == "BURN" then burns = burns + 1 end end
	eq(burns, 2)
	eq(util.index_of(side.hand, u1), nil)
	eq(util.index_of(side.discard, u2), nil)
end)

test("Последний рубеж: все герои мертвы — бой идёт, заклинания играются", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, BASIC_B)
	for i = 1, 4 do
		hero(s, "B", i).hp = 1
		play(s, "A", "warrior_1", R("B", i))
	end
	eq(s.phase, "main")
	end_turn(s)
	local plays = match.legal_plays(s)
	truthy(#plays > 0, "у B остались заклинания")
	for _, p in ipairs(plays) do eq(s.cards[p.card_uid].owner, nil, "только заклинания Командира") end
end)

test("Колода пуста → сброс замешивается", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, BASIC_B)
	local side = s.sides.A
	for _ = 1, #side.deck do table.insert(side.discard, table.remove(side.deck)) end
	side.hand = {}
	end_turn(s); end_turn(s)
	truthy(#side.hand > 0, "добрали из перетасованного сброса")
end)

test("Лимит руки: лишний добор остаётся в колоде", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, BASIC_B)
	local side = s.sides.A
	while #side.hand < T.hand_max do
		table.insert(side.hand, table.remove(side.deck))
	end
	end_turn(s); end_turn(s)
	eq(#side.hand, T.hand_max)
	eq(#side.hand + #side.deck + #side.discard, 11)
end)

------------------------------------------------------------------ Обмен
test("Обмен: 1⚡, до первой карты, раз за ход", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, BASIC_B)
	local hand = s.sides.A.hand
	local ok = match.apply(s, { t = "MULLIGAN", side = "A", hand_uids = { hand[1], hand[2] } })
	truthy(ok)
	eq(s.sides.A.energy, FIRST_ENERGY - T.mulligan_cost)
	eq(#s.sides.A.hand, T.start_hand)
	local ok2, r2 = match.apply(s, { t = "MULLIGAN", side = "A", hand_uids = { hand[1] } })
	eq(ok2, false); eq(r2, "mulligan_used")
	end_turn(s); end_turn(s)
	play(s, "A", "warrior_1", R("B", 1), true)
	local ok3, r3 = match.apply(s, { t = "MULLIGAN", side = "A", hand_uids = { s.sides.A.hand[1] } })
	eq(ok3, false); eq(r3, "mulligan_after_play")
end)

------------------------------------------------------------------ победа, превью, детерминизм
test("Победа при HP Командира 0, дальше команды не принимаются", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, BASIC_B)
	cmdr(s, "B").hp = 3
	cmdr(s, "B").shield = 0
	play(s, "A", "warrior_1", R("B", 0))
	eq(s.winner, "A")
	local ok, r = match.apply(s, { t = "END_TURN", side = "A" })
	eq(ok, false); eq(r, "game_over")
end)

test("Превью: череп только при летальном ударе", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, { "pyromancer", "warrior", "priestess", "bard" })
	local uid = to_hand(s, "A", "pyromancer_1")
	local p = match.preview(s, { t = "PLAY_CARD", side = "A", card_uid = uid, target = R("B", 1) })
	eq(p.lethal, false, "3 по 6 HP")
	hero(s, "B", 1).hp = 3
	p = match.preview(s, { t = "PLAY_CARD", side = "A", card_uid = uid, target = R("B", 1) })
	eq(p.lethal, true)
	eq(hero(s, "B", 1).hp, 3, "оригинал не изменился")
end)

local function full_game(seed)
	local s = new_match({ "paladin", "warrior", "pyromancer", "priestess" }, { "golem", "rogue", "archer", "bard" }, { seed = seed })
	local brains = { A = bot.new_brain(seed + 1, "normal"), B = bot.new_brain(seed + 2, "normal") }
	local guard = 0
	while s.phase ~= "over" and guard < 200 do
		bot.play_turn(s, brains[s.active])
		guard = guard + 1
	end
	return s
end

test("Детерминизм: один seed → один checksum; бой заканчивается", function()
	local a, b = full_game(777), full_game(777)
	eq(checksum.of(a), checksum.of(b))
	truthy(a.winner, "есть победитель")
	local c = full_game(778)
	truthy(checksum.of(a) ~= checksum.of(c), "другой seed — другой бой")
end)

test("Бой 1 (FTUE): игрок-бот выигрывает у лёгкого бота", function()
	local stage = require("game.data.stages_db").stages[1]
	local wins = 0
	for i = 1, 20 do
		local s = match.new({
			seed = stage.seed + i - 1, first = "A",
			sides = {
				A = { heroes = stage.player_heroes, spells = SPELLS },
				B = { heroes = stage.enemy.heroes, spells = stage.enemy.spells, commander_hp = stage.enemy.commander_hp },
			},
		})
		local brains = { A = bot.new_brain(i, "normal"), B = bot.new_brain(i + 100, stage.bot) }
		local guard = 0
		while s.phase ~= "over" and guard < 100 do
			bot.play_turn(s, brains[s.active]); guard = guard + 1
		end
		if s.winner == "A" then wins = wins + 1 end
	end
	truthy(wins >= 19, "побед " .. wins .. "/20")
end)

test("ядро: links связывает rules/triggers/effects без циклического require", function()
	local links = require("game.core.links")
	truthy(links.rules, "rules")
	truthy(links.triggers, "triggers")
	truthy(links.effects, "effects")
end)

test("card_display_value: аура, Боевой клич, Ярость и база", function()
	local rules = require("game.core.rules")
	local s = new_match({ "bannerman", "warrior", "priestess", "bard" }, BASIC_B)
	local uid = to_hand(s, "A", "warrior_1")
	local card = s.cards[uid]
	local v, op, base = rules.card_display_value(s, card)
	eq(op, "damage")
	eq(base, 3)
	eq(v, 4, "аура Знаменосца +1")
	s.sides.A.next_card_bonus = 2
	eq(rules.card_display_value(s, card), 6, "Боевой клич +2")
	s.turn = FURY_TURN
	eq(rules.card_display_value(s, card), 6 + T.fury_step, "Ярость")
	s.sides.A.heroes[1].alive = false
	eq(rules.card_display_value(s, card), 5 + T.fury_step, "аура ушла")
end)

test("revive: снимает winner, phase main, Командир 6 HP, ход игрока", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, BASIC_B)
	s.phase = "over"
	s.winner = "B"
	s.sides.A.commander.hp = 0
	s.sides.A.commander.shield = 4
	s.active = "B"
	local ok = match.revive(s, "A", 6)
	eq(ok, true)
	eq(s.phase, "main")
	eq(s.winner, nil)
	eq(s.active, "A")
	eq(s.sides.A.commander.hp, 6)
	eq(s.sides.A.commander.shield, 0)
	eq(s.sides.A.energy, T.energy)
	eq(match.revive(s, "A", 6), false, "только из завершённого боя")
end)

test("revive: прерванный ход врага завершён, у игрока новый ход с Обменом и добором", function()
	local s = new_match({ "warrior", "rogue", "pyromancer", "bard" }, { "bard", "warrior", "priestess", "golem" })
	play(s, "A", "warrior_1", R("B", 2), true)  -- A сыграл карту в свой ход
	end_turn(s)                                 -- ход B
	s.sides.B.turn_bonus = 1                    -- Бард B усилил свой ход
	s.sides.A.hand = {}                         -- рука A пуста
	local turn_before = s.turn
	s.sides.A.commander.hp = 0; s.phase = "over"; s.winner = "B"
	local ok, events = match.revive(s, "A", 6)
	eq(ok, true)
	eq(s.active, "A")
	eq(s.turn, turn_before + 1, "новый номер хода")
	eq(s.sides.B.turn_bonus, 0, "бонус хода врага не переживает его ход")
	eq(s.sides.A.cards_played, 0)
	eq(s.sides.A.mulligan_used, false)
	truthy(#s.sides.A.hand >= 3, "добор при пустой руке: " .. #s.sides.A.hand)
	truthy(type(events) == "table" and #events > 0, "события для визуала")
	local ok2, why = match.apply(s, { t = "MULLIGAN", side = "A", hand_uids = { s.sides.A.hand[1] } })
	eq(ok2, true, "Обмен доступен: " .. tostring(why))
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
