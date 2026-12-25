-- Юнит-тесты виртуального канваса (game/view/layout.lua). Без Defold API.
--   luajit tools/test_view.lua
package.path = "./?.lua;" .. package.path

local layout = require("game.view.layout")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL  " .. name .. "\n      " .. tostring(err))
	end
end

local function eq(a, b, msg)
	if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function near(a, b, eps, msg)
	if math.abs(a - b) > (eps or 1e-6) then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

test("compute(720,1280): портрет, scale 1, без letterbox", function()
	local L = layout.compute(720, 1280)
	eq(L.orientation, "portrait")
	eq(L.vw, 720); eq(L.vh, 1280)
	near(L.scale, 1)
	near(L.ox, 0); near(L.oy, 0)
end)

test("канвас растёт под окно, поля — только у необычных окон", function()
	local L = layout.compute(1440, 1280) -- ниже 4:3: канвас упирается в предел, остаются поля
	eq(L.orientation, "landscape")
	eq(L.vw, 1600); eq(L.vh, 1200)
	near(L.scale, 0.9)
	near(L.ox, 0); near(L.oy, 100)
	L = layout.compute(390, 844) -- длинный телефон: выше базового, полей нет
	near(L.vw, 720); near(L.vh, 844 / (390 / 720)); near(L.ox, 0); near(L.oy, 0)
	L = layout.compute(844, 390) -- он же боком: шире базового
	near(L.vh, 900); near(L.vw, 844 / (390 / 900)); near(L.ox, 0); near(L.oy, 0)
end)

test("зоны боя не выходят за канвас и не наезжают друг на друга", function()
	for _, size in ipairs({ { 720, 1280 }, { 390, 844 }, { 768, 1024 }, { 360, 640 }, { 1600, 900 }, { 844, 390 }, { 1024, 768 }, { 1920, 1080 }, { 1000, 1000 } }) do
		local L = layout.compute(size[1], size[2])
		local S = layout.slots(L)
		local r = {}
		local function add(name, z, w, h) r[#r + 1] = { name = name, x0 = z.x - w / 2, x1 = z.x + w / 2, y0 = z.y - h / 2, y1 = z.y + h / 2 } end
		for i = 1, 4 do add("enemy" .. i, S.enemy[i], S.slot_w, S.slot_h); add("ally" .. i, S.ally[i], S.slot_w, S.slot_h) end
		add("cmdrA", S.commander.ally, S.commander.ally.w, S.commander.ally.h)
		add("cmdrB", S.commander.enemy, S.commander.enemy.w, S.commander.enemy.h)
		add("end", S.end_turn, S.end_turn.w, S.end_turn.h)
		add("mull", S.mulligan, S.mulligan.w, S.mulligan.h)
		add("menu", S.menu, S.menu.w, S.menu.h)
		add("deck", S.deck, S.deck.w, S.deck.h)
		for i, a in ipairs(r) do
			local where = a.name .. " " .. size[1] .. "x" .. size[2]
			truthy(a.x0 >= -1 and a.x1 <= L.vw + 1 and a.y0 >= -1 and a.y1 <= L.vh + 1, where .. " за краем")
			for j = i + 1, #r do
				local b = r[j]
				local ox, oy = math.min(a.x1, b.x1) - math.max(a.x0, b.x0), math.min(a.y1, b.y1) - math.max(a.y0, b.y0)
				truthy(ox <= 4 or oy <= 4, where .. " наезжает на " .. b.name)
			end
		end
	end
end)

test("compute(1600,900): ландшафт ровно в кадре", function()
	local L = layout.compute(1600, 900)
	eq(L.orientation, "landscape")
	near(L.scale, 1); near(L.ox, 0); near(L.oy, 0)
end)

test("compute(720,1280) и (1280,720): поворот меняет ориентацию", function()
	eq(layout.compute(720, 1280).orientation, "portrait")
	eq(layout.compute(1280, 720).orientation, "landscape")
	eq(layout.compute(1000, 1000).orientation, "landscape")
end)

test("to_virtual(to_screen(p)) == p", function()
	for _, size in ipairs({ { 720, 1280 }, { 1600, 900 }, { 1000, 1000 }, { 390, 844 } }) do
		local L = layout.compute(size[1], size[2])
		for _, p in ipairs({ { 0, 0 }, { L.vw * 0.5, L.vh * 0.5 }, { L.vw, L.vh }, { 123.5, 456.25 } }) do
			local sx, sy = layout.to_screen(L, p[1], p[2])
			local vx, vy = layout.to_virtual(L, sx, sy)
			near(vx, p[1], 1e-6, "vx")
			near(vy, p[2], 1e-6, "vy")
		end
	end
end)

test("углы канваса внутри окна на любом размере", function()
	for _, size in ipairs({ { 720, 1280 }, { 1600, 900 }, { 1000, 1000 }, { 390, 844 }, { 844, 390 } }) do
		local L = layout.compute(size[1], size[2])
		local x0, y0 = layout.to_screen(L, 0, 0)
		local x1, y1 = layout.to_screen(L, L.vw, L.vh)
		near(x0, L.ox); near(y0, L.oy)
		near(x1, L.ox + L.vw * L.scale)
		near(y1, L.oy + L.vh * L.scale)
		if x0 < -1e-6 or y0 < -1e-6 or x1 > size[1] + 1e-6 or y1 > size[2] + 1e-6 then
			error("canvas outside window " .. size[1] .. "x" .. size[2])
		end
	end
end)

test("slots: 4 слота в ряду, Командиры и кнопки на месте", function()
	for _, size in ipairs({ { 720, 1280 }, { 1600, 900 } }) do
		local S = layout.slots(layout.compute(size[1], size[2]))
		eq(#S.enemy, 4); eq(#S.ally, 4)
		for i = 1, 4 do
			if not (S.enemy[i].x and S.enemy[i].y and S.ally[i].x and S.ally[i].y) then
				error("slot " .. i .. " missing")
			end
		end
		if not (S.commander.ally and S.commander.enemy and S.hand and S.end_turn and S.mulligan) then
			error("zones missing")
		end
		if S.enemy[1].x >= S.enemy[4].x then error("enemy row order") end
		if S.end_turn.x <= S.hand.x then error("end turn should be right of the hand") end
	end
end)

test("slots неизменяемы между вызовами (общий кэш не портится)", function()
	local S = layout.slots(layout.compute(720, 1280))
	S.enemy[1].x = -999
	local S2 = layout.slots(layout.compute(720, 1280))
	truthy(S2.enemy[1].x > 0)
end)

test("to_pick: центр виртуального канваса -> центр дисплея", function()
	local L = layout.compute(1000, 1000)
	local sx, sy = layout.to_screen(L, L.vw / 2, L.vh / 2)
	near(sx, 500); near(sy, 500)
	local px, py = layout.to_pick(L, sx, sy)
	near(px, 360); near(py, 640)
	local qx, qy = layout.virtual_to_pick(L, L.vw / 2, L.vh / 2)
	near(qx, 360); near(qy, 640)
end)

------------------------------------------------------------------ i18n / save
local i18n = require("game.platform.i18n")

test("i18n: паритет ключей en/ru/pt/tr", function()
	local base = i18n.table("en")
	local count = 0
	for _ in pairs(base) do count = count + 1 end
	truthy(count >= 25, "ключей " .. count)
	for _, lang in ipairs({ "ru", "pt", "tr" }) do
		local t = i18n.table(lang)
		for k in pairs(base) do
			if t[k] == nil then error(lang .. " missing key " .. k) end
		end
		for k in pairs(t) do
			if base[k] == nil then error(lang .. " extra key " .. k) end
		end
	end
end)

test("i18n: t с параметрами, fallback и неизвестный ключ", function()
	i18n.set_language("en")
	eq(i18n.t("stage", { n = 4 }), "Stage 4")
	eq(i18n.t("end_turn"), "End turn")
	i18n.set_language("ru")
	eq(i18n.t("stage", { n = 4 }), "Этап 4")
	eq(i18n.t("no_such_key_xyz"), "no_such_key_xyz")
	i18n.set_language("de")
	eq(i18n.get_language(), "en", "неподдерживаемый язык -> en")
end)

test("i18n: detect_language читает отладочный duel.lang", function()
	_G.sys = {
		get_config_string = function(key, default)
			if key == "duel.lang" then return "ru" end
			return default
		end,
	}
	eq(i18n.detect_language(), "ru")
	_G.sys = nil
	i18n.set_language("en")
end)

-- ---------------------------------------------------------------- motion
local motion = require("game.view.motion")

local function run(s, target, frames, dt)
	local peak = s.x
	for _ = 1, frames do
		motion.step(s, target, dt or 1 / 60)
		if s.x > peak then peak = s.x end
	end
	return peak
end

test("motion: пружина доезжает до цели и успокаивается", function()
	local s = motion.preset("hand", 0)
	run(s, 200, 120)
	near(s.x, 200, 0.05, "x")
	truthy(motion.settled(s, 200, 0.05), "скорость ~0")
end)

test("motion: карта в руке перелетает на 3–20 % — «вес», а не ease", function()
	local s = motion.preset("hand", 0)
	local peak = run(s, 100, 90)
	truthy(peak > 103, "перелёт есть, peak=" .. peak)
	truthy(peak < 120, "перелёт умеренный, peak=" .. peak)
end)

test("motion: z = 1 — без перелёта", function()
	local s = motion.spring(4, 1.0, 0, 0)
	local peak = run(s, 100, 120)
	truthy(peak <= 100.01, "peak=" .. peak)
end)

test("motion: под пальцем догоняет за ~0,25 с", function()
	local s = motion.preset("drag", 0)
	run(s, 100, 15)
	truthy(math.abs(s.x - 100) < 12, "через 15 кадров рядом: " .. s.x)
end)

test("motion: устойчива при рывке FPS (dt = 0.5 с)", function()
	local s = motion.preset("drag", 0)
	for _ = 1, 10 do motion.step(s, 100, 0.5) end
	truthy(s.x == s.x and math.abs(s.x - 100) < 1, "не разлетелась: " .. tostring(s.x))
end)

test("motion: встряска сжимает, пружинит и затухает", function()
	local b = motion.body(0, 0)
	motion.juice(b, 0.06, 4)
	local t = { x = 0, y = 0 }
	local min_s, max_s, max_r = 1, 1, 0
	for _ = 1, 90 do
		motion.update(b, t, 1 / 60)
		local _, _, rot, sx = motion.pose(b)
		min_s = math.min(min_s, sx); max_s = math.max(max_s, sx)
		max_r = math.max(max_r, math.abs(rot))
	end
	truthy(min_s < 0.97, "было сжатие: " .. min_s)
	truthy(max_s > 1.005, "был отскок: " .. max_s)
	truthy(max_r > 2 and max_r < 8, "покачивание ~4°: " .. max_r)
	local _, _, rot, sx = motion.pose(b)
	near(sx, 1, 0.005, "масштаб вернулся")
	near(rot, 0, 0.2, "поворот вернулся")
end)

test("motion: карта клонится по ходу движения и выпрямляется", function()
	local b = motion.body(0, 0)
	motion.set_mode(b, true)
	local _, _, r_right
	for _ = 1, 6 do motion.update(b, { x = 400, y = 0 }, 1 / 60) end
	_, _, r_right = motion.pose(b)
	truthy(r_right < -3, "едет вправо — низ отстаёт, карта клонится по часовой: " .. r_right)
	for _ = 1, 120 do motion.update(b, { x = 400, y = 0 }, 1 / 60) end
	local _, _, r_rest = motion.pose(b)
	near(r_rest, 0, 0.3, "стоит — прямо")
end)

test("motion: наклон к курсору укорачивает карту по оси наклона", function()
	local b = motion.body(0, 0)
	for _ = 1, 120 do motion.update(b, { x = 0, y = 0, tilt_x = 1, tilt_y = 0 }, 1 / 60) end
	local _, _, _, sx, sy, tx = motion.pose(b)
	near(tx, 1, 0.01)
	truthy(sx < sy, "sx=" .. sx .. " sy=" .. sy)
end)

test("motion: веер симметричен, центр прямо", function()
	near(motion.fan(1, 5), -motion.fan(5, 5), 1e-9)
	eq(motion.fan(3, 5), 0)
	eq(motion.fan(1, 1), 0)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
