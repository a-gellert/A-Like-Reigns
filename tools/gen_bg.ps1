# Фоны для игры: PNG из assets/gen/bg -> JPG в assets/bg (их читает game/view/backdrop.lua).
#   powershell -ExecutionPolicy Bypass -File tools/gen_bg.ps1      нужен ffmpeg
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$dst = Join-Path $root "assets\bg"
New-Item -ItemType Directory -Force $dst | Out-Null
Get-ChildItem (Join-Path $root "assets\gen\bg") -Filter *.png | ForEach-Object {
    $out = Join-Path $dst ($_.BaseName + ".jpg")
    & ffmpeg -y -v error -i $_.FullName -vf "scale='min(1280,iw)':-1" -pix_fmt yuvj420p -q:v 4 $out
    if ($LASTEXITCODE -ne 0) { throw "ffmpeg: $($_.Name)" }
    "{0,-18} {1,5:n0} КБ" -f $_.BaseName, ((Get-Item $out).Length / 1KB)
}
