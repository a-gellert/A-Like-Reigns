-- Площадка: реклама, жизненный цикл боя, пауза и звук от площадки, время сервера.
-- Единственное место, где игра говорит с Bridge об этом (покупки — iap.lua, рекорды — leaderboard.lua).
--
-- Сообщения уровня (на Яндексе превращаются в GameplayAPI.start/stop):
--   первый ввод в бою → level_started, пауза → level_paused, возврат → level_resumed,
--   конец боя → level_completed / level_failed. Парные вызовы не повторяются.
-- Реклама: запрос живёт один; если площадка не открыла ролик за 8 с, игра идёт дальше.
local bridge_api = require("game.platform.bridge")
local E = require("game.data.economy")

local M = {}

local OPEN_TIMEOUT = 8
local INTER_TIMEOUT = 120
local REWARD_TIMEOUT = 240

local state

local function reset()
	state = {
		inited = false, ready_sent = false,
		level_open = false, playing = false,
		ad = nil, watchdog = 0, last_ad = nil,
		on_pause = nil, on_audio = nil,
		time_offset = nil,
	}
end
reset()
M._reset = reset -- для тестов

local function now()
	if socket and socket.gettime then return socket.gettime() end
	return os.time()
end
M.clock = now

local function send(name)
	local b = bridge_api.get()
	if b and b.PLATFORM_MESSAGE and b.PLATFORM_MESSAGE[name] then
		bridge_api.call("platform", "send_message", b.PLATFORM_MESSAGE[name])
	end
end

-- on_pause(reason, on): reason = "ad" | "host"; on_audio(enabled)
function M.set_handlers(on_pause, on_audio)
	state.on_pause, state.on_audio = on_pause, on_audio
end

local function set_pause(reason, on)
	if state.on_pause then state.on_pause(reason, on) end
end

-- ---------------------------------------------------------------- бой
function M.level_start()
	if state.level_open then return end
	state.level_open, state.playing = true, true
	send("LEVEL_STARTED")
end

function M.level_pause()
	if not state.level_open or not state.playing then return end
	state.playing = false
	send("LEVEL_PAUSED")
end

function M.level_resume()
	if not state.level_open or state.playing or state.ad then return end
	state.playing = true
	send("LEVEL_RESUMED")
end

function M.level_end(won)
	if not state.level_open then return end
	state.level_open, state.playing = false, false
	send(won and "LEVEL_COMPLETED" or "LEVEL_FAILED")
end

-- «Второе дыхание»: бой, который уже закончился, продолжается
function M.level_reopen()
	if state.level_open then return end
	state.level_open, state.playing = true, true
	send("LEVEL_RESUMED")
end

function M.is_playing() return state.playing end

-- Первый кадр, с которым можно играть (на Яндексе — LoadingAPI.ready)
function M.game_ready()
	if state.ready_sent then return end
	state.ready_sent = true
	send("GAME_READY")
end

-- ---------------------------------------------------------------- реклама
local finish

local function arm(sec)
	state.watchdog = state.watchdog + 1
	local token = state.watchdog
	if not (timer and timer.delay) then return end
	timer.delay(sec, false, function()
		if token == state.watchdog and state.ad then finish(state.ad.rewarded) end
	end)
end

finish = function(ok)
	local ad = state.ad
	if not ad then return end
	state.ad = nil
	state.watchdog = state.watchdog + 1
	state.last_ad = now()
	set_pause("ad", false)
	ad.ok, ad.finished = ok and true or false, true
	if not ad.polled and ad.done then ad.done(ad.ok) end
end

local function begin(kind, done)
	local ad = { kind = kind, done = done, rewarded = false }
	state.ad = ad
	-- События рекламы приходят в main.script, а done рисует экран: gui.* работает только в своём скрипте.
	-- Таймер принадлежит тому, кто его завёл, поэтому done вызывается уже у экрана.
	if timer and timer.delay then
		ad.polled = true
		timer.delay(0.03, true, function(_, handle)
			if not ad.finished then return end
			timer.cancel(handle)
			if ad.done then ad.done(ad.ok) end
		end)
	end
	M.level_pause()
	set_pause("ad", true)
	arm(OPEN_TIMEOUT)
end

local function on_state(kind, s)
	local ad = state.ad
	if not ad or ad.kind ~= kind then return end
	if s == "opened" then
		arm(kind == "rewarded" and REWARD_TIMEOUT or INTER_TIMEOUT)
	elseif s == "rewarded" then
		ad.rewarded = true
	elseif s == "closed" then
		finish(kind == "interstitial" or ad.rewarded)
	elseif s == "failed" then
		finish(ad.rewarded)
	end
end

-- Межстраничная реклама между боями. on_done вызывается один раз, даже если показа не было.
function M.interstitial(stage_no, no_ads, on_done)
	on_done = on_done or function() end
	local b = bridge_api.get()
	local recent = state.last_ad and now() - state.last_ad < E.INTERSTITIAL_GAP
	if not b or no_ads or state.ad or recent or (stage_no or 1) < E.INTERSTITIAL_FROM_STAGE
		or not bridge_api.is("advertisement", "is_interstitial_supported") then
		on_done(false)
		return
	end
	begin("interstitial", on_done)
	if not bridge_api.call("advertisement", "show_interstitial", "between_battles") then finish(false) end
end

function M.rewarded_supported()
	if not bridge_api.get() then return true end -- вне движка: путь кнопки проверяют тесты
	return bridge_api.is("advertisement", "is_rewarded_supported")
end

-- Ролик за награду. on_result(true) — только после состояния rewarded.
function M.rewarded(placement, on_result)
	on_result = on_result or function() end
	if state.ad then on_result(false); return end
	if not bridge_api.get() then on_result(true); return end
	if not M.rewarded_supported() then on_result(false); return end
	begin("rewarded", on_result)
	if not bridge_api.call("advertisement", "show_rewarded", placement) then finish(false) end
end

function M.ad_active() return state.ad ~= nil end

-- ---------------------------------------------------------------- запуск
function M.init()
	if state.inited then return end
	state.inited = true
	local b = bridge_api.get()
	if not b then return end
	local EV = b.EVENT_NAME or {}
	bridge_api.call("advertisement", "set_minimum_delay_between_interstitial", E.INTERSTITIAL_GAP)
	bridge_api.call("advertisement", "on", EV.INTERSTITIAL_STATE_CHANGED, function(_, s) on_state("interstitial", s) end)
	bridge_api.call("advertisement", "on", EV.REWARDED_STATE_CHANGED, function(_, s) on_state("rewarded", s) end)
	bridge_api.call("platform", "on", EV.PAUSE_STATE_CHANGED, function(_, paused) set_pause("host", paused == true) end)
	bridge_api.call("platform", "on", EV.AUDIO_STATE_CHANGED, function(_, on)
		if state.on_audio then state.on_audio(on == true) end
	end)
	local ok, on = bridge_api.call("platform", "is_audio_enabled")
	if ok and state.on_audio then state.on_audio(on ~= false) end
end

function M.language()
	local ok, code = bridge_api.call("platform", "language")
	return ok and type(code) == "string" and code ~= "" and code or nil
end

function M.id()
	local ok, id = bridge_api.call("platform", "id")
	return ok and id or "none"
end

-- ---------------------------------------------------------------- время
-- Секунды UTC по часам площадки; пока ответа нет — часы устройства.
function M.time() return math.floor(now() + (state.time_offset or 0)) end

function M.sync_time(on_done)
	local called = false
	local function done()
		if called then return end
		called = true
		if on_done then on_done() end
	end
	local ok = bridge_api.call("platform", "get_server_time", function(_, t)
		t = tonumber(t)
		if t then
			if t > 1e11 then t = t / 1000 end -- миллисекунды
			state.time_offset = t - now()
		end
		done()
	end, done)
	if not ok then done() end
end

-- ---------------------------------------------------------------- аналитика
function M.event(name, data) bridge_api.call("analytics", "send", name, data or {}) end

return M
