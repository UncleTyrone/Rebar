# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Build Rebar (rebar.exe) into builds\<name>\.

.DESCRIPTION
Compiles a release (or diag) rebar.exe and packages it into
builds\rebar-<version>-<profile>\ (version from the workspace Cargo.toml).
The WPF/PowerShell launcher is **embedded in rebar.exe** at compile time
(apps/rebar/build_rebar.rs); a double-click, or `rebar.exe launcher`, unpacks it into
%LOCALAPPDATA%\rebar\launcher and opens it. No separate launcher folder is needed.

  builds\rebar-<version>-release\
    rebar.exe
    shader-replace\     (the compiled replacement shaders rebar.exe loads from its own folder)
    README.txt

This is the same flow and the same layout the Rebar build always had. Rebar's code is the
renamed larp tree (see sync\README.md); this script is Rebar's own.

.PARAMETER Profile
Cargo profile: release (default) or diag (adds the diagnostics feature).

.PARAMETER OutDir
Root for packaged builds. Default: <repo>\builds

.PARAMETER Clean
Delete OutDir entirely before packaging this build.

.PARAMETER Jobs
CARGO_BUILD_JOBS. 0 = logical CPU count. Default 0.
#>
[CmdletBinding()]
param(
    [ValidateSet("release", "diag")]
    [string]$Profile = "release",
    [string]$OutDir = "",
    [switch]$Clean,
    [int]$Jobs = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if ($OutDir -eq "") { $OutDir = Join-Path $Repo "builds" }

function Get-GitShortHash([string]$Dir) {
    try {
        $h = & git -C $Dir rev-parse --short HEAD 2>$null
        if ($LASTEXITCODE -eq 0 -and $h) { return ([string]$h).Trim() }
    } catch { }
    ""
}

function Get-RebarVersion([string]$Dir) {
    # workspace.package.version in the root Cargo.toml.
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

Write-Host "Rebar build -> $OutDir  (profile=$Profile)"

if ($Jobs -eq 0) {
    $Jobs = [int]$env:NUMBER_OF_PROCESSORS
    if ($Jobs -lt 1) { $Jobs = 4 }
}
$env:CARGO_BUILD_JOBS = "$Jobs"

$TargetRoot = if ($env:CARGO_TARGET_DIR) { $env:CARGO_TARGET_DIR } else { Join-Path $Repo "target" }

Push-Location $Repo
try {
    $cargoArgs = @("build", "-p", "rebar", "--locked")
    if ($Profile -eq "release") {
        $cargoArgs += "--release"
    } else {
        $cargoArgs += @("--profile", "diag", "--features", "diagnostics")
    }
    Write-Host ">> cargo $($cargoArgs -join ' ')"
    & cargo @cargoArgs
    if ($LASTEXITCODE -ne 0) { throw "cargo build failed ($LASTEXITCODE)" }

    $exeSrc = Join-Path $TargetRoot "$Profile\rebar.exe"
    if (-not (Test-Path -LiteralPath $exeSrc)) {
        throw "Missing $exeSrc after cargo build."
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

    # The replacement shaders the build compiled; rebar.exe reads them from <its folder>\shader-replace.
    # (apps/rebar/build.rs writes them to <repo>\target\shader-replace whatever CARGO_TARGET_DIR is.)
    $replaceSrc = @(
        (Join-Path $Repo "target\shader-replace"),
        (Join-Path $TargetRoot "shader-replace"),
        (Join-Path $TargetRoot "$Profile\shader-replace")
    ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if ($replaceSrc) {
        $replaceDst = Join-Path $pkg "shader-replace"
        New-Item -ItemType Directory -Force -Path $replaceDst | Out-Null
        Copy-Item -Path (Join-Path $replaceSrc "*") -Destination $replaceDst -Recurse -Force
    } else {
        Write-Warning "No compiled shader-replace folder under $TargetRoot; the package has none."
    }

    # The unified .bat launchers (bat\Rebar.bat, bat\Runtimes.bat, lib\, reference\) go to the package
    # root, and the runtime fetch scripts (scripts\get) to scripts\get\, where the .bat files and the launcher look.
    $batSrc = Join-Path $Repo "bat"
    if (Test-Path -LiteralPath $batSrc) {
        Get-ChildItem -LiteralPath $batSrc -Force | Where-Object { $_.Name -notin @("tests", ".gitignore") } | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $pkg -Recurse -Force
        }
    }
    # larp's own launcher files (docs\launchers, left where larp keeps them) are what the .bat launchers
    # read their flags from at run time: they go to reference\ beside Rebar.bat.
    $launchersSrc = Join-Path $Repo "docs\launchers"
    if (Test-Path -LiteralPath $launchersSrc) {
        $refDst = Join-Path $pkg "reference"
        New-Item -ItemType Directory -Force -Path $refDst | Out-Null
        Get-ChildItem -LiteralPath $launchersSrc -File | Where-Object { $_.Extension -in @(".bat", ".md") } | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $refDst -Force
        }
    }
    $fetchSrc = Join-Path $Repo "scripts\get"
    $fetchDst = Join-Path $pkg "scripts\get"
    $fetchFiles = @(Get-ChildItem -LiteralPath $fetchSrc -Filter "get-*.ps1" -File -ErrorAction SilentlyContinue)
    if ($fetchFiles.Count -gt 0) {
        New-Item -ItemType Directory -Force -Path $fetchDst | Out-Null
        $fetchFiles | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $fetchDst -Force }
    }
    $controls = Join-Path $Repo "docs\controls.example.ini"
    if (Test-Path -LiteralPath $controls) { Copy-Item -LiteralPath $controls -Destination $pkg -Force }

    # Vendor runtimes (DLSS, FSR, D3D12 Agility, MFG) are never packaged: Runtimes.bat (or
    # scripts\get\get-runtimes.ps1) fetches them on demand, only when they are not already supplied.
    foreach ($stale in @("D3D12", "dlss", "fsr")) {
        $gone = Join-Path $pkg $stale
        if (Test-Path -LiteralPath $gone) { Remove-Item -LiteralPath $gone -Recurse -Force -ErrorAction SilentlyContinue }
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

Prefer a .bat? Rebar.bat is the unified launcher (game folder, NVIDIA fix, Defender exclusion, play with
keyboard/gamepad). Runtimes.bat shows which runtimes (D3D12 Agility, DLSS, FSR, MFG) are supplied and fetches
only the missing ones.

CLI: rebar.exe run "D:\path\to\game_scarlett_master.exe" --console series-x --execute
"@
    Set-Content -LiteralPath (Join-Path $pkg "README.txt") -Value $note -Encoding UTF8

    Write-Host ""
    Write-Host "Done: $pkg"
    Write-Host "  rebar.exe ready (launcher embedded)."
} finally {
    Pop-Location
}
