-- Подделка движка для LuaJIT: gui, msg, timer, window, sys. Гоняет настоящие экраны без сборки
-- (tools/test_screens.lua). Строже движка: чужая картинка, удалённый узел и nil падают сразу.
local E = { time = 0, comps = {}, errors = {}, window = { 720, 1280 }, max_nodes = 0 }

-- ---------------------------------------------------------------- vmath, hash
local function vec(t)
	return setmetatable(t, { __index = function(_, k) error("нет поля вектора: " .. tostring(k), 2) end,
		__add = function(a, b) return vec({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }) end })
end
local function num(v, what) if type(v) ~= "number" or v ~= v then error("не число: " .. what .. " = " .. tostring(v), 3) end return v end
vmath = {
	vector3 = function(x, y, z)
		if type(x) == "table" then return vec({ x = x.x, y = x.y, z = x.z }) end
		return vec({ x = num(x, "x"), y = num(y, "y"), z = num(z, "z") })
	end,
	vector4 = function(x, y, z, w) return vec({ x = num(x, "x"), y = num(y, "y"), z = num(z, "z"), w = num(w, "w") }) end,
}
function hash(s) return "#hash:" .. s end

-- ---------------------------------------------------------------- картинки атласов
local images = {}
for _, a in ipairs({ "ui", "heroes", "cards" }) do
	images[a] = {}
	for line in io.lines("assets/atlas/" .. a .. ".atlas") do
		local n = line:match('image:%s*".-([%w_]+)%.png"')
		if n then images[a][n] = true end
	end
end
images.foil = {}
E.images = images

-- ---------------------------------------------------------------- gui
local current -- компонент, чей код сейчас выполняется
local CONST = {}
gui = setmetatable({}, { __index = function(_, k)
	if k:match("^PIVOT_") or k:match("^EASING_") or k:match("^PLAYBACK_") or k:match("^TYPE_") then CONST[k] = CONST[k] or k; return CONST[k] end
	error("нет gui." .. tostring(k), 2)
end })

local function check(n)
	if type(n) ~= "table" or not n.is_node then error("не узел: " .. tostring(n), 3) end
	if n.deleted then error("узел удалён", 3) end
	if n.comp ~= current then error("чужой узел", 3) end
	return n
end
local function new(kind, pos, extra)
	local n = { is_node = true, kind = kind, comp = current, pos = vmath.vector3(pos), scale = vmath.vector3(1, 1, 1), rot = vmath.vector3(0, 0, 0),
		color = vmath.vector4(1, 1, 1, 1), outline = vmath.vector4(0, 0, 0, 0), children = {}, enabled = true, visible = true, pivot = "PIVOT_CENTER" }
	for k, v in pairs(extra) do n[k] = v end
	current.nodes[n] = true
	current.count = current.count + 1
	E.max_nodes = math.max(E.max_nodes, current.count)
	return n
end
function gui.new_box_node(pos, size) return new("box", pos, { size = vmath.vector3(size) }) end
function gui.new_text_node(pos, text)
	if type(text) ~= "string" then error("текст не строка: " .. type(text), 2) end
	return new("text", pos, { text = text, size = vmath.vector3(0, 0, 0), font = "main" })
end
local function remove(n)
	n.deleted = true
	current.nodes[n] = nil
	current.count = current.count - 1
	for c in pairs(n.children) do remove(c) end
end
function gui.delete_node(n)
	check(n)
	if n.parent then n.parent.children[n] = nil end
	remove(n)
end
function gui.set_parent(n, p)
	check(n); check(p)
	if n.parent then n.parent.children[n] = nil end
	n.parent = p
	p.children[n] = true
end
function gui.get_parent(n) return check(n).parent end
function gui.set_position(n, v) check(n).pos = vmath.vector3(v) end
function gui.get_position(n) return vmath.vector3(check(n).pos) end
function gui.set_scale(n, v) check(n).scale = vmath.vector3(v) end
function gui.get_scale(n) return vmath.vector3(check(n).scale) end
function gui.set_rotation(n, v) check(n).rot = v end
function gui.set_size(n, v) check(n).size = vmath.vector3(v) end
function gui.set_color(n, v) num(v.w, "w"); check(n).color = vmath.vector4(v.x, v.y, v.z, v.w) end
function gui.get_color(n) local c = check(n).color; return vmath.vector4(c.x, c.y, c.z, c.w) end
function gui.set_outline(n, v) check(n).outline = v end
function gui.set_shadow(n, v) check(n) num(v.w, "w") end
function gui.set_pivot(n, p) if not p then error("пустой pivot", 2) end check(n).pivot = p end
function gui.set_enabled(n, v) check(n).enabled = v end
function gui.set_visible(n, v) check(n).visible = v end
function gui.set_font(n, f) if f ~= "main" and f ~= "title" then error("нет шрифта " .. tostring(f), 2) end check(n).font = f end
function gui.get_font_resource(f) return f end
function gui.set_text(n, s) if type(s) ~= "string" then error("текст не строка", 2) end check(n).text = s end
function gui.get_text(n) return check(n).text end
function gui.set_line_break(n, v) check(n).wrap = v end
function gui.set_leading(n) check(n) end
function gui.set_slice9(n, v) num(v.w, "w"); check(n) end
function gui.get_type(n) return check(n).kind == "text" and gui.TYPE_TEXT or gui.TYPE_BOX end
function gui.set_texture(n, t)
	check(n)
	if not images[t] and not current.textures[t] then error("нет текстуры " .. tostring(t), 2) end
	n.texture = t
end
function gui.play_flipbook(n, a)
	check(n)
	if not (images[n.texture] and images[n.texture][a]) then error("нет картинки " .. tostring(n.texture) .. "/" .. tostring(a), 2) end
	n.image = a
end
function gui.set_material(n, m) if m ~= "foil" and m ~= "dissolve" and m ~= "flash" then error("нет материала " .. tostring(m), 2) end check(n).material = m end
function gui.reset_material(n) check(n).material = nil end
function gui.move_above(a, b) check(a); check(b); if a.parent ~= b.parent then error("move_above: разные родители", 2) end end
function gui.move_below(a, b) check(a); check(b); if a.parent ~= b.parent then error("move_below: разные родители", 2) end end
function gui.new_texture(id) current.textures[id] = true; return true end
function gui.delete_texture(id) current.textures[id] = nil end
function gui.get_tree(n)
	local r = {}
	local function walk(x) r[#r + 1] = x; for c in pairs(x.children) do walk(c) end end
	walk(check(n))
	return r
end
local PROP = { position = 1, scale = 1, color = 1, size = 1, outline = 1, euler = 1 }
local anims = {}
function gui.animate(n, prop, to, easing, dur, delay, cb, playback)
	check(n)
	local base, axis = prop:match("^(%w+)%.?(%w?)$")
	if not PROP[base] then error("нет свойства " .. prop, 2) end
	if axis ~= "" and type(to) ~= "number" or axis == "" and type(to) == "number" then error("animate " .. prop .. ": не тот тип", 2) end
	if not easing then error("animate: нет easing", 2) end
	num(dur, "dur")
	if playback then return end
	-- как в движке: новая анимация свойства стирает прежнюю. С задержкой это почти всегда ошибка: нужна W.seq
	for i = #anims, 1, -1 do
		local a = anims[i]
		if a.n == n and a.base == base and (a.axis == axis or a.axis == "" or axis == "") then
			if (delay or 0) > 0 and a.at > E.time + 1e-6 then error("animate " .. prop .. ": стирает анимацию, которая ещё идёт", 2) end
			table.remove(anims, i)
		end
	end
	anims[#anims + 1] = { n = n, base = base, axis = axis, to = to, at = E.time + dur + (delay or 0), cb = cb, comp = current }
end
function gui.cancel_animations(n, prop)
	check(n)
	local base, axis = (prop or ""):match("^(%w*)%.?(%w?)$")
	for i = #anims, 1, -1 do
		local a = anims[i]
		if a.n == n and (not prop or a.base == base and (axis == "" or a.axis == axis)) then table.remove(anims, i) end
	end
end

-- положение узла в канвасе (повороты не считаем)
function E.world(n)
	local x, y, sx, sy = 0, 0, 1, 1
	local a = {}
	while n do a[#a + 1] = n; n = n.parent end
	for i = #a, 1, -1 do
		x, y = x + a[i].pos.x * sx, y + a[i].pos.y * sy
		sx, sy = sx * a[i].scale.x, sy * a[i].scale.y
	end
	return x, y, sx, sy
end
function gui.pick_node(n, x, y)
	check(n)
	-- координаты экрана проекта → окно
	local wx, wy = x * E.window[1] / 720, y * E.window[2] / 1280
	local p = n
	while p do if not p.enabled then return false end p = p.parent end
	local cx, cy, sx, sy = E.world(n)
	local w, h = n.size.x * sx, n.size.y * sy
	if n.pivot == "PIVOT_SW" then cx, cy = cx + w / 2, cy + h / 2 end
	return math.abs(wx - cx) <= w / 2 and math.abs(wy - cy) <= h / 2
end

-- ---------------------------------------------------------------- прочие модули
local function ulen(s) return select(2, s:gsub("[^\128-\191]", "")) end
resource = { get_text_metrics = function(font, text, o)
	local px = font == "title" and 56 or 40
	local cw = px * 0.56
	if o and o.line_break then
		local lines, x, widest = 1, 0, 0
		for word in text:gmatch("%S+") do
			local w = ulen(word) * cw
			if x > 0 and x + cw + w > o.width then lines, x = lines + 1, 0 end
			x = x + (x > 0 and cw or 0) + w
			widest = math.max(widest, x)
		end
		return { width = widest, height = lines * px * 1.1 }
	end
	return { width = ulen(text) * cw, height = px * 1.1 }
end }
window = { WINDOW_EVENT_RESIZED = 1, WINDOW_EVENT_FOCUS_LOST = 2, WINDOW_EVENT_FOCUS_GAINED = 3, WINDOW_EVENT_ICONFIED = 4, WINDOW_EVENT_DEICONIFIED = 5,
	get_size = function() return E.window[1], E.window[2] end, set_listener = function(fn) E.listener = fn end }
E.config = {}
sys = {
	get_config_string = function(k, d) return E.config[k] or d end,
	get_config_int = function(k, d) return tonumber(E.config[k]) or d end,
	load_resource = function(p)
		local f = io.open((p:gsub("^/", "")), "rb")
		if not f then error("нет ресурса " .. p, 2) end
		f:close()
		return "data"
	end,
	get_sys_info = function() return { language = "en", device_language = "en" } end,
}
-- звуки: имя должно быть среди компонентов main/audio.go
local sounds = {}
for line in io.lines("main/audio.go") do local n = line:match('id: "([%w_]+)"'); if n then sounds[n] = true end end
sound = { play = function(url) if not sounds[url:match("#(.*)$")] then E.bad_sound = url end end, stop = function() end,
	set_gain = function() end, set_group_gain = function() end }
image = { load = function() return { width = 4, height = 4, type = "rgb", buffer = "x" } end }
socket = { gettime = function() return 1766600000 + E.time end }

local timers = {}
timer = { delay = function(sec, rep, fn)
	timers[#timers + 1] = { at = E.time + sec, fn = fn, comp = current, rep = rep and sec or nil }
	return #timers
end, cancel = function() end }

local queue = {}
msg = { post = function(url, id, message)
	local name = url:match("#(.*)$") or ""
	if name == "" then name = current.name end
	queue[#queue + 1] = { to = name, id = id, message = message or {}, engine = id == "enable" or id == "disable" or id:match("input_focus$") }
end }

-- ---------------------------------------------------------------- компоненты
local function call(comp, fn, ...)
	if not comp.env[fn] then return end
	local prev = current
	current = comp
	local ok, err = xpcall(function(...) return comp.env[fn](comp.self, ...) end, debug.traceback, ...)
	current = prev
	if not ok then error(comp.name .. "." .. fn .. ": " .. tostring(err), 0) end
	return err
end
E.call = call

function E.load(name, path)
	local env = setmetatable({}, { __index = _G })
	local chunk = assert(loadfile(path))
	setfenv(chunk, env)
	local comp = { name = name, env = env, self = {}, nodes = {}, count = 0, textures = {}, enabled = true, focus = false }
	E.comps[name] = comp
	E.order = E.order or {}
	E.order[#E.order + 1] = comp
	current = comp
	chunk()
	current = nil
	return comp
end
function E.init() for _, c in ipairs(E.order) do call(c, "init") end end

local function run_in(comp, fn, ...)
	local prev = current
	current = comp
	local ok, err = xpcall(fn, debug.traceback, ...)
	current = prev
	if not ok then error(comp.name .. ": " .. tostring(err), 0) end
end

function E.step(dt)
	dt = dt or 1 / 30
	E.time = E.time + dt
	local due = {}
	for i = #timers, 1, -1 do if timers[i].at <= E.time then table.insert(due, 1, table.remove(timers, i)) end end
	for _, t in ipairs(due) do run_in(t.comp, t.fn, t.comp.self) end
	local done = {}
	for i = #anims, 1, -1 do if anims[i].at <= E.time then table.insert(done, 1, table.remove(anims, i)) end end
	for _, a in ipairs(done) do
		if not a.n.deleted then
			local key = a.base == "position" and "pos" or a.base == "euler" and "rot" or a.base
			if a.axis == "" then a.n[key] = a.to else a.n[key][a.axis] = a.to end
			if a.cb then run_in(a.comp, a.cb, a.comp.self, a.n) end
		end
	end
	for _, c in ipairs(E.order) do if c.enabled then call(c, "update", dt) end end
	for _ = 1, 20 do
		if #queue == 0 then break end
		local q = queue
		queue = {}
		for _, m in ipairs(q) do
			local c = E.comps[m.to]
			if c then
				if m.id == "enable" then c.enabled = true elseif m.id == "disable" then c.enabled = false
				elseif m.id == "acquire_input_focus" then c.focus = true elseif m.id == "release_input_focus" then c.focus = false
				else call(c, "on_message", hash(m.id), m.message, "sender") end
			end
		end
	end
end
function E.run(sec) for _ = 1, math.ceil(sec * 30) do E.step() end end

-- ввод в координатах окна (снизу вверх)
local function action(x, y, extra)
	local a = { x = x * 720 / E.window[1], y = y * 1280 / E.window[2], screen_x = x, screen_y = y, dx = 0, dy = 0 }
	for k, v in pairs(extra or {}) do a[k] = v end
	return a
end
function E.input(x, y, extra)
	for _, c in ipairs(E.order) do
		if c.focus and c.enabled then call(c, "on_input", not (extra and extra.move) and hash("touch") or nil, action(x, y, extra)) end
	end
end
function E.tap(x, y)
	E.input(x, y, { pressed = true })
	E.step()
	E.input(x, y, { released = true })
	E.step()
end
function E.drag(x0, y0, x1, y1)
	E.input(x0, y0, { pressed = true })
	for i = 1, 8 do E.input(x0 + (x1 - x0) * i / 8, y0 + (y1 - y0) * i / 8, {}); E.step() end
	E.input(x1, y1, { released = true })
	E.step()
end
function E.event(id) run_in(E.comps.main, E.listener, E.comps.main.self, id, {}) end
function E.resize(w, h)
	E.window = { w, h }
	E.event(window.WINDOW_EVENT_RESIZED)
	E.step()
	E.step()
end

return E
