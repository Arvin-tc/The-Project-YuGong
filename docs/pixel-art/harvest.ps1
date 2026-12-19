# agy 出图后要用命令行搬文件，会停在确认上。这里直接把它的成图复制到 art_raw，
# agy-image.ps1 看到文件后会自己收尾。-Until 给出父进程号，父进程结束就退出。
param([string]$Out, [int]$Until = 0)
$brain = "$env:USERPROFILE\.gemini\antigravity-cli\brain"
$spec = Get-Content (Join-Path $PSScriptRoot 'jobs.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$names = @($spec.jobs.name) + @($spec.jobs_seasons.name)
do {
    foreach ($n in $names) {
        $log = Join-Path $env:TEMP "agy-image-$n.log"
        if ((Test-Path "$Out\$n.png") -or -not (Test-Path $log)) { continue }
        $m = Select-String -Path $log -Pattern 'Forwarding user message to conversation ([0-9a-f-]{36})' | Select-Object -First 1
        if (-not $m) { continue }
        $dir = Join-Path $brain $m.Matches[0].Groups[1].Value
        $img = Get-ChildItem $dir -File -ErrorAction SilentlyContinue | Where-Object Extension -in '.jpg', '.jpeg', '.png', '.webp' |
            Where-Object { $_.Length -gt 50KB -and $_.LastWriteTime -lt (Get-Date).AddSeconds(-4) } | Sort-Object LastWriteTime | Select-Object -Last 1
        if ($img) { Copy-Item $img.FullName "$Out\$n.png"; Write-Output "harvested $n <- $($img.Name)" }
    }
    if ($Until) { Start-Sleep 3 }
} while ($Until -and (Get-Process -Id $Until -ErrorAction SilentlyContinue))
