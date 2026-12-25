-- Кампания: 40 этапов в 8 главах, каждый 5-й — босс. После 40-го — «Бездна»: этапы собираются
-- из номера детерминированно (M.get), поэтому у всех игроков одинаковы.
-- Этапы 1–10 расписаны вручную (обучение и первый час), 11–40 — короткими записями C(...).
-- enemy.heroes: { id, lvl, hp, skin }; enemy.commander — портрет; enemy.trait — черта (traits_db).
-- gold — награда за победу, считается по game/data/economy.lua. Баланс — tools/sim_campaign.ps1.
local rng = require("game.core.rng")
local economy = require("game.data.economy")

local M = {}

-- Главы: id — ключ названия (chapter_<id>), bg — стол (assets/bg), tint — его оттенок, commander — портрет обычных боёв.
M.chapters = {
	{ id = "camp", bg = "table", tint = { 1.00, 1.00, 1.00 }, commander = "cmdr_goblin" },
	{ id = "bones", bg = "table_stone", tint = { 1.00, 1.00, 1.00 }, commander = "cmdr_lich" },
	{ id = "frost", bg = "table_ice", tint = { 1.00, 1.00, 1.00 }, commander = "cmdr_ice" },
	{ id = "forge", bg = "table_lava", tint = { 1.00, 1.00, 1.00 }, commander = "cmdr_fire" },
	{ id = "swamp", bg = "table", tint = { 0.66, 0.92, 0.62 }, commander = "cmdr_hag" },
	{ id = "castle", bg = "table_stone", tint = { 1.00, 0.90, 0.76 }, commander = "cmdr_baron" },
	{ id = "temple", bg = "table_dark", tint = { 1.00, 1.00, 1.00 }, commander = "cmdr_priest" },
	{ id = "throne", bg = "table_dark", tint = { 1.00, 0.74, 0.74 }, commander = "cmdr_king" },
	{ id = "abyss", bg = "table_dark", tint = { 0.66, 0.72, 1.00 }, commander = "cmdr_king" }, -- этапы после 40-го
}
M.CHAPTER_SIZE = 5
M.MAX_STAGE = 40 -- последний этап кампании

function M.chapter_no(stage_no)
	if stage_no > M.MAX_STAGE then return #M.chapters end
	return math.max(1, math.ceil(stage_no / M.CHAPTER_SIZE))
end

function M.chapter(stage_no) return M.chapters[M.chapter_no(stage_no)] end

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
	},
	[5] = {
		boss = true,
		enemy = {
			trait = "rally",
			commander_hp = 25,
			spells = spells({ "lightning", 2 }, { "aegis", 2 }),
			heroes = {
				{ id = "golem", skin = "orc_guard" },
				{ id = "warrior", skin = "goblin_brute" },
				{ id = "pyromancer", skin = "goblin_shaman" },
				{ id = "archer", skin = "skeleton_archer" },
			},
		},
		bot = "normal",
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
	},
	[10] = {
		boss = true,
		enemy = {
			trait = "necro",
			commander_hp = 28,
			spells = spells({ "lightning", 2 }, { "aegis", 2 }, { "meteor", 1 }),
			heroes = {
				{ id = "golem", skin = "orc_guard" },
				{ id = "archer", skin = "skeleton_archer" },
				{ id = "pyromancer", skin = "goblin_shaman" },
				{ id = "warrior", skin = "goblin_brute" },
			},
		},
		bot = "normal",
	},
}

-- ---------------------------------------------------------------- этапы 11–40
-- C(отряд, уровень героев, HP Командира, заклинания, черта, бот)
-- отряд: "герой:скин ..."; уровень можно уточнить: "golem:orc_guard@4"
local function C(team, lvl, hp, sp, trait, bot)
	local heroes = {}
	for item in team:gmatch("%S+") do
		local id, skin, own = item:match("^([%w_]+):([%w_]+)@?(%d*)$")
		heroes[#heroes + 1] = { id = id, skin = skin, lvl = tonumber(own) or lvl }
	end
	return { enemy = { commander_hp = hp, spells = sp, heroes = heroes, trait = trait }, bot = bot or "normal" }
end
local S = spells

local LATE = {
	-- 11–15 Ледяной перевал
	[11] = C("golem:frost_orc warrior:goblin_brute ice_mage:frost_witch archer:skeleton_archer", 1, 19, S({ "lightning", 2 }, { "aegis", 1 })),
	[12] = C("berserker:frost_orc rogue:goblin_stabber ice_mage:frost_witch priestess:goblin_shaman", 1, 20, S({ "lightning", 2 }, { "aegis", 2 })),
	[13] = C("golem:frost_orc ice_mage:frost_witch ice_mage:frost_witch archer:skeleton_archer", 1, 20, S({ "aegis", 2 }, { "battle_cry", 2 }), "frost"),
	[14] = C("berserker:frost_orc warrior:goblin_brute ice_mage:frost_witch bard:goblin_shaman", 2, 21, S({ "lightning", 2 }, { "aegis", 2 }, { "battle_cry", 1 })),
	[15] = C("golem:frost_orc@3 berserker:frost_orc ice_mage:frost_witch priestess:frost_witch", 2, 25, S({ "lightning", 2 }, { "aegis", 2 }, { "light_of_life", 1 }), "frost"),
	-- 16–20 Огненные шахты
	[16] = C("golem:lava_golem warrior:imp pyromancer:goblin_shaman rogue:imp", 1, 20, S({ "lightning", 2 }, { "battle_cry", 1 })),
	[17] = C("berserker:orc_guard pyromancer:imp pyromancer:goblin_shaman archer:skeleton_archer", 2, 20, S({ "lightning", 2 }, { "meteor", 1 })),
	[18] = C("golem:lava_golem warrior:imp pyromancer:imp alchemist:goblin_shaman", 2, 21, S({ "meteor", 2 }, { "aegis", 2 }), "embers"),
	[19] = C("golem:lava_golem berserker:orc_guard pyromancer:imp bard:goblin_shaman", 2, 22, S({ "lightning", 3 }, { "aegis", 2 }, { "battle_cry", 2 })),
	[20] = C("golem:lava_golem@3 warrior:demon pyromancer:imp pyromancer:imp", 3, 26, S({ "meteor", 3 }, { "lightning", 2 }, { "aegis", 2 }), "embers"),
	-- 21–25 Гнилая топь
	[21] = C("golem:swamp_orc rogue:goblin_stabber rogue:goblin_stabber priestess:swamp_witch", 2, 21, S({ "lightning", 2 }, { "shield_break", 2 })),
	[22] = C("berserker:swamp_orc rogue:goblin_stabber alchemist:swamp_witch archer:skeleton_archer", 3, 22, S({ "shield_break", 2 }, { "aegis", 3 })),
	[23] = C("golem:swamp_orc rogue:goblin_stabber alchemist:swamp_witch priestess:swamp_witch", 3, 22, S({ "lightning", 3 }, { "aegis", 2 }), "venom"),
	[24] = C("paladin:swamp_orc rogue:goblin_stabber pyromancer:goblin_shaman bard:swamp_witch", 3, 23, S({ "lightning", 3 }, { "aegis", 3 }, { "battle_cry", 2 })),
	[25] = C("golem:swamp_orc@4 rogue:goblin_stabber@4 alchemist:swamp_witch priestess:swamp_witch", 3, 28, S({ "shield_break", 1 }, { "lightning", 2 }), "venom"),
	-- 26–30 Баронский замок
	[26] = C("paladin:guard warrior:bandit archer:crossbow priestess:cultist", 3, 23, S({ "aegis", 3 }, { "battle_cry", 2 })),
	[27] = C("paladin:guard bannerman:bandit rogue:bandit archer:crossbow", 3, 23, S({ "lightning", 3 }, { "aegis", 3 }, { "battle_cry", 2 })),
	[28] = C("paladin:guard golem:gargoyle archer:crossbow archer:crossbow", 4, 23, S({ "aegis", 3 }, { "lightning", 3 }), "bulwark"),
	[29] = C("berserker:bandit bannerman:guard warrior:bandit bard:cultist", 4, 24, S({ "lightning", 3 }, { "battle_cry", 3 }, { "aegis", 3 })),
	[30] = C("paladin:guard@5 bannerman:guard@5 warrior:dark_knight archer:crossbow", 4, 29, S({ "aegis", 2 }, { "lightning", 3 }), "bulwark"),
	-- 31–35 Тёмный храм
	[31] = C("golem:gargoyle pyromancer:cultist ice_mage:cultist priestess:cultist", 4, 24, S({ "lightning", 3 }, { "light_of_life", 3 })),
	[32] = C("golem:gargoyle rogue:bandit pyromancer:cultist alchemist:cultist", 4, 25, S({ "meteor", 3 }, { "aegis", 3 })),
	[33] = C("golem:gargoyle paladin:dark_knight pyromancer:cultist priestess:cultist", 5, 24, S({ "lightning", 4 }, { "aegis", 3 }), "regen"),
	[34] = C("berserker:demon warrior:dark_knight pyromancer:cultist archer:skeleton_archer", 5, 25, S({ "lightning", 3 }, { "shield_break", 2 }, { "aegis", 3 })),
	[35] = C("golem:gargoyle@6 paladin:dark_knight pyromancer:cultist priestess:cultist@6", 5, 30, S({ "meteor", 3 }, { "aegis", 4 }, { "light_of_life", 3 }), "regen"),
	-- 36–40 Чёрный трон
	[36] = C("berserker:demon bannerman:dark_knight rogue:bandit archer:crossbow", 5, 26, S({ "lightning", 4 }, { "battle_cry", 3 }, { "aegis", 3 })),
	[37] = C("golem:lava_golem pyromancer:imp pyromancer:demon bard:cultist", 5, 26, S({ "meteor", 3 }, { "aegis", 4 }, { "battle_cry", 3 }), "embers"),
	[38] = C("paladin:dark_knight ice_mage:frost_witch alchemist:cultist priestess:cultist", 6, 26, S({ "lightning", 4 }, { "light_of_life", 4 }), "frost"),
	[39] = C("golem:gargoyle berserker:demon bannerman:dark_knight pyromancer:imp", 6, 27, S({ "lightning", 4 }, { "aegis", 4 }, { "battle_cry", 4 })),
	[40] = C("berserker:demon@7 bannerman:dark_knight warrior:dark_knight pyromancer:demon@7", 6, 34, S({ "meteor", 3 }, { "aegis", 4 }, { "lightning", 4 }), "necro"),
}
for no, st in pairs(LATE) do M.stages[no] = st end

-- Подстройка под долю побед с первой попытки (обычный этап ~85 %, с чертой ~72 %, босс ~50 %):
-- { HP Командира, уровень героев }. Подобрано tools/calibrate.lua, проверяется sim_campaign.
local TUNE = {
	[2] = { 14, 1 },
	[3] = { 19, 2 },
	[4] = { 22, 1 },
	[5] = { 26, 2 },
	[6] = { 25, 4 },
	[7] = { 21, 2 },
	[8] = { 17, 2 },
	[9] = { 21, 1 },
	[10] = { 30, 3 },
	[11] = { 17, 2 },
	[12] = { 23, 3 },
	[13] = { 27, 4 },
	[14] = { 22, 2 },
	[15] = { 28, 4 },
	[16] = { 22, 5 },
	[17] = { 28, 5 },
	[18] = { 22, 1 },
	[19] = { 27, 2 },
	[20] = { 26, 1 },
	[21] = { 20, 2 },
	[22] = { 28, 2 },
	[23] = { 18, 2 },
	[24] = { 25, 4 },
	[25] = { 21, 2 },
	[26] = { 31, 6 },
	[27] = { 26, 5 },
	[28] = { 26, 4 },
	[29] = { 30, 4 },
	[30] = { 39, 5 },
	[31] = { 27, 5 },
	[32] = { 24, 2 },
	[33] = { 29, 4 },
	[34] = { 25, 2 },
	[35] = { 38, 4 },
	[36] = { 28, 4 },
	[37] = { 28, 2 },
	[38] = { 28, 5 },
	[39] = { 29, 2 },
	[40] = { 32, 3 },
}
function M.tune(no, hp, lvl)
	local e = M.stages[no].enemy
	e.commander_hp = hp
	for _, h in ipairs(e.heroes) do h.lvl = lvl end
end
for no, t in pairs(TUNE) do M.tune(no, t[1], t[2]) end

-- ---------------------------------------------------------------- «Бездна»: этапы 41+
local ABYSS = {
	tank = { "golem:lava_golem", "golem:gargoyle", "paladin:dark_knight", "berserker:demon", "golem:frost_orc", "berserker:swamp_orc" },
	other = { "warrior:dark_knight", "warrior:demon", "rogue:bandit", "bannerman:dark_knight", "pyromancer:imp", "pyromancer:cultist",
		"archer:crossbow", "archer:skeleton_archer", "ice_mage:frost_witch", "priestess:cultist", "bard:cultist", "alchemist:swamp_witch" },
	traits = { "regen", "bulwark", "embers", "frost", "rally", "venom", "necro" },
	commanders = { "cmdr_lich", "cmdr_ice", "cmdr_fire", "cmdr_hag", "cmdr_baron", "cmdr_priest", "cmdr_king" },
	spells = { "lightning", "aegis", "battle_cry", "meteor", "light_of_life", "shield_break" },
}

local function abyss_stage(no)
	local r = rng.new(no * 7919)
	local depth = no - M.MAX_STAGE -- 1, 2, 3…
	local boss = no % M.CHAPTER_SIZE == 0
	local lvl = math.min(7, 3 + math.floor(depth / 6))
	local team = { rng.pick(r, ABYSS.tank) }
	local rest = rng.shuffle(r, { unpack(ABYSS.other) })
	for i = 1, 3 do team[#team + 1] = rest[i] end
	local sp_lvl = math.min(5, 2 + math.floor(depth / 8))
	local list = rng.shuffle(r, { unpack(ABYSS.spells) })
	local hp = math.min(60, 22 + math.floor(depth * 0.6)) + (boss and 5 or 0)
	local st = C(table.concat(team, " "), lvl, hp,
		S({ list[1], sp_lvl }, { list[2], sp_lvl }, { list[3], sp_lvl }), rng.pick(r, ABYSS.traits), depth > 10 and "hard" or "normal")
	st.enemy.commander = rng.pick(r, ABYSS.commanders)
	return st
end

-- ---------------------------------------------------------------- доступ
local ready = {}

-- этап по номеру: общие поля дозаполняются здесь, чтобы не повторять их в таблицах
function M.get(no)
	no = math.max(1, math.floor(tonumber(no) or 1))
	if ready[no] then return ready[no] end
	local st = M.stages[no] or abyss_stage(no)
	st.no = no
	st.boss = no % M.CHAPTER_SIZE == 0
	st.gold = economy.stage_gold(no, st.boss)
	st.enemy.commander = st.enemy.commander or M.chapter(no).commander
	ready[no] = st
	return st
end

for no = 1, M.MAX_STAGE do assert(M.stages[no], "нет этапа " .. no); M.get(no) end

return M
