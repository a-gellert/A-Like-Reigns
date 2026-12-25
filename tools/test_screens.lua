-- Проверка экранов без сборки: настоящие main.script и GUI на подделке движка (tools/engine_mock.lua).
-- Проходит вкладки, окна, выбор отряда, бои, итог на разных окнах и языках; следит, чтобы кнопки
-- не выходили за экран и не перекрывали друг друга, а узлов хватало.
package.path = "./?.lua;" .. package.path
local E = require("tools.engine_mock")
local app_state = require("game.app_state")
local economy = require("game.meta.economy")
local campaign = require("game.meta.campaign")
local i18n = require("game.platform.i18n")
local W = require("game.view.widgets")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback() end)
	if ok then passed = passed + 1; print("ok   " .. name)
	else failed = failed + 1; print("FAIL " .. name .. "\n" .. tostring(err)) end
end
local function truthy(v, m) if not v then error(m or "ожидалось значение", 2) end return v end

for _, c in ipairs({ { "battle", "game/gui/battle.gui_script" }, { "draft", "game/gui/draft.gui_script" }, { "menu", "game/gui/menu.gui_script" }, { "main", "main/main.script" } }) do
	E.load(c[1], c[2])
end
E.init()
E.run(0.5)

local function screen() return E.comps[app_state.screen] end
local function ui() return screen().self.ui end

local function rect(b)
	local x, y, sx, sy = E.world(b.node)
	local w, h = b.node.size.x * math.abs(sx), b.node.size.y * math.abs(sy)
	return { id = b.id, x0 = x - w / 2, x1 = x + w / 2, y0 = y - h / 2, y1 = y + h / 2, x = x, y = y }
end
local function find(id)
	for i = #ui().list, 1, -1 do local b = ui().list[i]; if b.id == id and b.layer == ui().layer then return b end end
end
local function press(id)
	local b = truthy(find(id), "нет кнопки " .. id .. " на экране " .. app_state.screen)
	local r = rect(b)
	E.tap(r.x, r.y)
	E.run(0.3)
end

-- кнопки верхнего слоя в окне и не перекрываются
local function check_buttons(where)
	local list = {}
	for _, b in ipairs(ui().list) do
		if b.layer == ui().layer and b.id ~= "shade" and b.id ~= "body" and b.id ~= "chest_tap" then list[#list + 1] = rect(b) end
	end
	for i, a in ipairs(list) do
		if a.x0 < -2 or a.y0 < -2 or a.x1 > E.window[1] + 2 or a.y1 > E.window[2] + 2 then
			error(("%s: «%s» за краем (%d..%d, %d..%d)"):format(where, a.id, a.x0, a.x1, a.y0, a.y1))
		end
		for j = i + 1, #list do
			local b = list[j]
			local ox, oy = math.min(a.x1, b.x1) - math.max(a.x0, b.x0), math.min(a.y1, b.y1) - math.max(a.y0, b.y0)
			if ox > 6 and oy > 6 then error(("%s: «%s» перекрывает «%s» на %dx%d"):format(where, a.id, b.id, ox, oy)) end
		end
	end
	return #list
end

local SIZES = { { 720, 1280 }, { 390, 844 }, { 360, 640 }, { 768, 1024 }, { 1600, 900 }, { 844, 390 }, { 1024, 768 }, { 1920, 1080 } }

test("первый запуск: сразу бой 1", function()
	truthy(app_state.screen == "battle" and app_state.stage_no == 1, "экран " .. app_state.screen)
	check_buttons("бой 1")
end)

-- бой доигрывает бот тем же путём, что и игрок: карта → событие → показ
local function play_battle(turn_at)
	local s = screen().self
	s.autoplay = true
	for k = 1, 900 do
		E.run(0.4)
		if s.result then break end
		if not s.fx and not s.bot_pending then E.call(E.comps.battle, "on_message", hash("unpaused"), {}, "") end
		if k == turn_at then E.resize(E.window[2], E.window[1]) end -- поворот посреди боя
	end
	s.autoplay = false
	return truthy(s.result, "бой не закончился")
end

test("игрок перетаскивает карту на врага", function()
	local s = screen().self
	local st = app_state.match
	local before = #st.sides.A.hand
	local L = s.bv.L
	local function pt(x, y) return L.ox + x * L.scale, L.oy + y * L.scale end
	local played
	for _, uid in ipairs(s.hv.order) do
		local c = s.hv.cards[uid]
		if st.cards[uid].def:match("^warrior") then
			local x0, y0 = pt(c.x, c.y)
			local t = s.bv.slots.B1.center
			local x1, y1 = pt(t.x, t.y)
			E.drag(x0, y0, x1, y1)
			played = true
			break
		end
	end
	truthy(played, "в руке нет карты Воина")
	E.run(2)
	truthy(#st.sides.A.hand == before - 1, "карта не сыграна")
end)

test("настройки в бою: звук, язык, закрыть", function()
	press("gear")
	truthy(app_state.paused, "нет паузы")
	check_buttons("настройки")
	press("sound"); press("sound"); press("language"); press("close")
	E.run(0.3)
	truthy(not app_state.paused, "пауза осталась")
	app_state.progress.settings.lang = "ru"
	i18n.set_language("ru")
end)

test("бой 1 доигран, награда и переход к бою 2", function()
	play_battle()
	if app_state.match.winner == "B" then
		check_buttons("второе дыхание")
		press("accept")
		E.run(1)
	end
	E.run(2)
	check_buttons("итог 1")
	truthy(app_state.report, "нет отчёта")
	press("next")
	E.run(1)
	truthy(app_state.screen == "draft" or app_state.screen == "battle", "экран " .. app_state.screen)
end)

-- богатый прогресс для проверки всех экранов
local function rich(stage)
	local p = campaign.new_progress()
	p.stage, p.ftue_done, p.gold = stage, true, 12345
	campaign.unlock_new(p)
	for i = 1, stage - 1 do p.stars["s" .. i] = i % 3 + 1 end
	for i, id in ipairs(p.unlocked) do p.heroes[id] = { lvl = (i - 1) % 7 + 1, cards = i * 6 } end
	p.spells.lightning, p.spells.aegis = 5, 3
	p.settings.lang = i18n.get_language()
	economy.refresh_day(p, app_state.now())
	return p
end

for _, lang in ipairs({ "ru", "en", "pt", "tr" }) do
	for _, size in ipairs(SIZES) do
		local where = lang .. " " .. size[1] .. "x" .. size[2]
		test("меню и отряд " .. where, function()
			i18n.set_language(lang)
			app_state.progress = rich(size[1] > size[2] and 18 or 45)
			app_state.progress.settings.lang = lang
			E.resize(size[1], size[2])
			E.call(E.comps.main, "on_message", hash("to_menu"), {}, "")
			E.run(0.6)
			truthy(app_state.screen == "menu", "не меню")
			check_buttons(where .. " поход")
			press("prev")
			check_buttons(where .. " поход, прошлая глава")
			press("tab_heroes")
			check_buttons(where .. " герои")
			press("hero_paladin")
			check_buttons(where .. " паладин")
			if find("upgrade") and find("upgrade").enabled then press("upgrade") end
			E.run(0.8)
			press("close")
			press("hero_alchemist"); press("close")
			press("seg_spells")
			check_buttons(where .. " заклинания")
			press("cmd_up")
			press("spell_meteor")
			check_buttons(where .. " метеор")
			press("upgrade")
			press("close")
			press("slot_1"); press("spell_meteor")
			truthy(app_state.progress.slots[1] == "meteor", "заклинание не встало в ячейку")
			press("tab_shop")
			check_buttons(where .. " лавка")
			press("chest_free")
			E.run(4)
			check_buttons(where .. " сундук")
			press("chest_close")
			press("offer_1")
			E.run(2)
			press("chest_close")
			check_buttons(where .. " лавка после")
			press("tab_quests")
			check_buttons(where .. " задания")
			press("calendar")
			E.run(2)
			press("chest_close")
			for _, q in ipairs(app_state.progress.daily.quests) do q.have = economy.quest_def(q.q).goal end
			press("tab_home"); press("tab_quests")
			press("quest_1"); press("quest_2"); press("quest_3"); press("quest_bonus")
			E.run(4)
			press("chest_close")
			press("gear")
			check_buttons(where .. " настройки")
			press("reset")
			check_buttons(where .. " сброс")
			press("no")
			press("close")
			press("tab_home")
			press("fight")
			E.run(0.6)
			truthy(app_state.screen == "draft", "не выбор отряда")
			check_buttons(where .. " отряд")
			press("golden")
		end)
	end
end

test("покупки: каталог площадки, все товары видны", function()
	local iap = require("game.platform.iap")
	local EC = require("game.data.economy")
	local real = iap.supported
	iap.supported = function() return true end
	for _, d in ipairs(EC.IAP) do iap.catalog[d.id] = { price = "149 YAN", value = 149 } end
	for _, lang in ipairs({ "ru", "tr" }) do
		for _, size in ipairs(SIZES) do
			i18n.set_language(lang)
			app_state.progress = rich(9)
			E.resize(size[1], size[2])
			E.call(E.comps.main, "on_message", hash("to_menu"), {}, "")
			E.run(0.4)
			press("tab_shop")
			press("seg_purchases")
			check_buttons(lang .. " покупки " .. size[1] .. "x" .. size[2])
			for _, d in ipairs(EC.IAP) do truthy(find("iap_" .. d.id), "нет товара " .. d.id) end
			press("seg_chests")
		end
	end
	iap.supported, iap.catalog = real, {}
end)

test("бои на каждой главе: показ событий до конца, итог, сундук", function()
	i18n.set_language("ru")
	for i, stage in ipairs({ 2, 5, 10, 13, 20, 23, 30, 35, 40, 45 }) do
		local size = SIZES[(i - 1) % #SIZES + 1]
		app_state.progress = rich(stage)
		for _, id in ipairs(app_state.progress.unlocked) do app_state.progress.heroes[id].lvl = 7 end
		E.resize(size[1], size[2])
		E.call(E.comps.main, "on_message", hash("to_menu"), {}, "")
		E.run(0.3)
		press("fight")
		E.run(0.3)
		local n = 0
		for _, id in ipairs(screen().self.pool) do
			if #screen().self.selected < 4 then press("hero_" .. id) end
		end
		press("fight")
		E.run(0.4)
		truthy(app_state.screen == "battle", "этап " .. stage .. ": экран " .. app_state.screen)
		check_buttons("бой " .. stage)
		play_battle(6)
		if app_state.match.winner == "B" then
			if stage % 2 == 0 then
				press("revive")
				E.run(3)
				truthy(app_state.match.phase == "main", "не ожил")
				play_battle()
			else
				press("accept")
			end
			E.run(1)
		end
		E.run(2.5)
		check_buttons("итог " .. stage)
		truthy(app_state.report, "нет отчёта")
		if find("double") then press("double"); E.run(1) end
		press("next")
		E.run(5)
		if find("chest_close") then press("chest_close") end
		E.run(0.5)
		truthy(app_state.screen ~= "battle", "этап " .. stage .. ": остались в бою")
	end
	print("     узлов на экране: до " .. E.max_nodes)
	truthy(E.max_nodes < 1900, "узлов слишком много: " .. E.max_nodes)
end)

test("сдаться: поражение с наградой и возврат в меню", function()
	app_state.progress = rich(8)
	app_state.draft_stage = 8
	E.resize(720, 1280)
	E.call(E.comps.main, "on_message", hash("draft_done"), { heroes = { "paladin", "warrior", "pyromancer", "priestess" } }, "")
	E.run(1)
	-- поворот экрана при открытых настройках: окно и пауза остаются
	press("gear")
	E.resize(1600, 900); E.run(0.3)
	truthy(find("close") and app_state.paused, "окно настроек пропало при повороте")
	press("close")
	truthy(not app_state.paused, "пауза осталась после закрытия")
	E.resize(720, 1280); E.run(0.3)
	press("gear"); press("give_up")
	E.run(2)
	truthy(app_state.report and not app_state.report.won, "нет отчёта о поражении")
	press("to_menu")
	E.run(1)
	truthy(app_state.screen == "menu", "не меню")
	truthy(app_state.progress.fails == 1, "поражение не засчитано")
end)

test("скрытая вкладка: пауза ставится и снимается", function()
	E.event(window.WINDOW_EVENT_FOCUS_LOST)
	truthy(app_state.paused)
	E.event(window.WINDOW_EVENT_FOCUS_GAINED)
	E.run(0.6)
	truthy(not app_state.paused)
end)

test("все звуки есть", function() truthy(not E.bad_sound, tostring(E.bad_sound)) end)

print(("\n%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
