# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Build SandBar (victory.exe + launcher) into builds\<name>\.

.DESCRIPTION
Compiles a release (or diag) victory.exe, rebuilds SandBar-Launcher.exe, then
copies a complete runnable package into builds\<sandbar-<version>-<profile>\>
(version from the workspace `Cargo.toml`, e.g. 0.3.2):

  builds\sandbar-0.3.2-release\
    victory.exe
    README.txt
    launcher\          # WPF launcher (double-click victory.exe opens this)
      SandBar.ps1
      SandBar-Launcher.exe
      lib\, ui\, data\, …

Each run lands in its own folder. Matching SHA is reused; a rebuild of the same
version with a different exe gets -2, -3, … so earlier drops are never overwritten.

.PARAMETER Profile
Cargo profile: release (default) or diag.

.PARAMETER OutDir
Root for packaged builds. Default: <repo>\builds

.PARAMETER Clean
Delete OutDir entirely before packaging this build.

.PARAMETER SkipLauncher
Do not rebuild or copy the WPF launcher (victory.exe only).

.PARAMETER Jobs
CARGO_BUILD_JOBS. 0 = logical CPU count. Default 0.
#>
[CmdletBinding()]
param(
    [ValidateSet("release", "diag")]
    [string]$Profile = "release",
    [string]$OutDir = "",
    [switch]$Clean,
    [switch]$SkipLauncher,
    [int]$Jobs = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Repo = Split-Path -Parent $PSScriptRoot
if ($OutDir -eq "") { $OutDir = Join-Path $Repo "builds" }

function Get-GitShortHash([string]$Dir) {
    try {
        $h = & git -C $Dir rev-parse --short HEAD 2>$null
        if ($LASTEXITCODE -eq 0 -and $h) { return ([string]$h).Trim() }
    } catch { }
    ""
}

function Get-VictoryVersion([string]$Dir) {
    # workspace.package.version in the root Cargo.toml (e.g. 0.3.2).
    $toml = Join-Path $Dir "Cargo.toml"
    if (-not (Test-Path -LiteralPath $toml)) { return "" }
    $inWorkspacePackage = $false
    foreach ($line in Get-Content -LiteralPath $toml) {
        if ($line -match '^\s*\[workspace\.package\]\s*$') {
            $inWorkspacePackage = $true
            continue
        }
        if ($inWorkspacePackage -and $line -match '^\s*\[') { break }
        if ($inWorkspacePackage -and $line -match '^\s*version\s*=\s*"([^"]+)"') {
            return $Matches[1]
        }
    }
    ""
}

function Get-PackageName([string]$ProfileName) {
    $ver = Get-VictoryVersion $Repo
    if ($ver -eq "") { throw "No workspace.package.version in $Repo\Cargo.toml" }
    "sandbar-$ver-$ProfileName"
}

function Get-FileSha256([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Copy-LauncherTree([string]$Src, [string]$Dst) {
    # Runtime bits only: scripts, UI, known-good data, the two small exes. Skip tests/docs noise.
    New-Item -ItemType Directory -Force -Path $Dst | Out-Null
    foreach ($name in @(
        "SandBar.ps1",
        "Install-SandBar.ps1",
        "Set-SandBarContainment.ps1",
        "Build-Exe.ps1",
        "LICENSE",
        "credits.md",
        "SandBar-Launcher.exe",
        "Install-SandBar.exe"
    )) {
        $from = Join-Path $Src $name
        if (Test-Path -LiteralPath $from) {
            Copy-Item -LiteralPath $from -Destination (Join-Path $Dst $name) -Force
        }
    }
    foreach ($dir in @("lib", "ui", "data")) {
        $from = Join-Path $Src $dir
        if (Test-Path -LiteralPath $from) {
            Copy-Item -LiteralPath $from -Destination (Join-Path $Dst $dir) -Recurse -Force
        }
    }
    # Short player-facing note (full README stays in the source tree).
    $launcherReadme = @"
SandBar Launcher
================
Double-click SandBar-Launcher.exe, or let victory.exe beside this folder open it.

Set Game folder (Settings) to your dump with game_scarlett_master.exe.
On Play: pick this build's victory.exe if needed, Block (admin) once, then LAUNCH.
"@
    Set-Content -LiteralPath (Join-Path $Dst "README.txt") -Value $launcherReadme -Encoding UTF8
}

Write-Host "SandBar build → $OutDir  (profile=$Profile)"

if ($Jobs -eq 0) {
    $Jobs = [int]$env:NUMBER_OF_PROCESSORS
    if ($Jobs -lt 1) { $Jobs = 4 }
}
$env:CARGO_BUILD_JOBS = "$Jobs"

Push-Location $Repo
try {
    $cargoArgs = @("build", "-p", "victory", "--locked")
    if ($Profile -eq "release") {
        $cargoArgs += "--release"
    } else {
        $cargoArgs += @("--profile", "diag")
    }
    Write-Host ">> cargo $($cargoArgs -join ' ')"
    & cargo @cargoArgs
    if ($LASTEXITCODE -ne 0) { throw "cargo build failed ($LASTEXITCODE)" }

    $exeSrc = Join-Path $Repo "target\$Profile\victory.exe"
    if (-not (Test-Path -LiteralPath $exeSrc)) {
        throw "Missing $exeSrc after cargo build."
    }

    if (-not $SkipLauncher) {
        $buildExe = Join-Path $Repo "launcher\Build-Exe.ps1"
        if (-not (Test-Path -LiteralPath $buildExe)) {
            throw "Missing launcher\Build-Exe.ps1"
        }
        Write-Host ">> launcher\Build-Exe.ps1"
        & powershell -NoProfile -ExecutionPolicy Bypass -File $buildExe
        if ($LASTEXITCODE -ne 0) { throw "Build-Exe.ps1 failed ($LASTEXITCODE)" }
    }

    if ($Clean -and (Test-Path -LiteralPath $OutDir)) {
        Write-Host ">> cleaning $OutDir"
        Remove-Item -LiteralPath $OutDir -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

    $base = Get-PackageName $Profile
    $sha = Get-FileSha256 $exeSrc
    $name = $base
    $n = 1
    $destExe = $null
    while ($true) {
        $dir = Join-Path $OutDir $name
        $destExe = Join-Path $dir "victory.exe"
        if (-not (Test-Path -LiteralPath $destExe)) { break }
        if ((Get-FileSha256 $destExe) -eq $sha) {
            # Same victory.exe: still refresh the launcher tree so UI/script fixes ship.
            if (-not $SkipLauncher) {
                Write-Host ">> refreshing launcher in $dir"
                $launcherDst = Join-Path $dir "launcher"
                if (Test-Path -LiteralPath $launcherDst) {
                    Remove-Item -LiteralPath $launcherDst -Recurse -Force
                }
                Copy-LauncherTree (Join-Path $Repo "launcher") $launcherDst
            }
            Write-Host "Reused existing package (same victory.exe): $dir"
            Write-Host $dir
            return
        }
        $n++
        $name = "$base-$n"
    }

    $pkg = Join-Path $OutDir $name
    Write-Host ">> packaging $pkg"
    New-Item -ItemType Directory -Force -Path $pkg | Out-Null
    Copy-Item -LiteralPath $exeSrc -Destination $destExe -Force

    if (-not $SkipLauncher) {
        Copy-LauncherTree (Join-Path $Repo "launcher") (Join-Path $pkg "launcher")
    }

    # Optional sidecars already beside the cargo output (D3D12 Agility, etc.).
    $sidecar = Join-Path $Repo "target\$Profile\D3D12"
    if (Test-Path -LiteralPath $sidecar) {
        Copy-Item -LiteralPath $sidecar -Destination (Join-Path $pkg "D3D12") -Recurse -Force
    }

    $note = @"
SandBar package: $name
Version: $(Get-VictoryVersion $Repo)
Built: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
Profile: $Profile
Git: $(Get-GitShortHash $Repo)
SHA-256 victory.exe: $sha

Double-click victory.exe to open the SandBar launcher.
Or open launcher\SandBar-Launcher.exe, set Game folder, Block (admin), LAUNCH.

CLI: victory.exe play `"D:\path\to\game_scarlett_master.exe`"
"@
    Set-Content -LiteralPath (Join-Path $pkg "README.txt") -Value $note -Encoding UTF8

    Write-Host ""
    Write-Host "Done: $pkg"
    Write-Host "  victory.exe + launcher ready to copy or run."
} finally {
    Pop-Location
}
