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

-- Канвас подстраивается под окно: на длинных телефонах он выше, на планшетах и широких экранах шире.
-- Базовый размер помещается всегда, поля остаются только у совсем необычных окон.
M.MAX_W = { portrait = 960, landscape = 2000 }
M.MAX_H = { portrait = 1600, landscape = 1200 }

function M.compute(window_w, window_h)
	local w = tonumber(window_w) or 0
	local h = tonumber(window_h) or 0
	if w <= 0 or h <= 0 then
		w, h = M.PORTRAIT_W, M.PORTRAIT_H
	end
	local landscape = (w / h) >= 1.0
	local o = landscape and "landscape" or "portrait"
	local bw = landscape and M.LANDSCAPE_W or M.PORTRAIT_W
	local bh = landscape and M.LANDSCAPE_H or M.PORTRAIT_H
	local scale = math.min(w / bw, h / bh)
	if scale <= 0 then scale = 1 end
	local vw = math.max(bw, math.min(M.MAX_W[o], w / scale))
	local vh = math.max(bh, math.min(M.MAX_H[o], h / scale))
	return {
		orientation = o,
		landscape = landscape,
		vw = vw, vh = vh,
		dx = vw - bw, dy = vh - bh, -- насколько канвас больше базового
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
	local xs = { 98, 273, 447, 622 }
	local enemy, ally = {}, {}
	for i = 1, 4 do
		enemy[i] = { x = xs[i], y = 956 }
		ally[i] = { x = xs[i], y = 728 }
	end
	return {
		orientation = "portrait", vw = 720, vh = 1280,
		field = { x = 360, y = 842, w = 706, h = 474 },
		slot_w = 164, slot_h = 196,
		enemy = enemy, ally = ally,
		commander = {
			ally = { x = 86, y = 536, w = 142, h = 158 },
			enemy = { x = 360, y = 1178, w = 146, h = 162 },
		},
		energy = { x = 330, y = 556 },
		energy_crystal = 38,
		deck = { x = 192, y = 548, w = 52, h = 72 },
		enemy_hand = { x = 214, y = 1150 },
		hand = { x = 360, y = 176, card_w = 190, card_h = 265, span = 700 },
		mulligan = { x = 466, y = 538, w = 92, h = 88 },
		end_turn = { x = 616, y = 538, w = 188, h = 88 },
		hint = { x = 360, y = 416, w = 696, h = 92 },
		menu = { x = 676, y = 1236, w = 64, h = 64 },
		stage = { x = 20, y = 1240, w = 236 },
		trait = { x = 508, y = 1158, size = 62, w = 150 },
		fury_badge = { x = 654, y = 1096, w = 104, h = 52 },
		speech = { x = 360, y = 842 },
	}
end

local function landscape_slots()
	local xs = { 500, 700, 900, 1100 }
	local enemy, ally = {}, {}
	for i = 1, 4 do
		enemy[i] = { x = xs[i], y = 604 }
		ally[i] = { x = xs[i], y = 376 }
	end
	return {
		orientation = "landscape", vw = 1600, vh = 900,
		field = { x = 800, y = 490, w = 880, h = 486 },
		slot_w = 180, slot_h = 210,
		enemy = enemy, ally = ally,
		commander = {
			ally = { x = 104, y = 118, w = 164, h = 186 },
			enemy = { x = 800, y = 806, w = 160, h = 172 },
		},
		energy = { x = 300, y = 92 },
		energy_crystal = 42,
		deck = { x = 1396, y = 300, w = 84, h = 118 },
		enemy_hand = { x = 590, y = 812 },
		hand = { x = 780, y = 130, card_w = 170, card_h = 237, span = 690 },
		mulligan = { x = 1240, y = 104, w = 116, h = 100 },
		end_turn = { x = 1446, y = 104, w = 236, h = 104 },
		hint = { x = 178, y = 352, w = 330, h = 200 },
		menu = { x = 1546, y = 846, w = 70, h = 70 },
		stage = { x = 28, y = 856, w = 330 },
		trait = { x = 1010, y = 806, size = 74, w = 300, wide = true },
		fury_badge = { x = 1396, y = 470, w = 120, h = 60 },
		speech = { x = 800, y = 490 },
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

-- К какому краю привязана зона: x — left | mid | right, y — bottom | mid | top.
local ANCHOR = {
	portrait = {
		stage = { "left", "top" }, menu = { "right", "top" }, enemy_hand = { "mid", "top" }, trait = { "mid", "top" },
		fury_badge = { "right", "top" }, field = { "mid", "mid" }, enemy = { "mid", "mid" }, ally = { "mid", "mid" },
		speech = { "mid", "mid" }, enemy_commander = { "mid", "top" },
	},
	landscape = {
		stage = { "left", "top" }, menu = { "right", "top" }, enemy_hand = { "mid", "top" }, trait = { "mid", "top" },
		fury_badge = { "right", "mid" }, field = { "mid", "mid" }, enemy = { "mid", "mid" }, ally = { "mid", "mid" },
		speech = { "mid", "mid" }, enemy_commander = { "mid", "top" }, ally_commander = { "left", "bottom" },
		energy = { "left", "bottom" }, hint = { "left", "mid" }, deck = { "right", "mid" },
		mulligan = { "right", "bottom" }, end_turn = { "right", "bottom" },
	},
}
local PART = { left = 0, bottom = 0, mid = 0.5, right = 1, top = 1 }

function M.slots(L)
	local S = copy(CACHE[L.orientation] or CACHE.portrait)
	local anchors = ANCHOR[L.orientation] or ANCHOR.portrait
	local dx, dy = L.dx or 0, L.dy or 0
	local function move(z, name)
		local a = anchors[name] or { "mid", "bottom" }
		z.x, z.y = z.x + dx * PART[a[1]], z.y + dy * PART[a[2]]
	end
	for name, z in pairs(S) do
		if name == "commander" then
			move(z.ally, "ally_commander")
			move(z.enemy, "enemy_commander")
		elseif type(z) == "table" then
			if z.x then move(z, name) else for _, u in ipairs(z) do move(u, name) end end
		end
	end
	S.vw, S.vh = L.vw, L.vh
	return S
end

return M
