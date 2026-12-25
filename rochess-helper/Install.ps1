param(
    [switch]$AutoStart,
    [switch]$NoStart,
    [string]$InstallDirectory = (Join-Path $env:LOCALAPPDATA 'RoChessAdvisor'),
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
    $url = 'https://raw.githubusercontent.com/Toluwerr/Scripts-/main/RochessHelper.zip?t=' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    Invoke-WebRequest -Uri $url -OutFile $archive -UseBasicParsing
}
$unpack = Join-Path $installRoot 'package'
New-Item -ItemType Directory -Path $unpack -Force | Out-Null
& tar.exe -xf $archive -C $unpack
if ($LASTEXITCODE -ne 0) { throw 'Helper extraction failed.' }
$source = Join-Path $unpack 'rochess-helper'
$required = @('Start.ps1','Start.cmd','bridge.mjs','install.mjs','README.md')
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
    $shortcut = $shell.CreateShortcut((Join-Path $startupRoot 'RoChess Advisor.lnk'))
    $shortcut.TargetPath = (Get-Command powershell.exe).Source
    $shortcut.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $installRoot 'Start.ps1') + '"'
    $shortcut.WorkingDirectory = $installRoot
    $shortcut.WindowStyle = 7
    $shortcut.Description = 'Start the local Stockfish helper for RoChess'
    $shortcut.Save()
    Write-Host 'The Stockfish helper will start automatically when you sign in to Windows.'
}
Write-Host "RoChess helper installed in $installRoot"
if (-not $NoStart) {
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $installRoot 'Start.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'Helper startup failed. Run Start.cmd from the installation folder to see the error.' }
}
Write-Host 'Setup complete. Run the RoChess script in your executor.'
