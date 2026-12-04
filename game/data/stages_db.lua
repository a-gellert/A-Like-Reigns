-- Этапы кампании. M1: этап 1 (FTUE) и пример обычного этапа. Остальные 23 — в M4.
-- enemy.heroes: id героя или { id, hp, skin }. skin — картинка врага биома (docs/VISUAL.md, раздел 8).

local M = {}

M.stages = {
	[1] = {
		ftue = true,
		seed = 1001,                       -- фиксированный: бой 1 всегда одинаковый
		player_heroes = { "paladin", "warrior", "pyromancer", "priestess" },
		player_first = true,
		enemy = {
			commander_hp = 12,
			spells = { { id = "lightning", lvl = 1 } },
			heroes = {
				{ id = "warrior", hp = 5, skin = "goblin_brute" },
				{ id = "rogue", hp = 4, skin = "goblin_stabber" },
				{ id = "pyromancer", hp = 4, skin = "goblin_shaman" },
			},
		},
		bot = "easy",
		gold = 10,
	},
	[2] = {
		enemy = {
			commander_hp = 20,
			spells = { { id = "lightning", lvl = 1 }, { id = "aegis", lvl = 1 }, { id = "battle_cry", lvl = 1 } },
			heroes = {
				{ id = "golem", skin = "orc_guard" },
				{ id = "warrior", skin = "goblin_brute" },
				{ id = "pyromancer", skin = "goblin_shaman" },
				{ id = "archer", skin = "skeleton_archer" },
			},
		},
		bot = "normal",
		gold = 15,
	},
}

return M
