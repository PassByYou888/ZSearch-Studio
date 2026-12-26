# ZSearch Studio 安装脚本（UTF-8 with BOM）
param(
    [string]$InstallDir = "",
    [switch]$NoLaunch,
    [switch]$NoShortcuts
)

$ErrorActionPreference = "Stop"
$Payload = Join-Path $PSScriptRoot "payload"
if (-not (Test-Path (Join-Path $Payload "app\zsearch.exe"))) {
    Write-Host "安装包内容不完整：缺少 payload\app\zsearch.exe"
    exit 2
}
if (-not $InstallDir) {
    if ($env:ZSEARCH_INSTALL_DIR) { $InstallDir = $env:ZSEARCH_INSTALL_DIR }
    else { $InstallDir = Join-Path $env:LOCALAPPDATA "Programs\ZSearch Studio" }
}
if ($env:ZSEARCH_NO_LAUNCH -eq "1") { $NoLaunch = $true }

Write-Host "正在安装 ZSearch Studio 到：$InstallDir"
New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
$rc = Start-Process -FilePath "robocopy.exe" -ArgumentList @($Payload, $InstallDir, "/E", "/NFL", "/NDL", "/NJH", "/NJS", "/NP", "/R:2", "/W:1") -Wait -PassThru -WindowStyle Hidden
if ($rc.ExitCode -ge 8) {
    Write-Host "复制安装文件失败（robocopy 退出码 $($rc.ExitCode)）"
    exit 3
}
Copy-Item (Join-Path $PSScriptRoot "uninstall.ps1") (Join-Path $InstallDir "uninstall.ps1") -Force

$Launcher = Join-Path $InstallDir "ZSearch Studio.exe"
if (-not (Test-Path $Launcher)) {
    Write-Host "安装失败：未找到 $Launcher"
    exit 4
}
$BrandIcon = Join-Path $InstallDir "assets\branding\zsearch-studio.ico"
if (-not (Test-Path $BrandIcon)) { $BrandIcon = $Launcher }
$ManualPdf = Join-Path $InstallDir "docs\USER_MANUAL_zh.pdf"

if (-not $NoShortcuts) {
    try {
        $shell = New-Object -ComObject WScript.Shell
        $startDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
        New-Item -ItemType Directory -Path $startDir -Force | Out-Null
        foreach ($lnkPath in @((Join-Path $startDir "ZSearch Studio.lnk"), (Join-Path ([Environment]::GetFolderPath("Desktop")) "ZSearch Studio.lnk"))) {
            $lnk = $shell.CreateShortcut($lnkPath)
            $lnk.TargetPath = $Launcher
            $lnk.WorkingDirectory = $InstallDir
            $lnk.IconLocation = "$BrandIcon,0"
            $lnk.Description = "ZSearch Studio · 本地 AI 深度搜索工具"
            $lnk.Save()
        }
        if (Test-Path $ManualPdf) {
            $manualLnk = $shell.CreateShortcut((Join-Path $startDir "ZSearch Studio 使用手册.lnk"))
            $manualLnk.TargetPath = $ManualPdf
            $manualLnk.WorkingDirectory = $InstallDir
            $manualLnk.IconLocation = "$BrandIcon,0"
            $manualLnk.Description = "ZSearch Studio 使用手册（PDF）"
            $manualLnk.Save()
        }
        $uninstall = $shell.CreateShortcut((Join-Path $startDir "卸载 ZSearch Studio.lnk"))
        $uninstall.TargetPath = "powershell.exe"
        $uninstall.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $InstallDir 'uninstall.ps1')`""
        $uninstall.WorkingDirectory = $InstallDir
        $uninstall.IconLocation = "$BrandIcon,0"
        $uninstall.Description = "卸载 ZSearch Studio"
        $uninstall.Save()
    } catch {
        Write-Host "创建快捷方式失败（不影响安装）：$($_.Exception.Message)"
    }
}

try {
    $reg = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ZSearchStudio"
    New-Item -Path $reg -Force | Out-Null
    New-ItemProperty -Path $reg -Name DisplayName -Value "ZSearch Studio" -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $reg -Name DisplayVersion -Value "1.2.1" -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $reg -Name Publisher -Value "Z-Studio" -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $reg -Name InstallLocation -Value $InstallDir -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $reg -Name DisplayIcon -Value "$BrandIcon,0" -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $reg -Name NoModify -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $reg -Name NoRepair -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $reg -Name UninstallString -Value "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $InstallDir 'uninstall.ps1')`"" -PropertyType String -Force | Out-Null
} catch {
    Write-Host "写入卸载注册表项失败（不影响安装）：$($_.Exception.Message)"
}

Write-Host "安装完成。"
if (-not $NoLaunch) {
    Write-Host "正在启动 ZSearch Studio 启动器（首次启动会自动部署 Z-AgentHub 并下载本地文本与视觉模型）…"
    Start-Process -FilePath $Launcher -WorkingDirectory $InstallDir
}
exit 0
