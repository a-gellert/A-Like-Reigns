-- Поход: карта главы из пяти этапов, выбранный этап и кнопка боя.
-- Пройденный этап можно повторить: золота меньше, но можно добрать звёзды.
local app_state = require("game.app_state")
local stages_db = require("game.data.stages_db")
local traits_db = require("game.data.traits_db")
local campaign = require("game.meta.campaign")
local economy = require("game.meta.economy")
local E = require("game.data.economy")
local i18n = require("game.platform.i18n")
local motion = require("game.view.motion")
local W = require("game.view.widgets")

local M = {}
local C = W.C
local V3, V4 = vmath.vector3, vmath.vector4

-- путь: доли от размера карты, последний узел — босс
local PATH = {
	portrait = { { -0.31, -0.32 }, { 0.01, -0.25 }, { 0.32, -0.12 }, { 0.12, 0.12 }, { -0.23, 0.19 } },
	landscape = { { -0.37, -0.20 }, { -0.19, 0.12 }, { 0.02, -0.16 }, { 0.16, 0.16 }, { 0.34, 0.02 } },
}

local function page_of(no) return math.ceil(no / stages_db.CHAPTER_SIZE) end

local function draw_map(self, root, x, y, w, h, L)
	local p = app_state.progress
	local page = self.home_page
	local first = (page - 1) * stages_db.CHAPTER_SIZE
	W.slice(root, "parchment", x, y, w, h)
	local path = PATH[L.orientation]
	local pts = {}
	for i, k in ipairs(path) do pts[i] = { x = x + k[1] * w, y = y + k[2] * h } end
	-- пунктир: пройденная часть красная, дальше — бледная
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local d = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
		local n = math.floor(d / 24)
		local done = first + i < p.stage
		for k = 1, n - 1 do
			local t = k / n
			local bow = math.sin(t * math.pi) * 14 * (i % 2 == 0 and 1 or -1)
			W.icon(root, "fx_dot", a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t + bow, 15,
				done and V4(0.72, 0.20, 0.12, 0.9) or V4(0.42, 0.30, 0.18, 0.40))
		end
	end
	for i, pt in ipairs(pts) do
		local no = first + i
		local stage = stages_db.get(no)
		local done, current, locked = no < p.stage, no == p.stage, no > p.stage
		local size = stage.boss and 146 or 104
		local g = W.group(root, pt.x, pt.y)
		if current then
			local glow = W.icon(g, "fx_glow", 0, 0, size * 2.1, V4(1, 0.75, 0.25, 0.9))
			if not motion.reduced then
				gui.animate(glow, "scale", V3(1.18, 1.18, 1), gui.EASING_INOUTSINE, 1.4, 0, nil, gui.PLAYBACK_LOOP_PINGPONG)
			end
		end
		if no == self.home_stage then W.icon(g, "fx_ring", 0, 0, size * 1.34, V4(0.75, 0.15, 0.08, 1)) end
		local node
		if stage.boss then
			-- босса видно в лицо
			node = W.icon(g, "badge_round", 0, 0, size)
			W.sprite(g, "heroes", stage.enemy.commander, 0, 0, size * 0.66, size * 0.66, locked and V4(0.30, 0.26, 0.34, 1) or C.white)
			W.icon(g, "portrait_ring", 0, 0, size * 1.04)
			W.icon(g, done and "node_boss_done" or "node_boss", size * 0.36, -size * 0.32, size * 0.44)
		else
			node = W.icon(g, done and "node_done" or current and "node_current" or "node_locked", 0, 0, size)
		end
		if locked then
			W.text(g, 0, -size * 0.62, no, 26, { color = C.ink, outline = false })
		else
			W.text(g, 0, size * (no == self.home_stage and 0.76 or 0.62), no, 30, { color = C.ink, outline = false })
			local got = campaign.stars(p, no)
			for s = 1, 3 do W.icon(g, s <= got and "star_on" or "star_off", (s - 2) * 30, -size * 0.60 - (s == 2 and 5 or 0), 34) end
		end
		W.hot(self.ui, "node_" .. i, node, function()
			if locked then
				W.toast(self.ui, self.root, self.L, i18n.t("stage_locked", { n = p.stage }))
			else
				self.home_stage = no
				self.redraw()
			end
		end, { holder = g, sound = locked and "deny" or "pick" })
	end
end

local function draw_stage(self, root, x, y, w, h)
	local p = app_state.progress
	local no = self.home_stage
	local stage = stages_db.get(no)
	local foe = campaign.enemy_for(p, no)
	W.slice(root, "panel_dark", x, y, w, h)
	local top, left = y + h / 2, x - w / 2
	-- враг
	W.sprite(root, "heroes", stage.enemy.commander, left + 80, top - 82, 118, 118)
	local tx, tw = left + 152, w - 172
	W.text(root, tx, top - 40, i18n.t(stage.boss and "boss" or "stage", { n = no }) .. (stage.boss and " " .. no or ""), 34,
		{ align = "left", w = tw * 0.55, color = stage.boss and C.red or C.gold })
	W.icon_text(root, "heart_red", left + w - 24, top - 40, foe.commander_hp, 30, { align = "right" })
	local trait = stage.enemy.trait
	if trait then
		W.icon(root, traits_db.traits[trait].icon, tx + 15, top - 84, 32)
		W.text(root, tx + 38 + (tw - 38) / 2, top - 88, i18n.t("trait_" .. trait) .. ". " .. i18n.t("trait_" .. trait .. "_text"), 19,
			{ w = tw - 40, h = 50, wrap = true, color = C.cream, outline = false })
	end
	-- его герои и награда
	local tile = w < 500 and 50 or 60
	local hy = top - 158
	for i, e in ipairs(foe.heroes) do
		local hx = left + (w < 500 and 46 or 52) + (i - 1) * (tile + (w < 500 and 8 or 12))
		W.icon(root, "badge_round", hx, hy, tile + 8)
		W.sprite(root, "heroes", e.skin or e.id, hx, hy, tile - 8, tile - 8)
		W.icon(root, "portrait_ring", hx, hy, tile + 10)
	end
	local first = no >= p.stage
	local gold = first and stage.gold or math.floor(stage.gold * E.REPLAY)
	local rx = left + w - 24
	W.text(root, rx, hy + 22, i18n.t("stage_reward"), 19, { align = "right", w = w * 0.4, color = C.soft })
	local _, _, gw = W.icon_text(root, "ic_coins", rx, hy - 10, "+" .. gold, 30, { align = "right", color = C.gold })
	if first and no >= 2 then W.icon(root, stage.boss and "chest_big" or "chest_common", rx - gw - 36, hy - 8, 58) end
	if not first then
		W.text(root, x, y - h / 2 + 28, i18n.t("replay_note"), 18, { w = w - 40, color = C.soft, outline = false })
	end
end

function M.build(self, root, A)
	local L = self.L
	local p = app_state.progress
	self.home_stage = self.home_stage or p.stage
	self.home_page = self.home_page or page_of(self.home_stage)
	local page = self.home_page
	local cx = (A.x0 + A.x1) / 2
	local chapter = stages_db.chapter((page - 1) * stages_db.CHAPTER_SIZE + 1)
	local last = page_of(p.stage)

	local map
	if L.landscape then
		local right = 480
		map = { x = A.x0 + (A.w - right) / 2, w = A.w - right - 40, h = A.h - 128 }
		map.y = A.y0 + 20 + map.h / 2
	else
		map = { x = cx, w = A.w - 24, h = A.h - 128 - 232 - 128 }
		map.y = A.y1 - 116 - map.h / 2
	end
	draw_map(self, root, map.x, map.y, map.w, map.h, L)

	-- глава и листание
	local ty = A.y1 - 56
	W.ribbon(root, map.x, ty, math.min(map.w - 110, 620), 100)
	W.text(root, map.x, ty + 4, i18n.t("chapter_" .. chapter.id), 40, { font = "title", w = math.min(map.w - 270, 420), color = C.cream })
	local function flip(d)
		self.home_page = page + d
		local a, b = (self.home_page - 1) * stages_db.CHAPTER_SIZE + 1, self.home_page * stages_db.CHAPTER_SIZE
		self.home_stage = math.max(a, math.min(b, p.stage))
		if self.home_page < last then self.home_stage = b end
		self.redraw()
	end
	W.button(self.ui, "prev", root, map.x - map.w / 2 + 40, ty, 72, 78, "blue", { icon = "ic_left", icon_size = 44, enabled = page > 1, on = function() flip(-1) end })
	W.button(self.ui, "next", root, map.x + map.w / 2 - 40, ty, 72, 78, "blue", { icon = "ic_right", icon_size = 44, enabled = page < last, on = function() flip(1) end })

	-- подарки: видны, только когда их можно взять
	local now = app_state.now()
	local gx, gy = map.x + map.w / 2 - 66, L.landscape and map.y - map.h / 2 + 68 or map.y + map.h / 2 - 70
	if economy.calendar_ready(p, now) then
		W.button(self.ui, "gift", root, gx, gy, 92, 92, "gold", { icon = "ic_gift", icon_size = 66, pulse = true, on = function() self.go("quests") end })
		gx = gx - 104
	end
	if economy.free_chest_left(p, now) <= 0 and p.stage > 2 then
		W.button(self.ui, "free_chest", root, gx, gy, 92, 92, "gold", { icon = "chest_common", icon_size = 70, pulse = true, on = function() self.go("shop") end })
	end

	local label = { icon = "ic_swords", icon_size = 60, label = i18n.t("to_battle"), px = 44, pulse = true,
		on = function() self.fight(self.home_stage) end }
	if L.landscape then
		local px, pw = A.x1 - 250, 460
		draw_stage(self, root, px, A.y1 - 20 - 125, pw, 250)
		W.sprite(root, "ui", "emblem", px, A.y0 + 330, 340, 275)
		W.button(self.ui, "fight", root, px, A.y0 + 100, pw - 20, 128, "green", label)
	else
		draw_stage(self, root, cx, A.y0 + 128 + 112, A.w - 24, 224)
		W.button(self.ui, "fight", root, cx, A.y0 + 66, A.w - 60, 108, "green", label)
	end
end

return M
