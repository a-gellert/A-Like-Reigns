-- Доступ к Playgama Bridge. В юнит-тестах (LuaJIT без движка) модуля нет — возвращает nil.
-- Тест может подставить свой объект: M.override(mock).
local M = {}

local loaded, mod

local function load_bridge() return require("bridge.bridge") end

function M.get()
	if loaded == nil then
		loaded = true
		local ok, res = pcall(load_bridge)
		mod = ok and res or nil
	end
	return mod
end

function M.override(mock)
	loaded = mock ~= nil and true or nil
	mod = mock
end

-- вызвать b.<module>.<fn>(...) безопасно; возвращает ok, результат
function M.call(module, fn, ...)
	local b = M.get()
	local m = b and b[module]
	if not m or not m[fn] then return false, nil end
	return pcall(m[fn], ...)
end

-- булев признак поддержки: false, если модуля нет или вызов упал
function M.is(module, fn)
	local ok, v = M.call(module, fn)
	return ok and v == true
end

return M
