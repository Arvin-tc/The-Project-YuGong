# 生成像素素材原图。已有的文件会跳过，所以中断后重跑即可续做。
# 用法: powershell -ExecutionPolicy Bypass -File docs/pixel-art/generate.ps1 [-Set jobs|jobs_seasons] [-Only a,b] [-Parallel 3]
param([string]$Set = 'jobs', [string]$Only = '', [int]$Parallel = 3,
      [string]$Out = (Join-Path $PSScriptRoot '..\..\..\art_raw'))
$tool = "$env:USERPROFILE\.claude\tools\agy-image.ps1"
$Out = (Resolve-Path $Out).Path
$spec = Get-Content (Join-Path $PSScriptRoot 'jobs.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$pick = @($Only -split ',' | Where-Object { $_ })
$todo = @($spec.$Set | Where-Object { ($pick.Count -eq 0 -or $pick -contains $_.name) -and -not (Test-Path "$Out\$($_.name).png") })
Write-Output "todo: $($todo.name -join ', ')"
$running = @()
$reaper = Start-Job -ArgumentList "$PSScriptRoot\harvest.ps1", $Out, $PID -ScriptBlock { param($h, $o, $p) & powershell -ExecutionPolicy Bypass -File $h -Out $o -Until $p }
foreach ($j in $todo) {
    while (@($running | Where-Object State -eq 'Running').Count -ge $Parallel) { Start-Sleep 3 }
    $running += Start-Job -Name $j.name -ArgumentList $tool, "$($j.prompt) $($spec.($j.style))", "$Out\$($j.name).png" -ScriptBlock {
        param($t, $p, $o) & powershell -ExecutionPolicy Bypass -File $t -Prompt $p -OutFile $o -TimeoutSec 480
    }
}
$running | Wait-Job | ForEach-Object { Write-Output "[$($_.Name)] $(Receive-Job $_ | Out-String)" }
$reaper | Stop-Job; $reaper | Remove-Job -Force
