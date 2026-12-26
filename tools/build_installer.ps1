# Build ZSearch Studio Windows installer (7z SFX, per-user install, no admin required).
param(
    [string]$Version = "1.3.0",
    [string]$LlamaDir = "",
    [string]$VulkanDir = "",
    [string]$PythonZip = "",
    [string]$OutputDir = "",
    [string]$SfxModule = "",
    [string]$Rcedit = "",
    [string]$Lazbuild = "",
    [int]$Compression = 7,
    [switch]$SkipBuild
)

$ErrorActionPreference = "Stop"
$Repo = Split-Path -Parent $PSScriptRoot
if (-not $OutputDir) { $OutputDir = Join-Path $Repo "dist" }
$SevenZip = Join-Path $env:ProgramFiles "7-Zip\7z.exe"
if (-not (Test-Path $SevenZip)) { throw "未找到 7-Zip：$SevenZip" }
if ($SfxModule) {
    $Sfx = $SfxModule
} else {
    $candidates = @(
        (Join-Path $env:ProgramFiles "7-Zip\7zS.sfx"),
        (Join-Path $PSScriptRoot "7zS.sfx")
    )
    $Sfx = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $Sfx -or -not (Test-Path $Sfx)) { throw "未找到安装器 SFX 模块 7zS.sfx，请用 -SfxModule 指定（7z.sfx 是解压器模块，不执行安装脚本）" }

if (-not $SkipBuild) {
    $Laz = $Lazbuild
    if (-not $Laz) { $Laz = (Get-Command lazbuild.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
    if (-not $Laz) { $Laz = Join-Path $env:ProgramFiles "Lazarus\lazbuild.exe" }
    if (-not (Test-Path $Laz)) { throw "未找到 lazbuild.exe，请用 -Lazbuild 指定" }
    Write-Host "== 编译 ZSearch Studio 主程序 =="
    & $Laz --build-all (Join-Path $Repo "src\zsearch.lpi") | Select-Object -Last 2
    if ($LASTEXITCODE -ne 0) { throw "ZSearch Studio 编译失败" }
    Write-Host "== 编译 ZSearch 启动器 =="
    & $Laz --build-all (Join-Path $Repo "launcher\zsearch.launcher.lpi") | Select-Object -Last 2
    if ($LASTEXITCODE -ne 0) { throw "ZSearch 启动器编译失败" }
}
$MainExe = Join-Path $Repo "bin\zsearch.exe"
$LauncherExe = Join-Path $Repo "bin\zsearch-launcher.exe"
if (-not (Test-Path $MainExe)) { throw "缺少构建产物：$MainExe" }
if (-not (Test-Path $LauncherExe)) { throw "缺少构建产物：$LauncherExe" }
if (-not (Test-Path $LlamaDir)) { throw "请用 -LlamaDir 指定包含 llama-server.exe 的 llama.cpp 运行目录" }
if (-not (Test-Path (Join-Path $LlamaDir "llama-server.exe"))) { throw "LlamaDir 中缺少 llama-server.exe：$LlamaDir" }
if (-not $PythonZip -or -not (Test-Path $PythonZip)) { throw "请用 -PythonZip 指定 python-embed-amd64.zip" }

if (-not $Rcedit) {
    foreach ($cand in @((Join-Path $PSScriptRoot "rcedit-x64.exe"), (Join-Path $Repo "tools\rcedit-x64.exe"), $env:RCEDIT_EXE)) {
        if ($cand -and (Test-Path -LiteralPath $cand)) { $Rcedit = $cand; break }
    }
}

$Stage = Join-Path $OutputDir "stage"
$Payload = Join-Path $Stage "payload"
if (Test-Path $Stage) { Remove-Item $Stage -Recurse -Force }
New-Item -ItemType Directory -Path $Payload -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $Payload "app") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $Payload "runtime\llama\cpu") -Force | Out-Null

Write-Host "== 组装安装负载 =="
Copy-Item $LauncherExe (Join-Path $Payload "ZSearch Studio.exe")
Copy-Item $MainExe (Join-Path $Payload "app\zsearch.exe")
foreach ($f in @("core", "vendor", "docs", "assets", "runtime\bootstrap.py", "README.md", "README_en.md", "LICENSE", "llms.txt")) {
    $src = Join-Path $Repo $f
    if (-not (Test-Path $src)) { continue }
    $dst = Join-Path $Payload $f
    if ((Get-Item $src).PSIsContainer) {
        Copy-Item $src $dst -Recurse -Exclude "__pycache__"
    } else {
        if (-not (Test-Path (Split-Path -Parent $dst))) { New-Item -ItemType Directory -Path (Split-Path -Parent $dst) -Force | Out-Null }
        Copy-Item $src $dst
    }
}
Get-ChildItem $Payload -Recurse -Directory -Filter "__pycache__" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force

# Embedded Python
$PyTmp = Join-Path $OutputDir "python-embed-tmp"
if (Test-Path $PyTmp) { Remove-Item $PyTmp -Recurse -Force }
Expand-Archive -Path $PythonZip -DestinationPath $PyTmp -Force
$PyDst = Join-Path $Payload "runtime\python"
New-Item -ItemType Directory -Path $PyDst -Force | Out-Null
Copy-Item (Join-Path $PyTmp "*") $PyDst -Recurse -Force
# Enable standard library path in embedded distribution
$pth = Get-ChildItem $PyDst -Filter "python*._pth" | Select-Object -First 1
if ($pth) {
    $lines = Get-Content $pth.FullName
    if ($lines -notcontains "import site") { Add-Content $pth.FullName "import site" }
}

# llama.cpp runtime (CPU always; Vulkan optional)
Copy-Item (Join-Path $LlamaDir "*") (Join-Path $Payload "runtime\llama\cpu") -Recurse -Force
if ($VulkanDir -and (Test-Path $VulkanDir) -and (Test-Path (Join-Path $VulkanDir "llama-server.exe"))) {
    New-Item -ItemType Directory -Path (Join-Path $Payload "runtime\llama\vulkan") -Force | Out-Null
    Copy-Item (Join-Path $VulkanDir "*") (Join-Path $Payload "runtime\llama\vulkan") -Recurse -Force
}

Copy-Item (Join-Path $Repo "installer\install.cmd") $Stage
Copy-Item (Join-Path $Repo "installer\install.ps1") $Stage
Copy-Item (Join-Path $Repo "installer\uninstall.ps1") $Stage
Copy-Item (Join-Path $Repo "installer\sfx-config.txt") $Stage

$Archive = Join-Path $OutputDir "ZSearchStudio-payload.7z"
if (Test-Path $Archive) { Remove-Item $Archive -Force }
Write-Host "== 压缩安装负载（7z -mx=$Compression）=="
Push-Location $Stage
try {
    & $SevenZip a -t7z "-mx=$Compression" -mmt=on $Archive "install.cmd" "install.ps1" "uninstall.ps1" "payload" | Select-Object -Last 2
    if ($LASTEXITCODE -ne 0) { throw "7z 压缩失败" }
} finally { Pop-Location }

$SetupExe = Join-Path $OutputDir ("ZSearchStudio-Setup-{0}.exe" -f $Version)
if (Test-Path $SetupExe) { Remove-Item $SetupExe -Force }
$ConfigFile = Join-Path $Stage "sfx-config.txt"
$SfxUse = $Sfx
$BrandIcon = Join-Path $Repo "assets\branding\zsearch-studio.ico"
if ($Rcedit -and (Test-Path -LiteralPath $Rcedit) -and (Test-Path -LiteralPath $BrandIcon)) {
    $SfxBranded = Join-Path $Stage "7zS-branded.sfx"
    Copy-Item -LiteralPath $Sfx -Destination $SfxBranded -Force
    & $Rcedit $SfxBranded --set-icon $BrandIcon --set-version-string "ProductName" "ZSearch Studio" --set-version-string "FileDescription" "ZSearch Studio Setup" --set-version-string "CompanyName" "Z-Studio" --set-file-version ("{0}.0" -f $Version) --set-product-version ("{0}.0" -f $Version) | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "rcedit 写入安装器图标失败（退出码 $LASTEXITCODE）" }
    $SfxUse = $SfxBranded
} else {
    Write-Warning "未找到 rcedit，生成的安装包将使用 SFX 默认图标（用 -Rcedit 指定 rcedit-x64.exe）"
}
$outStream = [System.IO.File]::Create($SetupExe)
try {
    foreach ($part in @($SfxUse, $ConfigFile, $Archive)) {
        $bytes = [System.IO.File]::ReadAllBytes($part)
        $outStream.Write($bytes, 0, $bytes.Length)
    }
} finally { $outStream.Close() }
if (-not (Test-Path $SetupExe)) { throw "生成安装程序失败" }
$len = (Get-Item $SetupExe).Length
Write-Host ("安装程序已生成：{0}（{1:N1} MB）" -f $SetupExe, ($len / 1MB))
