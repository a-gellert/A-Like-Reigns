-- Общие элементы интерфейса: узлы, текст, который всегда влезает, кнопки, полосы, всплывающие сообщения.
-- Размер текста — в единицах виртуального канваса (px), а не в масштабе узла.
--
-- Кнопки живут в списке ui (W.ui()): у каждой есть слой. Нажатия получает только верхний слой —
-- окно поверх экрана не даёт нажать то, что под ним. Кнопка срабатывает на отпускание внутри неё.
local layout = require("game.view.layout")
local motion = require("game.view.motion")
local audio = require("game.platform.audio")

local M = {}

local V3, V4 = vmath.vector3, vmath.vector4

M.C = {
	white = V4(1, 1, 1, 1),
	cream = V4(1.0, 0.95, 0.84, 1),
	soft = V4(0.80, 0.76, 0.88, 1),
	gold = V4(1.0, 0.84, 0.36, 1),
	green = V4(0.50, 0.92, 0.46, 1),
	red = V4(1.0, 0.42, 0.36, 1),
	blue = V4(0.55, 0.80, 1.0, 1),
	purple = V4(0.80, 0.58, 1.0, 1),
	ink = V4(0.20, 0.13, 0.08, 1),
	line = V4(0.08, 0.05, 0.10, 0.92),
	clear = V4(0, 0, 0, 0),
	shade = V4(0.03, 0.02, 0.06, 0.72),
	grey = V4(0.62, 0.60, 0.68, 1),
}
local C = M.C

-- Цепочка анимаций одного свойства: шаги { значение, easing, длительность, пауза перед шагом }, последним может идти функция.
-- Два gui.animate подряд для этого не годятся: новая анимация свойства сразу стирает прежнюю, даже если у неё есть задержка.
function M.seq(node, prop, ...)
	local steps, i = { ... }, 0
	local function go()
		i = i + 1
		local s = steps[i]
		if type(s) == "function" then s() elseif s then gui.animate(node, prop, s[1], s[2], s[3], s[4] or 0, go) end
	end
	go()
end

local FONT_PX = { main = 40, title = 56 }
-- картинки 9-slice и размер их угла
local CORNER = {
	btn_green = 28, btn_blue = 28, btn_gold = 28, btn_purple = 28, btn_red = 28, btn_grey = 28,
	panel_dark = 28, panel_light = 28, panel_inset = 28, tab_on = 28, tab_off = 28,
	bar_bg = 18, bar_fill = 18, panel = 18, parchment = 96,
}

-- ---------------------------------------------------------------- узлы
function M.box(parent, x, y, w, h, color)
	local n = gui.new_box_node(V3(x, y, 0), V3(w, h, 0))
	gui.set_pivot(n, gui.PIVOT_CENTER)
	gui.set_color(n, color or C.white)
	if parent then gui.set_parent(n, parent) end
	return n
end

-- пустой узел-контейнер
function M.group(parent, x, y) return M.box(parent, x or 0, y or 0, 1, 1, C.clear) end

function M.sprite(parent, atlas, image, x, y, w, h, color)
	local n = M.box(parent, x, y, w, h, color)
	gui.set_texture(n, atlas)
	if image then gui.play_flipbook(n, image) end
	return n
end

function M.icon(parent, image, x, y, size, color) return M.sprite(parent, "ui", image, x, y, size, size, color) end

-- панель с углами, которые не растягиваются; scale уменьшает угол у маленьких панелей
function M.slice(parent, image, x, y, w, h, color)
	local n = M.sprite(parent, "ui", image, x, y, w, h, color)
	local c = CORNER[image] or 18
	gui.set_slice9(n, V4(c, c, c, c))
	return n
end

function M.ribbon(parent, x, y, w, h)
	local n = M.sprite(parent, "ui", "title_ribbon", x, y, w, h)
	gui.set_slice9(n, V4(60, 0, 60, 0))
	return n
end

function M.show(n, v) gui.set_visible(n, v and true or false) end

function M.alpha(n, a)
	local c = gui.get_color(n)
	c.w = a
	gui.set_color(n, c)
end

-- ---------------------------------------------------------------- текст
function M.text_width(str, px, font)
	font = font or "main"
	return resource.get_text_metrics(gui.get_font_resource(font), tostring(str)).width * px / FONT_PX[font]
end

local PIVOT = { left = "PIVOT_W", center = "PIVOT_CENTER", right = "PIVOT_E" }

-- подобрать масштаб, чтобы строка (или абзац) влезла в отведённое место
local function fit(node, o, str)
	local base = FONT_PX[o.font]
	local px = o.px
	if o.wrap then
		local res = gui.get_font_resource(o.font)
		for _ = 1, 14 do
			local s = px / base
			local m = resource.get_text_metrics(res, str, { width = o.w / s, line_break = true, leading = o.leading or 0.92 })
			if m.height * s <= o.h and m.width * s <= o.w * 1.02 then break end
			px = px * 0.94
		end
		gui.set_size(node, V3(o.w / (px / base), o.h / (px / base), 0))
	elseif o.w then
		local width = M.text_width(str, px, o.font)
		if width > o.w then px = px * o.w / width end
	end
	gui.set_scale(node, V3(px / base, px / base, 1))
end

-- opts: color, font, w (предел ширины), h + wrap (абзац), align, outline (цвет | false)
-- Возвращает узел; изменить строку — M.set_text(узел, строка).
local TEXTS = setmetatable({}, { __mode = "k" })
function M.text(parent, x, y, str, px, opts)
	opts = opts or {}
	str = tostring(str)
	local font = opts.font or "main"
	local node = gui.new_text_node(V3(x, y, 0), str)
	gui.set_font(node, font)
	gui.set_pivot(node, gui[PIVOT[opts.align or "center"]])
	gui.set_color(node, opts.color or C.white)
	if opts.outline == false then gui.set_outline(node, C.clear) else gui.set_outline(node, opts.outline or C.line) end
	gui.set_shadow(node, C.clear)
	gui.set_size(node, V3(10, 10, 0))
	if opts.wrap then
		gui.set_line_break(node, true)
		gui.set_leading(node, opts.leading or 0.92)
	end
	if parent then gui.set_parent(node, parent) end
	local o = { font = font, px = px, w = opts.w, h = opts.h or 200, wrap = opts.wrap, leading = opts.leading }
	fit(node, o, str)
	TEXTS[node] = o
	return node
end

function M.set_text(node, str)
	str = tostring(str)
	if gui.get_text(node) == str then return end
	gui.set_text(node, str)
	local o = TEXTS[node]
	if o then fit(node, o, str) end
end

-- масштаб узла текста, при котором он нарисован своим размером (для анимаций «от нуля»)
function M.text_scale(node) return gui.get_scale(node).x end

-- число с пробелом между тысячами: 12 500
function M.num(n)
	local s = tostring(math.floor(n or 0))
	while true do
		local r, k = s:gsub("^(-?%d+)(%d%d%d)", "%1 %2")
		s = r
		if k == 0 then return s end
	end
end

-- значок и подпись рядом, вместе по центру точки. Возвращает группу, узел текста и ширину.
function M.icon_text(parent, image, x, y, str, px, opts)
	opts = opts or {}
	local g = M.group(parent, x, y)
	local size = opts.icon or px * 1.35
	local gap = opts.gap or px * 0.22
	local max = opts.w and opts.w - size - gap or nil
	local tw = M.text_width(str, px, opts.font)
	if max and tw > max then tw = max end
	local total = size + gap + tw
	local left = opts.align == "left" and 0 or (opts.align == "right" and -total or -total / 2)
	M.sprite(g, opts.atlas or "ui", image, left + size / 2, 0, size, size)
	local t = M.text(g, left + size + gap, 0, str, px, { align = "left", color = opts.color, w = max, font = opts.font, outline = opts.outline })
	return g, t, total
end

-- ---------------------------------------------------------------- полоса прогресса
function M.bar(parent, x, y, w, h, share, color)
	local g = M.group(parent, x, y)
	local bg = M.slice(g, "bar_bg", 0, 0, w, h)
	local iw, ih = w - 8, h - 8
	local fill = M.slice(g, "bar_fill", -iw / 2, 0, iw, ih, color or C.green)
	gui.set_pivot(fill, gui.PIVOT_W)
	local b = { group = g, bg = bg, fill = fill, w = iw, h = ih }
	function b.set(v, dur)
		v = math.max(0, math.min(1, v or 0))
		M.show(fill, v > 0.001)
		local size = V3(math.max(ih * 0.9, iw * v), ih, 0)
		if dur and dur > 0 then gui.animate(fill, "size", size, gui.EASING_OUTQUAD, dur) else gui.set_size(fill, size) end
	end
	b.set(share)
	return b
end

-- ---------------------------------------------------------------- кнопки
function M.ui() return { list = {}, layer = 0, t = 0, toasts = {} } end

-- новый слой (окно поверх экрана); вернуть слой — pop_layer
function M.push_layer(ui)
	ui.layer = ui.layer + 1
	return ui.layer
end
function M.pop_layer(ui)
	for i = #ui.list, 1, -1 do
		if ui.list[i].layer >= ui.layer then table.remove(ui.list, i) end
	end
	ui.layer = math.max(0, ui.layer - 1)
	ui.down, ui.hover = nil, nil
end

-- убрать кнопки, чьи узлы сейчас удалят (вкладка перерисовывается)
function M.drop(ui, tag)
	for i = #ui.list, 1, -1 do
		if ui.list[i].tag == tag then table.remove(ui.list, i) end
	end
	ui.down, ui.hover = nil, nil
end

local function register(ui, b)
	b.layer = ui.layer
	b.tag = ui.tag
	b.s = motion.preset("ui", 1)
	b.k = motion.preset("kick_s", 0)
	ui.list[#ui.list + 1] = b
	return b
end

-- область без оформления: узел уже нарисован, нужен отклик и нажатие
function M.hot(ui, id, node, on, opts)
	opts = opts or {}
	return register(ui, { id = id, node = node, holder = opts.holder, on = on, sound = opts.sound, enabled = true, still = opts.still })
end

-- style: green | blue | gold | purple | red | grey
-- opts: label, icon, icon_atlas, px, sub (вторая строка), price (цена с монетой), video (значок ролика),
--       on, on_disabled, enabled, pulse, sound
function M.button(ui, id, parent, x, y, w, h, style, opts)
	opts = opts or {}
	local holder = M.group(parent, x, y)
	local enabled = opts.enabled ~= false
	local node = M.slice(holder, "btn_" .. (enabled and style or "grey"), 0, 0, w, h)
	local b = { id = id, holder = holder, node = node, style = style, w = w, h = h, enabled = enabled,
		on = opts.on, on_disabled = opts.on_disabled, pulse = opts.pulse, sound = opts.sound }
	local cy = opts.sub and h * 0.13 or h * 0.03
	local px = opts.px or math.min(34, h * 0.42)
	local icon = opts.video and "ic_video" or (opts.price and not opts.icon and "ic_coin") or opts.icon
	local label = opts.price and M.num(opts.price) or opts.label
	local room = w - 28
	if icon and label then
		local _, t = M.icon_text(holder, icon, 0, cy, label, px, { w = room, icon = opts.icon_size or px * 1.35, atlas = opts.icon_atlas,
			color = opts.color })
		b.label = t
	elseif icon then
		M.sprite(holder, opts.icon_atlas or "ui", icon, 0, cy, opts.icon_size or h * 0.62, opts.icon_size or h * 0.62)
	elseif label then
		b.label = M.text(holder, 0, cy, label, px, { w = room, color = opts.color })
	end
	if opts.sub then b.sub = M.text(holder, 0, -h * 0.24, opts.sub, px * 0.62, { w = room, color = C.cream }) end
	return register(ui, b)
end

-- красная точка с числом (или без) у края кнопки или вкладки
function M.badge(parent, x, y, n, size)
	size = size or 34
	local g = M.group(parent, x, y)
	M.icon(g, "badge_dot", 0, 0, size)
	if n then M.text(g, 0, 1, n, size * 0.56, { w = size * 0.8 }) end
	return g
end

function M.kick(b, amount) motion.kick(b.k, -(amount or 0.07) * 22) end

-- вызывать в update экрана
function M.update(ui, dt)
	ui.t = ui.t + dt
	for _, b in ipairs(ui.list) do
		if b.holder and not b.still then
			local target = 1
			if ui.down == b then target = 0.93
			elseif ui.hover == b and b.enabled then target = 1.05 end
			if b.pulse and b.enabled and ui.down ~= b and not motion.reduced then target = target + 0.025 * math.sin(ui.t * 4.2) end
			local s = motion.step(b.s, target, dt) + motion.step(b.k, 0, dt)
			gui.set_scale(b.holder, V3(s, s, 1))
		end
	end
	for i = #ui.toasts, 1, -1 do
		local t = ui.toasts[i]
		t.left = t.left - dt
		if t.left <= 0 then
			gui.delete_node(t.node)
			table.remove(ui.toasts, i)
		end
	end
end

local function find(ui, x, y)
	for i = #ui.list, 1, -1 do
		local b = ui.list[i]
		if b.layer == ui.layer and b.on ~= nil and gui.pick_node(b.node, x, y) then return b end
	end
	return nil
end

-- true — ввод забрала кнопка (или открытое окно)
function M.input(ui, action)
	if not action.x then return ui.layer > 0 end
	if action.pressed then
		ui.down = find(ui, action.x, action.y)
		return ui.down ~= nil or ui.layer > 0
	elseif action.released then
		local b = ui.down
		ui.down = nil
		if b and find(ui, action.x, action.y) == b then
			if b.enabled then
				M.kick(b)
				if b.sound ~= "none" then audio.play(b.sound or "click") end
				b.on(b)
			else
				M.kick(b, 0.03)
				audio.play("deny")
				if b.on_disabled then b.on_disabled(b) end
			end
			return true
		end
		return b ~= nil or ui.layer > 0
	end
	ui.hover = find(ui, action.x, action.y)
	return ui.layer > 0 or ui.down ~= nil
end

-- ---------------------------------------------------------------- сообщение внизу экрана
function M.toast(ui, root, L, str, y)
	for _, t in ipairs(ui.toasts) do gui.delete_node(t.node) end
	ui.toasts = {}
	local w = math.min(L.vw - 60, math.max(300, M.text_width(str, 26) + 70))
	local lines = M.text_width(str, 26) > L.vw - 130 and 2 or 1
	local g = M.group(root, L.vw / 2, (y or L.vh * 0.24) - 20)
	M.slice(g, "panel_dark", 0, 0, w, lines == 2 and 104 or 72)
	M.text(g, 0, 0, str, 26, { w = w - 50, h = 84, wrap = lines == 2, color = C.cream })
	gui.set_scale(g, V3(0.7, 0.7, 1))
	gui.animate(g, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.25)
	gui.animate(g, "position.y", y or L.vh * 0.24, gui.EASING_OUTQUAD, 0.25)
	ui.toasts[1] = { node = g, left = 2.2 + #str * 0.012 }
end

-- ---------------------------------------------------------------- корень экрана
-- корневой узел в координатах виртуального канваса, начало — левый нижний угол
function M.root(L)
	local n = gui.new_box_node(V3(L.ox, L.oy, 0), V3(L.vw, L.vh, 0))
	gui.set_pivot(n, gui.PIVOT_SW)
	gui.set_scale(n, V3(L.scale, L.scale, 1))
	gui.set_color(n, C.clear)
	return n
end

-- затемнение на всё окно, включая поля по краям
function M.shade(root, L, color)
	return M.box(root, L.vw / 2, L.vh / 2, L.window_w / L.scale + 4, L.window_h / L.scale + 4, color or C.shade)
end

-- центр узла в координатах канваса (родители без поворота)
function M.center(node)
	local x, y = 0, 0
	while node do
		local p, up = gui.get_position(node), gui.get_parent(node)
		if not up then break end -- корень: его сдвиг и масштаб — это уже окно
		local s = gui.get_scale(node)
		x, y = p.x + x * s.x, p.y + y * s.y
		node = up
	end
	return x, y
end

-- переключатель: items = { { id, label, icon, badge }, ... }
function M.segments(ui, parent, x, y, w, h, items, current, on)
	local step = w / #items
	for i, it in ipairs(items) do
		local active = it.id == current
		local holder = M.group(parent, x + (i - (#items + 1) / 2) * step, y)
		local node = M.slice(holder, active and "tab_on" or "tab_off", 0, 0, step - 8, h)
		M.icon_text(holder, it.icon, 0, 2, it.label, 27, { w = step - 44, color = active and C.white or C.soft })
		if it.badge and it.badge > 0 then M.badge(holder, step / 2 - 20, h / 2 - 8, it.badge, 32) end
		M.hot(ui, "seg_" .. it.id, node, function() if not active then on(it.id) end end, { holder = holder, sound = "tab" })
	end
end

-- окно по центру экрана: затемнение, панель, крестик. Возвращает { root, win, close() }
function M.modal(ui, root, L, w, h, opts)
	opts = opts or {}
	M.push_layer(ui)
	local m = { root = M.group(root) }
	gui.set_pivot(m.root, gui.PIVOT_SW)
	function m.close()
		if m.closed then return end
		m.closed = true
		M.pop_layer(ui)
		gui.delete_node(m.root)
		if opts.on_close then opts.on_close() end
	end
	M.hot(ui, "shade", M.shade(m.root, L), m.close, { still = true })
	m.win = M.group(m.root, L.vw / 2, L.vh / 2 + (opts.dy or 0))
	local back = opts.bare and M.box(m.win, 0, 0, w, h, C.clear) or M.slice(m.win, "panel_dark", 0, 0, w, h)
	M.hot(ui, "body", back, function() end, { still = true, sound = "none" })
	m.top = M.group(m.root, L.vw / 2, L.vh / 2 + (opts.dy or 0)) -- крестик поверх всего, что нарисуют в win
	if not opts.still then
		for _, n in ipairs({ m.win, m.top }) do
			gui.set_scale(n, V3(0.8, 0.8, 1))
			gui.animate(n, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.24)
		end
	end
	M.button(ui, "close", m.top, w / 2 - 34, h / 2 - 34, 66, 62, "red", { icon = "ic_close", icon_size = 36, on = m.close })
	return m
end

-- координаты указателя на канвасе
function M.pointer(L, action)
	return layout.to_virtual(L, action.screen_x or action.x or 0, action.screen_y or action.y or 0)
end

return M
