# Дуэль 4×4 — для агентов

Перед работой с движком и релизом прочитай базу знаний: `C:\Users\gellert.alexandr\Desktop\JS_Projects\Knowledge\AGENTS.md`.

## Коротко

- Defold 1.14, Lua 5.1 в HTML5 и LuaJIT в тестах, `shared_state = 1`, экраны на чистом `gui.*`.
- Площадка: Яндекс Игры через Playgama Bridge 2.5.0 (расширение в `game.project`). Других SDK нет.
- `playgama-bridge.js` кладёт в сборку само расширение. С CDN страница ничего не грузит.
- Канвас: 720×1280 или 1600×900, растёт вместе с окном (`game/view/layout.lua`).
- Языки: ru, en, tr, pt. Тексты — по `docs/copy/slopotron.md`.

## Команды

```powershell
powershell -File tools/test.ps1                   # все тесты
powershell -File tools/build.ps1 [-Variant release]
powershell -File tools/smoke_all.ps1 [-Only магазин]
powershell -File tools/smoke.ps1 -Steps "ready;tap:tab_shop;shot:shop" -Lang ru -Platform -Save "@tools/web/save_rich.json"
powershell -File tools/package.ps1                # dist/duel4x4-web.zip
node tools/gen_placeholders.js [имена]            # графика
node tools/store/parts.js; node tools/store/covers.js; node tools/store/shots.js; node tools/store/video.js   # материалы карточки
```

Браузер в проверках всегда невидимый и только один за раз.

## Где что

| Папка | Что там |
|---|---|
| `main/main.script` | порядок экранов, итог боя, паузы, сохранение |
| `game/core/` | правила боя: команда на вход, состояние и события на выход |
| `game/ai/bot.lua` | противник |
| `game/data/` | герои, заклинания, этапы, черты боссов, экономика, строки |
| `game/meta/` | поход, экономика, отряд, модель сохранения |
| `game/platform/` | площадка: `bridge` (вызовы), `portal` (реклама, уровень, время), `iap`, `leaderboard`, `save`; звук, язык, вибрация |
| `game/view/` | всё, что рисуется: стол, рука, эффекты, окна, вкладки меню (`view/menu/`) |
| `game/gui/` | тонкие скрипты трёх экранов: `battle`, `draft`, `menu` |
| `tools/engine_mock.lua` | подставной движок: `test_screens.lua` гоняет на нём настоящие экраны |
| `tools/web/fake_platform.js` | подставная площадка для браузера: ролики, покупки, рекорды |

## Правила

- Правила боя не знают про GUI. Новый эффект карты — операция в `core/effects.lua` и тест.
- Случайность в игре — только `core/rng.lua`. `math.random` допустим в эффектах.
- `rules` и `triggers` связаны через `core/links.lua`: прямой `require` друг друга ломает сборщик.
- **Два `gui.animate` подряд на одно свойство не складываются**: новая анимация стирает прежнюю, даже если у неё есть
  задержка. Для цепочек есть `W.seq` (`view/widgets.lua`). `engine_mock` на такой ошибке роняет тест.
- `gui.*` работает только в своём скрипте. Ответы площадки приходят в `main.script`, поэтому `portal` отдаёт
  результат рекламы через таймер того экрана, который её запросил.
- Награду сначала записать (`app_state.persist(true)`), потом показывать. Покупку: выдать → сохранить → списать.
- Цена, валюта и её значок — только из каталога площадки. Отказ каталога прячет вкладку покупок.
- Пауза — набор причин (`ad`, `host`, `focus`, `menu`). Снимается, когда ушли все.
- Каждая строка на экране — ключ в `game/data/locales/`, один набор ключей на все языки.
- Lua 5.1: без `goto`, `//`, `table.unpack`.

## Отладка

Ключи сборки (`--cfg=` в `web_smoke.js`): `duel.stage`, `duel.screen=draft|menu`, `duel.gold`,
`duel.autoplay=1` (за игрока ходит бот) или `2` (игрок пропускает ходы), `duel.hp` и `duel.foe_hp` (здоровье сторон).
Состояние игры для проверок — `window.__game`, журнал сообщений площадке — `window.__log`; оба есть только при `window.__smoke`.
