# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Local gate: fmt, policy, clippy x2, then cargo test --workspace --locked.

.DESCRIPTION
Default steps (in order):

  1. rustup toolchain install              (optional: -InstallToolchain)
  2. cargo fmt --all -- --check
  3. cargo xtask policy
  4. cargo clippy --workspace --all-targets --locked -- -D warnings
  5. cargo clippy --workspace --all-targets --all-features --locked -- -D warnings
  6. cargo test  --workspace --locked

.PARAMETER CiOnly
Only clippy x2 + cargo test (exact GitHub CI steps).

.PARAMETER Quick
Fmt + policy + clippy; skip tests.

.PARAMETER SkipFmt
Skip rustfmt --check.

.PARAMETER SkipPolicy
Skip cargo xtask policy.

.PARAMETER FailFast
Stop on the first failed step.

.PARAMETER InstallToolchain
Run rustup toolchain install first.

.PARAMETER Jobs
Pass -j N to cargo.

.PARAMETER Log
Write step headers / OK-FAILED lines to this path (UTF-8).
#>
[CmdletBinding()]
param(
    [switch]$CiOnly,
    [switch]$Quick,
    [switch]$SkipFmt,
    [switch]$SkipPolicy,
    [switch]$FailFast,
    [switch]$InstallToolchain,
    [ValidateRange(1, 256)]
    [int]$Jobs = 0,
    [string]$Log = ''
)

$ErrorActionPreference = 'Stop'
$Repo = Split-Path $PSScriptRoot -Parent
Set-Location $Repo
$env:CARGO_TERM_COLOR = 'always'

$script:Results = [System.Collections.Generic.List[object]]::new()
$script:LogWriter = $null
$script:LastStepExit = 0

if ($Log) {
    $dir = Split-Path -Parent $Log
    if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $script:LogWriter = [IO.StreamWriter]::new($Log, $false, [Text.UTF8Encoding]::new($false))
}

function Write-Log([string]$Line) {
    if ($script:LogWriter) { $script:LogWriter.WriteLine($Line) }
}

function Invoke-VerifyStep {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][scriptblock]$Action,
        [string]$Display = ''
    )
    Write-Host ""
    Write-Host "=== $Name ===" -ForegroundColor Cyan
    if ($Display) { Write-Host $Display }
    Write-Log ""
    Write-Log "=== $Name ==="
    if ($Display) { Write-Log $Display }

    $stepSw = [Diagnostics.Stopwatch]::StartNew()
    $script:LastStepExit = 0
    try {
        # Do not assign/capture Action output. `$null = & $Action` steals cargo's
        # stdout (the `test … ok` lines) while leaving stderr (`Running`/`Compiling`).
        & $Action
        $code = [int]$script:LastStepExit
    } catch {
        Write-Host $_ -ForegroundColor Red
        Write-Log $_.ToString()
        $code = 1
    }
    $stepSw.Stop()
    $secs = [math]::Round($stepSw.Elapsed.TotalSeconds, 1)
    $ok = ($code -eq 0)
    $script:Results.Add([pscustomobject]@{
        Name = $Name
        Ok = $ok
        Exit = $code
        Seconds = $secs
    }) | Out-Null

    if ($ok) {
        Write-Host "OK: $Name (${secs}s)" -ForegroundColor Green
        Write-Log "OK: $Name (${secs}s)"
    } else {
        Write-Host "FAILED: $Name (exit $code, ${secs}s)" -ForegroundColor Red
        Write-Log "FAILED: $Name (exit $code, ${secs}s)"
        if ($FailFast) {
            if ($script:LogWriter) { $script:LogWriter.Flush(); $script:LogWriter.Dispose() }
            Write-Host ""
            Write-Host "Stopping early (-FailFast)." -ForegroundColor Yellow
            exit $(if ($code -ne 0) { $code } else { 1 })
        }
    }
}

function Invoke-Cargo {
    param([Parameter(Mandatory)][string[]]$CargoArgs)
    $list = [System.Collections.Generic.List[string]]::new()
    foreach ($a in $CargoArgs) { [void]$list.Add($a) }
    if ($Jobs -gt 0 -and $list.Count -ge 1) {
        $list.Insert(1, '-j')
        $list.Insert(2, "$Jobs")
    }
    $argv = $list.ToArray()
    $display = 'cargo ' + ($argv -join ' ')
    Write-Host $display
    Write-Log $display
    # Native stdout must reach the console (test harness `… ok` lines live there).
    & cargo @argv
    if ($null -eq $LASTEXITCODE) { $code = 0 } else { $code = [int]$LASTEXITCODE }
    $script:LastStepExit = $code
    # Avoid emitting $code into the caller's pipeline (would print a bare number).
    return
}

$total = [Diagnostics.Stopwatch]::StartNew()
Write-Host "verify — $Repo" -ForegroundColor Cyan
if ($CiOnly) {
    Write-Host "Mode: CiOnly (clippy x2 + cargo test --workspace --locked)."
} elseif ($Quick) {
    Write-Host "Mode: Quick (fmt + policy + clippy; no tests)."
} else {
    Write-Host "Mode: default (fmt, policy, clippy x2, cargo test --workspace --locked)."
}

$doFmt = -not $SkipFmt -and -not $CiOnly
$doPolicy = -not $SkipPolicy -and -not $CiOnly
$doClippy = $true
$doClippyAll = $true
$doTests = -not $Quick

if ($InstallToolchain) {
    Invoke-VerifyStep -Name 'rustup toolchain install' -Display 'rustup toolchain install' -Action {
        & rustup toolchain install
        if ($null -eq $LASTEXITCODE) { $script:LastStepExit = 0 } else { $script:LastStepExit = [int]$LASTEXITCODE }
    }
}

if ($doFmt) {
    Invoke-VerifyStep -Name 'Fmt check' -Display 'cargo fmt --all -- --check' -Action {
        Invoke-Cargo -CargoArgs @('fmt', '--all', '--', '--check')
    }
}

if ($doPolicy) {
    Invoke-VerifyStep -Name 'Asset policy' -Display 'cargo xtask policy' -Action {
        Invoke-Cargo -CargoArgs @('xtask', 'policy')
    }
}

if ($doClippy) {
    Invoke-VerifyStep -Name 'Clippy' -Display 'cargo clippy --workspace --all-targets --locked -- -D warnings' -Action {
        Invoke-Cargo -CargoArgs @(
            'clippy', '--workspace', '--all-targets', '--locked', '--', '-D', 'warnings'
        )
    }
}

if ($doClippyAll) {
    Invoke-VerifyStep -Name 'Clippy, all-features' -Display 'cargo clippy --workspace --all-targets --all-features --locked -- -D warnings' -Action {
        Invoke-Cargo -CargoArgs @(
            'clippy', '--workspace', '--all-targets', '--all-features', '--locked', '--', '-D', 'warnings'
        )
    }
}

if ($doTests) {
    Invoke-VerifyStep -Name 'Tests' -Display 'cargo test --workspace --locked' -Action {
        Invoke-Cargo -CargoArgs @('test', '--workspace', '--locked')
    }
}

$total.Stop()
if ($script:LogWriter) {
    $script:LogWriter.Flush()
    $script:LogWriter.Dispose()
}

Write-Host ""
Write-Host "======== summary ========" -ForegroundColor Cyan
$failed = @($script:Results | Where-Object { -not $_.Ok })
foreach ($r in $script:Results) {
    $mark = if ($r.Ok) { 'OK  ' } else { 'FAIL' }
    $color = if ($r.Ok) { 'Green' } else { 'Red' }
    Write-Host ("  [{0}] {1,-40} {2,7}s  exit {3}" -f $mark, $r.Name, $r.Seconds, $r.Exit) -ForegroundColor $color
}
Write-Host ("Elapsed {0:mm\:ss}  ({1} step(s), {2} failed)" -f $total.Elapsed, $script:Results.Count, $failed.Count)
if ($Log) { Write-Host "Log: $Log" }

if ($failed.Count -gt 0) {
    Write-Host ""
    Write-Host "Failed steps:" -ForegroundColor Red
    foreach ($r in $failed) { Write-Host "  - $($r.Name)" -ForegroundColor Red }
    Write-Host ""
    Write-Host "  cargo test --workspace --locked" -ForegroundColor Yellow
    exit 1
}

Write-Host ""
Write-Host "All verify steps passed." -ForegroundColor Green
exit 0
