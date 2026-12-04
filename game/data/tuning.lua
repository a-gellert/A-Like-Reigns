-- Числовые правила боя. Логика читает только отсюда, хардкода в core/ нет.
return {
	energy = 4,                 -- ⚡ в начале каждого хода, не копится
	start_hand = 4,
	draw_per_turn = 2,
	draw_if_empty = 3,          -- рука пуста в начале хода
	hand_max = 5,               -- лишний добор не берётся, карта остаётся в колоде
	skip_first_draw = true,     -- в свой первый ход сторона не добирает (уже есть 4 карты)

	commander_hp = 20,
	second_player_shield = 5,   -- бонус ходящему вторым

	fury_start_turn = 6,        -- turn считается по ходам обеих сторон (1, 2, 3 ...)
	fury_step = 1,              -- +1 урона за каждый ход начиная с fury_start_turn

	mulligan_cost = 1,
	mulligan_max = 3,

	golden_hp = 2,              -- rewarded «Золотой герой»
	golden_dmg = 1,

	armor_min_damage = 1,       -- броня (Голем) не опускает урон ниже 1
}
