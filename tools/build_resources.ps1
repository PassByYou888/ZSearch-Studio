# -*- coding: utf-8 -*-
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$candidates = @()
if ($env:WINDIRES) { $candidates += $env:WINDIRES }
$cmd = Get-Command windres.exe -ErrorAction SilentlyContinue
if ($cmd) { $candidates += $cmd.Source }
if ($env:LAZARUS_DIR) {
    $candidates += (Join-Path $env:LAZARUS_DIR 'fpc\3.2.2\bin\x86_64-win64\windres.exe')
    $candidates += (Join-Path $env:LAZARUS_DIR 'fpc\3.2.2\bin\i386-win32\windres.exe')
} else {
    $lazRoot = Join-Path $env:SystemDrive 'lazarus\fpc\3.2.2\bin'
    $candidates += (Join-Path $lazRoot 'x86_64-win64\windres.exe')
    $candidates += (Join-Path $lazRoot 'i386-win32\windres.exe')
}
$windres = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
if (-not $windres) { throw 'windres.exe not found; set WINDIRES or LAZARUS_DIR' }
$ico = (Join-Path $repo 'assets\branding\zsearch-studio.ico').Replace('\','/')
if (-not (Test-Path -LiteralPath $ico)) { throw "missing icon: $ico" }
$ver = '1.3.0.0'
$verComma = '1,3,0,0'

function New-VersionBlock([string]$Desc, [string]$Internal, [string]$Original) {
@"
1 VERSIONINFO
FILEVERSION $verComma
PRODUCTVERSION $verComma
FILEFLAGSMASK 0x3fL
FILEFLAGS 0x0L
FILEOS 0x40004L
FILETYPE 0x1L
FILESUBTYPE 0x0L
BEGIN
  BLOCK "StringFileInfo"
  BEGIN
    BLOCK "040904b0"
    BEGIN
      VALUE "CompanyName", "Z-Studio / PassByYou888"
      VALUE "FileDescription", "$Desc"
      VALUE "FileVersion", "$ver"
      VALUE "InternalName", "$Internal"
      VALUE "LegalCopyright", "MIT License"
      VALUE "OriginalFilename", "$Original"
      VALUE "ProductName", "ZSearch Studio"
      VALUE "ProductVersion", "1.3.0"
    END
  END
  BLOCK "VarFileInfo"
  BEGIN
    VALUE "Translation", 0x409, 1200
  END
END
"@
}

$tmp = Join-Path $repo 'build\resources'
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

$rcMain = Join-Path $tmp 'zsearch.rc'
$body = "1 ICON `"$ico`"`r`n" + (New-VersionBlock 'ZSearch Studio - AI Deep Search Desktop' 'zsearch' 'zsearch.exe')
[System.IO.File]::WriteAllText($rcMain, $body, [System.Text.Encoding]::ASCII)
& $windres -i $rcMain -o (Join-Path $repo 'src\zsearch.res') -O coff
if ($LASTEXITCODE -ne 0) { throw "windres main failed: $LASTEXITCODE" }

$rcL = Join-Path $tmp 'zsearch.launcher.rc'
$bodyL = "1 ICON `"$ico`"`r`n1 24 `"$((Join-Path $repo 'launcher\zsearch.launcher.manifest').Replace('\','/'))`"`r`n" + (New-VersionBlock 'ZSearch Studio Launcher' 'zsearch-launcher' 'zsearch-launcher.exe')
[System.IO.File]::WriteAllText($rcL, $bodyL, [System.Text.Encoding]::ASCII)
& $windres -i $rcL -o (Join-Path $repo 'launcher\zsearch.launcher.res') -O coff
if ($LASTEXITCODE -ne 0) { throw "windres launcher failed: $LASTEXITCODE" }
Write-Output "resource files generated: src\zsearch.res, launcher\zsearch.launcher.res"
