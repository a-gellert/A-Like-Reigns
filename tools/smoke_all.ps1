# Duel 4x4 - полный smoke-прогон. Падает при любой Lua/JS ошибке или провале проверки.
# Usage: powershell -ExecutionPolicy Bypass -File tools/smoke_all.ps1
param(
    [string]$Out = "captures\smoke_all"
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$index = Get-ChildItem (Join-Path $root "bundle\web") -Recurse -Filter "index.html" -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $index) { throw "No build found. Run: powershell -File tools/build.ps1" }
$bundle = $index.DirectoryName
$runner = Join-Path $PSScriptRoot "web_smoke.js"
$outDir = Join-Path $root $Out
$failed = 0

function Invoke-Smoke([string]$name, [string[]]$extra) {
    Write-Host "=== $name" -ForegroundColor Cyan
    $old = $ErrorActionPreference
    $ErrorActionPreference = "SilentlyContinue"
    $out = & node $runner $bundle $outDir @extra 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    ($out -split "`n") | Where-Object { $_ -match 'lua-err|js-err|Lua/JS|shot:' } | ForEach-Object {
        Write-Host ("  " + $_.TrimEnd())
    }
    if ($code -ne 0) {
        $script:failed++
        Write-Host "  FAIL $name (exit $code)" -ForegroundColor Red
    }
    return $out
}

$null = Invoke-Smoke "portrait 720x1280: drag -> end turn -> bot" @(
    "--size=720x1280",
    "--steps=wait:6;shot:p_boot;drag:175,1030,100,320;wait:1;shot:p_hit;click:630,740;wait:4;shot:p_bot"
)

$null = Invoke-Smoke "landscape 1600x900: drag -> end turn -> bot" @(
    "--size=1600x900",
    "--steps=wait:6;shot:l_boot;drag:616,775,530,260;wait:1;shot:l_hit;click:1490,800;wait:4;shot:l_bot"
)

$null = Invoke-Smoke "phone 390x844: load" @(
    "--size=390x844",
    "--steps=wait:6;shot:phone"
)

$null = Invoke-Smoke "autoplay: battle 1 -> draft -> battle 2" @(
    "--size=720x1280",
    "--cfg=duel.autoplay=1",
    "--steps=wait:100;click:360,750;wait:1;click:620,400;click:446,400;click:273,640;click:100,640;wait:0.3;click:585,910;wait:2;shot:a_draft_battle;wait:120;shot:a_battle2_end"
)

$poki = Invoke-Smoke "poki: gameplay_start только после ввода" @(
    "--size=720x1280",
    "--poki=1",
    "--steps=wait:5;js:window.__pokiLog.filter(function(e){return e.name.indexOf('gameplay')===0}).length;click:630,740;wait:1;js:window.__pokiLog.filter(function(e){return e.name.indexOf('gameplay')===0}).length"
)
if ($poki -notmatch '=> 0' -or $poki -notmatch '=> 1') {
    $failed++
    Write-Host "  FAIL poki order: expected 0 before input and 1 after" -ForegroundColor Red
}

$null = Invoke-Smoke "lang ru: battle + draft" @(
    "--size=720x1280",
    "--lang=ru",
    "--steps=wait:5;shot:ru_battle"
)
$null = Invoke-Smoke "lang ru: draft" @(
    "--size=720x1280",
    "--lang=ru",
    "--cfg=duel.screen=draft,duel.stage=2",
    "--steps=wait:5;shot:ru_draft"
)
$null = Invoke-Smoke "lang en: battle + draft" @(
    "--size=720x1280",
    "--lang=en",
    "--steps=wait:5;shot:en_battle"
)
$null = Invoke-Smoke "lang en: draft" @(
    "--size=720x1280",
    "--lang=en",
    "--cfg=duel.screen=draft,duel.stage=2",
    "--steps=wait:5;shot:en_draft"
)

Write-Host ""
if ($failed -gt 0) {
    Write-Host "SMOKE ALL FAILED: $failed scenario(s)" -ForegroundColor Red
    exit 1
}
Write-Host "SMOKE ALL OK" -ForegroundColor Green
Write-Host "Screenshots: $outDir"
exit 0
