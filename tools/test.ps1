# Юнит-тесты ядра боя (LuaJIT, без движка).
# LuaJIT: $env:LUAJIT или ..\_tools\luajit\luajit-64.exe (копия из Defold/Bob).
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$lua = if ($env:LUAJIT) { $env:LUAJIT } else { Join-Path (Split-Path -Parent $root) "_tools\luajit\luajit-64.exe" }
if (-not (Test-Path $lua)) { throw "LuaJIT не найден: $lua (задайте `$env:LUAJIT)" }
Push-Location $root
try { & $lua tools/test_core.lua; exit $LASTEXITCODE } finally { Pop-Location }
