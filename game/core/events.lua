-- Справочник событий, которые ядро отдаёт визуалу (fx_player проигрывает их по порядку).
-- Каждое событие: { e = <тип>, n = <порядковый номер в пачке>, ...поля }.

return {
	TURN      = "TURN",      -- side, turn, fury
	ENERGY    = "ENERGY",    -- side, energy
	DRAW      = "DRAW",      -- side, card_uid
	SHUFFLE   = "SHUFFLE",   -- side, count (сброс замешан в колоду)
	MULLIGAN  = "MULLIGAN",  -- side, card_uids, energy
	PLAY      = "PLAY",      -- side, card_uid, def, owner (ref), target (ref|nil), energy
	DAMAGE    = "DAMAGE",    -- target, amount, absorbed, hp, shield, kind ("card"|"poison"|"self"|"effect")
	HEAL      = "HEAL",      -- target, amount, hp
	SHIELD    = "SHIELD",    -- target, amount (<0 — снят), shield
	STATUS    = "STATUS",    -- target, status ("poison"|"atk_mod"|"strike_bonus"), value, turns
	SIDE_BUFF = "SIDE_BUFF", -- side, buff ("turn_bonus"|"next_card_bonus"), value
	PASSIVE   = "PASSIVE",   -- target, hero, trigger (подсветить героя, чья пассивка сработала)
	DEATH     = "DEATH",     -- target
	BURN      = "BURN",      -- side, card_uid, zone ("hand"|"deck"|"discard"|"play")
	WIN       = "WIN",       -- side
}
