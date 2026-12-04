-- 12 героев MVP. Эффекты карт — данные (см. game/core/effects.lua).
--
-- card.target: "enemy" | "ally" (герой или свой Командир) | "ally_hero" | "none"
-- op.to:       "target" (по умолчанию) | "self" | "all_allies" | "all_allies_and_commander"
--              | "all_enemy_heroes" | "all_enemies" | "random_enemy" | "most_wounded_ally" | "random_other_ally"
-- category:    "strike" | "magic" | "support" — цвет карты (docs/VISUAL.md, раздел 3)
-- passive:     { trigger = "on_battle_start"|"on_turn_end"|"on_damaged", ops = {...} }
--              и/или флаги: armor, bypass_taunt, pierce, aura_damage, draw_bonus, spell_power

local M = {}

M.order = {
	"paladin", "golem", "berserker",
	"warrior", "rogue", "bannerman",
	"pyromancer", "archer", "ice_mage",
	"priestess", "bard", "alchemist",
}

M.heroes = {
	paladin = {
		role = "tank", hp = 10, unlock_stage = 0,
		passive = { trigger = "on_turn_end", ops = { { op = "heal", amount = 1, to = "most_wounded_ally" } } },
		cards = {
			{ id = "paladin_1", cost = 1, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 2 }, { op = "shield", amount = 2, to = "self" } } },
			{ id = "paladin_2", cost = 2, target = "none", category = "support",
				ops = { { op = "shield", amount = 2, to = "all_allies" } } },
		},
	},
	golem = {
		role = "tank", hp = 11, unlock_stage = 0,
		passive = { armor = 1 },
		cards = {
			{ id = "golem_1", cost = 1, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 2 } } },
			{ id = "golem_2", cost = 2, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 3 }, { op = "shield", amount = 4, to = "self" } } },
		},
	},
	berserker = {
		role = "tank", hp = 9, unlock_stage = 5,
		passive = { trigger = "on_damaged", ops = { { op = "strike_bonus", amount = 1, to = "random_other_ally" } } },
		cards = {
			{ id = "berserker_1", cost = 1, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 3 }, { op = "self_damage", amount = 1 } } },
			{ id = "berserker_2", cost = 2, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 4 }, { op = "shield", amount = 2, to = "self" } } },
		},
	},
	warrior = {
		role = "fighter", hp = 8, unlock_stage = 0,
		cards = {
			{ id = "warrior_1", cost = 1, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 3 } } },
			{ id = "warrior_2", cost = 2, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 5 } } },
		},
	},
	rogue = {
		role = "fighter", hp = 6, unlock_stage = 0,
		passive = { bypass_taunt = true },
		cards = {
			{ id = "rogue_1", cost = 1, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 2 }, { op = "poison", amount = 1, turns = 2 } } },
			{ id = "rogue_2", cost = 2, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 4, below_pct = 50, alt_amount = 6 } } },
		},
	},
	bannerman = {
		role = "fighter", hp = 7, unlock_stage = 10,
		passive = { aura_damage = 1 },
		cards = {
			{ id = "bannerman_1", cost = 1, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 2 } } },
			{ id = "bannerman_2", cost = 2, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 3 }, { op = "draw", amount = 1 } } },
		},
	},
	pyromancer = {
		role = "mage", hp = 6, unlock_stage = 0,
		cards = {
			{ id = "pyromancer_1", cost = 1, target = "enemy", category = "magic",
				ops = { { op = "damage", amount = 3 } } },
			{ id = "pyromancer_2", cost = 2, target = "none", category = "magic",
				ops = { { op = "damage", amount = 2, to = "all_enemy_heroes" } } },
		},
	},
	archer = {
		role = "mage", hp = 6, unlock_stage = 0,
		passive = { pierce = true },
		cards = {
			{ id = "archer_1", cost = 1, target = "enemy", category = "magic",
				ops = { { op = "damage", amount = 2 } } },
			{ id = "archer_2", cost = 2, target = "enemy", category = "magic",
				ops = { { op = "damage", amount = 2 }, { op = "damage", amount = 2, to = "random_enemy" } } },
		},
	},
	ice_mage = {
		role = "mage", hp = 6, unlock_stage = 15,
		passive = { trigger = "on_battle_start", ops = { { op = "shield", amount = 2, to = "all_allies" } } },
		cards = {
			{ id = "ice_mage_1", cost = 1, target = "enemy", category = "magic",
				ops = { { op = "damage", amount = 2 }, { op = "atk_mod", amount = -1, turns = 1 } } },
			{ id = "ice_mage_2", cost = 2, target = "none", category = "magic",
				ops = { { op = "damage", amount = 2, to = "all_enemy_heroes" }, { op = "shield", amount = 2, to = "self" } } },
		},
	},
	priestess = {
		role = "support", hp = 6, unlock_stage = 0,
		cards = {
			{ id = "priestess_1", cost = 1, target = "ally", category = "support",
				ops = { { op = "heal", amount = 3 } } },
			{ id = "priestess_2", cost = 2, target = "none", category = "support",
				ops = { { op = "heal", amount = 2, to = "all_allies_and_commander" } } },
		},
	},
	bard = {
		role = "support", hp = 6, unlock_stage = 0,
		passive = { draw_bonus = 1 },
		cards = {
			{ id = "bard_1", cost = 1, target = "enemy", category = "strike",
				ops = { { op = "damage", amount = 1 }, { op = "draw", amount = 1 } } },
			{ id = "bard_2", cost = 2, target = "none", category = "support",
				ops = { { op = "turn_bonus", amount = 1 } } },
		},
	},
	alchemist = {
		role = "support", hp = 7, unlock_stage = 20,
		passive = { spell_power = 1 },
		cards = {
			{ id = "alchemist_1", cost = 1, target = "enemy", category = "magic",
				ops = { { op = "strip_shield" }, { op = "damage", amount = 2 } } },
			{ id = "alchemist_2", cost = 2, target = "ally_hero", category = "support",
				ops = { { op = "heal", amount = 2 }, { op = "strike_bonus", amount = 2 } } },
		},
	},
}

return M
