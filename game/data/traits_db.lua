-- Черты вражеских Командиров: одна операция по событию. Игроку черта показана до боя.
-- trigger: "on_turn_end" (конец хода владельца) | "on_ally_death" (погиб герой владельца)
local M = {}

M.traits = {
	regen = { icon = "ic_heart", trigger = "on_turn_end", ops = { { op = "heal", amount = 2, to = "self" } } },
	bulwark = { icon = "ic_shield", trigger = "on_turn_end", ops = { { op = "shield", amount = 2, to = "self" } } },
	embers = { icon = "ic_fire", trigger = "on_turn_end", ops = { { op = "damage", amount = 1, to = "random_enemy" } } },
	frost = { icon = "ic_ice", trigger = "on_turn_end", ops = { { op = "atk_mod", amount = -1, turns = 1, to = "random_enemy" } } },
	rally = { icon = "ic_fist", trigger = "on_turn_end", ops = { { op = "strike_bonus", amount = 1, to = "random_other_ally" } } },
	venom = { icon = "ic_poison", trigger = "on_turn_end", ops = { { op = "poison", amount = 1, turns = 1, to = "random_enemy" } } },
	necro = { icon = "skull", trigger = "on_ally_death", ops = { { op = "heal", amount = 4, to = "self" } } },
}

return M
