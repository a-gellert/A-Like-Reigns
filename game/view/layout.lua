-- Виртуальный канвас и раскладка экрана боя.
-- Чистый Lua: без gui/window, чтобы модуль гонялся в LuaJIT (tools/test_view.lua).
--
-- Координаты: виртуальные единицы, начало в ЛЕВОМ НИЖНЕМ углу окна (как GUI/action.x).
-- Пиксели окна в to_virtual/to_screen — тоже снизу вверх. Для smoke/маяков
-- (координаты сверху вниз) вызывающий переворачивает Y: sy_top = window_h - sy.
--
-- Экспериментальные факты (проверено smoke'ом на high_dpi = 1, 04.12.2026):
--   1. window.get_size() в HTML5 возвращает CSS-пиксели окна: 720x1280 при
--      окне 720x1280 и 1000x1000 при 1000x1000. Не физические пиксели канваса.
--   2. action.x/action.y приходят в пикселях экрана проекта (720x1280), растянутых
--      на окно; это же пространство понимает gui.pick_node. Для виртуального канваса
--      берём action.screen_x/action.screen_y — это CSS-пиксели окна (снизу слева).
--   3. gui.pick_node с ADJUST_REFERENCE_DISABLED принимает координаты в пространстве
--      дисплея (720x1280), а не окна и не виртуального канваса. Для попадания по ноде
--      передавайте action.x/action.y напрямую (или layout.virtual_to_pick/to_pick).

local M = {}

M.PORTRAIT_W, M.PORTRAIT_H = 720, 1280
M.LANDSCAPE_W, M.LANDSCAPE_H = 1600, 900
-- Разрешение из game.project [display]: в нём gui.pick_node и action.x/y.
M.DISPLAY_W, M.DISPLAY_H = 720, 1280

function M.compute(window_w, window_h)
	local w = tonumber(window_w) or 0
	local h = tonumber(window_h) or 0
	if w <= 0 or h <= 0 then
		w, h = M.PORTRAIT_W, M.PORTRAIT_H
	end
	local landscape = (w / h) >= 1.0
	local vw = landscape and M.LANDSCAPE_W or M.PORTRAIT_W
	local vh = landscape and M.LANDSCAPE_H or M.PORTRAIT_H
	local scale = math.min(w / vw, h / vh)
	if scale <= 0 then scale = 1 end
	return {
		orientation = landscape and "landscape" or "portrait",
		landscape = landscape,
		vw = vw, vh = vh,
		scale = scale,
		ox = (w - vw * scale) * 0.5,
		oy = (h - vh * scale) * 0.5,
		window_w = w, window_h = h,
	}
end

function M.to_virtual(L, sx, sy)
	return (sx - L.ox) / L.scale, (sy - L.oy) / L.scale
end

function M.to_screen(L, vx, vy)
	return L.ox + vx * L.scale, L.oy + vy * L.scale
end

-- Пиксели окна -> пространство gui.pick_node/action.x (дисплей проекта).
function M.to_pick(L, sx, sy)
	return sx * M.DISPLAY_W / L.window_w, sy * M.DISPLAY_H / L.window_h
end

-- Виртуальные координаты -> пространство gui.pick_node/action.x.
function M.virtual_to_pick(L, vx, vy)
	local sx, sy = M.to_screen(L, vx, vy)
	return M.to_pick(L, sx, sy)
end

-- Координаты зон экрана боя. x/y — центры; w/h — размеры.
-- Слоты рядов: enemy[i], ally[i], i = 1..4 (слева направо).
local function portrait_slots()
	local xs = { 100, 273, 446, 620 }
	local enemy, ally = {}, {}
	for i = 1, 4 do
		enemy[i] = { x = xs[i], y = 960 }
		ally[i] = { x = xs[i], y = 735 }
	end
	return {
		orientation = "portrait", vw = 720, vh = 1280,
		field = { x = 360, y = 850, w = 680, h = 470 },
		slot_w = 160, slot_h = 185,
		enemy = enemy, ally = ally,
		commander = {
			ally = { x = 90, y = 540, w = 130, h = 150 },
			enemy = { x = 360, y = 1190, w = 130, h = 150 },
		},
		energy = { x = 290, y = 540 },
		energy_crystal = 34,
		deck = { x = 185, y = 540, w = 48, h = 64 },
		discard = { x = 185, y = 455 },
		enemy_hand = { x = 470, y = 1190 },
		enemy_shield = { x = 250, y = 1190 },
		hand = { x = 360, y = 250, card_w = 190, card_h = 265, span = 690 },
		mulligan = { x = 500, y = 540, w = 100, h = 100 },
		end_turn = { x = 630, y = 540, r = 60 },
		menu = { x = 670, y = 1240, w = 64, h = 64 },
		turn_badge = { x = 60, y = 1090, w = 96, h = 54 },
		fury_badge = { x = 660, y = 1090, w = 96, h = 54 },
		log = nil,
	}
end

local function landscape_slots()
	local xs = { 530, 750, 970, 1190 }
	local enemy, ally = {}, {}
	for i = 1, 4 do
		enemy[i] = { x = xs[i], y = 640 }
		ally[i] = { x = xs[i], y = 370 }
	end
	return {
		orientation = "landscape", vw = 1600, vh = 900,
		field = { x = 800, y = 500, w = 1120, h = 620 },
		slot_w = 190, slot_h = 220,
		enemy = enemy, ally = ally,
		commander = {
			ally = { x = 110, y = 110, w = 160, h = 190 },
			enemy = { x = 1490, y = 790, w = 160, h = 190 },
		},
		energy = { x = 290, y = 75 },
		energy_crystal = 40,
		deck = { x = 290, y = 160, w = 70, h = 95 },
		discard = { x = 390, y = 160 },
		enemy_hand = { x = 1330, y = 820 },
		enemy_shield = { x = 1490, y = 650 },
		hand = { x = 800, y = 125, card_w = 170, card_h = 235, span = 780 },
		mulligan = { x = 1330, y = 100, w = 120, h = 120 },
		end_turn = { x = 1490, y = 100, r = 75 },
		menu = { x = 1290, y = 860, w = 70, h = 70 },
		turn_badge = { x = 80, y = 830, w = 110, h = 60 },
		fury_badge = { x = 1200, y = 830, w = 110, h = 60 },
		log = { x = 1520, y = 400, w = 140, h = 260 },
	}
end

local CACHE = {
	portrait = portrait_slots(),
	landscape = landscape_slots(),
}

local function copy(t)
	local r = {}
	for k, v in pairs(t) do
		r[k] = type(v) == "table" and copy(v) or v
	end
	return r
end

function M.slots(L)
	return copy(CACHE[L.orientation] or CACHE.portrait)
end

return M
