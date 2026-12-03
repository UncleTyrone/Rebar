# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Exhaustive local gate for VIctory-SandBar: every automated check that can catch a break.

.DESCRIPTION
Stricter and wider than GitHub CI. Default mode runs the full matrix below so a
green local run means CI should pass and far more.

  Default steps (in order):
    1.  rustup toolchain install                         (optional: -InstallToolchain)
    2.  cargo fmt --all -- --check
    3.  cargo xtask policy                               (asset policy; also covered by an xtask test)
    4.  cargo clippy --workspace --all-targets --locked -- -D warnings
    5.  cargo clippy --workspace --all-targets --all-features --locked -- -D warnings
    6.  cargo test  --workspace --locked                                              (= GitHub CI Tests)
    7.  cargo test  --workspace --all-features --all-targets --locked                  (bins/examples/benches + diagnostics)
    8.  cargo test  --workspace --release --locked                                    (opt codegen)
    9.  cargo test  --workspace --release --all-features --all-targets --locked
    10. cargo test  --doc --workspace --locked
    11. cargo test  --doc --workspace --all-features --locked
    12. cargo build --release --workspace --locked                                    (every package release)
    13. cargo build --profile diag --locked -p victory --features diagnostics
    14. cargo doc   --workspace --no-deps --document-private-items --locked            (RUSTDOCFLAGS=-D warnings)

  Optional:
    -IncludeIgnored   also cargo test --workspace --all-features --all-targets -- --include-ignored
                      (benches / title-cache / hardware fixtures; many need local env)
    -Serial           pass -- --test-threads=1 to every cargo test step

GitHub CI (.github/workflows/ci.yml) is steps 4–6 only. Use -CiOnly for that
exact subset. Prefer the default before push.

.PARAMETER CiOnly
Only the three GitHub CI steps (clippy, clippy all-features, test).

.PARAMETER Quick
Fmt + policy + both clippy steps; skip tests and builds.

.PARAMETER SkipFmt
Skip rustfmt --check.

.PARAMETER SkipPolicy
Skip cargo xtask policy.

.PARAMETER SkipRelease
Skip release builds and release-mode test passes.

.PARAMETER SkipDiag
Skip the diagnostics-profile victory build.

.PARAMETER SkipDocTests
Skip cargo test --doc passes.

.PARAMETER SkipDocBuild
Skip cargo doc.

.PARAMETER SkipAllFeaturesTests
Skip all-features / all-targets test passes (debug and release).

.PARAMETER IncludeIgnored
Also run #[ignore] tests (needs GPU / title caches / special env for many).

.PARAMETER Serial
Run cargo tests with --test-threads=1.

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
    [switch]$SkipPolicy,
    [switch]$SkipRelease,
    [switch]$SkipDiag,
    [switch]$SkipDocTests,
    [switch]$SkipDocBuild,
    [switch]$SkipAllFeaturesTests,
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
    param(
        [Parameter(Mandatory)][string[]]$CargoArgs,
        [string[]]$TestHarnessArgs = @()
    )
    $list = [System.Collections.Generic.List[string]]::new()
    foreach ($a in $CargoArgs) { [void]$list.Add($a) }
    if ($Jobs -gt 0 -and $list.Count -ge 1) {
        # Insert -j after the subcommand (clippy/test/build/doc).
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
    & cargo @argv
    if ($null -eq $LASTEXITCODE) { return 0 }
    return $LASTEXITCODE
}

$total = [Diagnostics.Stopwatch]::StartNew()
Write-Host "verify — $Repo" -ForegroundColor Cyan
if ($CiOnly) {
    Write-Host "Mode: CiOnly (exact GitHub CI steps)."
} elseif ($Quick) {
    Write-Host "Mode: Quick (fmt + policy + clippy only)."
} else {
    Write-Host "Mode: full gate (fmt, policy, clippy x2, tests debug+release x2, doc-tests x2, release workspace build, diag build, rustdoc)."
    if ($IncludeIgnored) { Write-Host "Also: --include-ignored workspace tests." }
    if ($Serial) { Write-Host "Serial: --test-threads=1 on every cargo test." }
}
Write-Host "GitHub CI subset: clippy, clippy --all-features, test --workspace."

if ($InstallToolchain) {
    Invoke-VerifyStep -Name 'rustup toolchain install' -Display 'rustup toolchain install' -Action {
        & rustup toolchain install
    }
}

$doFmt = -not $SkipFmt -and -not $CiOnly
$doPolicy = -not $SkipPolicy -and -not $CiOnly
$doClippy = $true
$doClippyAll = $true
$doTests = -not $Quick
$doTestsAll = -not $Quick -and -not $CiOnly -and -not $SkipAllFeaturesTests
$doTestsRelease = -not $Quick -and -not $CiOnly -and -not $SkipRelease
$doTestsReleaseAll = $doTestsRelease -and -not $SkipAllFeaturesTests
$doDoc = -not $Quick -and -not $CiOnly -and -not $SkipDocTests
$doDocAll = $doDoc -and -not $SkipAllFeaturesTests
$doReleaseBuild = -not $Quick -and -not $CiOnly -and -not $SkipRelease
$doDiag = -not $Quick -and -not $CiOnly -and -not $SkipDiag
$doDocBuild = -not $Quick -and -not $CiOnly -and -not $SkipDocBuild
$doIgnored = -not $Quick -and -not $CiOnly -and $IncludeIgnored

if ($doFmt) {
    Invoke-VerifyStep -Name 'Fmt check' -Display 'cargo fmt --all -- --check' -Action {
        $code = Invoke-Cargo -CargoArgs @('fmt', '--all', '--', '--check')
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doPolicy) {
    Invoke-VerifyStep -Name 'Asset policy' -Display 'cargo xtask policy' -Action {
        $code = Invoke-Cargo -CargoArgs @('xtask', 'policy')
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
    Invoke-VerifyStep -Name 'Tests (CI / debug)' -Display 'cargo test --workspace --locked' -Action {
        $code = Invoke-Cargo -CargoArgs @('test', '--workspace', '--locked')
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doTestsAll) {
    Invoke-VerifyStep -Name 'Tests (debug, all-features, all-targets)' -Display 'cargo test --workspace --all-features --all-targets --locked' -Action {
        $code = Invoke-Cargo -CargoArgs @(
            'test', '--workspace', '--all-features', '--all-targets', '--locked'
        )
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doTestsRelease) {
    Invoke-VerifyStep -Name 'Tests (release)' -Display 'cargo test --workspace --release --locked' -Action {
        $code = Invoke-Cargo -CargoArgs @('test', '--workspace', '--release', '--locked')
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doTestsReleaseAll) {
    Invoke-VerifyStep -Name 'Tests (release, all-features, all-targets)' -Display 'cargo test --workspace --release --all-features --all-targets --locked' -Action {
        $code = Invoke-Cargo -CargoArgs @(
            'test', '--workspace', '--release', '--all-features', '--all-targets', '--locked'
        )
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doIgnored) {
    Invoke-VerifyStep -Name 'Tests (include-ignored)' -Display 'cargo test --workspace --all-features --all-targets --locked -- --include-ignored' -Action {
        $code = Invoke-Cargo -CargoArgs @(
            'test', '--workspace', '--all-features', '--all-targets', '--locked'
        ) -TestHarnessArgs @('--', '--include-ignored')
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doDoc) {
    Invoke-VerifyStep -Name 'Doc tests' -Display 'cargo test --doc --workspace --locked' -Action {
        $code = Invoke-Cargo -CargoArgs @('test', '--doc', '--workspace', '--locked')
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doDocAll) {
    Invoke-VerifyStep -Name 'Doc tests (all-features)' -Display 'cargo test --doc --workspace --all-features --locked' -Action {
        $code = Invoke-Cargo -CargoArgs @(
            'test', '--doc', '--workspace', '--all-features', '--locked'
        )
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doReleaseBuild) {
    Invoke-VerifyStep -Name 'Release build (workspace)' -Display 'cargo build --release --workspace --locked' -Action {
        $code = Invoke-Cargo -CargoArgs @('build', '--release', '--workspace', '--locked')
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doDiag) {
    Invoke-VerifyStep -Name 'Diag build (victory + diagnostics)' -Display 'cargo build --profile diag --locked -p victory --features diagnostics' -Action {
        $code = Invoke-Cargo -CargoArgs @(
            'build', '--profile', 'diag', '--locked', '-p', 'victory', '--features', 'diagnostics'
        )
        if ($code -ne 0) { $global:LASTEXITCODE = $code }
    }
}

if ($doDocBuild) {
    Invoke-VerifyStep -Name 'Rustdoc (-D warnings)' -Display 'cargo doc --workspace --no-deps --document-private-items --locked' -Action {
        $prev = $env:RUSTDOCFLAGS
        $env:RUSTDOCFLAGS = '-D warnings'
        try {
            $code = Invoke-Cargo -CargoArgs @(
                'doc', '--workspace', '--no-deps', '--document-private-items', '--locked'
            )
        } finally {
            if ($null -eq $prev) { Remove-Item Env:RUSTDOCFLAGS -ErrorAction SilentlyContinue }
            else { $env:RUSTDOCFLAGS = $prev }
        }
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
    Write-Host ("  [{0}] {1,-52} {2,7}s  exit {3}" -f $mark, $r.Name, $r.Seconds, $r.Exit) -ForegroundColor $color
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
    Write-Host "  cargo test --workspace --release --all-features --all-targets --locked"
    exit 1
}

Write-Host ""
Write-Host "All verify steps passed." -ForegroundColor Green
exit 0
