-- Локализация: en / ru / pt / tr. Ключи плоские, подстановка {name}.
-- Язык: отладочный duel.lang -> язык площадки (Bridge) -> язык системы -> en.
-- Где русский понятнее английского (kk, be, uk, uz…), берём русский.
-- Отсутствующий ключ не роняет игру: fallback на en, затем сам ключ.

local M = {}

M.LANGS = { "en", "ru", "pt", "tr" }

local locales = {
	en = require("game.data.locales.en"),
	ru = require("game.data.locales.ru"),
	pt = require("game.data.locales.pt"),
	tr = require("game.data.locales.tr"),
}

local current = "en"

local TO_RU = { kk = true, be = true, uk = true, uz = true, ky = true, tg = true, hy = true, az = true, ka = true }

local function normalize(code)
	if type(code) ~= "string" then return nil end
	code = code:lower():gsub("_", "-")
	local short = code:match("^([a-z][a-z])")
	if short and locales[short] then return short end
	if short and TO_RU[short] then return "ru" end
	return nil
end

local function fill(s, params)
	if not params then return s end
	for k, v in pairs(params) do
		s = s:gsub("{" .. tostring(k) .. "}", tostring(v))
	end
	return s
end

function M.set_language(code)
	current = normalize(code) or "en"
	return current
end

function M.get_language()
	return current
end

function M.detect_language()
	local code = nil

	-- Отладочный/тестовый override: --config=duel.lang=ru
	if not code and sys and type(sys.get_config_string) == "function" then
		local ok, v = pcall(sys.get_config_string, "duel.lang", "")
		if ok and v and v ~= "" then code = v end
	end

	-- Площадка знает язык интерфейса игрока.
	if not code then code = require("game.platform.portal").language() end

	-- Язык системы.
	if not code and sys and type(sys.get_sys_info) == "function" then
		local ok, info = pcall(sys.get_sys_info)
		if ok and type(info) == "table" then code = info.device_language or info.language end
	end

	return M.set_language(code or "en")
end

function M.t(key, params)
	local k = tostring(key)
	local s = locales[current] and locales[current][k]
	if s == nil then s = locales.en[k] end
	if s == nil then return k end
	return fill(s, params)
end

-- Для тестов паритета ключей.
function M.table(code)
	return locales[normalize(code) or "en"]
end

return M
