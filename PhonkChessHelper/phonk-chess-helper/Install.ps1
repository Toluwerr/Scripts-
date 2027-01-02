param(
    [switch]$AutoStart,
    [switch]$NoStart,
    [string]$InstallDirectory = (Join-Path $env:LOCALAPPDATA 'PhonkChess'),
    [string]$StartupDirectory = ([Environment]::GetFolderPath('Startup')),
    [string]$PackagePath
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$installRoot = [IO.Path]::GetFullPath($InstallDirectory)
New-Item -ItemType Directory -Path $installRoot -Force | Out-Null
$archive = Join-Path $installRoot 'helper-package.zip'
if ($PackagePath) {
    Copy-Item -LiteralPath ([IO.Path]::GetFullPath($PackagePath)) -Destination $archive -Force
} else {
    $url = 'https://raw.githubusercontent.com/Toluwerr/Scripts-/main/PhonkChessHelper.zip?t=' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    Invoke-WebRequest -Uri $url -OutFile $archive -UseBasicParsing
}
$unpack = Join-Path $installRoot 'package'
New-Item -ItemType Directory -Path $unpack -Force | Out-Null
& tar.exe -xf $archive -C $unpack
if ($LASTEXITCODE -ne 0) { throw 'Helper extraction failed.' }
$source = Join-Path $unpack 'phonk-chess-helper'
if (-not (Test-Path -LiteralPath $source)) { $source = $unpack }
$required = @('Start.ps1','Watch.ps1','Start.cmd','bridge.mjs','install.mjs')
foreach ($name in $required) {
    $file = Join-Path $source $name
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Helper package is missing $name." }
}
foreach ($file in Get-ChildItem -LiteralPath $source -File) {
    Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $installRoot $file.Name) -Force
}
if ($AutoStart) {
    $startupRoot = [IO.Path]::GetFullPath($StartupDirectory)
    New-Item -ItemType Directory -Path $startupRoot -Force | Out-Null
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut((Join-Path $startupRoot 'Phonk Chess.lnk'))
    $shortcut.TargetPath = (Get-Command powershell.exe).Source
    $shortcut.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $installRoot 'Watch.ps1') + '" -Background'
    $shortcut.WorkingDirectory = $installRoot
    $shortcut.WindowStyle = 7
    $shortcut.Description = 'Keep the local Stockfish helper running for Phonk Chess'
    $shortcut.Save()
    Write-Host 'The Stockfish helper will start automatically when you sign in to Windows.'
}
Write-Host "Phonk Chess helper installed in $installRoot"
if (-not $NoStart) {
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $installRoot 'Watch.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'Helper startup failed. Run Start.cmd from the installation folder to see the error.' }
    $deadline = (Get-Date).AddMinutes(5)
    $ready = $false
    do {
        try {
            $health = Invoke-RestMethod -Uri 'http://127.0.0.1:24820/health' -TimeoutSec 2
            $ready = $health.application -eq 'phonk-chess' -and $health.name -like 'Stockfish*' -and $health.ready -ne $false
        } catch {}
        if (-not $ready) { Start-Sleep -Milliseconds 500 }
    } while (-not $ready -and (Get-Date) -lt $deadline)
    if (-not $ready) { throw 'Helper startup timed out. Check helper-error.log and watcher.log in the installation folder.' }
    Write-Host "$($health.name) is ready. Its watcher will restart it if it stops."
}
Write-Host 'Setup complete. Run the Phonk Chess script in your executor.'
