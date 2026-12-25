-- Задания дня, большой сундук за все три и подарок дня.
local app_state = require("game.app_state")
local E = require("game.data.economy")
local economy = require("game.meta.economy")
local portal = require("game.platform.portal")
local audio = require("game.platform.audio")
local describe = require("game.view.describe")
local i18n = require("game.platform.i18n")
local W = require("game.view.widgets")

local M = {}
local C = W.C
local V4 = vmath.vector4

local QUEST_ICON = { win = "ic_trophy", play_cards = "ic_cards", kill_heroes = "skull", deal_damage = "ic_sword",
	cast_spells = "ic_energy", stars = "ic_star", upgrade = "ic_up", open_chest = "ic_gift" }

local function calendar(self, root, cx, y, w, h)
	local p = app_state.progress
	local ready = economy.calendar_ready(p, app_state.now())
	local idx = economy.calendar_index(p)
	-- сегодняшний уже взят: подсвечен следующий, а взятые остаются с галочкой до конца круга
	W.slice(root, "panel_dark", cx, y, w, h)
	W.text(root, cx, y + h / 2 - 34, i18n.t("calendar"), 30, { w = w - 60, color = C.gold })
	local n = #E.CALENDAR
	local gap = 8
	local cw = math.min(120, (w - 36 - gap * (n - 1)) / n)
	local ch = 128
	local cy = y + h / 2 - 64 - ch / 2
	for i, item in ipairs(E.CALENDAR) do
		local x = cx + (i - (n + 1) / 2) * (cw + gap)
		local now = ready and i == idx
		local g = W.group(root, x, cy)
		if now then W.sprite(g, "ui", "fx_halo", 0, 0, cw * 1.4, ch * 1.3, V4(1, 0.8, 0.3, 1)) end
		W.slice(g, now and "panel_light" or "panel_inset", 0, 0, cw, ch)
		local tint = i < idx and V4(1, 1, 1, 0.4) or C.white
		W.text(g, 0, ch / 2 - 22, i18n.t("day_n", { n = i }), 18, { w = cw - 14, color = now and C.ink or C.soft, outline = not now and C.line or false })
		local s = math.min(62, cw - 20)
		W.icon(g, item.chest and "chest_" .. item.chest or item.cards and "ic_cards" or "ic_coins", 0, 2, s, tint)
		local num = item.gold or item.cards
		if num then W.text(g, 0, -ch / 2 + 22, num, 22, { w = cw - 12, color = now and C.ink or C.cream, outline = not now and C.line or false }) end
		if i < idx then W.icon(g, "ic_check", 0, 0, 44) end
	end
	local by = y - h / 2 + 50
	if ready then
		W.button(self.ui, "calendar", root, cx, by, 260, 74, "green", { label = i18n.t("claim"), pulse = true,
			on = function()
				local loot = economy.claim_calendar(p, app_state.now())
				if not loot then return end
				app_state.persist(true)
				portal.event("calendar_claim", { day = idx })
				self.open_loot(loot, "calendar")
			end })
	else
		W.text(root, cx, by + 6, i18n.t("come_tomorrow") .. ". " .. i18n.t("calendar_text"), 21, { w = w - 50, color = C.soft })
	end
end

local function quest_row(self, root, i, q, cx, y, w, h)
	local p = app_state.progress
	local def = economy.quest_def(q.q)
	local g = W.group(root, cx, y)
	W.slice(g, "panel_dark", 0, 0, w, h, q.done and V4(0.8, 0.8, 0.8, 0.8) or C.white)
	W.icon(g, QUEST_ICON[q.q] or "ic_quest", -w / 2 + 58, 0, 66)
	local bw = 170
	local tx = -w / 2 + 104
	local tw = w - 104 - bw - 40
	W.text(g, tx, h * 0.18, i18n.t("quest_" .. q.q, { n = def.goal }), 25, { align = "left", w = tw, color = C.cream })
	W.bar(g, tx + tw / 2, -h * 0.20, tw, 28, q.have / def.goal, q.have >= def.goal and C.green or C.blue)
	W.text(g, tx + tw / 2, -h * 0.20 + 1, q.have .. "/" .. def.goal, 19)
	local bx = w / 2 - bw / 2 - 18
	if q.done then
		W.icon(g, "ic_check", bx, 0, 60)
	elseif q.have >= def.goal then
		W.button(self.ui, "quest_" .. i, g, bx, 0, bw, 78, "green", { label = "+" .. def.gold, icon = "ic_coin", px = 30, pulse = true, sound = "quest",
			on = function(b)
				local x, by = W.center(b.node)
				if economy.claim_quest(p, i) then
					app_state.persist(true)
					portal.event("quest_claim", { quest = q.q })
					audio.play("coin")
					self.fly_coins(x, by, 8)
					self.refresh_bar(true)
					self.redraw()
				end
			end })
	else
		W.icon_text(g, "ic_coins", bx, 0, "+" .. def.gold, 28, { color = C.gold })
	end
end

function M.build(self, root, A)
	local L = self.L
	local p = app_state.progress
	local quests = (p.daily and p.daily.quests) or {}
	local cx, w = (A.x0 + A.x1) / 2, A.w - 28
	local qx, qw, qy = cx, w, nil
	if L.landscape then
		w = (A.w - 42) / 2
		calendar(self, root, A.x0 + 14 + w / 2, A.y1 - 14 - 160, w, 320)
		qx, qw, qy = A.x1 - 14 - w / 2, w, A.y1 - 14
	else
		calendar(self, root, cx, A.y1 - 10 - 145, w, 290)
		qy = A.y1 - 10 - 290 - 14
	end
	W.text(root, qx - qw / 2 + 14, qy - 28, i18n.t("quests_today"), 30, { align = "left", w = qw * 0.5, color = C.gold })
	self.day_label = W.text(root, qx + qw / 2 - 14, qy - 28, "", 21, { align = "right", w = qw * 0.44, color = C.soft })
	local h = math.min(168, (qy - 60 - A.y0 - 20) / 4 - 12)
	local y = qy - 60 - h / 2
	for i, q in ipairs(quests) do
		quest_row(self, root, i, q, qx, y, qw, h)
		y = y - h - 12
	end
	-- сундук за все три
	local done = 0
	for _, q in ipairs(quests) do if q.done then done = done + 1 end end
	local ready = economy.quest_bonus_ready(p)
	local g = W.group(root, qx, y)
	W.slice(g, "panel_dark", 0, 0, qw, h)
	W.sprite(g, "ui", "chest_big", -qw / 2 + 66, 0, 98, 92)
	W.text(g, -qw / 2 + 126, 0, i18n.t("quest_bonus"), 25, { align = "left", w = qw - 126 - 210, color = C.cream })
	if p.daily and p.daily.bonus then
		W.icon(g, "ic_check", qw / 2 - 103, 0, 60)
	elseif ready then
		W.button(self.ui, "quest_bonus", g, qw / 2 - 103, 0, 170, 78, "gold", { label = i18n.t("open"), px = 28, pulse = true,
			on = function()
				local loot = economy.claim_quest_bonus(p)
				if not loot then return end
				app_state.persist(true)
				portal.event("quest_bonus", {})
				self.open_loot(loot)
			end })
	else
		W.text(g, qw / 2 - 103, 0, done .. "/" .. #quests, 34, { color = C.gold })
	end
	M.update(self)
end

function M.update(self)
	if self.day_label then
		W.set_text(self.day_label, i18n.t("new_day_in", { t = describe.time_left(economy.seconds_to_new_day(app_state.now())) }))
	end
end

return M
