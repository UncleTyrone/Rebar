# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Build Rebar (rebar.exe) into builds\<name>\.

.DESCRIPTION
Compiles a release (or diag) rebar.exe and packages it into
builds\<rebar-<version>-<profile>\> (version from the workspace Cargo.toml).
The WPF/PowerShell launcher is **embedded in rebar.exe** at compile time;
double-click opens it (no separate launcher\ folder required).

  builds\rebar-0.3.2-release\
    rebar.exe
    README.txt

.PARAMETER Profile
Cargo profile: release (default) or diag.

.PARAMETER OutDir
Root for packaged builds. Default: <repo>\builds

.PARAMETER Clean
Delete OutDir entirely before packaging this build.

.PARAMETER IncludeLauncher
Also rebuild and copy the standalone launcher\ tree (debug / optional).
Default packages only rebar.exe.

.PARAMETER Jobs
CARGO_BUILD_JOBS. 0 = logical CPU count. Default 0.
#>
[CmdletBinding()]
param(
    [ValidateSet("release", "diag")]
    [string]$Profile = "release",
    [string]$OutDir = "",
    [switch]$Clean,
    [switch]$IncludeLauncher,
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

function Get-RebarVersion([string]$Dir) {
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
    $ver = Get-RebarVersion $Repo
    if ($ver -eq "") { throw "No workspace.package.version in $Repo\Cargo.toml" }
    "rebar-$ver-$ProfileName"
}

function Get-FileSha256([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Copy-LauncherTree([string]$Src, [string]$Dst) {
    # Runtime bits only: scripts, UI, known-good data, the two small exes. Skip tests/docs noise.
    # Locked exes (launcher still open) are skipped with a warning — other files still refresh.
    New-Item -ItemType Directory -Force -Path $Dst | Out-Null
    foreach ($name in @(
        "Rebar.ps1",
        "Install-Rebar.ps1",
        "Set-RebarContainment.ps1",
        "Build-Exe.ps1",
        "LICENSE",
        "credits.md",
        "Rebar-Launcher.exe",
        "Install-Rebar.exe"
    )) {
        $from = Join-Path $Src $name
        if (Test-Path -LiteralPath $from) {
            try {
                Copy-Item -LiteralPath $from -Destination (Join-Path $Dst $name) -Force -ErrorAction Stop
            } catch {
                Write-Warning "could not refresh $name (in use?): $($_.Exception.Message)"
            }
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
Rebar Launcher
================
Double-click Rebar-Launcher.exe, or let rebar.exe beside this folder open it.

Set Game folder (Settings) to your dump with game_scarlett_master.exe.
On Play: pick this build's rebar.exe if needed, Block (admin) once, then LAUNCH.
"@
    Set-Content -LiteralPath (Join-Path $Dst "README.txt") -Value $launcherReadme -Encoding UTF8
}

Write-Host "Rebar build → $OutDir  (profile=$Profile)"

if ($Jobs -eq 0) {
    $Jobs = [int]$env:NUMBER_OF_PROCESSORS
    if ($Jobs -lt 1) { $Jobs = 4 }
}
$env:CARGO_BUILD_JOBS = "$Jobs"

Push-Location $Repo
try {
    $cargoArgs = @("build", "-p", "rebar", "--locked")
    if ($Profile -eq "release") {
        $cargoArgs += "--release"
    } else {
        $cargoArgs += @("--profile", "diag")
    }
    Write-Host ">> cargo $($cargoArgs -join ' ')"
    & cargo @cargoArgs
    if ($LASTEXITCODE -ne 0) { throw "cargo build failed ($LASTEXITCODE)" }

    $exeSrc = Join-Path $Repo "target\$Profile\rebar.exe"
    if (-not (Test-Path -LiteralPath $exeSrc)) {
        throw "Missing $exeSrc after cargo build."
    }

    if ($IncludeLauncher) {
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

    $name = Get-PackageName $Profile
    $sha = Get-FileSha256 $exeSrc
    $pkg = Join-Path $OutDir $name
    Write-Host ">> packaging $pkg (overwrite in place)"
    New-Item -ItemType Directory -Force -Path $pkg | Out-Null
    # Copy over existing files so a running rebar.exe does not block the whole package.
    Copy-Item -LiteralPath $exeSrc -Destination (Join-Path $pkg "rebar.exe") -Force

    if ($IncludeLauncher) {
        $launcherDst = Join-Path $pkg "launcher"
        New-Item -ItemType Directory -Force -Path $launcherDst | Out-Null
        Copy-LauncherTree (Join-Path $Repo "launcher") $launcherDst
    }

    # Optional sidecars already beside the cargo output (D3D12 Agility, etc.).
    $sidecar = Join-Path $Repo "target\$Profile\D3D12"
    if (Test-Path -LiteralPath $sidecar) {
        $d3dDst = Join-Path $pkg "D3D12"
        if (Test-Path -LiteralPath $d3dDst) {
            Remove-Item -LiteralPath $d3dDst -Recurse -Force -ErrorAction SilentlyContinue
        }
        Copy-Item -LiteralPath $sidecar -Destination $d3dDst -Recurse -Force
    }

    $note = @"
Rebar package: $name
Version: $(Get-RebarVersion $Repo)
Built: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
Profile: $Profile
Git: $(Get-GitShortHash $Repo)
SHA-256 rebar.exe: $sha

Double-click rebar.exe to open the built-in Rebar launcher
(game_scarlett_master.exe beside rebar.exe is detected automatically).

CLI: rebar.exe play `"D:\path\to\game_scarlett_master.exe`"
"@
    Set-Content -LiteralPath (Join-Path $pkg "README.txt") -Value $note -Encoding UTF8

    Write-Host ""
    Write-Host "Done: $pkg"
    Write-Host "  rebar.exe ready (launcher embedded)."
} finally {
    Pop-Location
}
