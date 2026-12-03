# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Runs the same cargo checks as .github/workflows/ci.yml on this machine.

.DESCRIPTION
Mirrors the Windows CI job so a green local run means the GitHub check should
pass for the same tree:

  1. Clippy            cargo clippy --workspace --all-targets --locked -- -D warnings
  2. Clippy diagnostics cargo clippy --workspace --all-targets --all-features --locked -- -D warnings
  3. Tests             cargo test --workspace --locked

Run from anywhere; the script uses the repository that holds this file.

.PARAMETER SkipTests
Stop after both clippy steps (no cargo test).

.PARAMETER InstallToolchain
Run `rustup toolchain install` first (CI does this every job).
#>
[CmdletBinding()]
param(
    [switch]$SkipTests,
    [switch]$InstallToolchain
)

$ErrorActionPreference = 'Stop'
$Repo = Split-Path $PSScriptRoot -Parent
Set-Location $Repo
$env:CARGO_TERM_COLOR = 'always'

function Invoke-CiStep {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string[]]$CargoArgs
    )
    Write-Host ""
    Write-Host "=== $Name ===" -ForegroundColor Cyan
    Write-Host ("cargo " + ($CargoArgs -join ' '))
    & cargo @CargoArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Host ""
        Write-Host "FAILED: $Name (exit $LASTEXITCODE)" -ForegroundColor Red
        exit $LASTEXITCODE
    }
    Write-Host "OK: $Name" -ForegroundColor Green
}

$sw = [Diagnostics.Stopwatch]::StartNew()
Write-Host "CI local — $Repo" -ForegroundColor Cyan
Write-Host "Matches .github/workflows/ci.yml (clippy, clippy all-features, test)."

if ($InstallToolchain) {
    Write-Host ""
    Write-Host "=== rustup toolchain install ===" -ForegroundColor Cyan
    & rustup toolchain install
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAILED: rustup toolchain install (exit $LASTEXITCODE)" -ForegroundColor Red
        exit $LASTEXITCODE
    }
}

Invoke-CiStep -Name 'Clippy' -CargoArgs @(
    'clippy', '--workspace', '--all-targets', '--locked', '--', '-D', 'warnings'
)
Invoke-CiStep -Name 'Clippy, diagnostics build' -CargoArgs @(
    'clippy', '--workspace', '--all-targets', '--all-features', '--locked', '--', '-D', 'warnings'
)
if (-not $SkipTests) {
    Invoke-CiStep -Name 'Tests' -CargoArgs @(
        'test', '--workspace', '--locked'
    )
}

$sw.Stop()
Write-Host ""
Write-Host ("All CI steps passed in {0:mm\:ss}." -f $sw.Elapsed) -ForegroundColor Green
exit 0
