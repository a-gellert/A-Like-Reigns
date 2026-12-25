# План: от ядра боя до тестовой сборки

> План первой версии (MVP под Poki). Выполнен, хранится как история. Как игра устроена сейчас — `ARCHITECTURE.md`.

Для исполнителя-агента. Задачи выполняются строго по порядку, одна за раз. Каждая задача заканчивается зелёными проверками и коммитом.

## 0. Цель и «готово к тесту»

**Цель:** HTML5-сборка, которую можно открыть локально (и загрузить в Poki Inspector). В ней играются бой 1 (обучение), драфт, хаб и этапы 2–10 кампании, с ботом, в портрете и ландшафте, без ошибок в консоли.

**Готово к тесту, когда выполнено всё:**
- [ ] `tools/test.ps1` — 0 падений (старые 26 тестов + новые).
- [ ] `tools/build.ps1 -Variant release` собирается, бандл ≤ 5 МБ.
- [ ] `tools/smoke_all.ps1` (задача T13) — 0 ошибок Lua/JS во всех сценариях, скриншоты в `captures/smoke/`.
- [ ] Бой 1 проходится вручную мышью и тапом (DevTools, режим телефона), портрет и ландшафт.
- [ ] После боя 1: драфт → бой → хаб → следующий бой, прогресс сохраняется после перезагрузки страницы.
- [ ] `docs/TEST_GUIDE.md` написан: как запустить, что проверить.

## 1. Правила для исполнителя

1. **Сначала прочитай:** `AGENTS.md`, `docs/ARCHITECTURE.md`, `docs/VISUAL.md`. Для API Defold — `C:\Users\gellert.alexandr\Desktop\JS_Projects\Knowledge\skills\defold-dev\SKILL.md`.
2. **Ядро (`game/core/`, `game/ai/`) не меняй** без нужды. Если меняешь — добавь тест в `tools/test_core.lua`. Числа баланса (`game/data/heroes_db.lua`, `tuning.lua`) не трогай: это решение владельца.
3. **Lua 5.1:** без `goto`, `//`, битовых операторов, `table.unpack` (есть `unpack`), `utf8.*`. Проверка после каждой задачи — поиск (инструмент Grep или `rg`) по `game/` шаблона `goto |//|table\.unpack|utf8\.` → пусто (комментарии `--` не в счёт).
4. **`math.random` только в визуале** (`game/view/`). В `core/`, `ai/`, `meta/` — запрещён.
5. **Визуал не хранит игровых данных.** Всё рисуется из `state` матча и событий. После проигрыша очереди событий экран сверяется с `state` (полная перерисовка допустима).
6. **Каждая видимая строка — через `i18n.t("key")`.** Литералов в GUI нет (цифры можно).
7. **После каждой задачи:** тесты → сборка → smoke (если задача касается экрана) → коммит `T<NN>: <кратко>`. Сломалось и не чинится за 2–3 попытки → `git restore`/`git stash` к последнему коммиту и подход заново, не латать по кругу.
8. **Не выдумывай API.** Если не уверен в функции Defold — найди пример в `C:\Users\gellert.alexandr\Desktop\D_Projects\Boom-Bastion` (рабочий проект на Defold 1.14) или в документации <https://defold.com/ref/stable/gui/>.
9. **Если задача требует решения владельца** (баланс, название игры, стиль) — оставь `TODO(owner):` и продолжай.
10. **Не добавляй зависимости.** Druid в MVP не используется: экраны на чистом `gui.*`.

## 2. Окружение

| Что | Где |
|---|---|
| Проект | `C:\Users\gellert.alexandr\Desktop\D_Projects\A-Like-Reigns` |
| LuaJIT | `..\_tools\luajit\luajit-64.exe` (или `$env:LUAJIT`) |
| Defold | `C:\Program Files (x86)\Defold` (`packages\defold-*.jar`, `packages\jdk-*`) |
| Node | v24 в PATH |
| Образец инструментов | `..\Boom-Bastion\tools\` (`build.ps1`, `serve.ps1`, `serve.js`, `smoke.ps1`, `web_smoke.js`, `patch_bundle.js`, `package.ps1`, `web\poki.js`, PNG-писатель в `gen_sprites.js`) |

Команды (после T01):

```powershell
powershell -File tools/test.ps1                      # юнит-тесты ядра и меты
powershell -File tools/sim.ps1 500 normal 1          # симулятор (не обязателен в каждой задаче)
powershell -File tools/build.ps1                     # debug-сборка → bundle/web
powershell -File tools/serve.ps1                     # http://127.0.0.1:8080/
powershell -File tools/smoke.ps1 -Size 720x1280 -Steps "wait:6;shot:boot"
```

## 3. Справка по Defold GUI (то, на чём чаще всего ошибаются)

- Ноды из кода: `gui.new_box_node(vmath.vector3(x, y, 0), vmath.vector3(w, h, 0))`, `gui.new_text_node(pos, text)`.
- Картинка: в `.gui` объявлены текстуры (`textures { name: "ui" texture: "/assets/atlas/ui.atlas" }`). В коде: `gui.set_texture(node, "ui")`, затем `gui.play_flipbook(node, "card_strike")`.
- Шрифт: в `.gui` объявлен `fonts { name: "main" ... }`. В коде: `gui.set_font(node, "main")`.
- Иерархия: `gui.set_parent(child, parent)`. Позиция ребёнка — относительно родителя.
- Анимация: `gui.animate(node, "position.y", 120, gui.EASING_OUTQUAD, 0.2, 0, function(self, node) ... end)`. Свойства: `"position"`, `"position.x"`, `"scale"`, `"color.w"`, `"rotation.z"`.
- Удаление: `gui.delete_node(node)` удаляет и детей. После удаления ссылку нельзя использовать и сравнивать — ошибка «Deleted node». Отложенные колбэки проверяют токен перерисовки (`if token ~= self.render_token then return end`).
- Лимит нод: в `.gui` задай `max_nodes: 1024` (по умолчанию 512 — стол + рука + эффекты упираются).
- Таймер: `timer.delay(0.6, false, function(self, handle) ... end)`.
- Ввод: в `init` — `msg.post(".", "acquire_input_focus")`. В `on_input(self, action_id, action)`: `action.pressed`, `action.released`, `action.x/y` и `action.screen_x/screen_y`. Ось Y — **снизу вверх**.
- `gui.pick_node(node, x, y)` — попадание по ноде. Какие координаты передавать, определяется в T02 и фиксируется в `layout.lua`.
- Ресайз: `window.set_listener(function(self, event, data) if event == window.WINDOW_EVENT_RESIZED then ... end end)`.
- Включение экранов: GUI-компоненты висят на одном GO в `main.collection`. `msg.post("main:/screens#battle", "enable")` / `"disable"`.
- HTML5-only код: `if html5 then html5.run("...js...") end`. Poki SDK: глобальная таблица `poki_sdk` существует только в HTML5-сборке.
- Конфиг из командной строки движка: `sys.get_config_string("duel.stage", "")` (`--config=duel.stage=3`; smoke передаёт это через `--cfg`).

---

## M0. Каркас

### T01. Чистка шаблона, инструменты сборки
**Цель:** пустой проект, который собирается в HTML5 и показывает тёмный экран 720×1280 с текстом «Duel 4×4» и номером версии.

Что сделать:
1. Удалить старый шаблон Reigns: `game/gui/game.gui`, `game/gui/game.gui_script`, `game/scripts/deck_engine.lua`, `game/data/cards.json`, `game/data/cards_data.lua`, `game/data/i18n.lua`, `game/data/locales/` (тексты Reigns), `assets/sprites/characters/`, `assets/sprites/icons/`, `assets/sprites/ui/*` (кроме `white.png` и `circle.png`), `assets/atlas/game.atlas`, `wasm-web/`, `poki.zip`.
2. `game/scripts/ads_bridge.lua` → перенести в `game/platform/poki.lua` (переделка в T04), старый файл удалить.
3. `game.project`:
   - `title = Duel 4x4` (`TODO(owner): название`);
   - `[display] width = 720`, `height = 1280`, `high_dpi = 1`;
   - `dependencies#0` — Poki SDK, закреплённый тег: `https://github.com/defold/extension-poki-sdk/archive/refs/tags/4.1.0.zip`;
   - `dependencies#2` (Druid) **удалить**, defold-event **удалить** (не используются);
   - `[html5]` оставить `scale_mode = stretch`, `show_fullscreen_button = 0`.
4. Скопировать из `..\Boom-Bastion\tools\` в `tools\`: `build.ps1`, `serve.ps1`, `serve.js`, `smoke.ps1`, `web_smoke.js`, `package.ps1`, `patch_bundle.js`, `web\poki.js`. Адаптировать:
   - имена «Bastion Blast» → «Duel 4x4»;
   - в `web_smoke.js` префикс конфига `potato_war.` → `duel.`, `window.BastionPokiTest` → `window.DuelPokiTest` (и в `web\poki.js`);
   - в `patch_bundle.js` убрать копирование `OFL-Rubik.txt`. Иконку взять из `assets/icon.png`: создать временную 256×256 (сделает генератор в T03, пока любой PNG).
5. `main/main.collection`: один GO `screens` с компонентом `boot` (`main/boot.gui` + `main/boot.gui_script`) и скриптом `main/main.script`. В `boot.gui` — шрифт `main` (`/assets/fonts/game_font.font`), `adjust_reference: ADJUST_REFERENCE_DISABLED`, `max_nodes: 1024`.
6. `boot.gui_script`: фон-нода во весь экран + текст по центру.
7. `.gitignore`: добавить `/bundle`, `/dist`, `/captures`.

Критерии приёмки:
- [ ] `tools/build.ps1` → `BUILD OK`, бандл < 3 МБ.
- [ ] `tools/smoke.ps1 -Size 720x1280 -Steps "wait:5;shot:boot"` → `Lua/JS errors: 0`, на скриншоте текст по центру.
- [ ] `tools/test.ps1` — 26 passed.
- [ ] В проекте не осталось ссылок на удалённые файлы (`rg -n "deck_engine|cards_data|office_bg|boss_simulator" .` → пусто, кроме `docs/`).

---

### T02. Адаптив и ввод (spike + `layout.lua`)
**Цель:** виртуальный канвас 720×1280 (портрет) / 1600×900 (ландшафт) с letterbox, корректный пересчёт ввода. Это фундамент для всех экранов — сделать и проверить до любого UI.

Что сделать:
1. `game/view/layout.lua` (чистый Lua, без gui-вызовов, тестируемый):
   ```lua
   layout.compute(window_w, window_h) → {
     orientation = "portrait"|"landscape",   -- landscape, если w/h >= 1.0
     vw, vh,                                  -- 720×1280 или 1600×900
     scale,                                   -- min(window_w / vw, window_h / vh)
     ox, oy,                                  -- смещение letterbox в пикселях окна
   }
   layout.to_virtual(L, sx, sy) → vx, vy      -- пиксели окна → виртуальные
   layout.to_screen(L, vx, vy) → sx, sy
   layout.slots(L) → таблица координат всех зон экрана боя (docs/VISUAL.md, раздел 7) для текущей ориентации
   ```
2. Тестовый экран (временно в `boot.gui_script`):
   - корневая нода `root` (pivot — левый нижний угол), позиция `(ox, oy)`, масштаб `scale`. Все остальные ноды — дети `root` в виртуальных координатах;
   - рамка канваса и 4 маркера в углах;
   - по клику — маркер в точке клика в виртуальных координатах и `print` координат.
3. Определить экспериментально и записать в шапку `layout.lua` комментарием:
   - что возвращает `window.get_size()` при `high_dpi = 1` в браузере (физические или CSS-пиксели);
   - какие поля `action` дают пиксели окна (`screen_x/screen_y` или `x/y`) — маркер должен встать точно под курсор;
   - какие координаты принимает `gui.pick_node` при `ADJUST_REFERENCE_DISABLED`.
4. Ресайз через `window.set_listener` → пересчёт `L` → перестроение экрана.
5. Юнит-тест `layout` в новом файле `tools/test_view.lua` (подключить в `tools/test.ps1` вторым прогоном): `compute(720,1280)` → `scale = 1`, `ox = oy = 0`; `compute(1440,1280)` → landscape; `to_virtual(to_screen(p)) == p`.

Критерии приёмки:
- [ ] Smoke `-Size 720x1280` и `-Size 1600x900`: рамка канваса вписана, углы видны.
- [ ] Smoke `-Size 1000x1000 -Steps "wait:5;click:500,500;shot:click"`: маркер ровно в центре кадра.
- [ ] В шапке `layout.lua` записаны три вывода из шага 3.

---

### T03. Генератор временной графики
**Цель:** все спрайты из `docs/VISUAL.md` (раздел 8) существуют как процедурные заглушки, чтобы экран полностью играл без арта.

Что сделать:
1. `tools/gen_placeholders.js` на основе PNG-писателя из `..\Boom-Bastion\tools\gen_sprites.js` (функции CRC/zlib/PNG, рисование кругов, скруглённых прямоугольников, контуров — переносить только нужное). Без npm-зависимостей.
2. Выход:
   - `assets/gen/ui/*.png` → атлас `assets/atlas/ui.atlas`;
   - `assets/gen/heroes/*.png` → `assets/atlas/heroes.atlas`;
   - `assets/gen/bg/table.png`;
   - контактный лист `captures/placeholders.png`.
3. Список картинок (толстый тёмный контур 4 px, плоские цвета):
   - **рамки слота:** `slot_enemy` (бордо #7a2430, кант #3b1016), `slot_ally` (синий #2f5fb3, кант золото #d9a441), `slot_tank_enemy` / `slot_tank_ally` (силуэт геральдического щита), `slot_empty` (серый камень). Размер 190×220;
   - **рамки карт:** `card_strike` (сталь-синий #4f7fbf), `card_magic` (огонь #d9542b), `card_support` (золото #e3b23c), `card_spell` (фиолет #7b3fb8), `card_back`. 170×235;
   - **чипы и иконки 64×64:** `heart_red`, `heart_green`, `shield_chip`, `crystal_on`, `crystal_off`, `cost_gem`, `skull`, `lock`, `ic_sword`, `ic_fire`, `ic_shield`, `ic_heart`, `ic_poison`, `ic_ice`, `ic_pierce`, `ic_aoe`, `ic_draw`, `ic_energy`, `ic_fist`, `ic_break`, `ic_burn`, `ic_star`, `role_tank`, `role_fighter`, `role_mage`, `role_support`;
   - **кнопки:** `btn_end_turn` (зелёный круг Ø150 со стрелкой), `btn_mulligan` (камень 120×120 с круговыми стрелками), `btn_wide` (9-slice 64×64), `btn_rewarded` (фиолетовый 9-slice, НЕ зелёный — правило Poki), `panel` (пергамент 9-slice);
   - **стрелка прицела:** `arrow_seg` (32×32), `arrow_head` (64×64);
   - **портреты 256×256:** по одному на каждого из 12 героев (цветной фон по роли + крупный значок роли + первые 2 буквы id) и 4 скина врагов (`goblin_brute`, `goblin_stabber`, `goblin_shaman`, `orc_guard`, `skeleton_archer`) и 2 Командира (`cmdr_player`, `cmdr_goblin`);
   - **эффекты 64×64:** `fx_spark`, `fx_flame`, `fx_crack`, `fx_ring`;
   - **фон** `table.png` 1600×1600: дерево + пергамент в центре. Будет обрезаться под ориентацию.
4. В `.atlas` для 9-slice-картинок 9-slice не задаётся: в Defold это свойство ноды (`gui.set_slice9`).

Критерии приёмки:
- [ ] `node tools/gen_placeholders.js` → файлы созданы, повторный запуск даёт побайтно те же PNG (детерминизм).
- [ ] `captures/placeholders.png` открыт и просмотрен; заглушки различимы по цвету и форме.
- [ ] Сборка проходит с новыми атласами (подключить их в `boot.gui` для проверки).

---

### T04. Платформа: Poki, сохранение, i18n
**Цель:** три модуля в `game/platform/` с безопасными заглушками вне HTML5.

1. `poki.lua` (из старого `ads_bridge.lua`):
   - `init()`, `gameplay_start()`, `gameplay_stop()` — без дублей подряд (флаг);
   - `commercial_break(on_done)`: перед показом `gameplay_stop`, `on_pause(true)`; по `COMMERCIAL_BREAK_SUCCESS`/ошибке — `on_pause(false)`, `on_done()`;
   - `rewarded_break(on_result)` — `on_result(true|false)`; вне Poki — `true` через `timer.delay(0.3)`;
   - `is_html5 = (html5 ~= nil)`, `has_sdk = (poki_sdk ~= nil)`;
   - `set_pause_handler(fn)` — main.script ставит паузу мира и блок ввода.
   Правила — `JS_Projects\Knowledge\knowledge\publishing\poki.md`. Свои таймеры рекламы не делать.
2. `save.lua`: `load()`, `save(tbl)`; путь `sys.get_save_file("duel4x4", "progress")`. Если загрузка падает или данные битые — вернуть `nil`.
3. `i18n.lua`:
   - ключи в `game/data/locales/en.lua` и `ru.lua` (pt, tr — копия en с `TODO(owner)`);
   - `t(key, params)` с подстановкой `{name}`; нет ключа → значение из en; нет и там → сам ключ;
   - язык: параметр Poki URL (`lang`) → `sys.get_sys_info().language` → `en`.
   Ключи MVP: `end_turn`, `mulligan`, `your_turn`, `enemy_turn`, `victory`, `defeat`, `retry`, `next_battle`, `to_battle`, `pick_heroes` (`"Выбери {n}"`), `refresh_pool`, `gold`, `upgrade`, `second_wind`, `golden_hero`, `double_gold`, `fury`, `stage` (`"Этап {n}"`), `boss`, `continue`, `settings`, `sound`, `language`, `tutorial_drag` (`"Перетащи карту на врага"`), `tutorial_end_turn`, `last_stand`.
4. Тест в `tools/test_view.lua`: паритет ключей en/ru/pt/tr; `t` с отсутствующим ключом не падает. Для i18n и save сделать заглушки `sys`, если модули их требуют.

Критерии приёмки:
- [ ] Тесты зелёные, паритет ключей проверяется автоматически.
- [ ] Сборка и smoke без ошибок (модули подключены в `boot.gui_script`, текст из `i18n.t("end_turn")`).

---

## M2. Экран боя

### T05. Отрисовка стола из состояния
**Цель:** `battle.gui` показывает бой этапа 1 в статике по `docs/VISUAL.md`: стол, 2 ряда героев, Командиры, энергия, колода, рука врага (рубашки), номер хода, кнопки. Ввода и анимаций пока нет.

1. `game/gui/battle.gui` (текстуры `ui`, `heroes`, `bg`; шрифт `main`; `max_nodes: 1024`; `adjust_reference: ADJUST_REFERENCE_DISABLED`) + `battle.gui_script` — тонкий контроллер.
2. `game/view/board_view.lua`: `board_view.build(self, L, state)` создаёт ноды, `board_view.sync(self, state)` обновляет цифры и состояния без пересоздания. Хранит таблицу нод по ключу `"A1".."A4"`, `"B1".."B4"`, `"A0"`, `"B0"`.
   - Слот героя: рамка (`slot_ally`/`slot_enemy`, у танков — `slot_tank_*`), портрет (`skin` или id героя), сердце с HP (зелёное/красное), чип щита слева (скрыт при 0), значок роли, ряд статусов (яд с ходами, снежинка, кулак), звезда золотого героя. Погибший — `slot_empty`.
   - Командир: портрет, сердце, щит-плашка, статус яда.
   - Энергия: 4 кристалла (вкл/выкл) + текст `3/4`; при `energy > 4` (Прилив маны) — текст `5/4`.
   - Колода: рубашка + число карт в колоде; сброс — число.
   - Рука врага: N мини-рубашек.
   - Плашка хода: номер хода; с хода `tuning.fury_start_turn` — красная плашка `🔥+N` (`rules.fury(state)`).
   - Кнопки «Конец хода» и «Обмен» (бейдж цены 1).
3. Позиции — только из `layout.slots(L)`.
4. `main.script`: при старте создаёт матч этапа 1 (`stages_db[1]`; заклинания игрока — `spells_db.base`, уровень 1) и отправляет его в battle (через общий модуль-хранилище `game/app_state.lua`: `shared_state = 1`, модули общие).
5. Дебаг-конфиг: `duel.stage` (номер этапа), `duel.seed`.

Критерии приёмки:
- [ ] Smoke `-Size 720x1280` и `-Size 1600x900` → скриншоты совпадают с раскладкой `docs/VISUAL.md` (раздел 7): 8 слотов, у танков рамка-щит, у Командира B щит 5, у этапа 1 три врага и пустой слот.
- [ ] Ресайз (smoke `-Size 1280x720`, затем `720x1280`) перестраивает экран без ошибок.
- [ ] Ни одного литерала текста, кроме цифр.

---

### T06. Рука и ввод: drag, Tap-Tap, цели, превью
**Цель:** игрок может сыграть карту мышью или тапом. Команда уходит в `match.apply`, экран перерисовывается через `sync` (пока без анимаций).

1. `game/view/hand_view.lua`:
   - веер карт из `state.sides.A.hand`: рамка по категории (`cards.get(def).category`), цена, мини-портрет владельца (у заклинаний — портрет Командира), главная цифра, до 3 чипов вторичных эффектов (из `ops`);
   - главная цифра = итог с бонусами. Считать через `match.preview` на первой легальной цели, либо отдельной функцией `rules.card_display_value` (добавить в ядро с тестом). Зелёная, если выше базы;
   - недоступная карта (`commands.card_playable` = false) — затемнение 40%;
   - хитбокс шире визуала на 20%.
2. Ввод (в `battle.gui_script` → `hand_view.on_input`):
   - **drag:** нажатие на карте → карта следует за пальцем, герой-владелец подпрыгивает (+20 px), легальные цели (`rules.legal_targets`) — пульсирующий контур, Командир за Танком — замок. Наведение на цель → превью: `match.preview` → `−N` над сердцем или череп при `lethal`. Отпускание на легальной цели → команда, иначе карта возвращается;
   - **Tap-Tap:** короткий тап по карте выбирает её (поднята), тап по цели — розыгрыш, тап мимо — отмена;
   - карты с `target = "none"`: отпускание в зоне стола (выше руки) или второй тап по той же карте;
   - стрелка прицела от владельца (у заклинаний — от Командира) к пальцу: сегменты `arrow_seg` + `arrow_head`.
3. Кнопки: «Конец хода» (+ клавиша `Space` в `input/game.input_binding`), «Обмен» → режим выбора до 3 карт (поднятые карты с галочкой) → повторное нажатие «Обмен» отправляет `MULLIGAN`. Кнопка серая, если `commands.validate` не пропустит.
4. Ввод заблокирован, когда `state.active ~= "A"` или идёт проигрыш событий (флаг `self.input_locked`).

Критерии приёмки:
- [ ] Smoke со сценарием drag карты из руки на врага (координаты брать из маяка, см. T09; пока — вручную по раскладке): HP цели уменьшилось на скриншоте.
- [ ] Вручную в браузере: drag, Tap-Tap, отмена, «нельзя» для недоступной карты, Обмен, Конец хода.
- [ ] Череп показывается только при летальном ударе (`docs/VISUAL.md`, раздел 2, п. 2).

---

### T07. Проигрыватель событий и анимации
**Цель:** каждое действие (своё и бота) проигрывается последовательно по событиям из ядра.

1. `game/view/fx_timing.lua` — длительности из `docs/VISUAL.md` (раздел 6).
2. `game/view/fx_player.lua`:
   - `fx_player.play(self, events, on_done)` — очередь, следующее событие только после завершения предыдущего; на время — `input_locked = true`;
   - обработчики по `e`: `PLAY` (удар: рывок владельца к цели и назад; магия: снаряд-нода от владельца к цели; заклинание: вспышка Командира), `DAMAGE` (тряска, белая вспышка, всплывающее `−N`, удар сердца; если `absorbed > 0` — сначала трещина щита), `HEAL`/`SHIELD` (`+N`), `STATUS` (иконка появляется), `DEATH` (обесцвечивание и исчезновение портрета → `slot_empty`), `BURN` (карта в руке/колоде вспыхивает и исчезает, бейдж `−1` у колоды), `DRAW` (карта летит из колоды в веер), `SHUFFLE`, `TURN` (плашка `your_turn`/`enemy_turn` 0,5 с), `PASSIVE` (подсветка героя), `WIN`;
   - неизвестное событие — пропуск без ошибки;
   - в конце очереди — `board_view.sync` + `hand_view.rebuild` из `state` (страховка от рассинхрона);
   - ускорение ×1,5, если в очереди больше 12 событий.
3. Всплывающие цифры, тряска и частицы могут использовать `math.random` (только визуал).

Критерии приёмки:
- [ ] Smoke: сыграть карту, `wait:1.5` → в кадре нет «залипших» нод (снаряды, цифры удаляются).
- [ ] Смерть героя: его карты в руке видимо сгорают, счётчик колоды уменьшается.
- [ ] Быстрые клики во время анимации не ломают состояние (ввод заблокирован).

---

### T08. Контроллер боя, бот, результат, обучение
**Цель:** полный бой против бота от первого хода до экрана результата; бой 1 — с подсказками.

1. `battle.gui_script`:
   - ход бота: когда `state.active == "B"` и очередь пуста → `timer.delay(0.6)` → `bot.next_command(state, brain)` → `match.apply` → `fx_player.play` → повторять до `END_TURN`. Мозг: `bot.new_brain(seed + 99, stage.bot or "normal")`;
   - конец боя (`state.winner`) → оверлей результата: `victory`/`defeat`, золото этапа, кнопки (`next_battle` / `retry`). Сообщение в `main.script`: `msg.post("main:/screens#main", "battle_over", { winner = ..., stage = ... })`.
2. Обучение (этап 1, `stage.ftue`):
   - ход 1: пульсирующая рука-указатель от карты Воина (`warrior_1`/`warrior_2`, если в руке) к первому врагу + текст `tutorial_drag`;
   - после первой сыгранной карты — указатель на «Конец хода» + `tutorial_end_turn`, если энергия < 1 или нет ходов;
   - подсказки — слой `game/view/tutorial_view.lua`, исчезают навсегда после боя 1 (флаг в сохранении в T10).
   - Гарантия победы: бой 1 уже проверен тестом (20/20). Если вручную проигрывается — `TODO(owner)` и пометка, баланс не менять.
3. Бой не начинается с меню: игра сразу грузит бой 1.

Критерии приёмки:
- [ ] Smoke длинного сценария: `wait:6` → drag → `click:<конец хода>` → `wait:4` → скриншоты (`shot:` после каждого шага); ход бота виден, ход возвращается игроку.
- [ ] Бой доходит до результата: временный дебаг-конфиг `duel.autoplay=1` (игрок тоже ходит ботом) → smoke `wait:90` → маяк `winner` не пустой.
- [ ] Ход бота длится ≤ 2,5 с (видно по таймингам в логе `print`).

---

### T09. Poki lifecycle и маяки для smoke
**Цель:** события SDK по правилам и машиночитаемое состояние для автотестов.

1. `main.script`:
   - `gameplay_start` — на первом вводе игрока в бою (не на загрузке), и при каждом возврате в бой;
   - `gameplay_stop` — показ результата, драфт, хаб, пауза;
   - `commercial_break` — только на переходе «хаб → следующий бой» (T11), не на первом бою;
   - на время рекламы — пауза: `input_locked`, таймеры бота не идут, звук не трогаем.
2. Маяки (только `if html5`):
   `html5.run("window.__game = " .. json.encode(snapshot))` после каждой очереди событий и смены экрана. Снимок:
   ```json
   { "screen": "battle", "stage": 1, "turn": 3, "active": "A", "winner": null,
     "hand": [{"uid": 5, "def": "warrior_1", "x": 300, "y": 1030, "playable": true}],
     "slots": {"B1": {"x": 100, "y": 320, "hp": 5, "alive": true}},
     "buttons": {"end_turn": {"x": 630, "y": 740}, "mulligan": {"x": 500, "y": 740}} }
   ```
   `x/y` — **в пикселях окна, начало вверху слева** (как в `click:`/`drag:` у smoke): `layout.to_screen` + переворот `y = window_h − y`.
3. `tools/web/poki.js` — мок SDK: печатает вызовы в консоль (`[poki] gameplay_start`), чтобы smoke мог проверить порядок.

Критерии приёмки:
- [ ] Smoke `--poki`: в логе `gameplay_start` появляется только после первого `click`/`drag`, двух подряд нет.
- [ ] Smoke `-Steps "wait:6;js:JSON.stringify(window.__game)"` печатает снимок с координатами руки.

---

## M4-lite. Мета для теста

### T10. Драфт, кампания, сохранение (чистый Lua + тесты)
1. `game/meta/draft.lua`: `draft.pool(unlocked_ids, seed, size = 8)` → 8 героев, минимум по 1 каждой роли, если роль открыта. Детерминирован по seed.
2. `game/meta/campaign.lua`:
   - `campaign.new_progress()` → `{ v = 1, stage = 1, gold = 0, unlocked = {...стартовые 8...}, spells = { lightning = 1, aegis = 1, battle_cry = 1 }, slots = { "lightning", "aegis", "battle_cry" }, ftue_done = false, draft_seed = 1 }`;
   - `campaign.setup_for_stage(progress, picked_heroes, golden_slot)` → `setup` для `match.new`;
   - `campaign.on_win(progress, stage)` → золото, `stage + 1`, разблокировки героев (`unlock_stage` в `heroes_db`) и заклинаний (`unlock_stage` в `spells_db`), новый `draft_seed`;
   - `campaign.upgrade_cost(spell, lvl)` (`TODO(owner)`: формула; временно `20 * lvl`), `campaign.upgrade(progress, spell)`.
3. `game/meta/progress.lua`: загрузка/сохранение через `platform/save.lua`, миграция по `v`.
4. `game/data/stages_db.lua`: этапы 3–10.
   - Этапы 1–3 лёгкие (`bot = "easy"`, 3–4 врага, Командир 15–18);
   - 4–9 — `normal`, 4 врага, Командир 20;
   - 6 — «яма разрядки»: слабее, золота ×2;
   - 5 и 10 — боссы: Командир 25 и 28, `boss = true`, данные-механики без нового кода: «два Голема» (этап 5), `enemy.spells` уровня 2–3 (этап 10).
   - Скины врагов — существующие заглушки из T03. Числа — `TODO(owner)` в комментарии.
5. Тесты (`tools/test_meta.lua`, подключить в `test.ps1`): пул 8 с ролями; детерминизм пула; `on_win` открывает героя на этапе 5; сохранение → загрузка даёт ту же таблицу; все этапы 1–10 собираются в валидный `match.new` и доигрываются ботами (как тест FTUE).

Критерии приёмки:
- [ ] Все тесты зелёные.
- [ ] `tools/sim.ps1` не сломан.

### T11. Экраны драфта и хаба
1. `game/gui/draft.gui` + script:
   - сверху — отряд врага этапа (портреты + роли);
   - сетка 8 героев из `draft.pool`: портрет, роль, HP, иконки двух карт. Тап — выбор/снятие (максимум 4, выбранные подсвечены);
   - кнопка `to_battle` активна при 4 выбранных;
   - кнопка `refresh_pool` (rewarded, фиолетовая, с иконкой видео) → `poki.rewarded_break` → новый seed → новый пул;
   - перед боссом — кнопка `golden_hero` (rewarded) → выбор героя → `golden_slot`.
2. `game/gui/hub.gui` + script (после победы):
   - золото (+начисление), 3 слота заклинаний с уровнем и кнопкой `upgrade` (цена, серая при нехватке);
   - кнопка `next_battle` → `commercial_break` → драфт следующего этапа;
   - после босса — `double_gold` (rewarded).
3. Поражение → оверлей `retry` (тот же этап, новый драфт) и `second_wind` (rewarded, раз за бой). Для `second_wind` добавить в ядро `match.revive(state, side, hp)` (не команда, только для одиночной игры) + тест: снимает `winner`, `phase = "main"`, Командир `hp = 6`, ход переходит к игроку.
4. `main.script` — FSM: `boot → battle(1) → result → draft → battle → result → hub → draft → …`; сохранение после каждого боя и покупки; при загрузке — продолжить с `progress.stage` (если `ftue_done`).

Критерии приёмки:
- [ ] Smoke `duel.autoplay=1`: бой 1 → драфт (выбрать 4 через `click` по маяку) → бой 2 → результат → хаб. Скриншот каждого экрана в портрете и ландшафте.
- [ ] Перезагрузка страницы после боя 2 начинает с драфта этапа 3.
- [ ] Rewarded-кнопки не зелёные и не крупнее основной кнопки (`knowledge/publishing/poki.md`).

---

## M5-lite. К тесту

### T12. Минимальная сочность и звук-заглушки
- Тряска экрана на летальном ударе (±6 px, 0,15 с); затемнение стола при выборе цели (кроме легальных целей); всплывающее золото на результате.
- Звук: только если есть время. Иначе `TODO(owner)` — звуки не блокируют тест.
- Проверить, что анимации не замедляют ход бота сверх 2,5 с.

### T13. Тестовый пакет
1. `tools/smoke_all.ps1` — серия smoke-запусков, падает при любой ошибке:
   - `720x1280` и `1600x900`: загрузка → бой 1 drag → конец хода → ход бота;
   - `390x844` (телефон): загрузка и скриншот;
   - `duel.autoplay=1`, `wait:120`: бой 1 → драфт → бой 2;
   - `--poki`: порядок вызовов SDK;
   - `--lang=ru` и `--lang=en`: скриншот боя и драфта.
2. `tools/build.ps1 -Variant release` → размер ≤ 5 МБ. Если больше — проверить `game_font.ttf` (1 МБ) и вынести в `TODO(owner)` замену шрифта с ограниченным набором глифов (`JS_Projects\Knowledge\skills\asset-generators`, `check_glyphs.js`).
3. `tools/package.ps1` → `dist/duel4x4-web.zip` для Poki Inspector.
4. `docs/TEST_GUIDE.md` для человека-тестировщика:
   - как запустить (`build`, `serve`, ссылка, режим телефона в DevTools);
   - чек-лист: бой 1 мышью и тапом; drag и Tap-Tap; Обмен; смерть героя и сжигание карт; «последний рубеж»; Ярость (с 6-го хода); драфт, хаб, сохранение после перезагрузки; поворот экрана посреди боя; rewarded-кнопки (мок);
   - что записывать: этап, ход, скриншот, что ожидал — что увидел.
5. Обновить `AGENTS.md` (code map) и `docs/ARCHITECTURE.md`, если по ходу что-то изменилось.

Критерии приёмки — раздел 0 целиком.

---

## 4. Что НЕ входит в этот план

Финальный арт и звук, этапы 11–25 и механики боссов с новым кодом, P2P, CrazyGames, правки баланса (`docs/BALANCE.md` — решение владельца), локализация pt/tr по-настоящему, аналитика.

## 5. Если застрял

| Симптом | Что проверить |
|---|---|
| `attempt to index nil` в GUI | Нода удалена (токен перерисовки), имя текстуры/анимации не совпадает с атласом |
| Ноды не появляются | `max_nodes`, родитель `root` выключен, `color.w = 0`, позиция вне канваса |
| Клик мимо | Формулы из шапки `layout.lua` (T02), ось Y снизу вверх, `pick_node` и координаты |
| Бот «завис» | `timer.delay` не перезапускается после очереди; `input_locked` не сброшен в `on_done` |
| Разные бои при одном seed | `math.random` или `pairs` в `core/`/`meta/` |
| Ошибка только в браузере | Lua 5.1: `goto`, `//`, `table.unpack`; HTML5-only API без `if html5` |
| Сборка падает на зависимостях | Нет сети для `resolve` — повторить; тег Poki SDK `4.1.0` |
