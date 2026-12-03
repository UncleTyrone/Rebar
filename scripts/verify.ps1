# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Local gate matching GitHub CI (plus fmt/policy), with an opt-in fuller matrix.

.DESCRIPTION
Default mode mirrors .github/workflows/ci.yml so a green run means CI's
clippy + test steps should pass:

  1. rustup toolchain install              (optional: -InstallToolchain)
  2. cargo fmt --all -- --check            (local only; skip with -CiOnly / -SkipFmt)
  3. cargo xtask policy                    (local only; skip with -CiOnly / -SkipPolicy)
  4. cargo clippy --workspace --all-targets --locked -- -D warnings
  5. cargo clippy --workspace --all-targets --all-features --locked -- -D warnings
  6. cargo test  --workspace --locked      (= GitHub "Tests" step)

Use -Full for the wider local matrix (all-features tests, release tests,
doc-tests, workspace release build, diag build, rustdoc).

.PARAMETER CiOnly
Only the three GitHub CI steps (clippy, clippy all-features, test).

.PARAMETER Full
Also run all-features/all-targets tests, release tests, doc-tests, release
workspace build, diag victory build, and rustdoc -D warnings.

.PARAMETER Quick
Fmt + policy + both clippy steps; skip tests.

.PARAMETER SkipFmt
Skip rustfmt --check.

.PARAMETER SkipPolicy
Skip cargo xtask policy.

.PARAMETER IncludeIgnored
With -Full: also cargo test -- --include-ignored.

.PARAMETER Serial
Pass -- --test-threads=1 to cargo test.

.PARAMETER FailFast
Stop on the first failed step (default: keep going and print a summary).

.PARAMETER InstallToolchain
Run `rustup toolchain install` first (CI does this every job).

.PARAMETER Jobs
Pass -j N to cargo (optional).

.PARAMETER Log
Write step headers / OK-FAILED lines to this path (UTF-8). Cargo still
streams live to the console (same as GitHub's log).
#>
[CmdletBinding()]
param(
    [switch]$CiOnly,
    [switch]$Full,
    [switch]$Quick,
    [switch]$SkipFmt,
    [switch]$SkipPolicy,
    [switch]$IncludeIgnored,
    [switch]$Serial,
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
# Match Swatinem/rust-cache on GitHub Actions.
$env:CARGO_INCREMENTAL = '0'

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
        $null = & $Action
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
            Write-Host "Stopping early (-FailFast). Re-run without it to collect every failure." -ForegroundColor Yellow
            exit $(if ($code -ne 0) { $code } else { 1 })
        }
    }
}

function Invoke-Cargo {
    param(
        [Parameter(Mandatory)][string[]]$CargoArgs,
        [string[]]$TestHarnessArgs = @()
    )
    $list = [System.Collections.Generic.List[string]]::new()
    foreach ($a in $CargoArgs) { [void]$list.Add($a) }
    if ($Jobs -gt 0 -and $list.Count -ge 1) {
        $list.Insert(1, '-j')
        $list.Insert(2, "$Jobs")
    }
    $harness = [System.Collections.Generic.List[string]]::new()
    foreach ($a in $TestHarnessArgs) { [void]$harness.Add($a) }
    if ($Serial -and $CargoArgs.Count -ge 1 -and $CargoArgs[0] -eq 'test') {
        if (-not ($harness -contains '--test-threads=1') -and -not ($harness -contains '--test-threads')) {
            if ($harness.Count -eq 0 -or $harness[0] -ne '--') { [void]$harness.Insert(0, '--') }
            [void]$harness.Add('--test-threads=1')
        }
    }
    if ($harness.Count -gt 0) {
        foreach ($a in $harness) { [void]$list.Add($a) }
    }
    $argv = $list.ToArray()
    $display = 'cargo ' + ($argv -join ' ')
    Write-Host $display
    Write-Log $display
    # Live console stream — same Compiling/Running lines GitHub shows.
    & cargo @argv
    if ($null -eq $LASTEXITCODE) { $code = 0 } else { $code = [int]$LASTEXITCODE }
    $script:LastStepExit = $code
}

$total = [Diagnostics.Stopwatch]::StartNew()
Write-Host "verify — $Repo" -ForegroundColor Cyan
if ($CiOnly) {
    Write-Host "Mode: CiOnly (exact GitHub CI steps)."
} elseif ($Quick) {
    Write-Host "Mode: Quick (fmt + policy + clippy only)."
} elseif ($Full) {
    Write-Host "Mode: Full (CI steps + release/all-features/doc/diag/rustdoc)."
} else {
    Write-Host "Mode: default (fmt, policy, then exact GitHub CI: clippy x2 + test --workspace --locked)."
}
Write-Host "GitHub CI: clippy, clippy --all-features, cargo test --workspace --locked."

if ($InstallToolchain) {
    Invoke-VerifyStep -Name 'rustup toolchain install' -Display 'rustup toolchain install' -Action {
        & rustup toolchain install
        if ($null -eq $LASTEXITCODE) { $script:LastStepExit = 0 } else { $script:LastStepExit = [int]$LASTEXITCODE }
    }
}

$doFmt = -not $SkipFmt -and -not $CiOnly
$doPolicy = -not $SkipPolicy -and -not $CiOnly
$doClippy = $true
$doClippyAll = $true
$doTests = -not $Quick
$doExtra = $Full -and -not $Quick -and -not $CiOnly
$doIgnored = $doExtra -and $IncludeIgnored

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
    # Exact GitHub "Tests" step. Wipe warm debug/test artifacts first so cargo
    # Compiles windows-* / workspace crates like Actions (the screenshots), instead
    # of skipping straight to Running target\debug\deps\*.exe from a stale cache.
    Invoke-VerifyStep -Name 'Tests (CI)' -Display 'cargo test --workspace --locked' -Action {
        if (Test-Path 'target\debug') {
            Write-Host 'Removing target\debug (cold compile like GitHub CI Tests)'
            Write-Log 'Removing target\debug (cold compile like GitHub CI Tests)'
            Remove-Item -Recurse -Force 'target\debug'
        }
        Invoke-Cargo -CargoArgs @('test', '--workspace', '--locked')
    }
}

if ($doExtra) {
    Invoke-VerifyStep -Name 'Tests (all-features, all-targets)' -Display 'cargo test --workspace --all-features --all-targets --locked' -Action {
        Invoke-Cargo -CargoArgs @(
            'test', '--workspace', '--all-features', '--all-targets', '--locked'
        )
    }
    Invoke-VerifyStep -Name 'Tests (release)' -Display 'cargo test --workspace --release --locked' -Action {
        Invoke-Cargo -CargoArgs @('test', '--workspace', '--release', '--locked')
    }
    Invoke-VerifyStep -Name 'Tests (release, all-features, all-targets)' -Display 'cargo test --workspace --release --all-features --all-targets --locked' -Action {
        Invoke-Cargo -CargoArgs @(
            'test', '--workspace', '--release', '--all-features', '--all-targets', '--locked'
        )
    }
    if ($doIgnored) {
        Invoke-VerifyStep -Name 'Tests (include-ignored)' -Display 'cargo test --workspace --all-features --all-targets --locked -- --include-ignored' -Action {
            Invoke-Cargo -CargoArgs @(
                'test', '--workspace', '--all-features', '--all-targets', '--locked'
            ) -TestHarnessArgs @('--', '--include-ignored')
        }
    }
    Invoke-VerifyStep -Name 'Doc tests' -Display 'cargo test --doc --workspace --locked' -Action {
        Invoke-Cargo -CargoArgs @('test', '--doc', '--workspace', '--locked')
    }
    Invoke-VerifyStep -Name 'Doc tests (all-features)' -Display 'cargo test --doc --workspace --all-features --locked' -Action {
        Invoke-Cargo -CargoArgs @(
            'test', '--doc', '--workspace', '--all-features', '--locked'
        )
    }
    Invoke-VerifyStep -Name 'Release build (workspace)' -Display 'cargo build --release --workspace --locked' -Action {
        Invoke-Cargo -CargoArgs @('build', '--release', '--workspace', '--locked')
    }
    Invoke-VerifyStep -Name 'Diag build (victory + diagnostics)' -Display 'cargo build --profile diag --locked -p victory --features diagnostics' -Action {
        Invoke-Cargo -CargoArgs @(
            'build', '--profile', 'diag', '--locked', '-p', 'victory', '--features', 'diagnostics'
        )
    }
    Invoke-VerifyStep -Name 'Rustdoc (-D warnings)' -Display 'cargo doc --workspace --no-deps --document-private-items --locked' -Action {
        $prev = $env:RUSTDOCFLAGS
        $env:RUSTDOCFLAGS = '-D warnings'
        try {
            Invoke-Cargo -CargoArgs @(
                'doc', '--workspace', '--no-deps', '--document-private-items', '--locked'
            )
        } finally {
            if ($null -eq $prev) { Remove-Item Env:RUSTDOCFLAGS -ErrorAction SilentlyContinue }
            else { $env:RUSTDOCFLAGS = $prev }
        }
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
    Write-Host ("  [{0}] {1,-52} {2,7}s  exit {3}" -f $mark, $r.Name, $r.Seconds, $r.Exit) -ForegroundColor $color
}
Write-Host ("Elapsed {0:mm\:ss}  ({1} step(s), {2} failed)" -f $total.Elapsed, $script:Results.Count, $failed.Count)
if ($Log) { Write-Host "Log: $Log" }

if ($failed.Count -gt 0) {
    Write-Host ""
    Write-Host "Failed steps:" -ForegroundColor Red
    foreach ($r in $failed) { Write-Host "  - $($r.Name)" -ForegroundColor Red }
    Write-Host ""
    Write-Host "Re-run GitHub's test step:" -ForegroundColor Yellow
    Write-Host "  cargo test --workspace --locked"
    exit 1
}

Write-Host ""
Write-Host "All verify steps passed." -ForegroundColor Green
exit 0
