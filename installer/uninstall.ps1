param([switch]$PurgeData)
$ErrorActionPreference = "SilentlyContinue"
$Dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$state = Join-Path $env:LOCALAPPDATA "ZSearchStudio"
$shell = New-Object -ComObject WScript.Shell
$startDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
Remove-Item (Join-Path $startDir "ZSearch Studio.lnk") -Force
Remove-Item (Join-Path $startDir "ZSearch Studio 使用手册.lnk") -Force
Remove-Item (Join-Path $startDir "卸载 ZSearch Studio.lnk") -Force
Remove-Item (Join-Path ([Environment]::GetFolderPath("Desktop")) "ZSearch Studio.lnk") -Force
Remove-Item "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ZSearchStudio" -Recurse -Force
try { Get-CimInstance Win32_Process | Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($Dir, [System.StringComparison]::OrdinalIgnoreCase) } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force } } catch {}
if ($PurgeData) { Remove-Item $state -Recurse -Force }
Start-Process -FilePath "cmd.exe" -ArgumentList @("/c", "timeout /t 2 /nobreak >nul & rmdir /s /q `"$Dir`"") -WindowStyle Hidden
Write-Host "ZSearch Studio 已卸载。"