$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$bridge = Join-Path $PSScriptRoot 'bridge.mjs'
$health = $null
try {
    $health = Invoke-RestMethod -Uri 'http://127.0.0.1:24819/health' -TimeoutSec 2
} catch {}
if ($health -and $health.application -eq 'rochess-advisor' -and $health.ready -eq $false) {
    Invoke-RestMethod -Uri 'http://127.0.0.1:24819/shutdown' -Method Post -Headers @{Authorization="Bearer $($health.token)"} -TimeoutSec 3 | Out-Null
    Start-Sleep -Seconds 1
    $health = $null
}
if ($health -and $health.name -like 'Stockfish*') {
    try {
        $latest = Invoke-RestMethod -Uri 'https://api.github.com/repos/official-stockfish/Stockfish/releases/latest' -Headers @{'User-Agent'='RoChess-Advisor'} -TimeoutSec 10
    } catch { Write-Host "$($health.name) is running. Update check is currently unavailable."; exit 0 }
    if ($latest.tag_name -eq $health.tag) { Write-Host "$($health.name) helper is already running."; exit 0 }
    if ($health.application -ne 'rochess-advisor') { throw 'Restart the existing Stockfish helper to update it.' }
    Invoke-RestMethod -Uri 'http://127.0.0.1:24819/shutdown' -Method Post -Headers @{Authorization="Bearer $($health.token)"} -TimeoutSec 3 | Out-Null
    Start-Sleep -Seconds 1
}
$node = (Get-Command node.exe -ErrorAction SilentlyContinue).Source
if ($node) {
    $major = & $node -p 'parseInt(process.versions.node)'
    if ([int]$major -lt 22) { $node = $null }
}
if (-not $node) {
    $runtime = Join-Path $PSScriptRoot 'runtime'
    if (Test-Path -LiteralPath $runtime) {
        $cached = Get-ChildItem -LiteralPath $runtime -Directory -Filter 'node-v*-win-*' | Sort-Object LastWriteTimeUtc -Descending
        foreach ($directory in $cached) {
            $candidate = Join-Path $directory.FullName 'node.exe'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { $node = $candidate; break }
        }
    }
}
if (-not $node) {
    $portable = Join-Path $PSScriptRoot 'runtime'
    New-Item -ItemType Directory -Path $portable -Force | Out-Null
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
    $releases = Invoke-RestMethod -Uri 'https://nodejs.org/dist/index.json'
    $release = $releases | Where-Object { $_.lts -and $_.files -contains "win-$arch-zip" } | Select-Object -First 1
    if (-not $release) { throw 'No supported Node.js LTS runtime was found.' }
    $name = "node-$($release.version)-win-$arch.zip"
    $archive = Join-Path $portable $name
    Invoke-WebRequest -Uri "https://nodejs.org/dist/$($release.version)/$name" -OutFile $archive -UseBasicParsing
    $sums = (Invoke-WebRequest -Uri "https://nodejs.org/dist/$($release.version)/SHASUMS256.txt" -UseBasicParsing).Content
    $expected = (($sums -split "`n" | Where-Object { $_.Trim().EndsWith("  $name") }) -split '\s+')[0]
    $actual = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
    if (-not $expected -or $actual -ne $expected) { throw 'Node.js download checksum mismatch.' }
    & tar.exe -xf $archive -C $portable
    if ($LASTEXITCODE -ne 0) { throw 'Node.js extraction failed.' }
    $node = Join-Path $portable "node-$($release.version)-win-$arch/node.exe"
}
$outLog = Join-Path $PSScriptRoot 'helper.log'
$errLog = Join-Path $PSScriptRoot 'helper-error.log'
$process = Start-Process -FilePath $node -ArgumentList @(('"' + $bridge + '"')) -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru -RedirectStandardOutput $outLog -RedirectStandardError $errLog
$process.Id | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'helper.pid')
$deadline = (Get-Date).AddMinutes(5)
do {
    Start-Sleep -Milliseconds 500
    try {
        $health = Invoke-RestMethod -Uri 'http://127.0.0.1:24819/health' -TimeoutSec 2
        if ($health.name -like 'Stockfish*') { Write-Host "$($health.name) is ready. You can run Rochess.lua now."; exit 0 }
    } catch {}
    $process.Refresh()
    if ($process.HasExited) { throw (Get-Content -LiteralPath $errLog -Raw) }
} while ((Get-Date) -lt $deadline)
throw 'Helper startup timed out. Check helper-error.log.'
