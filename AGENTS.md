# Duel 4×4 — Agent Guidelines

## Shared knowledge

Перед работой с движком, релизом или шаблонами прочитай базу знаний: `C:\Users\gellert.alexandr\Desktop\JS_Projects\Knowledge\AGENTS.md`.

## Project facts

- Engine: Defold 1.14, Lua 5.1 (HTML5) / LuaJIT (десктоп), `shared_state = 1`.
- Target: HTML5 / Poki, затем CrazyGames и P2P (V2). Бандл release ≈ 6,2 МБ, zip ≈ 3,6 МБ.
- Ориентации: виртуальный канвас 720×1280 (портрет) и 1600×900 (ландшафт), letterbox.
- Языки: en, ru, pt, tr (pt/tr пока копии en с `TODO(owner)`).
- Зависимости: только Poki SDK 4.1.0. Экраны на чистом `gui.*`, без Druid/defold-event.
- Документы: `docs/PLAN.md` (порядок работ), `docs/ARCHITECTURE.md`, `docs/VISUAL.md`,
  `docs/BALANCE.md`, `docs/TEST_GUIDE.md`, макет `docs/reference/`.
- Статус: MVP T01–T13 собран. Арт — процедурные иллюстрации (`tools/gen_placeholders.js`):
  портреты героев, резные рамки, стол, пергамент, HUD и эффекты; звук — сгенерированные сэмплы.

## Commands

```powershell
powershell -File tools/test.ps1                        # 60 юнит-тестов (core + view + meta)
powershell -File tools/build.ps1                       # debug → bundle/web
powershell -File tools/build.ps1 -Variant release      # release ≤ 7 МБ (детальный арт)
powershell -File tools/serve.ps1                       # http://127.0.0.1:8080/
powershell -File tools/smoke.ps1 -Size 720x1280 -Steps "wait:5;shot:boot"
powershell -File tools/smoke_all.ps1                   # полный smoke, падает на любой ошибке
powershell -File tools/package.ps1                     # dist/duel4x4-web.zip
powershell -File tools/sim.ps1 200 normal 1            # симулятор баланса
```

`tools/smoke_all.ps1` запускайте на **debug**-сборке: release отключает `window.DuelPokiTest`
и проверка мок-рекламы не сработает. Перед релизом: `smoke_all` → `build -Variant release` → `package`.

## Code map

- `main/main.script` — оркестратор: FSM battle → draft → battle → hub, Poki lifecycle, сохранение,
  единственный `window.set_listener` (рассылает `resized` активному экрану).
- `main/boot.gui(.gui_script)` — заставка, сразу выключается.
- `main/main.collection` — один GO `screens`: boot + battle + draft + hub + main.script.
- `game/core/` — чистая симуляция без Defold API: `match.lua` (API + `revive`), `rules.lua`
  (цели/урон/`card_display_value`), `effects.lua`, `triggers.lua`, `deck.lua`, `commands.lua`,
  `rng.lua`, `checksum.lua`, `links.lua` (разрыв циклического require rules ↔ triggers).
- `game/ai/bot.lua` — жадный бот на копиях состояния.
- `game/data/` — `heroes_db`, `spells_db`, `stages_db` (1–10, боссы 5/10), `tuning`, `locales/`.
- `game/meta/` — `campaign.lua` (прогресс/награды/разблокировки/апгрейды), `draft.lua`
  (пул 8 с ролями), `progress.lua` (save/load, миграция `v`).
- `game/view/` — `layout.lua` (канвас/слоты/ввод), `board_view.lua`, `hand_view.lua`
  (drag/Tap-Tap/цели/дим), `motion.lua` (пружины и встряски — ощущение карт и кнопок), `fx_player.lua` + `fx_timing.lua`,
  `tutorial_view.lua`, `result_view.lua`.
- `game/platform/` — `poki.lua` (SDK, без дублей, pause), `save.lua`, `i18n.lua`, `beacon.lua`,
  `audio.lua` (звуки: высота ±8 %, лимит повтора, лесенка, глушение по причинам), `settings.lua` (звук/анимации/язык).
- `game/view/settings_view.lua` — меню-шестерёнка; `inspect_view.lua` — просмотр карты/героя значками.
- Звуки: `tools/gen_sfx.js` → `assets/sfx/*.wav|.sound`, `main/audio.go` (компоненты `main:/audio#<имя>`).
- Пауза — причины в `app_state.set_pause("ad"|"focus"|"menu", on)`; вкладка скрыта → пауза и тишина.
- `game/gui/` — `battle`, `draft`, `hub` (`.gui` + тонкие `.gui_script`).
- `game/app_state.lua` — общий модуль состояния приложения (`shared_state = 1`).
- `tools/` — `test_core.lua`, `test_view.lua`, `test_meta.lua`, `sim.lua`, `build.ps1`, `serve.ps1`,
  `smoke.ps1`, `smoke_all.ps1`, `web_smoke.js`, `patch_bundle.js`, `package.ps1`,
  `gen_placeholders.js`, `web/poki.js`.
- `assets/gen/` — сгенерированные заглушки; атласы `assets/atlas/ui.atlas`, `heroes.atlas`.

## Architecture rules

- Ядро боя — чистый Lua: команды на вход, состояние и события на выход. GUI только проигрывает события.
- Геймплейный RNG — `game/core/rng.lua` в state матча; `math.random` только в визуальных эффектах.
- Порядок в ядре — только `ipairs`/индексы; `pairs` не влияет на ход боя.
- rules ↔ triggers связаны через `game/core/links.lua`; не добавляйте прямой `require` друг друга —
  сборщик Defold падает на циклической зависимости.
- Баланс и контент — в `game/data/`, не в логике. Новый эффект = операция в `effects.lua` + тест.
- Lua 5.1: без `goto`, `//`, битовых операторов, `table.unpack`.
- Ввод: `window.get_size()` — CSS-пиксели окна; виртуальные координаты — `action.screen_x/screen_y`
  через `layout.to_virtual`; `action.x/y` и `gui.pick_node` живут в пространстве дисплея 720×1280
  (`layout.to_pick`). Подробности — в шапке `game/view/layout.lua`.
- Каждая видимая строка — через `i18n.t("key")`; паритет ключей en/ru/pt/tr проверяет `test_view.lua`.
- Сохранение: `sys.get_save_file("duel4x4", "progress")`, версия `v = 1`, миграция в `meta/progress.lua`.
- Отладочные ключи: `duel.stage`, `duel.seed`, `duel.screen=draft|hub`, `duel.gold`, `duel.autoplay`.

## Testing

- После правки ядра/меты: `tools/test.ps1` зелёный (30 core + 22 view + 8 meta).
- После правки экрана: `tools/smoke_all.ps1` (0 Lua/JS errors), скриншоты в `captures/smoke_all/`.
- После правки баланса: `tools/sim.ps1` и запись в `docs/BALANCE.md`.
- Маяк `window.__game` (только HTML5) — состояние для smoke: экран, ход, рука, слоты, кнопки.
