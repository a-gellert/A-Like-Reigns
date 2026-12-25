# Проходимость кампании без рекламы и покупок: боты-игроки, параллельно по частям.
#   powershell -ExecutionPolicy Bypass -File tools/sim_campaign.ps1 [-Players 6] [-Shards 6] [-Skill normal|easy] [-Last 45]
param([int]$Players = 6, [int]$Shards = 6, [string]$Skill = "normal", [int]$Last = 45)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$lua = if ($env:LUAJIT) { $env:LUAJIT } else { Join-Path (Split-Path -Parent $root) "_tools\luajit\luajit-64.exe" }
$t0 = Get-Date
$procs = 1..$Shards | ForEach-Object {
    $out = Join-Path $env:TEMP "duel_sim_$_.txt"
    $p = Start-Process -FilePath $lua -ArgumentList "tools/sim_campaign.lua", $Players, $_, $Skill, $Last `
        -WorkingDirectory $root -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError "$out.err"
    $null = $p.Handle
    @{ p = $p; out = $out }
}
$sum = @{}
$runs = @()
foreach ($x in $procs) {
    $x.p.WaitForExit()
    if ($x.p.ExitCode -ne 0) { Get-Content "$($x.out).err"; throw "симулятор упал" }
    foreach ($line in Get-Content $x.out) {
        $f = $line -split " "
        if ($f[0] -eq "S") {
            $n = [int]$f[1]
            if (-not $sum[$n]) { $sum[$n] = New-Object 'double[]' 10 }
            for ($i = 2; $i -lt $f.Count; $i++) { $sum[$n][$i - 2] += [double]::Parse($f[$i], [Globalization.CultureInfo]::InvariantCulture) }
        }
        elseif ($f[0] -eq "P") { $runs += , @([int]$f[2], [int]$f[3], [int]$f[4], [int]$f[5]) }
    }
    Remove-Item $x.out, "$($x.out).err"
}
"этап  с 1-й %  попыток  ур.отряда  золото  ходов  звёзд  застряли"
foreach ($n in ($sum.Keys | Sort-Object)) {
    $s = $sum[$n]
    $passed = [math]::Max(1, $s[2] - $s[7])
    "{0,4}{1,9:n0}{2,9:n1}{3,11:n1}{4,8:n0}{5,7:n1}{6,9:n1}{7,10}" -f $n, (100 * $s[1] / $s[2]), ($s[0] / $s[2]), ($s[4] / $passed),
        ($s[3] / $passed), ($s[5] / $s[8]), ($s[6] / $passed), $s[7]
}
$done = @($runs | Where-Object { $_[0] -gt 40 }).Count
"Игроков: {0}, прошли 40 этапов: {1}. Боёв в среднем: {2:n0}, дней по 14 боёв: {3:n1}, звёзд: {4:n0}. Время: {5:n0} с" -f $runs.Count, $done,
    (($runs | ForEach-Object { $_[1] } | Measure-Object -Average).Average), (($runs | ForEach-Object { $_[2] } | Measure-Object -Average).Average),
    (($runs | ForEach-Object { $_[3] } | Measure-Object -Average).Average), ((Get-Date) - $t0).TotalSeconds
