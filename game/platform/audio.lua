-- Звук: тонкая обёртка над sound.play.
--   * высота каждого проигрывания чуть плавает (±8 %) — один сэмпл не звучит как сэмпл;
--   * один и тот же звук не чаще раза в 40 мс — серия событий не превращается в кашу;
--   * «лесенка»: серия ударов в одной очереди звучит всё выше (сброс — audio.reset_ladder);
--   * музыка — отдельный выключатель, плавная смена дорожек и приглушение под громкие моменты;
--   * глушение складывается из независимых причин ("ad", "focus", "host"): снятие одной
--     не включает звук, пока держится другая, и не трогает выбор игрока.
-- Компоненты звуков — main:/audio#<имя> (tools/gen_sfx.js, tools/gen_music.js).
local M = {}

M.URL = "main:/audio#"
M.COOLDOWN = 0.04
M.JITTER = 0.08
M.MUSIC_GAIN = 0.55
M.FADE = 1.2 -- громкостей в секунду

local enabled, music_on = true, true
local muted = {}
local last = {}
local ladder = 0
local track, want = nil, nil   -- играет сейчас / должна играть
local level = 0                -- текущая громкость дорожки 0..1
local duck, duck_t = 1, 0

local function now()
	if socket and socket.gettime then return socket.gettime() end
	return os.clock()
end

local function any_mute() return next(muted) ~= nil end

local function apply_gain()
	if not sound or not sound.set_group_gain then return end
	pcall(sound.set_group_gain, hash("master"), any_mute() and 0 or 1)
end

function M.set_enabled(on) enabled = on and true or false end
function M.is_enabled() return enabled end
function M.set_music_enabled(on) music_on = on and true or false end

-- временное глушение по причине; настройку игрока не трогает
function M.mute(reason, on)
	muted[reason] = on and true or nil
	apply_gain()
end

function M.is_muted() return any_mute() end

function M.reset_ladder() ladder = 0 end
function M.ladder_step() return ladder end

-- opts: gain, pitch (множитель), ladder (true — поднять ступень), jitter
function M.play(name, opts)
	if not enabled or not sound or not sound.play or any_mute() then return end
	opts = opts or {}
	local t = now()
	if last[name] and t - last[name] < M.COOLDOWN then return end
	last[name] = t
	local pitch = opts.pitch or 1
	if opts.ladder then
		pitch = pitch * (1 + math.min(ladder, 8) * 0.045)
		ladder = ladder + 1
	end
	pitch = pitch * (1 + (math.random() * 2 - 1) * (opts.jitter or M.JITTER)) -- случайность только для звука
	pcall(sound.play, M.URL .. name, { gain = opts.gain or 1, speed = pitch })
end

-- ---------------------------------------------------------------- музыка
-- имя дорожки без префикса: "menu" | "battle" | "boss" | nil
function M.music(name) want = name and ("music_" .. name) or nil end

-- приглушить музыку на sec секунд (победа, сундук)
function M.duck(sec, to)
	duck, duck_t = to or 0.25, sec or 1
end

-- вызывать каждый кадр из main.script: плавная смена и громкость
function M.update(dt)
	if not sound or not sound.play then return end
	if duck_t > 0 then duck_t = duck_t - dt end
	local target = (want == track and want and music_on) and 1 or 0
	if level < target then level = math.min(target, level + dt * M.FADE)
	elseif level > target then level = math.max(target, level - dt * M.FADE * 1.6) end
	if track and level <= 0 and (want ~= track or not music_on) then
		pcall(sound.stop, M.URL .. track)
		track = nil
	end
	-- новая дорожка стартует, только когда звук разрешён: иначе браузер её всё равно заглушит
	if not track and want and music_on and not any_mute() then
		track = want
		level = 0
		pcall(sound.play, M.URL .. track, { gain = 0.001 })
	end
	if track then
		local g = level * M.MUSIC_GAIN * (duck_t > 0 and duck or 1)
		M._g = (M._g or g) + (g - (M._g or g)) * math.min(1, dt * 8)
		pcall(sound.set_gain, M.URL .. track, math.max(0.0001, M._g))
	end
end

return M
