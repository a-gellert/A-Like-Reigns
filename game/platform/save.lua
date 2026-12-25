-- Хранилище прогресса: Bridge Storage (облако площадки, если оно есть), вне движка — память.
-- Правила:
--   * «сохранения нет» и «не смогли прочитать» — разные ответы: во втором случае писать нельзя,
--     иначе новый прогресс затрёт настоящий;
--   * первая запись уходит сразу, следующие — не чаще раза в 3 с (у площадок есть лимит запросов);
--   * flush() пишет немедленно: конец боя, покупка, скрытая вкладка.
local bridge_api = require("game.platform.bridge")

local M = {}

M.KEY = "progress"
M.MIN_GAP = 3

local st

local function reset()
	st = { blocked = true, pending = nil, last = nil, timer = false, memory = nil }
end
reset()
M._reset = reset

local function now()
	if socket and socket.gettime then return socket.gettime() end
	return os.time()
end

-- on_done(data|nil, status): "ok" | "empty" | "error"
function M.load(on_done)
	local called = false
	local function done(data, status)
		if called then return end
		called = true
		if status ~= "error" then st.blocked = false end
		on_done(data, status)
	end
	if not bridge_api.get() then
		done(st.memory, st.memory and "ok" or "empty")
		return
	end
	local ok = bridge_api.call("storage", "get", { M.KEY }, function(_, data)
		local v = type(data) == "table" and data[M.KEY] or nil
		if v == nil then done(nil, "empty")
		elseif type(v) == "table" then done(v, "ok")
		else done(nil, "error") end
	end, function() done(nil, "error") end)
	if not ok then done(nil, "error") end
	-- площадка молчит — считаем ошибкой чтения, игра повторит позже
	if timer and timer.delay then timer.delay(8, false, function() done(nil, "error") end) end
end

function M.is_blocked() return st.blocked end

local function write()
	local data = st.pending
	if not data or st.blocked then return false end
	st.pending = nil
	st.last = now()
	if not bridge_api.get() then
		st.memory = data
		return true
	end
	return (bridge_api.call("storage", "set", { [M.KEY] = data }, function() end, function()
		-- запись не прошла: вернём в очередь, уйдёт со следующим сохранением
		if not st.pending then st.pending = data end
	end))
end

-- Поставить прогресс на запись. true — принято (или отложено на пару секунд).
function M.save(tbl)
	if type(tbl) ~= "table" then return false end
	st.pending = tbl
	if st.blocked then return false end
	local wait = st.last and M.MIN_GAP - (now() - st.last) or 0
	if wait <= 0 or not (timer and timer.delay) then return write() end
	if not st.timer then
		st.timer = true
		timer.delay(wait, false, function()
			st.timer = false
			write()
		end)
	end
	return true
end

function M.flush() return write() end

return M
