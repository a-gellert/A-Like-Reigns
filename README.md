# Duel 4×4

Пошаговый карточный баттлер «4 на 4» для HTML5 / Poki: 12 героев, заклинания Командира,
кампания 1–10, драфт, хаб и сохранение. Портрет 720×1280 и ландшафт 1600×900.

Сделано на Defold 1.14 (Lua 5.1), ядро боя — чистый Lua без Defold API (детерминированный RNG,
тесты и симулятор в LuaJIT).

## Быстрый старт

```powershell
powershell -File tools/build.ps1            # debug-сборка → bundle/web
powershell -File tools/serve.ps1            # http://127.0.0.1:8080/
```

Release и zip для Poki Inspector:

```powershell
powershell -File tools/build.ps1 -Variant release
powershell -File tools/package.ps1          # dist/duel4x4-web.zip
```

## Проверки

```powershell
powershell -File tools/test.ps1             # 60 юнит-тестов
powershell -File tools/smoke.ps1 -Size 720x1280 -Steps "wait:6;shot:boot"
powershell -File tools/smoke_all.ps1        # полный smoke (debug-сборка)
powershell -File tools/sim.ps1 200 normal 1 # баланс
```

## Документы

- `docs/TEST_GUIDE.md` — как играть и что проверять.
- `docs/ARCHITECTURE.md` — устройство ядра, экранов, сохранения и Poki.
- `docs/VISUAL.md` — визуальная спецификация.
- `docs/BALANCE.md` — баланс (решение владельца).
- `docs/PLAN.md` — порядок работ.

Графика — процедурные иллюстрации (`node tools/gen_placeholders.js`): портреты героев,
резные рамки, стол, пергамент, HUD и эффекты; звук — сгенерированные сэмплы (`tools/gen_sfx.js`).
