# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Full local gate for VIctory-SandBar: every check that should pass before push.

.DESCRIPTION
Runs a wider suite than GitHub CI so regressions show up here first.

  Default steps (in order):
    1. rustup toolchain install          (optional: -InstallToolchain)
    2. cargo fmt --all -- --check
    3. cargo clippy --workspace --all-targets --locked -- -D warnings
    4. cargo clippy --workspace --all-targets --all-features --locked -- -D warnings
    5. cargo test  --workspace --locked                              (= GitHub CI Tests)
    6. cargo test  --workspace --all-features --all-targets --locked (diagnostics + bins/examples)
    7. cargo build --release --locked -p victory
    8. cargo test  --doc --workspace --locked                        (doc-tests)

GitHub CI (.github/workflows/ci.yml) is steps 3–5 only. Use -CiOnly for that
exact subset. A green default run means CI should pass and more.

.PARAMETER CiOnly
Only the three GitHub CI steps (clippy, clippy all-features, test).

.PARAMETER Quick
Fmt + both clippy steps; skip tests and release build.

.PARAMETER SkipFmt
Skip rustfmt --check.

.PARAMETER SkipRelease
Skip the release build of victory.

.PARAMETER SkipDocTests
Skip cargo test --doc.

.PARAMETER SkipAllFeaturesTests
Skip the all-features / all-targets test pass (still runs default CI tests).

.PARAMETER FailFast
Stop on the first failed step (default: keep going and print a summary).

.PARAMETER InstallToolchain
Run `rustup toolchain install` first (CI does this every job).

.PARAMETER Jobs
Pass -j N to cargo (optional).

.PARAMETER Log
Write full step output to this path (UTF-8). Console still gets the summary.
#>
[CmdletBinding()]
param(
    [switch]$CiOnly,
    [switch]$Quick,
    [switch]$SkipFmt,
    [switch]$SkipRelease,
    [switch]$SkipDocTests,
    [switch]$SkipAllFeaturesTests,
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
    $code = 0
    try {
        & $Action
        if ($null -ne $LASTEXITCODE -and $LASTEXITCODE -ne 0) {
            $code = $LASTEXITCODE
        }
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
            Write-Host "Stopping early (-FailFast). Re-run without it to collect every failure." -ForegroundColor Yellow
            exit $code
        }
    }
}

function Invoke-Cargo {
    param([Parameter(Mandatory)][string[]]$CargoArgs)
    $list = [System.Collections.Generic.List[string]]::new()
    foreach ($a in $CargoArgs) { [void]$list.Add($a) }
    if ($Jobs -gt 0 -and $list.Count -ge 1) {
        # Insert -j after the subcommand (clippy/test/build).
        $list.Insert(1, '-j')
        $list.Insert(2, "$Jobs")
    }
    $argv = $list.ToArray()
    $display = 'cargo ' + ($argv -join ' ')
    Write-Host $display
    Write-Log $display
    & cargo @argv
    if ($null -eq $LASTEXITCODE) { return 0 }
    return $LASTEXITCODE
}

$total = [Diagnostics.Stopwatch]::StartNew()
Write-Host "verify — $Repo" -ForegroundColor Cyan
if ($CiOnly) {
    Write-Host "Mode: CiOnly (exact GitHub CI steps)."
} elseif ($Quick) {
    Write-Host "Mode: Quick (fmt + clippy only)."
} else {
    Write-Host "Mode: full gate (fmt, clippy x2, tests x2, release build, doc-tests)."
}
Write-Host "GitHub CI subset: clippy, clippy --all-features, test --workspace."

if ($InstallToolchain) {
    Invoke-VerifyStep -Name 'rustup toolchain install' -Display 'rustup toolchain install' -Action {
        & rustup toolchain install
    }
}

$doFmt = -not $SkipFmt -and -not $CiOnly
$doClippy = $true
$doClippyAll = $true
$doTests = -not $Quick
$doTestsAll = -not $Quick -and -not $CiOnly -and -not $SkipAllFeaturesTests
$doRelease = -not $Quick -and -not $CiOnly -and -not $SkipRelease
$doDoc = -not $Quick -and -not $CiOnly -and -not $SkipDocTests

if ($doFmt) {
    Invoke-VerifyStep -Name 'Fmt check' -Display 'cargo fmt --all -- --check' -Action {
        $code = Invoke-Cargo -CargoArgs @('fmt', '--all', '--', '--check')
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doClippy) {
    Invoke-VerifyStep -Name 'Clippy' -Display 'cargo clippy --workspace --all-targets --locked -- -D warnings' -Action {
        $code = Invoke-Cargo -CargoArgs @(
            'clippy', '--workspace', '--all-targets', '--locked', '--', '-D', 'warnings'
        )
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doClippyAll) {
    Invoke-VerifyStep -Name 'Clippy, all-features' -Display 'cargo clippy --workspace --all-targets --all-features --locked -- -D warnings' -Action {
        $code = Invoke-Cargo -CargoArgs @(
            'clippy', '--workspace', '--all-targets', '--all-features', '--locked', '--', '-D', 'warnings'
        )
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doTests) {
    Invoke-VerifyStep -Name 'Tests (CI)' -Display 'cargo test --workspace --locked' -Action {
        $code = Invoke-Cargo -CargoArgs @('test', '--workspace', '--locked')
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doTestsAll) {
    Invoke-VerifyStep -Name 'Tests (all-features, all-targets)' -Display 'cargo test --workspace --all-features --all-targets --locked' -Action {
        $code = Invoke-Cargo -CargoArgs @(
            'test', '--workspace', '--all-features', '--all-targets', '--locked'
        )
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doRelease) {
    Invoke-VerifyStep -Name 'Release build (victory)' -Display 'cargo build --release --locked -p victory' -Action {
        $code = Invoke-Cargo -CargoArgs @('build', '--release', '--locked', '-p', 'victory')
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doDoc) {
    Invoke-VerifyStep -Name 'Doc tests' -Display 'cargo test --doc --workspace --locked' -Action {
        $code = Invoke-Cargo -CargoArgs @('test', '--doc', '--workspace', '--locked')
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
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
    Write-Host ("  [{0}] {1,-42} {2,7}s  exit {3}" -f $mark, $r.Name, $r.Seconds, $r.Exit) -ForegroundColor $color
}
Write-Host ("Elapsed {0:mm\:ss}  ({1} step(s), {2} failed)" -f $total.Elapsed, $script:Results.Count, $failed.Count)
if ($Log) { Write-Host "Log: $Log" }

if ($failed.Count -gt 0) {
    Write-Host ""
    Write-Host "Failed steps:" -ForegroundColor Red
    foreach ($r in $failed) { Write-Host "  - $($r.Name)" -ForegroundColor Red }
    Write-Host ""
    Write-Host "Re-run a step, e.g.:" -ForegroundColor Yellow
    Write-Host "  cargo test --workspace --locked -- --nocapture"
    exit 1
}

Write-Host ""
Write-Host "All verify steps passed." -ForegroundColor Green
exit 0
