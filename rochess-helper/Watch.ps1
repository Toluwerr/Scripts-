param([switch]$Background)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$powershell = (Get-Command powershell.exe).Source
if (-not $Background) {
    Start-Process -FilePath $powershell -ArgumentList @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',('"' + $PSCommandPath + '"'),'-Background') -WorkingDirectory $PSScriptRoot -WindowStyle Hidden | Out-Null
    exit 0
}
$identity = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$mutex = New-Object Threading.Mutex($false, ('Local\RoChessAdvisorWatch-' + $identity))
$owned = $false
try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
if (-not $owned) { $mutex.Dispose(); exit 0 }
$pidFile = Join-Path $PSScriptRoot 'watcher.pid'
$logFile = Join-Path $PSScriptRoot 'watcher.log'
try {
    $PID | Set-Content -LiteralPath $pidFile
    $first = $true
    $failures = 0
    while ($true) {
        $healthy = $false
        try {
            $health = Invoke-RestMethod -Uri 'http://127.0.0.1:24819/health' -TimeoutSec 2
            $healthy = $health.application -eq 'rochess-advisor' -and $health.name -like 'Stockfish*' -and $health.ready -ne $false
        } catch {}
        if ($healthy) { $failures = 0 } else { $failures += 1 }
        if ($first -or $failures -ge 2) {
            $first = $false
            try {
                $starter = Join-Path $PSScriptRoot 'Start.ps1'
                $process = Start-Process -FilePath $powershell -ArgumentList @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',('"' + $starter + '"')) -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -Wait -PassThru
                if ($process.ExitCode -ne 0) { throw 'Helper startup failed. Check helper-error.log.' }
                $failures = 0
            } catch {
                if ((Test-Path -LiteralPath $logFile) -and (Get-Item -LiteralPath $logFile).Length -gt 65536) { Clear-Content -LiteralPath $logFile }
                Add-Content -LiteralPath $logFile -Value ((Get-Date -Format o) + ' ' + $_.Exception.Message)
                Start-Sleep -Seconds 15
            }
        }
        Start-Sleep -Seconds 5
    }
} finally {
    if ((Test-Path -LiteralPath $pidFile) -and (Get-Content -LiteralPath $pidFile -Raw).Trim() -eq [string]$PID) { Remove-Item -LiteralPath $pidFile }
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
