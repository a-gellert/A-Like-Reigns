# Симулятор баланса: powershell -File tools/sim.ps1 [боёв] [easy|normal|hard] [seed]
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$lua = if ($env:LUAJIT) { $env:LUAJIT } else { Join-Path (Split-Path -Parent $root) "_tools\luajit\luajit-64.exe" }
if (-not (Test-Path $lua)) { throw "LuaJIT не найден: $lua (задайте `$env:LUAJIT)" }
Push-Location $root
try { & $lua tools/sim.lua @args; exit $LASTEXITCODE } finally { Pop-Location }
