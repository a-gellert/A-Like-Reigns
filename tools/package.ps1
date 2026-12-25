# Duel 4x4 - release web bundle.
# Builds release, patches the web bundle (icon, favicon, page) and zips it for Yandex Games / Playgama.
#
#   powershell -ExecutionPolicy Bypass -File tools/package.ps1
#
# Output: dist/duel4x4-web.zip

param(
    [string]$Out = "dist"
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Push-Location $root
try {
    & (Join-Path $PSScriptRoot "build.ps1") -Variant release
    if ($LASTEXITCODE -ne 0) { throw "release build failed" }

    $index = Get-ChildItem (Join-Path $root "bundle\web") -Recurse -Filter "index.html" |
        Select-Object -First 1
    if (-not $index) { throw "index.html not found after build" }

    $dist = Join-Path $root $Out
    New-Item -ItemType Directory -Force -Path $dist | Out-Null
    $zip = Join-Path $dist "duel4x4-web.zip"
    if (Test-Path $zip) { Remove-Item $zip -Force }

    # not Compress-Archive: PowerShell 5.1 writes "archive\file" with a backslash and the folder breaks on Linux servers
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $app = $index.DirectoryName
    $pack = [IO.Compression.ZipFile]::Open($zip, "Create")
    try {
        foreach ($f in Get-ChildItem $app -Recurse -File) {
            $name = $f.FullName.Substring($app.Length + 1).Replace("\", "/")
            if ($name -match "[^\x21-\x7e]") { throw "bad file name for the store: $name" }
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($pack, $f.FullName, $name, "Optimal")
        }
    }
    finally { $pack.Dispose() }
    $sizeMb = [math]::Round((Get-Item $zip).Length / 1MB, 2)
    Write-Host ""
    Write-Host "PACKAGE OK  ($sizeMb MB)" -ForegroundColor Green
    Write-Host "ZIP:        $zip"
    Write-Host "APP DIR:    $($index.DirectoryName)"
}
finally {
    Pop-Location
}
