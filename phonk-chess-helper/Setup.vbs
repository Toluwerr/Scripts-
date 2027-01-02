Option Explicit
Dim shell, files, installRoot, script, command
Set shell = CreateObject("WScript.Shell")
Set files = CreateObject("Scripting.FileSystemObject")
installRoot = shell.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\RoChessAdvisor"
If Not files.FolderExists(installRoot) Then files.CreateFolder installRoot
script = "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; "
script = script & "try { Start-Transcript -LiteralPath (Join-Path $env:LOCALAPPDATA 'RoChessAdvisor\setup.log') -Append | Out-Null; "
script = script & "& ([scriptblock]::Create((Invoke-RestMethod ('https://raw.githubusercontent.com/Toluwerr/Scripts-/main/rochess-helper/Install.ps1?t=' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds())))) -AutoStart; "
script = script & "Stop-Transcript | Out-Null } catch { Add-Content -LiteralPath (Join-Path $env:LOCALAPPDATA 'RoChessAdvisor\setup-error.log') -Value $_.Exception.Message; exit 1 }"
command = "powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -Command " & Chr(34) & script & Chr(34)
shell.Run command, 0, False
