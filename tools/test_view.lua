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

test("compute(1440,1280): ландшафт и letterbox по высоте", function()
	local L = layout.compute(1440, 1280)
	eq(L.orientation, "landscape")
	eq(L.vw, 1600); eq(L.vh, 900)
	near(L.scale, 0.9)
	near(L.ox, 0)
	near(L.oy, 235)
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
	eq(S2.enemy[1].x, 100)
end)

test("to_pick: центр виртуального канваса -> центр дисплея", function()
	local L = layout.compute(1000, 1000)
	local sx, sy = layout.to_screen(L, 800, 450)
	near(sx, 500); near(sy, 500)
	local px, py = layout.to_pick(L, sx, sy)
	near(px, 360); near(py, 640)
	local qx, qy = layout.virtual_to_pick(L, 800, 450)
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
	eq(i18n.t("pick_heroes", { n = 4 }), "Pick 4")
	eq(i18n.t("end_turn"), "End turn")
	i18n.set_language("ru")
	eq(i18n.t("pick_heroes", { n = 4 }), "Выбери 4")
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

test("save: roundtrip, битые данные и отсутствие sys", function()
	local stored = nil
	_G.sys = {
		get_save_file = function(app, file) return app .. "/" .. file end,
		save = function(path, tbl) stored = tbl; return true end,
		load = function(path) return stored end,
	}
	local save = require("game.platform.save")
	truthy(save.save({ v = 1, stage = 3 }))
	local d = save.load()
	eq(d.v, 1); eq(d.stage, 3)
	_G.sys.load = function() return "junk" end
	eq(save.load(), nil, "строка вместо таблицы -> nil")
	_G.sys = nil
	eq(save.load(), nil, "вне движка -> nil")
	eq(save.save({}), false)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
