# Дуэль 4×4 — один прогон сборки в невидимом браузере: снимки экранов и счёт ошибок.
# Шаги и ключи описаны в начале tools/web_smoke.js.
#   powershell -ExecutionPolicy Bypass -File tools/smoke.ps1 -Steps "ready;shot:boot" -Size 390x844 -Lang ru -Platform
param(
    [string]$Steps = "ready;wait:1;shot:boot",
    [string]$Size = "720x1280",
    [string]$Out = "captures\smoke",
    [string]$Cfg = "",
    [string]$Lang = "",
    [string]$Save = "",
    [switch]$Platform
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$index = Get-ChildItem (Join-Path $root "bundle\web") -Recurse -Filter "index.html" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $index) { throw "Сборки нет. Сначала: powershell -File tools/build.ps1" }

$list = @((Join-Path $PSScriptRoot "web_smoke.js"), $index.DirectoryName, (Join-Path $root $Out), "--size=$Size", "--steps=$Steps")
if ($Cfg) { $list += "--cfg=$Cfg" }
if ($Lang) { $list += "--lang=$Lang" }
if ($Save) { $list += "--save=$Save" }
if ($Platform) { $list += "--platform=1" }

& node @list
exit $LASTEXITCODE
