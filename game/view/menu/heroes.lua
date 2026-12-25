-- Герои: сетка с уровнями и картами; отдельно — Командир и заклинания.
local app_state = require("game.app_state")
local heroes_db = require("game.data.heroes_db")
local spells_db = require("game.data.spells_db")
local growth = require("game.data.growth")
local E = require("game.data.economy")
local T = require("game.data.tuning")
local economy = require("game.meta.economy")
local cards = require("game.core.cards")
local card_face = require("game.view.card_face")
local hero_tile = require("game.view.hero_tile")
local inspect_view = require("game.view.inspect_view")
local describe = require("game.view.describe")
local audio = require("game.platform.audio")
local haptics = require("game.platform.haptics")
local portal = require("game.platform.portal")
local i18n = require("game.platform.i18n")
local W = require("game.view.widgets")

local M = {}
local C = W.C
local V3, V4 = vmath.vector3, vmath.vector4

-- вспышка «уровень вырос»
local function celebrate(self, x, y)
	audio.play("levelup")
	haptics.buzz("big")
	local ring = W.icon(self.root, "fx_ring", x, y, 160, C.gold)
	gui.animate(ring, "scale", V3(3, 3, 1), gui.EASING_OUTQUAD, 0.5)
	gui.animate(ring, "color.w", 0, gui.EASING_INQUAD, 0.5, 0, function(_, n) gui.delete_node(n) end)
	for i = 1, 12 do
		local a = i / 12 * math.pi * 2
		local s = W.icon(self.root, "fx_spark", x, y, 40, C.gold)
		gui.animate(s, "position", V3(x + math.cos(a) * 190, y + math.sin(a) * 190, 0), gui.EASING_OUTQUAD, 0.55)
		gui.animate(s, "color.w", 0, gui.EASING_INQUAD, 0.55, 0, function(_, n) gui.delete_node(n) end)
	end
end

local function lacks(self, info)
	if info.reason == "cards" then return i18n.t("need_cards", { n = info.need - info.cards }) end
	return i18n.t("need_gold", { n = W.num(info.gold - app_state.progress.gold) })
end

local function upgrade_button(self, id, parent, x, y, w, info, on)
	return W.button(self.ui, id, parent, x, y, w, 88, "green", {
		price = info.gold, sub = i18n.t("upgrade"), px = 34, enabled = info.ok == true, pulse = info.ok, sound = "upgrade", on = on,
		on_disabled = function() W.toast(self.ui, self.root, self.L, lacks(self, info)) end,
	})
end

-- ---------------------------------------------------------------- окно героя
local function open_hero(self, id, still)
	local p = app_state.progress
	local unlocked = economy.is_unlocked(p, id)
	local info = economy.hero_upgrade_info(p, id)
	local def = heroes_db.heroes[id]
	local w, h = 600, 760
	local m = W.modal(self.ui, self.root, self.L, w, h, { bare = true, still = still, on_close = function() self.modal = nil; self.redraw() end })
	self.modal = m
	local top = W.group(m.win, 0, h / 2 - 260)
	inspect_view.hero_panel(top, { id = id, lvl = info.lvl, hp = def.hp + growth.at(info.lvl).hp, side = "A" }, w)

	local by = -h / 2 + 112
	W.slice(m.win, "panel_dark", 0, by, w, 224)
	if not unlocked then
		W.icon(m.win, "ic_lock", 0, by + 36, 74)
		W.text(m.win, 0, by - 44, i18n.t("hero_locked", { n = def.unlock_stage }), 26, { w = w - 60, color = C.gold })
	elseif info.max then
		W.icon(m.win, "ic_crown", 0, by + 34, 84)
		W.text(m.win, 0, by - 46, i18n.t("max"), 32, { color = C.gold })
	else
		-- что даст следующий уровень
		local step, lines = growth.STEPS[info.lvl + 1], {}
		if step.hp then lines[#lines + 1] = i18n.t("grow_hp", { n = step.hp }) end
		if step.c1 then lines[#lines + 1] = i18n.t("grow_card", { name = describe.card_name(def.cards[1].id), n = step.c1 }) end
		if step.c2 then lines[#lines + 1] = i18n.t("grow_card", { name = describe.card_name(def.cards[2].id), n = step.c2 }) end
		W.text(m.win, -w / 2 + 28, by + 76, i18n.t("next_level") .. ":", 22, { align = "left", w = w * 0.40, color = C.soft })
		W.text(m.win, w / 2 - 28, by + 76, table.concat(lines, ", "), 24, { align = "right", w = w * 0.54, color = C.green })
		W.icon(m.win, "ic_cards", -w / 2 + 50, by + 26, 44)
		W.bar(m.win, 26, by + 26, w - 120, 34, info.cards / info.need, info.cards >= info.need and C.green or C.blue)
		W.text(m.win, 26, by + 28, info.cards .. "/" .. info.need, 22)
		upgrade_button(self, "upgrade", m.win, 0, by - 48, w - 60, info, function()
			local ok, lvl = economy.upgrade_hero(p, id)
			if not ok then return end
			app_state.persist()
			portal.event("hero_upgrade", { hero = id, level = lvl })
			m.closed = true
			W.pop_layer(self.ui)
			gui.delete_node(m.root)
			self.refresh_bar()
			open_hero(self, id, true)
			celebrate(self, self.L.vw / 2, self.L.vh / 2 + 200)
		end)
	end
end

local function grid(self, root, A, y1)
	local p = app_state.progress
	-- столько столбцов, чтобы плитки вышли крупнее: на вытянутом телефоне — три, обычно — четыре
	local gap, cols, rows, w, h = 14, nil, nil, 0, 0
	for _, c in ipairs(self.L.landscape and { 6 } or { 4, 3 }) do
		local r = math.ceil(#heroes_db.order / c)
		local cw = math.min(240, (A.w - 28 - (c - 1) * gap) / c)
		local ch = math.min(cw * 1.40, (y1 - A.y0 - 10 - (r - 1) * gap) / r)
		if math.min(cw, ch / 1.25) > math.min(w, h / 1.25) then cols, rows, w, h = c, r, cw, ch end
	end
	w = math.min(w, h / 1.15)
	local cx = (A.x0 + A.x1) / 2
	local used = rows * h + (rows - 1) * gap
	local y0 = y1 - (y1 - A.y0 - used) * 0.35
	for i, id in ipairs(heroes_db.order) do
		local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
		local x = cx + (col - (cols - 1) / 2) * (w + gap)
		local y = y0 - h / 2 - row * (h + gap)
		local open = economy.is_unlocked(p, id)
		local t = hero_tile.build(root, id, x, y, w, h, { lvl = economy.hero(p, id).lvl, bar = true, locked = not open and heroes_db.heroes[id].unlock_stage or nil })
		if t.info and t.info.ok then
			local b = W.icon(t.root, "ic_up", w / 2 - 22, -h / 2 + 62, 50)
			gui.animate(b, "position.y", -h / 2 + 72, gui.EASING_INOUTSINE, 0.7, 0, nil, gui.PLAYBACK_LOOP_PINGPONG)
		end
		W.hot(self.ui, "hero_" .. id, t.panel, function() open_hero(self, id) end, { holder = t.root, sound = "pick" })
	end
end

-- ---------------------------------------------------------------- Командир и заклинания
local function open_spell(self, id, still)
	local p = app_state.progress
	local lvl = p.spells[id]
	local def = cards.get(id)
	local w, h = 460, lvl and 700 or 640
	local m = W.modal(self.ui, self.root, self.L, w, h, { still = still, on_close = function() self.modal = nil; self.redraw() end })
	self.modal = m
	local ch = 440
	local g = W.group(m.win, 0, h / 2 - 48 - ch / 2)
	card_face.build(g, def, ch / 1.4, ch, { root = g, value = card_face.base_value(def, lvl or 1), lvl = lvl or 1, desc = describe.card(def, lvl or 1) })
	local y = h / 2 - ch - 92
	if not lvl then
		W.icon_text(m.win, "ic_lock", 0, y, i18n.t("hero_locked", { n = spells_db.spells[id].unlock_stage }), 24, { w = w - 50, color = C.gold })
		return
	end
	local info = economy.spell_upgrade_info(p, id)
	W.text(m.win, 0, y, i18n.t("level", { n = lvl }) .. (info.max and ". " .. i18n.t("max") or ""), 28, { color = C.gold })
	if not info.max then
		W.text(m.win, 0, y - 36, i18n.t("next_level") .. ": " .. describe.card(def, lvl + 1), 20, { w = w - 50, color = C.green })
		upgrade_button(self, "upgrade", m.win, 0, -h / 2 + 66, w - 60, info, function()
			local ok, new = economy.upgrade_spell(p, id)
			if not ok then return end
			app_state.persist()
			portal.event("spell_upgrade", { spell = id, level = new })
			m.closed = true
			W.pop_layer(self.ui)
			gui.delete_node(m.root)
			self.refresh_bar()
			open_spell(self, id, true)
			celebrate(self, self.L.vw / 2, self.L.vh / 2 + 80)
		end)
	end
end

local function commander(self, root, x, y, w)
	local p = app_state.progress
	local h = 150
	local info = economy.commander_info(p)
	W.slice(root, "panel_dark", x, y, w, h)
	W.sprite(root, "heroes", "cmdr_player", x - w / 2 + 80, y, 122, 122)
	local tx = x - w / 2 + 154
	local bw = info.max and 0 or 190
	local tw = w - 154 - bw - 34
	W.text(root, tx, y + 42, i18n.t("commander") .. ", " .. i18n.t("level", { n = info.lvl }), 28, { align = "left", w = tw, color = C.gold })
	local hp = economy.commander_hp(p, T.commander_hp)
	W.icon_text(root, "heart_green", tx, y + 4, info.max and hp or hp .. " +" .. E.CMD_HP, 28, { align = "left" })
	W.text(root, tx + tw / 2, y - 42, i18n.t("commander_text"), 18, { w = tw, h = 46, wrap = true, color = C.soft, outline = false })
	if not info.max then
		upgrade_button(self, "cmd_up", root, x + w / 2 - bw / 2 - 18, y, bw, info, function()
			local ok, lvl = economy.upgrade_commander(p)
			if not ok then return end
			app_state.persist()
			portal.event("commander_upgrade", { level = lvl })
			self.refresh_bar()
			self.redraw()
			celebrate(self, x - w / 2 + 80, y)
		end)
	end
end

local function slots(self, root, x, y, w)
	local p = app_state.progress
	local size = 118
	for i = 1, 3 do
		local id = p.slots[i]
		local sx = x + (i - 2) * (size + 28)
		local g = W.group(root, sx, y)
		if self.slot == i then W.sprite(g, "ui", "fx_halo", 0, 0, size * 1.5, size * 1.5, V4(1, 0.8, 0.3, 1)) end
		local node = W.slice(g, "panel_light", 0, 0, size, size)
		W.sprite(g, "cards", "art_" .. id, 0, 0, size - 22, size - 22)
		W.icon(g, "badge_round", size / 2 - 14, -size / 2 + 14, 42)
		W.text(g, size / 2 - 14, -size / 2 + 15, p.spells[id], 24, { color = C.gold })
		W.hot(self.ui, "slot_" .. i, node, function()
			self.slot = self.slot ~= i and i or nil
			self.redraw()
		end, { holder = g, sound = "pick" })
	end
end

local function spell_grid(self, root, cx, y1, y0, w)
	local p = app_state.progress
	local gap = 14
	local cw = math.min((w - 3 * gap) / 4, ((y1 - y0 - gap) / 2) / 1.4)
	local ch = cw * 1.4
	for i, id in ipairs(spells_db.order) do
		local row = i <= 4 and 0 or 1
		local n = row == 0 and 4 or #spells_db.order - 4
		local col = row == 0 and i - 1 or i - 5
		local x = cx + (col - (n - 1) / 2) * (cw + gap)
		local y = y1 - ch / 2 - row * (ch + gap)
		local g = W.group(root, x, y)
		local lvl = p.spells[id]
		local def = cards.get(id)
		local face = card_face.build(g, def, cw, ch, { root = g, value = card_face.base_value(def, lvl or 1), lvl = lvl or 1, desc = describe.card(def, lvl or 1) })
		local used = false
		for _, s in ipairs(p.slots) do if s == id then used = true end end
		if not lvl then
			W.sprite(g, "ui", "fx_foil", 0, 0, cw, ch, V4(0.05, 0.03, 0.09, 0.72))
			W.icon(g, "ic_lock", 0, 20, 60)
			W.text(g, 0, -34, i18n.t("stage", { n = spells_db.spells[id].unlock_stage + 1 }), 22, { w = cw - 20, color = C.gold })
		elseif used then
			W.icon(g, "ic_check", cw / 2 - 20, ch / 2 - 20, 44)
		elseif economy.spell_upgrade_info(p, id).ok then
			W.icon(g, "ic_up", cw / 2 - 20, ch / 2 - 20, 40)
		end
		W.hot(self.ui, "spell_" .. id, face.frame, function()
			if self.slot and lvl then
				economy.equip_spell(p, self.slot, id)
				self.slot = nil
				app_state.persist()
				audio.play("place")
				self.redraw()
			else
				open_spell(self, id)
			end
		end, { holder = g, sound = "pick" })
	end
end

function M.build(self, root, A)
	local L = self.L
	local cx = (A.x0 + A.x1) / 2
	local sub = self.heroes_sub or "heroes"
	W.segments(self.ui, root, cx, A.y1 - 44, math.min(A.w - 24, 700), 78, {
		{ id = "heroes", label = i18n.t("tab_heroes"), icon = "ic_heroes", badge = economy.upgrades_ready(app_state.progress) },
		{ id = "spells", label = i18n.t("spells"), icon = "ic_cards" },
	}, sub, function(id) self.heroes_sub = id; self.slot = nil; self.redraw() end)
	local y1 = A.y1 - 98
	if sub == "heroes" then grid(self, root, A, y1); return end
	if L.landscape then
		local w = math.min(640, A.w * 0.44)
		local x = A.x0 + 14 + w / 2
		commander(self, root, x, y1 - 80, w)
		W.text(root, x, y1 - 210, i18n.t("spells_text"), 22, { w = w - 20, h = 60, wrap = true, color = C.cream })
		slots(self, root, x, y1 - 320, w)
		local gx0 = A.x0 + w + 40
		spell_grid(self, root, (gx0 + A.x1 - 14) / 2, y1, A.y0 + 14, A.x1 - 14 - gx0)
	else
		commander(self, root, cx, y1 - 78, A.w - 24)
		W.text(root, cx, y1 - 194, i18n.t("spells_text"), 21, { w = A.w - 60, h = 56, wrap = true, color = C.cream })
		slots(self, root, cx, y1 - 300, A.w)
		spell_grid(self, root, cx, y1 - 386, A.y0 + 10, A.w - 28)
	end
end

return M
