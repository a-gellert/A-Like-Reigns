# Дуэль 4×4: битва героев

Пошаговый карточный бой «четыре на четыре» для браузера. Основная площадка — Яндекс Игры,
связь с площадкой идёт через [Playgama Bridge](https://wiki.playgama.com/), поэтому тот же архив
подходит и для Playgama.

12 героев, 7 заклинаний, 40 этапов, 8 боссов и бесконечная «Бездна». Русский, английский,
турецкий, португальский. Телефон и компьютер, портрет и ландшафт.

Сделано на Defold 1.14. Правила боя и экономика — чистый Lua, который проверяется тестами без движка.

## Собрать и запустить

```powershell
powershell -File tools/build.ps1            # отладочная сборка → bundle/web
powershell -File tools/serve.ps1            # http://127.0.0.1:8080/
powershell -File tools/package.ps1          # релиз → dist/duel4x4-web.zip (его и загружать)
```

Релиз весит 9,6 МБ без сжатия.

## Проверить

```powershell
powershell -File tools/test.ps1             # правила, экономика, все экраны на подставном движке (~10 с)
powershell -File tools/smoke_all.ps1        # сборка в невидимом браузере: реклама, покупки, пауза, поворот (~2 мин)
powershell -File tools/sim_campaign.ps1     # боты проходят поход по экономике
```

## Документы

| Файл | О чём |
|---|---|
| [docs/RELEASE_YANDEX.md](docs/RELEASE_YANDEX.md) | что сделать в консоли, чтобы выпустить игру |
| [docs/ECONOMY.md](docs/ECONOMY.md) | золото, сундуки, реклама, покупки и зачем числа такие |
| [docs/BALANCE.md](docs/BALANCE.md) | результаты симулятора |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | как устроен код |
| [docs/TEST_GUIDE.md](docs/TEST_GUIDE.md) | ручная проверка перед выпуском |
| [docs/VISUAL.md](docs/VISUAL.md) | визуальный стиль |
| [docs/copy/slopotron.md](docs/copy/slopotron.md) | как писать тексты игры |
| [store/](store/) | иконка, обложки, снимки, видео и тексты карточки |

Графику рисует код (`node tools/gen_placeholders.js`), звуки и музыку — тоже (`tools/gen_sfx.js`, `tools/gen_music.js`).
