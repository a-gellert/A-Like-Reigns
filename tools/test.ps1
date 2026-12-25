# Юнит-тесты чистой логики (LuaJIT, без движка).
# LuaJIT: $env:LUAJIT или ..\_tools\luajit\luajit-64.exe (копия из Defold/Bob).
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$lua = if ($env:LUAJIT) { $env:LUAJIT } else { Join-Path (Split-Path -Parent $root) "_tools\luajit\luajit-64.exe" }
if (-not (Test-Path $lua)) { throw "LuaJIT не найден: $lua (задайте `$env:LUAJIT)" }
Push-Location $root
$failed = 0
try {
    foreach ($suite in @("test_core.lua", "test_view.lua", "test_meta.lua", "test_economy.lua", "test_screens.lua")) {
        $path = Join-Path $PSScriptRoot $suite
        if (-not (Test-Path $path)) { continue }
        Write-Host "== $suite" -ForegroundColor Cyan
        & $lua $path
        if ($LASTEXITCODE -ne 0) { $failed++ }
    }
}
finally {
    Pop-Location
}
if ($failed -gt 0) { exit 1 }
exit 0
