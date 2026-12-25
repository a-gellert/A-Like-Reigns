-- Рекорды: сколько этапов прошли игроки. Гость видит таблицу; вход — отдельной кнопкой, играть он не мешает.
local app_state = require("game.app_state")
local leaderboard = require("game.platform.leaderboard")
local campaign = require("game.meta.campaign")
local i18n = require("game.platform.i18n")
local W = require("game.view.widgets")

local M = {}
local C = W.C
local V4 = vmath.vector4

local MEDAL = { C.gold, V4(0.82, 0.86, 0.94, 1), V4(0.92, 0.62, 0.38, 1) }

local function load(self)
	self.top_state = "loading"
	leaderboard.submit(campaign.cleared(app_state.progress))
	leaderboard.fetch(function(list)
		self.top_list = list
		self.top_state = list and "ok" or "error"
		if self.root and self.tab == "top" and not self.modal then self.redraw() end
	end)
end

function M.open(self) load(self) end

function M.build(self, root, A)
	local cx = (A.x0 + A.x1) / 2
	local w = math.min(A.w - 28, 860)
	local guest = leaderboard.can_authorize()
	W.text(root, cx, A.y1 - 40, i18n.t("top_title"), 34, { w = w, color = C.gold })
	local y1 = A.y1 - 84
	local y0 = A.y0 + (guest and 150 or 14)
	W.slice(root, "panel_dark", cx, (y1 + y0) / 2, w, y1 - y0)
	if self.top_state ~= "ok" or #self.top_list == 0 then
		local key = self.top_state == "error" and "top_error" or self.top_state == "ok" and "top_empty" or "loading"
		W.text(root, cx, (y1 + y0) / 2, i18n.t(key), 28, { w = w - 60, color = C.soft })
		if self.top_state == "error" then
			W.button(self.ui, "top_retry", root, cx, (y1 + y0) / 2 - 90, 260, 80, "blue", { icon = "ic_retry", label = i18n.t("retry"),
				on = function() load(self); self.redraw() end })
		end
	else
		local n = math.min(10, #self.top_list)
		local h = math.min(84, (y1 - y0 - 28) / 10)
		for i = 1, n do
			local e = self.top_list[i]
			local y = y1 - 14 - h * (i - 0.5)
			W.slice(root, e.me and "panel_light" or "panel_inset", cx, y, w - 32, h - 8)
			local ink = e.me and C.ink or C.cream
			local line = not e.me and C.line or false
			if MEDAL[e.rank] then W.icon(root, "badge_round", cx - w / 2 + 62, y, h * 0.72, MEDAL[e.rank]) end
			W.text(root, cx - w / 2 + 62, y, e.rank, 26, { w = 60, color = ink, outline = line })
			local name = (e.name and e.name ~= "") and e.name or i18n.t("player")
			if e.me then name = i18n.t("you") end
			W.text(root, cx - w / 2 + 110, y, name, 25, { align = "left", w = w - 260, color = ink, outline = line })
			W.icon_text(root, "ic_flag", cx + w / 2 - 36, y, e.score, 26, { align = "right", color = ink, outline = line })
		end
	end
	if guest then
		W.text(root, cx, A.y0 + 118, i18n.t("top_login"), 22, { w = w - 20, color = C.cream })
		W.button(self.ui, "login", root, cx, A.y0 + 54, 300, 84, "blue", { icon = "ic_self", label = i18n.t("login"),
			on = function()
				if self.busy then return end
				self.busy = true
				leaderboard.authorize(function(ok)
					self.busy = nil
					if ok then msg.post("#main", "authorized") end
				end)
			end })
	end
end

return M
