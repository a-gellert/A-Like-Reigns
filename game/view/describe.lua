-- Тексты карт и героев из данных: число берётся из тех же операций, что и в бою,
-- поэтому описание не расходится с действием. Чистый Lua — проверяется tools/test_view.lua.
local i18n = require("game.platform.i18n")
local util = require("game.core.util")
local effects = require("game.core.effects")
local heroes_db = require("game.data.heroes_db")

local M = {}

local function key_for(op)
	local to = op.to or "target"
	if op.op == "damage" then
		if op.below_pct then return "fx_damage_alt" end
		if to == "all_enemy_heroes" then return "fx_damage_heroes" end
		if to == "all_enemies" then return "fx_damage_all" end
		if to == "random_enemy" then return "fx_damage_random" end
		return "fx_damage"
	elseif op.op == "shield" then
		if to == "self" then return "fx_shield_self" end
		if to == "all_allies" then return "fx_shield_allies" end
		return "fx_shield"
	elseif op.op == "heal" then
		if to == "all_allies_and_commander" then return "fx_heal_all" end
		return "fx_heal"
	end
	return "fx_" .. op.op
end

-- def — карта из core/cards, lvl — уровень заклинания, plus — прибавка уровня героя.
-- value (если есть) — итоговое число главной операции в бою, с аурами и Яростью.
function M.card(def, lvl, plus, value)
	local primary = effects.primary_op(def.ops)
	local parts = {}
	for _, op in ipairs(def.ops) do
		local n = util.level_value(op.amount, lvl or 1) or 0
		local extra = 0
		if op == primary then
			extra = plus or 0
			if value then extra = value - n end
		end
		if not op.amount or n ~= 0 then
			parts[#parts + 1] = i18n.t(key_for(op), {
				n = math.abs(n + extra),
				m = op.alt_amount and op.alt_amount + extra or op.turns,
			})
		end
	end
	return table.concat(parts, ". ")
end

function M.card_name(id) return i18n.t("card_" .. id) end
function M.hero_name(id) return i18n.t("hero_" .. id) end

-- умение героя; у кого его нет — пояснение роли (для танка) или пусто
function M.hero_text(id)
	local h = heroes_db.heroes[id]
	if h.passive then return i18n.t("passive_" .. id) end
	if h.role == "tank" then return i18n.t("role_tank_text") end
	return ""
end

-- "1:05:09" или "4:09" до события
function M.time_left(sec)
	sec = math.max(0, math.floor(sec or 0))
	local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
	if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
	return string.format("%d:%02d", m, s)
end

return M
