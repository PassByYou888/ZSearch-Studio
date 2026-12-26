# Build ZSearch Studio Windows installer (Inno Setup 7, per-user install, no admin required).
# 用法：pwsh -File tools\build_installer.ps1 -Version 1.4.0 -LlamaDir <llama.cpp目录> -PythonZip <python-embed.zip> [-Iscc <ISCC.exe>]
param(
    [string]$Version = "1.5.0",
    [string]$LlamaDir = "",
    [string]$VulkanDir = "",
    [string]$PythonZip = "",
    [string]$OutputDir = "",
    [string]$Iscc = "",
    [string]$Lazbuild = "",
    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"
$Repo = Split-Path -Parent $PSScriptRoot
if (-not $OutputDir) { $OutputDir = Join-Path $Repo "dist" }
New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

function Find-Iscc {
    param([string]$Hint)
    $cands = @()
    if ($Hint) { $cands += $Hint }
    if ($env:INNO_SETUP_ISCC) { $cands += $env:INNO_SETUP_ISCC }
    $cmd = Get-Command "ISCC.exe" -ErrorAction SilentlyContinue
    if ($cmd) { $cands += $cmd.Source }
    $cands += @(
        (Join-Path $env:ProgramFiles "Inno Setup 7\ISCC.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Inno Setup 7\ISCC.exe")
    )
    foreach ($c in $cands) {
        if ($c -and (Test-Path -LiteralPath $c)) { return $c }
    }
    return ""
}
$IsccExe = Find-Iscc -Hint $Iscc
if (-not $IsccExe) { throw "未找到 ISCC.exe，请用 -Iscc 指定或设置 INNO_SETUP_ISCC" }

if (-not $SkipBuild) {
    $Laz = $Lazbuild
    if (-not $Laz) { $Laz = (Get-Command lazbuild.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
    if (-not (Test-Path -LiteralPath $Laz)) { throw "未找到 lazbuild.exe，请用 -Lazbuild 指定" }
    Write-Host "== 编译 ZSearch Studio 主程序 =="
    & $Laz --build-all (Join-Path $Repo "src\zsearch.lpi") | Select-Object -Last 2
    if ($LASTEXITCODE -ne 0) { throw "ZSearch Studio 编译失败" }
    Write-Host "== 编译 ZSearch 启动器 =="
    & $Laz --build-all (Join-Path $Repo "launcher\zsearch.launcher.lpi") | Select-Object -Last 2
    if ($LASTEXITCODE -ne 0) { throw "ZSearch 启动器编译失败" }
}
$MainExe = Join-Path $Repo "bin\zsearch.exe"
$LauncherExe = Join-Path $Repo "bin\zsearch-launcher.exe"
if (-not (Test-Path -LiteralPath $MainExe)) { throw "缺少构建产物：$MainExe" }
if (-not (Test-Path -LiteralPath $LauncherExe)) { throw "缺少构建产物：$LauncherExe" }
if (-not (Test-Path -LiteralPath $LlamaDir)) { throw "请用 -LlamaDir 指定包含 llama-server.exe 的 llama.cpp 运行目录" }
if (-not (Test-Path -LiteralPath (Join-Path $LlamaDir "llama-server.exe"))) { throw "LlamaDir 中缺少 llama-server.exe：$LlamaDir" }
if (-not $PythonZip -or -not (Test-Path -LiteralPath $PythonZip)) { throw "请用 -PythonZip 指定 python-embed-amd64.zip" }

$Stage = Join-Path $OutputDir "stage"
if (Test-Path -LiteralPath $Stage) { Remove-Item -LiteralPath $Stage -Recurse -Force }
New-Item -ItemType Directory -Path $Stage -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $Stage "app") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $Stage "runtime\llama\cpu") -Force | Out-Null

Write-Host "== 组装安装负载 =="
Copy-Item -LiteralPath $LauncherExe -Destination (Join-Path $Stage "ZSearch Studio.exe") -Force
Copy-Item -LiteralPath $MainExe -Destination (Join-Path $Stage "app\zsearch.exe") -Force
foreach ($f in @("core", "vendor", "docs", "assets", "runtime\bootstrap.py", "README.md", "README_en.md", "LICENSE", "llms.txt")) {
    $src = Join-Path $Repo $f
    if (-not (Test-Path -LiteralPath $src)) { continue }
    $dst = Join-Path $Stage $f
    if ((Get-Item -LiteralPath $src).PSIsContainer) {
        $parent = Split-Path -Parent $dst
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        Copy-Item -LiteralPath $src -Destination $dst -Recurse -Force
    } else {
        $parent = Split-Path -Parent $dst
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        Copy-Item -LiteralPath $src -Destination $dst -Force
    }
}
Get-ChildItem -LiteralPath $Stage -Recurse -Directory -Filter "__pycache__" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force
Get-ChildItem -LiteralPath $Stage -Recurse -File -Filter "*.pyc" -ErrorAction SilentlyContinue | Remove-Item -Force

# Embedded Python
$PyTmp = Join-Path $OutputDir "python-embed-tmp"
if (Test-Path -LiteralPath $PyTmp) { Remove-Item -LiteralPath $PyTmp -Recurse -Force }
Expand-Archive -LiteralPath $PythonZip -DestinationPath $PyTmp -Force
$PyDst = Join-Path $Stage "runtime\python"
New-Item -ItemType Directory -Path $PyDst -Force | Out-Null
Copy-Item -Path (Join-Path $PyTmp "*") -Destination $PyDst -Recurse -Force
$pth = Get-ChildItem -LiteralPath $PyDst -Filter "python*._pth" | Select-Object -First 1
if ($pth) {
    $lines = Get-Content -LiteralPath $pth.FullName
    if ($lines -notcontains "import site") { Add-Content -LiteralPath $pth.FullName "import site" }
}

# llama.cpp runtime (CPU always; Vulkan optional)
Copy-Item -Path (Join-Path $LlamaDir "*") -Destination (Join-Path $Stage "runtime\llama\cpu") -Recurse -Force
if ($VulkanDir -and (Test-Path -LiteralPath $VulkanDir) -and (Test-Path -LiteralPath (Join-Path $VulkanDir "llama-server.exe"))) {
    New-Item -ItemType Directory -Path (Join-Path $Stage "runtime\llama\vulkan") -Force | Out-Null
    Copy-Item -Path (Join-Path $VulkanDir "*") -Destination (Join-Path $Stage "runtime\llama\vulkan") -Recurse -Force
}

$Iss = Join-Path $Repo "installer\ZSearchStudio.iss"
Write-Host "== 调用 Inno Setup 生成安装程序 =="
& $IsccExe ("/DStageDir=" + $Stage) ("/DOutputDir=" + $OutputDir) $Iss
if ($LASTEXITCODE -ne 0) { throw "ISCC 生成安装程序失败（退出码 $LASTEXITCODE）" }

$SetupExe = Join-Path $OutputDir ("ZSearchStudio-Setup-{0}.exe" -f $Version)
if (-not (Test-Path -LiteralPath $SetupExe)) { throw "未生成预期安装程序：$SetupExe" }
$len = (Get-Item -LiteralPath $SetupExe).Length
$sha = (Get-FileHash -LiteralPath $SetupExe -Algorithm SHA256).Hash
Write-Host ("安装程序已生成：{0}（{1:N1} MB）" -f $SetupExe, ($len / 1MB))
Write-Host ("SHA-256：{0}" -f $sha)