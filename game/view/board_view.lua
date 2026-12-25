-- Стол боя: герои, Командиры, энергия, колода, кнопки. Позиции — layout.slots(L).
-- build создаёт узлы один раз, sync обновляет их из state. Во время показа событий здоровье и Щит
-- двигает fx_player через set_hp / set_shield, чтобы число менялось в момент удара.
-- Ключи слотов: "A1".."A4", "B1".."B4" — герои, "A0"/"B0" — Командиры.
-- Слот: group (позиция; её двигает fx_player) → body (отклик на курсор) → рамка, портрет, числа.
local rules = require("game.core.rules")
local motion = require("game.view.motion")
local layout = require("game.view.layout")
local backdrop = require("game.view.backdrop")
local W = require("game.view.widgets")
local T = require("game.data.tuning")
local traits_db = require("game.data.traits_db")
local stages_db = require("game.data.stages_db")
local i18n = require("game.platform.i18n")
local app_state = require("game.app_state")

local M = {}
local C = W.C
local V3, V4 = vmath.vector3, vmath.vector4

local KEYS = { "A0", "A1", "A2", "A3", "A4", "B0", "B1", "B2", "B3", "B4" }
M.KEYS = KEYS

function M.commander_image(side)
	if side == "A" then return "cmdr_player" end
	local st = app_state.stage
	return st and st.enemy and st.enemy.commander or "cmdr_goblin"
end

-- ---------------------------------------------------------------- build
local function build_status(root, image, x, y)
	local g = W.group(root, x, y)
	W.icon(g, "badge_round", 0, 0, 38)
	W.icon(g, image, 0, 2, 25)
	local t = W.text(g, 11, -11, "", 20, {})
	W.show(g, true)
	gui.set_enabled(g, false)
	return { group = g, text = t, on = false }
end

local function build_unit(bv, S, side, index)
	local cmd = index == 0
	local ally = side == "A"
	local pos = cmd and (ally and S.commander.ally or S.commander.enemy) or (ally and S.ally or S.enemy)[index]
	local w, h = cmd and pos.w or S.slot_w, cmd and pos.h or S.slot_h
	local key = side .. index

	local outer = W.group(bv.root, pos.x, pos.y)
	local shadow = W.sprite(outer, "ui", "card_shadow", 3, -8, w * 1.24, h * 1.2, V4(1, 1, 1, 0.4))
	local body = W.group(outer)
	local frame = W.sprite(body, "ui", ally and "slot_ally" or "slot_enemy", 0, 0, w, h)
	local ps = cmd and math.min(w - 30, h - 40) or math.min(w - 32, h - 52)
	local portrait = W.sprite(body, "heroes", cmd and M.commander_image(side) or "warrior", 0, cmd and 4 or 3, ps, ps)

	local hs = math.floor(h * (cmd and 0.32 or 0.27))
	local hx, hy = w / 2 - hs * 0.42, -h / 2 + hs * 0.44
	local heart = W.icon(body, ally and "heart_green" or "heart_red", hx, hy, hs)
	local hp = W.text(body, hx, hy + 1, "0", hs * 0.60, { w = hs * 0.86 })
	local shield = W.icon(body, "shield_chip", -hx, hy, hs)
	local shield_text = W.text(body, -hx, hy + 1, "0", hs * 0.56, { w = hs * 0.8 })

	local u = {
		key = key, side = side, index = index, commander = cmd or nil, center = pos, w = w, h = h, ps = ps,
		group = outer, body = body, shadow = shadow, frame = frame, portrait = portrait,
		heart = heart, hp = hp, shield = shield, shield_text = shield_text, hx = hx, hy = hy,
		portrait_img = cmd and M.commander_image(side) or nil,
		hs = motion.preset("ui", 0), ks = motion.preset("kick_s", 0), kr = motion.preset("kick_r", 0),
	}
	local sy = h / 2 - 14
	u.statuses = { poison = build_status(body, "ic_poison", cmd and 0 or -38, sy) }
	if not cmd then
		u.statuses.ice = build_status(body, "ic_ice", 0, sy)
		u.statuses.fist = build_status(body, "ic_fist", 38, sy)
		u.role = W.icon(body, "role_fighter", -w / 2 + 20, h / 2 - 20, 34)
		u.star = W.icon(body, "ic_star", w / 2 - 20, h / 2 - 20, 34)
	end
	bv.slots[key] = u
end

local function build_energy(bv, S)
	local e, size = S.energy, S.energy_crystal
	local step = size * 1.04
	bv.energy = { nodes = {}, pos = {}, img = {}, size = size, max = T.energy }
	W.slice(bv.root, "panel_inset", e.x, e.y - 6, step * T.energy + 34, size + 54, V4(1, 1, 1, 0.82))
	for i = 1, T.energy do
		local x = e.x + (i - (T.energy + 1) / 2) * step
		bv.energy.pos[i] = { x = x, y = e.y + 8 }
		bv.energy.nodes[i] = W.icon(bv.root, "crystal_on", x, e.y + 8, size)
	end
	bv.energy.count = W.text(bv.root, e.x, e.y - size * 0.72, "", 25, { color = C.blue })
end

local function build_deck(bv, S)
	local d = S.deck
	for i = 2, 1, -1 do W.sprite(bv.root, "ui", "card_back", d.x + i * 3, d.y - i * 3, d.w, d.h) end
	local back = W.sprite(bv.root, "ui", "card_back", d.x, d.y, d.w, d.h)
	W.icon(bv.root, "badge_round", d.x + d.w * 0.42, d.y - d.h * 0.42, 38)
	local count = W.text(bv.root, d.x + d.w * 0.42, d.y - d.h * 0.42, "0", 21, { w = 30 })
	bv.deck = { back = back, count = count }
end

-- номер этапа и глава, черта Командира, Ярость
local function build_hud(self, bv, S)
	local stage = app_state.stage or stages_db.get(1)
	local no = app_state.stage_no or 1
	local st = S.stage
	W.slice(bv.root, "panel_dark", st.x + st.w / 2, st.y - 12, st.w, 74, V4(1, 1, 1, 0.9))
	W.text(bv.root, st.x + 20, st.y + 4, i18n.t("stage", { n = no }), 27, { align = "left", w = st.w - 74, color = stage.boss and C.red or C.gold })
	W.text(bv.root, st.x + 20, st.y - 27, i18n.t("chapter_" .. stages_db.chapter(no).id), 18, { align = "left", w = st.w - 40, color = C.soft })
	if stage.boss then W.icon(bv.root, "skull", st.x + st.w - 32, st.y + 2, 38) end

	local trait = stage.enemy and stage.enemy.trait
	if trait then
		local tr = S.trait
		local def = traits_db.traits[trait]
		local g = W.group(bv.root, tr.x, tr.y)
		local bg
		if tr.wide then
			bg = W.slice(g, "panel_dark", tr.w / 2 - tr.size / 2, 0, tr.w + 16, tr.size + 28)
			W.text(g, tr.size / 2 + 10, 22, i18n.t("trait_" .. trait), 24, { align = "left", w = tr.w - tr.size - 14, color = C.gold })
			W.text(g, (tr.w) / 2 + 6, -16, i18n.t("trait_" .. trait .. "_text"), 17,
				{ w = tr.w - tr.size - 12, h = 48, wrap = true, color = C.cream, outline = false })
			W.icon(g, def.icon, 0, 0, tr.size * 0.8)
		else
			bg = W.icon(g, "badge_round", 0, 0, tr.size + 8)
			W.icon(g, def.icon, 0, 1, tr.size * 0.62)
			W.text(g, 0, -tr.size * 0.72, i18n.t("trait_" .. trait), 19, { w = tr.w, color = C.gold })
		end
		bv.trait = { group = g, x = tr.x, y = tr.y }
		if not tr.wide then
			W.hot(self.ui, "trait", bg, function()
				W.toast(self.ui, bv.root, bv.L, i18n.t("trait_" .. trait .. "_text"), S.field.y)
			end, { holder = g })
		end
	end

	local fb = S.fury_badge
	local g = W.group(bv.root, fb.x, fb.y)
	W.slice(g, "panel_dark", 0, 0, fb.w, fb.h + 8, V4(1, 0.55, 0.5, 1))
	W.icon(g, "ic_fire", -fb.w * 0.22, 1, fb.h * 0.72)
	bv.fury = { group = g, text = W.text(g, fb.w * 0.16, 1, "", 27, { color = C.gold }) }
	gui.set_enabled(g, false)
end

local function build_buttons(self, bv, S)
	local act = self.actions or {}
	local e, m = S.end_turn, S.mulligan
	bv.btn = {
		end_turn = W.button(self.ui, "end_turn", bv.root, e.x, e.y, e.w, e.h, "green",
			{ label = i18n.t("end_turn"), px = 29, on = act.end_turn or function() end, on_disabled = function() end }),
		mulligan = W.button(self.ui, "mulligan", bv.root, m.x, m.y, m.w, m.h, "blue",
			{ icon = "ic_refresh", icon_size = 42, sub = i18n.t("mulligan"), px = 30, on = act.mulligan or function() end, on_disabled = function() end }),
	}
	W.icon(bv.btn.mulligan.holder, "crystal_on", m.w / 2 - 12, m.h / 2 - 8, 34)
	W.text(bv.btn.mulligan.holder, m.w / 2 - 12, m.h / 2 - 8, T.mulligan_cost, 21)
end

-- строка подсказки: название и действие карты, обучение, причина отказа
local function build_hint(bv, S)
	local h = S.hint
	local g = W.group(bv.root, h.x, h.y)
	W.slice(g, "panel_dark", 0, 0, h.w, h.h, V4(1, 1, 1, 0.94))
	local tall = h.h > 120
	local title = W.text(g, 0, tall and h.h / 2 - 32 or h.h / 2 - 25, "", 26, { w = h.w - 40, color = C.gold })
	local text = W.text(g, 0, tall and -16 or -13, "", 22, { w = h.w - 40, h = h.h - (tall and 74 or 50), wrap = true, color = C.cream, outline = false })
	local solo = W.text(g, 0, 0, "", 25, { w = h.w - 40, h = h.h - 24, wrap = true, color = C.cream, outline = false })
	bv.hint = { group = g, title = title, text = text, solo = solo, a = 0 }
	gui.set_enabled(g, false)
end

function M.build(self, L, state)
	local old = self.bv
	-- Пока новый стол не построен, self.bv = nil: узлы удаляются в конце кадра,
	-- и update не должен трогать уже удалённые.
	self.bv, self.hv = nil, nil
	if old and old.root then gui.delete_node(old.root) end
	self.ui = W.ui()
	local bv = { L = L, slots = {}, token = (old and old.token or 0) + 1, t = 0 }
	bv.root = W.root(L)
	local S = layout.slots(L)
	bv.S = S

	local ch = stages_db.chapter(app_state.stage_no or 1)
	backdrop.build(self, bv.root, L, ch.bg, ch.tint)

	local f = S.field
	W.sprite(bv.root, "ui", "card_shadow", f.x + 6, f.y - 14, f.w * 1.05, f.h * 1.10, V4(1, 1, 1, 0.6))
	W.slice(bv.root, "parchment", f.x, f.y, f.w, f.h, V4(ch.tint[1], ch.tint[2], ch.tint[3], 1))

	bv.enemy_hand = { nodes = {}, count = -1, x = S.enemy_hand.x, y = S.enemy_hand.y,
		w = L.landscape and 44 or 38, h = L.landscape and 62 or 53 }
	bv.hand_layer = W.group(bv.root)
	gui.set_pivot(bv.hand_layer, gui.PIVOT_SW)

	for i = 1, 4 do build_unit(bv, S, "A", i); build_unit(bv, S, "B", i) end
	build_unit(bv, S, "A", 0)
	build_unit(bv, S, "B", 0)
	build_energy(bv, S)
	build_deck(bv, S)
	self.bv = bv
	build_hud(self, bv, S)
	build_buttons(self, bv, S)
	build_hint(bv, S)
	if state then M.sync(self, state) end
	return bv
end

-- ---------------------------------------------------------------- подсказка
-- title + text — карта; только text — сообщение; без аргументов — спрятать
function M.hint(self, title, text)
	local h = self.bv and self.bv.hint
	if not h then return end
	local key = (title or "") .. "|" .. (text or "")
	if h.key == key then return end
	h.key = key
	local on = text ~= nil
	if on then
		W.set_text(h.title, title or "")
		W.set_text(h.text, title and text or "")
		W.set_text(h.solo, title and "" or text)
	end
	if on ~= h.on then
		h.on = on
		gui.set_enabled(h.group, on)
		if on then
			gui.set_scale(h.group, V3(0.94, 0.94, 1))
			gui.animate(h.group, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.18)
		end
	end
end

-- ---------------------------------------------------------------- sync
local function set_status(s, on, value)
	if s.on ~= on then
		s.on = on
		gui.set_enabled(s.group, on)
		if on then
			gui.set_scale(s.group, V3(0.3, 0.3, 1))
			gui.animate(s.group, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.3)
		end
	end
	if on then W.set_text(s.text, value) end
end

function M.set_hp(self, key, hp)
	local u = self.bv and self.bv.slots[key]
	if not u then return end
	hp = math.max(0, hp or 0)
	W.set_text(u.hp, hp)
	gui.set_color(u.hp, hp <= 2 and C.gold or C.white)
	u.low = hp > 0 and hp <= (u.commander and 5 or 2)
end

function M.set_shield(self, key, n)
	local u = self.bv and self.bv.slots[key]
	if not u then return end
	n = n or 0
	W.show(u.shield, n > 0)
	W.show(u.shield_text, n > 0)
	if n > 0 then W.set_text(u.shield_text, n) end
end

-- пустой слот на месте погибшего
function M.set_empty(u)
	u.empty = true
	if u.frame_img ~= "slot_empty" then u.frame_img = "slot_empty"; gui.play_flipbook(u.frame, "slot_empty") end
	for _, n in ipairs({ u.portrait, u.heart, u.hp, u.shield, u.shield_text, u.role, u.star }) do W.show(n, false) end
	for _, s in pairs(u.statuses) do set_status(s, false) end
end

local function sync_unit(self, u, unit, side)
	if not unit or (not u.commander and not unit.alive) then M.set_empty(u); return end
	u.empty = nil
	W.show(u.portrait, true); W.show(u.heart, true); W.show(u.hp, true)
	gui.reset_material(u.portrait)
	gui.set_color(u.portrait, C.white)
	gui.set_color(u.heart, C.white)
	local team = side == "A" and "ally" or "enemy"
	local frame = (unit.role == "tank" and "slot_tank_" or "slot_") .. team
	if u.frame_img ~= frame then u.frame_img = frame; gui.play_flipbook(u.frame, frame) end
	if not u.commander then
		local img = unit.skin or unit.def
		if u.portrait_img ~= img then u.portrait_img = img; gui.play_flipbook(u.portrait, img) end
		W.show(u.role, true)
		if u.role_img ~= unit.role then u.role_img = unit.role; gui.play_flipbook(u.role, "role_" .. unit.role) end
		W.show(u.star, unit.golden == true)
		local st = unit.statuses
		set_status(u.statuses.ice, st.atk_mod ~= nil, st.atk_mod and st.atk_mod.v or 0)
		set_status(u.statuses.fist, st.strike_bonus ~= nil, "+" .. tostring(st.strike_bonus or 0))
	end
	local poison = unit.statuses and unit.statuses.poison
	set_status(u.statuses.poison, poison ~= nil, poison and poison.turns or 0)
	M.set_hp(self, u.key, unit.hp)
	M.set_shield(self, u.key, unit.shield)
end

-- энергия, колоды, рука врага, Ярость: меняются сразу, не дожидаясь показа событий
function M.sync_side(self, state)
	local bv = self.bv
	if not bv then return end
	local side = state.sides.A
	local e = bv.energy
	local energy = state.active == "A" and side.energy or 0
	for i, node in ipairs(e.nodes) do
		local img = i <= energy and "crystal_on" or "crystal_off"
		if e.img[i] ~= img then
			e.img[i] = img
			gui.play_flipbook(node, img)
			gui.set_scale(node, V3(1.4, 1.4, 1))
			gui.animate(node, "scale", V3(1, 1, 1), gui.EASING_OUTBACK, 0.25, (i - 1) * 0.03)
		end
	end
	W.set_text(e.count, energy .. "/" .. math.max(T.energy, energy))
	W.set_text(bv.deck.count, #side.deck)

	local eh = bv.enemy_hand
	local n = math.min(#state.sides.B.hand, 6)
	if n ~= eh.count then
		for _, node in ipairs(eh.nodes) do gui.delete_node(node) end
		eh.nodes = {}
		local step = eh.w * 0.44
		for i = 1, n do
			local k = i - (n + 1) / 2
			local node = W.sprite(bv.hand_layer, "ui", "card_back_enemy", eh.x + k * step, eh.y - math.abs(k) * 1.6, eh.w, eh.h)
			gui.set_rotation(node, V3(0, 0, k * 5))
			eh.nodes[i] = node
		end
		eh.count = n
	end

	local fury = rules.fury(state)
	if bv.fury.v ~= fury then
		bv.fury.v = fury
		gui.set_enabled(bv.fury.group, fury > 0)
		if fury > 0 then W.set_text(bv.fury.text, "+" .. fury) end
	end
end

function M.sync(self, state)
	local bv = self.bv
	if not bv or not state then return end
	for i = 1, 4 do
		sync_unit(self, bv.slots["A" .. i], state.sides.A.heroes[i], "A")
		sync_unit(self, bv.slots["B" .. i], state.sides.B.heroes[i], "B")
	end
	sync_unit(self, bv.slots.A0, state.sides.A.commander, "A")
	sync_unit(self, bv.slots.B0, state.sides.B.commander, "B")
	M.sync_side(self, state)
end

-- кристаллы летят в сыгранную карту: from — сколько энергии было, n — цена
function M.fly_energy(self, from, n, x, y)
	local bv = self.bv
	if not bv or motion.reduced then return end
	local token = bv.token
	for k = 0, n - 1 do
		local p = bv.energy.pos[math.max(1, math.min(bv.energy.max, from - k))]
		local node = W.icon(bv.root, "crystal_on", p.x, p.y, bv.energy.size)
		gui.animate(node, "position.x", x, gui.EASING_INQUAD, 0.22, k * 0.04)
		gui.animate(node, "position.y", y, gui.EASING_INBACK, 0.22, k * 0.04)
		gui.animate(node, "scale", V3(0.45, 0.45, 1), gui.EASING_INQUAD, 0.22, k * 0.04, function()
			if self.bv and self.bv.token == token then gui.delete_node(node) end
		end)
	end
end

-- ---------------------------------------------------------------- отклик слотов
function M.raise_slot(self, key, dy)
	local u = self.bv and self.bv.slots[key]
	if not u then return end
	local was = u.raise or 0
	u.raise = dy or 0
	if u.raise > was then M.kick_slot(self, key) end
end

function M.kick_slot(self, key, strength)
	local u = self.bv and self.bv.slots[key]
	if not u or motion.reduced then return end
	motion.kick(u.ks, -(strength or 0.05) * 22)
	motion.kick(u.kr, (u.index % 2 == 0 and 1 or -1) * 3 * 20)
end

-- слот под стрелкой прицела
function M.set_focus(self, key)
	local bv = self.bv
	if not bv then return end
	if bv.focus ~= key and key then M.kick_slot(self, key, 0.04) end
	bv.focus = key
end

-- ---------------------------------------------------------------- кнопки
function M.set_buttons(self, flags)
	local bv = self.bv
	if not bv or not bv.btn then return end
	for name, b in pairs(bv.btn) do
		local on = flags[name] and true or false
		if b.enabled ~= on or not b.inited then
			b.enabled, b.inited = on, true
			gui.play_flipbook(b.node, "btn_" .. (on and b.style or "grey"))
			local col = on and C.white or C.grey
			if b.label then gui.set_color(b.label, col) end
			if b.sub then gui.set_color(b.sub, on and C.cream or C.grey) end
		end
	end
	bv.btn.end_turn.pulse = flags.hint_end and true or false
end

-- ---------------------------------------------------------------- тряска экрана
-- Копится от ударов и быстро затухает; в режиме «меньше движения» её нет.
function M.add_shake(self, amount)
	local bv = self.bv
	if not bv or motion.reduced then return end
	bv.shake = math.min(14, (bv.shake or 0) + (amount or 4))
end

local function apply_shake(bv, dt)
	local s = bv.shake or 0
	if s <= 0.05 then
		if bv.shaking then
			bv.shaking = false
			gui.set_position(bv.root, V3(bv.L.ox, bv.L.oy, 0))
		end
		bv.shake = 0
		return
	end
	bv.shaking = true
	bv.shake = s * math.exp(-dt * 11)
	local k = s * bv.L.scale
	-- случайность только визуальная
	gui.set_position(bv.root, V3(bv.L.ox + (math.random() * 2 - 1) * k, bv.L.oy + (math.random() * 2 - 1) * k, 0))
end

-- ---------------------------------------------------------------- update
function M.update(self, dt, state)
	local bv = self.bv
	if not bv then return end
	bv.t = bv.t + dt
	apply_shake(bv, dt)
	W.update(self.ui, dt)
	local p = self.hv and self.hv.pointer
	local live = p and p.live
	local under = live and M.slot_at(self, p.x, p.y)

	for _, key in ipairs(KEYS) do
		local u = bv.slots[key]
		local alive = not u.empty
		local target = 0
		if alive and under == u then target = 1 end
		if alive and bv.focus == key then target = 1.7 end
		local hs = motion.step(u.hs, target + (u.raise or 0) / 20, dt)
		local ks = motion.step(u.ks, 0, dt)
		local kr = motion.step(u.kr, 0, dt)
		local tilt = 0
		if live and under == u then tilt = motion.clamp((p.x - u.center.x) / (u.w * 0.5), -1, 1) end
		u.tilt = (u.tilt or 0) + (tilt - (u.tilt or 0)) * math.min(1, dt * 10)
		local s = 1 + 0.045 * hs + ks
		-- живые герои чуть дышат, каждый в своей фазе
		local br = alive and not motion.reduced and 0.006 * math.sin(bv.t * 1.9 + u.center.x * 0.02 + u.center.y) or 0
		gui.set_scale(u.body, V3((s - br) * (1 - 0.03 * math.abs(u.tilt)), s + br, 1))
		gui.set_position(u.body, V3(0, 6 * hs, 0))
		gui.set_rotation(u.body, V3(0, 0, -u.tilt * 2.5 + kr))
		gui.set_position(u.shadow, V3(3 - u.tilt * 6, -8 - 5 * hs, 0))
		W.alpha(u.shadow, alive and 0.4 or 0.12)
		-- мало здоровья — сердце бьётся
		if u.low and alive and not u.heart_busy then
			local b = 1 + 0.10 * math.max(0, math.sin(bv.t * 7))
			gui.set_scale(u.heart, V3(b, b, 1))
		end
	end
	if bv.fury.v and bv.fury.v > 0 then
		local s = 1 + 0.03 * math.sin(bv.t * 5)
		gui.set_scale(bv.fury.group, V3(s, s, 1))
	end
end

-- слот под точкой канваса
function M.slot_at(self, x, y)
	local bv = self.bv
	if not bv then return nil end
	for _, key in ipairs(KEYS) do
		local u = bv.slots[key]
		if u and math.abs(x - u.center.x) <= u.w / 2 and math.abs(y - u.center.y) <= u.h / 2 then return u end
	end
	return nil
end

return M
