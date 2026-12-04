-- Этапы кампании MVP (1–10). Числа — TODO(owner): временный баланс до docs/BALANCE.md.
-- Этапы 1–3 лёгкие, 4–9 normal, 5 и 10 — боссы (механики только данными).
-- enemy.heroes: id героя + hp + skin (заглушка из T03). enemy.spells: { id, lvl }.
-- gold — награда за победу; этап 6 «яма разрядки»: слабее, золото ×2.

local M = {}

local function spells(...)
	local r = {}
	for _, s in ipairs({ ... }) do r[#r + 1] = { id = s[1], lvl = s[2] or 1 } end
	return r
end

M.stages = {
	[1] = {
		ftue = true,
		seed = 1001,
		player_heroes = { "paladin", "warrior", "pyromancer", "priestess" },
		player_first = true,
		enemy = {
			commander_hp = 12,
			spells = spells({ "lightning", 1 }),
			heroes = {
				{ id = "golem", hp = 6, skin = "orc_guard" },
				{ id = "warrior", hp = 5, skin = "goblin_brute" },
				{ id = "pyromancer", hp = 4, skin = "goblin_shaman" },
				{ id = "archer", hp = 4, skin = "skeleton_archer" },
			},
		},
		bot = "easy",
		gold = 10,
	},
	[2] = {
		enemy = {
			commander_hp = 20,
			spells = spells({ "lightning", 1 }, { "aegis", 1 }, { "battle_cry", 1 }),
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
	[3] = {
		enemy = {
			commander_hp = 18,
			spells = spells({ "lightning", 1 }, { "aegis", 1 }),
			heroes = {
				{ id = "warrior", hp = 6, skin = "goblin_brute" },
				{ id = "rogue", hp = 5, skin = "goblin_stabber" },
				{ id = "pyromancer", hp = 5, skin = "goblin_shaman" },
				{ id = "archer", hp = 5, skin = "skeleton_archer" },
			},
		},
		bot = "easy",
		gold = 18,
	},
	[4] = {
		enemy = {
			commander_hp = 20,
			spells = spells({ "lightning", 1 }, { "aegis", 1 }, { "battle_cry", 1 }),
			heroes = {
				{ id = "golem", skin = "orc_guard" },
				{ id = "warrior", skin = "goblin_brute" },
				{ id = "archer", skin = "skeleton_archer" },
				{ id = "pyromancer", skin = "goblin_shaman" },
			},
		},
		bot = "normal",
		gold = 20,
	},
	[5] = {
		boss = true,
		enemy = {
			commander_hp = 25,
			spells = spells({ "lightning", 2 }, { "aegis", 2 }),
			heroes = {
				{ id = "golem", hp = 12, skin = "orc_guard" },
				{ id = "golem", hp = 11, skin = "goblin_brute" },
				{ id = "pyromancer", hp = 6, skin = "goblin_shaman" },
				{ id = "archer", hp = 6, skin = "skeleton_archer" },
			},
		},
		bot = "normal",
		gold = 30,
	},
	[6] = {
		enemy = {
			commander_hp = 16,
			spells = spells({ "lightning", 1 }),
			heroes = {
				{ id = "rogue", hp = 4, skin = "goblin_stabber" },
				{ id = "pyromancer", hp = 4, skin = "goblin_shaman" },
				{ id = "archer", hp = 4, skin = "skeleton_archer" },
			},
		},
		bot = "easy",
		gold = 30,
	},
	[7] = {
		enemy = {
			commander_hp = 20,
			spells = spells({ "lightning", 2 }, { "aegis", 1 }, { "battle_cry", 1 }),
			heroes = {
				{ id = "golem", skin = "orc_guard" },
				{ id = "warrior", skin = "goblin_brute" },
				{ id = "rogue", skin = "goblin_stabber" },
				{ id = "archer", skin = "skeleton_archer" },
			},
		},
		bot = "normal",
		gold = 22,
	},
	[8] = {
		enemy = {
			commander_hp = 20,
			spells = spells({ "lightning", 2 }, { "aegis", 2 }, { "battle_cry", 1 }),
			heroes = {
				{ id = "golem", skin = "orc_guard" },
				{ id = "pyromancer", skin = "goblin_shaman" },
				{ id = "priestess", skin = "goblin_shaman" },
				{ id = "archer", skin = "skeleton_archer" },
			},
		},
		bot = "normal",
		gold = 24,
	},
	[9] = {
		enemy = {
			commander_hp = 20,
			spells = spells({ "lightning", 2 }, { "aegis", 2 }, { "battle_cry", 2 }),
			heroes = {
				{ id = "golem", skin = "orc_guard" },
				{ id = "berserker", skin = "goblin_brute" },
				{ id = "warrior", skin = "goblin_stabber" },
				{ id = "archer", skin = "skeleton_archer" },
			},
		},
		bot = "normal",
		gold = 26,
	},
	[10] = {
		boss = true,
		enemy = {
			commander_hp = 28,
			spells = spells({ "lightning", 3 }, { "aegis", 2 }, { "meteor", 2 }),
			heroes = {
				{ id = "golem", hp = 12, skin = "orc_guard" },
				{ id = "archer", hp = 7, skin = "skeleton_archer" },
				{ id = "pyromancer", hp = 7, skin = "goblin_shaman" },
				{ id = "warrior", hp = 8, skin = "goblin_brute" },
			},
		},
		bot = "normal",
		gold = 40,
	},
}

M.MAX_STAGE = 10

return M
