-- Плитка героя: портрет, имя, роль, уровень. Одна на выбор отряда, «Героев», лавку и сундук.
local heroes_db = require("game.data.heroes_db")
local describe = require("game.view.describe")
local economy = require("game.meta.economy")
local app_state = require("game.app_state")
local W = require("game.view.widgets")
local i18n = require("game.platform.i18n")

local M = {}
local C = W.C
local V4 = vmath.vector4

-- opts: lvl, bar (показать карты до уровня), plus (сколько карт пришло), locked (номер этапа), root, no_name
function M.build(parent, id, x, y, w, h, opts)
	opts = opts or {}
	local def = heroes_db.heroes[id]
	local g = opts.root or W.group(parent, x, y)
	local t = { root = g, id = id, x = x, y = y, w = w, h = h }
	t.halo = W.sprite(g, "ui", "fx_halo", 0, 0, w * 1.36, h * 1.30, C.clear)
	t.panel = W.slice(g, "panel_dark", 0, 0, w, h)
	local foot = opts.no_name and 0 or (opts.bar and 58 or 32)
	local ps = math.min(w - 16, h - 20 - foot)
	local py = h / 2 - 9 - ps / 2
	t.portrait = W.sprite(g, "heroes", id, 0, py, ps, ps, opts.locked and V4(0.22, 0.20, 0.30, 1) or C.white)
	t.portrait_y, t.portrait_size = py, ps
	if not opts.no_name then
		t.name = W.text(g, 0, -h / 2 + foot - 6, describe.hero_name(id), 21, { w = w - 20, color = opts.locked and C.grey or C.cream })
	end
	W.icon(g, "badge_round", -w / 2 + 20, h / 2 - 20, 40)
	W.icon(g, "role_" .. def.role, -w / 2 + 20, h / 2 - 20, 27)
	if opts.locked then
		W.icon(g, "ic_lock", 0, py + 14, 48)
		W.text(g, 0, py - 30, i18n.t("stage", { n = opts.locked + 1 }), 20, { w = w - 24, color = C.gold })
	elseif opts.lvl then
		t.lvl = W.text(g, w / 2 - 18, h / 2 - 27, i18n.t("level", { n = opts.lvl }), 21, { align = "right", color = C.gold })
	end
	if opts.bar and not opts.locked then
		local info = economy.hero_upgrade_info(app_state.progress, id)
		t.info = info
		local by = -h / 2 + 21
		if info.max then
			W.text(g, 0, by, i18n.t("max"), 19, { color = C.gold })
		else
			t.bar = W.bar(g, 0, by, w - 24, 26, info.cards / info.need, info.cards >= info.need and C.green or C.blue)
			t.count = W.text(g, 0, by + 1, info.cards .. "/" .. info.need, 18)
		end
	end
	if opts.plus then
		t.plus = W.text(g, w / 2 - 14, py - ps / 2 + 20, "+" .. opts.plus, 34, { align = "right", color = C.green })
	end
	return t
end

return M
