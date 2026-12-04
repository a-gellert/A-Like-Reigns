-- Движение интерфейса: пружины второго порядка и «встряски».
-- Чистый Lua без gui/vmath — проверяется в LuaJIT (tools/test_view.lua).
--
-- Каждая величина (x, y, поворот, масштаб, наклон) — отдельная пружина, которая догоняет цель.
-- Пружина задаётся тремя понятными числами вместо жёсткости/массы:
--   f — частота отклика, Гц (выше — быстрее догоняет);
--   z — затухание: < 1 перелетает и покачивается, 1 — ровно без перелёта, > 1 — вязко;
--   r — реакция на рывок цели: 0 — плавный старт, 1 — сразу, > 1 — с упреждением.
-- «Встряска» (kick) — толчок скорости в пружину с целью 0: сжатие, отскок и затухающее покачивание.
-- Шаг полунеявный (Эйлер) с ограничением, поэтому устойчив при любом dt и рывках FPS.

local M = {}

local PI = math.pi
local MAX_DT = 1 / 30

local function coeffs(s, f, z, r)
	s.f, s.z, s.r = f, z, r
	s.k1 = z / (PI * f)
	s.k2 = 1 / ((2 * PI * f) * (2 * PI * f))
	s.k3 = r * z / (2 * PI * f)
end

function M.spring(f, z, r, x0)
	local s = { x = x0 or 0, v = 0, prev = x0 or 0 }
	coeffs(s, f, z, r or 0)
	return s
end

-- сменить характер пружины на лету, не сбрасывая положение и скорость
function M.tune(s, f, z, r)
	if s.f ~= f or s.z ~= z or s.r ~= (r or 0) then coeffs(s, f, z, r or 0) end
	return s
end

-- телепорт без инерции
function M.reset(s, x)
	s.x, s.v, s.prev = x, 0, x
	return s
end

local function substep(s, target, target_vel, dt)
	-- ограничение k2 держит шаг устойчивым при большом dt
	local k2 = math.max(s.k2, dt * dt / 2 + dt * s.k1 / 2, dt * s.k1)
	s.x = s.x + dt * s.v
	s.v = s.v + dt * (target + s.k3 * target_vel - s.x - s.k1 * s.v) / k2
end

-- шаг к цели; возвращает текущее значение
function M.step(s, target, dt)
	if not dt or dt <= 0 then return s.x end
	local target_vel = (target - s.prev) / dt
	-- рывок цели (телепорт слота, первый кадр) не должен давать выброс
	local lim = 6000
	if target_vel > lim then target_vel = lim elseif target_vel < -lim then target_vel = -lim end
	s.prev = target
	local n = math.ceil(dt / MAX_DT)
	local h = dt / n
	for _ = 1, n do substep(s, target, target_vel, h) end
	return s.x
end

-- толчок скорости (для встрясок: пружина с целью 0)
function M.kick(s, impulse)
	s.v = s.v + impulse
	return s
end

function M.settled(s, target, eps)
	eps = eps or 0.001
	return math.abs(s.x - target) < eps and math.abs(s.v) < eps * 10
end

function M.clamp(v, a, b)
	if v < a then return a elseif v > b then return b end
	return v
end

-- ---------------------------------------------------------------- пресеты
-- Подобраны под ощущение «лёгкой, но весомой» карты: ~10 % перелёта, успокоение за 0,25–0,35 с.
M.P = {
	hand   = { 3.4, 0.62, 0.8 },  -- карта едет к своему месту в веере
	drag   = { 7.5, 0.78, 1.15 }, -- карта под пальцем: быстро и с лёгким упреждением
	rot    = { 2.8, 0.55, 0.0 },
	scale  = { 3.6, 0.52, 0.0 },
	tilt   = { 4.5, 0.70, 0.0 },  -- наклон к курсору
	kick_s = { 3.2, 0.22, 0.0 },  -- встряска масштаба: пружинит 3–4 раза
	kick_r = { 2.6, 0.20, 0.0 },  -- встряска поворота
	ui     = { 4.2, 0.48, 0.0 },  -- кнопки и слоты
	lean   = 0.035,               -- градусов наклона на px/с скорости
	lean_max = 16,                -- градусов
}

local function preset(name, x0)
	local p = M.P[name]
	return M.spring(p[1], p[2], p[3], x0)
end
M.preset = preset

-- ---------------------------------------------------------------- тело карты
function M.body(x, y)
	return {
		x = preset("hand", x), y = preset("hand", y),
		rot = preset("rot", 0), scale = preset("scale", 1),
		tilt_x = preset("tilt", 0), tilt_y = preset("tilt", 0),
		lift = preset("ui", 0),
		kick_s = preset("kick_s", 0), kick_r = preset("kick_r", 0),
		vx = 0, last_x = x,
	}
end

function M.place(b, x, y)
	M.reset(b.x, x)
	M.reset(b.y, y)
	b.last_x = x
	b.vx = 0
	return b
end

-- быстрый режим «под пальцем» или обычный «в руке»
function M.set_mode(b, dragging)
	local p = dragging and M.P.drag or M.P.hand
	M.tune(b.x, p[1], p[2], p[3])
	M.tune(b.y, p[1], p[2], p[3])
end

-- встряска: s — масштаб (0.05 = заметный щелчок), r — поворот в градусах
function M.juice(b, s, r, sign)
	if M.reduced then return b end
	M.kick(b.kick_s, -(s or 0.05) * 22)
	if r and r ~= 0 then M.kick(b.kick_r, (sign or 1) * r * 20) end
	return b
end

-- цель тела: { x, y, rot (град), scale, tilt_x, tilt_y (-1..1), lift (px) }
function M.update(b, t, dt)
	if not dt or dt <= 0 then return b end
	local x = M.step(b.x, t.x, dt)
	M.step(b.y, t.y, dt)
	local vx = (x - b.last_x) / dt
	b.last_x = x
	b.vx = b.vx + (vx - b.vx) * math.min(1, dt * 18)
	local lean = 0
	if t.lean ~= false then
		lean = M.clamp(-b.vx * M.P.lean, -M.P.lean_max, M.P.lean_max)
	end
	M.step(b.rot, (t.rot or 0) + lean, dt)
	M.step(b.scale, t.scale or 1, dt)
	M.step(b.tilt_x, t.tilt_x or 0, dt)
	M.step(b.tilt_y, t.tilt_y or 0, dt)
	M.step(b.lift, t.lift or 0, dt)
	M.step(b.kick_s, 0, dt)
	M.step(b.kick_r, 0, dt)
	return b
end

-- итоговый вид для отрисовки
-- возвращает x, y, rot (град), sx, sy, tilt_x, tilt_y, lift
function M.pose(b)
	local tx, ty = b.tilt_x.x, b.tilt_y.x
	local s = b.scale.x + b.kick_s.x
	-- «перспектива»: наклон к курсору чуть укорачивает карту по оси наклона
	local sx = s * (1 - 0.045 * math.abs(tx))
	local sy = s * (1 - 0.045 * math.abs(ty))
	local rot = b.rot.x + b.kick_r.x - tx * 2.5
	return b.x.x, b.y.x + b.lift.x, rot, sx, sy, tx, ty, b.lift.x
end

-- веер: поворот карты i из n (градусы), края наклонены сильнее
function M.fan(i, n, spread)
	if n <= 1 then return 0 end
	local k = (i - (n + 1) / 2) / ((n - 1) / 2)
	return -k * (spread or 5)
end

-- лёгкое «дыхание» руки, фаза от x — по руке бежит волна
function M.breath(t, x)
	if M.reduced then return 0, 0 end
	return 2.2 * math.sin(1.7 * t + x * 0.013), 0.6 * math.sin(1.1 * t + x * 0.009 + 1.3)
end

-- «Меньше анимаций» (настройка): без встрясок, дыхания, покачивания и тряски экрана.
-- Пружины остаются — без них карты бы прыгали.
M.reduced = false
function M.set_reduced(on)
	M.reduced = on and true or false
end

return M
