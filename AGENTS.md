# Duel 4×4 — Agent Guidelines

## Shared knowledge

Перед работой с движком, релизом или шаблонами прочитай базу знаний: `C:\Users\gellert.alexandr\Desktop\JS_Projects\Knowledge\AGENTS.md`.

## Project facts

- Engine: Defold 1.14, Lua 5.1 (HTML5) / LuaJIT (десктоп), `shared_state = 1`.
- Target: HTML5 / Poki, затем CrazyGames и P2P (V2). Бандл 3–5 МБ.
- Ориентации: портрет 720×1280 и ландшафт 1600×900 (виртуальный канвас).
- Языки (план): en, ru, pt, tr. Ключи — `game/platform/i18n.lua` (M5).
- Зависимости: только Poki SDK (тег 4.1.0 после T01). Druid и defold-event убираются в T01 — экраны на чистом `gui.*`. Новые не добавлять без решения.
- Документы: `docs/PLAN.md` (порядок работ до тестовой сборки), `docs/ARCHITECTURE.md`, `docs/VISUAL.md`, `docs/BALANCE.md`, макет `docs/reference/`.

## Commands

```powershell
powershell -File tools/test.ps1                 # юнит-тесты ядра (LuaJIT)
powershell -File tools/sim.ps1 2000 normal 1    # симулятор баланса
```

LuaJIT: `$env:LUAJIT` или `..\_tools\luajit\luajit-64.exe` (копия из Bob).

## Code map

- `game/core/` — симуляция боя, без Defold API: `match.lua` (API), `rules.lua` (цели, урон), `effects.lua` (операции карт), `triggers.lua` (пассивки, ход), `deck.lua`, `commands.lua`, `rng.lua`, `checksum.lua`.
- `game/ai/bot.lua` — бот: жадный перебор на копиях состояния.
- `game/data/` — `heroes_db.lua`, `spells_db.lua`, `stages_db.lua`, `tuning.lua`.
- `tools/` — `test_core.lua`, `sim.lua`.
- Старый шаблон Reigns (`game/gui/game.*`, `game/scripts/deck_engine.lua`, `game/data/cards*`, `i18n.lua`, `locales/`, спрайты `characters/`, `icons/`) заменяется в M2. `ads_bridge.lua` переезжает в `game/platform/poki.lua`.

## Architecture rules

- Ядро боя — чистый Lua: команды на вход, состояние и события на выход. GUI только проигрывает события.
- Геймплейный RNG — `game/core/rng.lua` в state матча; `math.random` только в визуальных эффектах.
- Порядок в ядре — только `ipairs`/индексы; `pairs` не влияет на ход боя.
- Баланс и контент — в `game/data/`, не в логике. Новый эффект = новая операция в `effects.lua` + тест.
- Lua 5.1: без `goto`, `//`, битовых операторов, `table.unpack`.
- После правки ядра: `tools/test.ps1` зелёный; после правки баланса — прогон `sim.ps1` и запись в `docs/BALANCE.md`.
