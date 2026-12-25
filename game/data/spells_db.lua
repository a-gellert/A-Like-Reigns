-- Заклинания Командира. amount-таблица = значения по уровням 1..5.
-- Каждый уровень меняет хотя бы одно число; операция с нулём на этом уровне не выполняется.
-- Не сгорают при гибели отряда. Цвет карты — фиолетовый ("spell").

local M = {}

M.order = { "lightning", "aegis", "battle_cry", "meteor", "light_of_life", "shield_break", "mana_surge" }

M.base = { "lightning", "aegis", "battle_cry" }

M.spells = {
	lightning = { cost = 2, target = "enemy", unlock_stage = 0,
		ops = { { op = "damage", amount = { 3, 4, 5, 6, 7 } } } },
	aegis = { cost = 1, target = "ally", unlock_stage = 0,
		ops = { { op = "shield", amount = { 3, 4, 5, 6, 7 } } } },
	battle_cry = { cost = 1, target = "none", unlock_stage = 0,
		ops = { { op = "next_card_bonus", amount = { 2, 3, 3, 4, 5 } }, { op = "draw", amount = { 1, 1, 2, 2, 2 } } } },
	meteor = { cost = 3, target = "none", unlock_stage = 4,
		ops = { { op = "damage", amount = { 2, 3, 4, 5, 6 }, to = "all_enemies" } } },
	light_of_life = { cost = 2, target = "ally", unlock_stage = 7,
		ops = { { op = "heal", amount = { 4, 5, 6, 7, 8 } } } },
	shield_break = { cost = 2, target = "enemy", unlock_stage = 11,
		ops = { { op = "strip_shield" }, { op = "damage", amount = { 2, 3, 4, 5, 6 } } } },
	mana_surge = { cost = 0, target = "none", unlock_stage = 13,
		ops = { { op = "energy", amount = { 1, 1, 1, 2, 2 } }, { op = "draw", amount = 1 },
			{ op = "next_card_bonus", amount = { 0, 1, 2, 2, 3 } } } },
}

return M
