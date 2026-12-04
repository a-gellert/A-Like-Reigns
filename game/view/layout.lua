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
		field = { x = 360, y = 850, w = 690, h = 470 },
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
		enemy_shield = { x = 286, y = 1188 },
		enemy_deck = nil,
		hand = { x = 360, y = 210, card_w = 190, card_h = 265, span = 690 },
		mulligan = { x = 500, y = 540, w = 100, h = 100 },
		end_turn = { x = 630, y = 540, r = 60 },
		menu = { x = 680, y = 1240, w = 64, h = 64 },
		sound = { x = 600, y = 1240, w = 64, h = 64 },
		stage_bar = { x = 132, y = 1238, w = 252, h = 50 },
		gold = { x = 92, y = 1160, w = 168, h = 48 },
		turn_badge = { x = 60, y = 1090, w = 96, h = 54 },
		fury_badge = { x = 660, y = 1090, w = 96, h = 54 },
		log = nil,
	}
end

local function landscape_slots()
	local xs = { 500, 700, 900, 1100 }
	local enemy, ally = {}, {}
	for i = 1, 4 do
		enemy[i] = { x = xs[i], y = 600 }
		ally[i] = { x = xs[i], y = 375 }
	end
	return {
		orientation = "landscape", vw = 1600, vh = 900,
		field = { x = 800, y = 488, w = 1040, h = 560 },
		slot_w = 190, slot_h = 220,
		enemy = enemy, ally = ally,
		commander = {
			ally = { x = 95, y = 108, w = 160, h = 190 },
			enemy = { x = 800, y = 810, w = 158, h = 172 },
		},
		energy = { x = 285, y = 78 },
		energy_crystal = 38,
		deck = { x = 1380, y = 285, w = 72, h = 100 },
		discard = { x = 1470, y = 285, w = 58, h = 80 },
		enemy_hand = { x = 470, y = 815 },
		enemy_shield = { x = 905, y = 752 },
		enemy_deck = { x = 1160, y = 805, w = 66, h = 92 },
		hand = { x = 780, y = 140, card_w = 170, card_h = 235, span = 680 },
		mulligan = { x = 1180, y = 150, w = 120, h = 120 },
		end_turn = { x = 1470, y = 105, r = 74 },
		menu = { x = 1540, y = 844, w = 64, h = 64 },
		sound = { x = 1450, y = 844, w = 64, h = 64 },
		stage_bar = { x = 210, y = 856, w = 320, h = 58 },
		gold = { x = 112, y = 786, w = 176, h = 50 },
		turn_badge = { x = 344, y = 740, w = 100, h = 48 },
		fury_badge = { x = 1370, y = 690, w = 110, h = 54 },
		log = nil,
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
