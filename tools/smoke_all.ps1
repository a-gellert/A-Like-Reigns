# Дуэль 4×4 — полный прогон сборки в невидимом браузере (около двух минут, по одному браузеру за раз).
# Падает при любой ошибке Lua или JS и при любой непройденной проверке expect.
#   powershell -ExecutionPolicy Bypass -File tools/smoke_all.ps1 [-Only магазин]
param([string]$Out = "captures\smoke_all", [string]$Only = "")

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$index = Get-ChildItem (Join-Path $root "bundle\web") -Recurse -Filter "index.html" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $index) { throw "Сборки нет. Сначала: powershell -File tools/build.ps1" }
$rich = "--save=@" + (Join-Path $PSScriptRoot "web\save_rich.json")
$log = "expect:window.__log.join(' ')"
$go = "tap:fight;tap:hero_bannerman;tap:fight"

$list = @(
    @{ name = "первый запуск: бой с подсказкой"; args = @("--size=390x844", "--dpr=2", "--lang=ru"); steps = @(
        "ready", "wait:1.5", "shot:first", "$log=='game_ready'", "card:0,B1", "wait:1.5", "$log=='game_ready level_started'",
        "hide", "wait:0.5", "$log.endsWith('level_paused')", "expect:window.__game.paused", "show", "wait:0.8", "$log.endsWith('level_resumed')") },
    @{ name = "экраны меню и отряд"; args = @("--platform=1", "--lang=en", $rich); steps = @(
        "ready", "shot:home", "tap:tab_heroes", "tap:hero_warrior", "shot:hero", "tap:close", "tap:tab_quests", "wait:0.4", "shot:quests",
        "tap:tab_top", "wait:0.6", "shot:top", "tap:tab_home", "tap:fight", "wait:0.6", "shot:draft") },
    @{ name = "магазин: покупки и ролик"; args = @("--size=1600x900", "--platform=1", "--lang=ru", $rich); steps = @(
        "ready", "tap:tab_shop", "tap:seg_purchases", "wait:0.6", "shot:iap", "tap:iap_gold_s", "wait:0.6",
        "$log.includes('buy:gold_s consume:gold_s')", "tap:iap_no_ads", "wait:0.6", "expect:!window.__log.includes('consume:no_ads')",
        "tap:seg_chests", "tap:chest_free", "tap:chest_close", "tap:chest_ad", "tap:chest_close",
        "$log.includes('placement:chest ad:rewarded rewarded:opened rewarded:rewarded rewarded:closed')", "shot:shop") },
    @{ name = "победа, сундук, реклама между боями"; args = @("--platform=1", "--lang=ru", "--cfg=duel.autoplay=1,duel.foe_hp=3", $rich); steps = @(
        "ready", $go, "until:window.__game.result,40", "wait:2", "shot:win", "tap:next", "tap:chest_close", "wait:2",
        "$log.includes('level_started level_completed ad:interstitial interstitial:opened interstitial:closed')", "expect:window.__game.screen=='menu'") },
    @{ name = "поражение и второе дыхание"; args = @("--platform=1", "--lang=ru", "--cfg=duel.autoplay=2,duel.hp=1", $rich); steps = @(
        "ready", $go, "until:window.__game.buttons.revive,40", "shot:revive", "tap:revive", "wait:2.4",
        "$log.endsWith('placement:revive ad:rewarded rewarded:opened rewarded:rewarded rewarded:closed level_resumed')",
        "until:window.__game.buttons.next,40", "wait:1", "shot:lose", "$log.endsWith('level_failed')") },
    @{ name = "поворот экрана в бою"; args = @("--size=844x390", "--dpr=2", "--lang=tr", $rich); steps = @(
        "ready", $go, "wait:2.6", "shot:land", "size:390,844", "wait:0.8", "card:0,B0", "wait:1", "size:844,390", "wait:0.8", "tap:end_turn", "wait:2", "shot:land2") }
)

$failed = @()
foreach ($s in $list) {
    if ($Only -and $s.name -notlike "*$Only*") { continue }
    Write-Host "=== $($s.name)" -ForegroundColor Cyan
    $a = @((Join-Path $PSScriptRoot "web_smoke.js"), $index.DirectoryName, (Join-Path $root $Out)) + $s.args + @("--steps=" + ($s.steps -join ";"))
    & node @a | Where-Object { $_ -match "\[fail\]|\[lua|\[js|ready:|ошибок" } | ForEach-Object { Write-Host "  $_" }
    if ($LASTEXITCODE -ne 0) { $failed += $s.name }
}
if ($failed.Count) { Write-Host "НЕ ПРОШЛО: $($failed -join '; ')" -ForegroundColor Red; exit 1 }
Write-Host "ВСЁ ПРОШЛО. Снимки: $Out" -ForegroundColor Green
