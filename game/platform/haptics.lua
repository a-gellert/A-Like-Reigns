-- Короткая вибрация на телефоне. Работает там, где браузер её разрешает (Android), иначе молчит.
-- Отключается вместе с «Тряской и покачиванием».
local motion = require("game.view.motion")

local M = {}

local MS = { tick = 8, hit = 18, big = 35, win = 60 }

function M.buzz(kind)
	if motion.reduced or not html5 then return end
	pcall(html5.run, "window.navigator&&navigator.vibrate&&navigator.vibrate(" .. (MS[kind] or 10) .. ")")
end

return M
