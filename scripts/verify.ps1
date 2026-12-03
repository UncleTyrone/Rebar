# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Local gate: fmt, policy, clippy, then cargo test.

.DESCRIPTION
Default steps (in order):

  1. rustup toolchain install              (optional: -InstallToolchain)
  2. cargo fmt --all -- --check
  3. cargo xtask policy
  4. cargo clippy --workspace --all-targets --locked -- -D warnings
  5. cargo clippy --workspace --all-targets --all-features --locked -- -D warnings
  6. cargo test  --workspace --locked

Wall time is dominated by step 6 (especially victory-shader). For a tight local
loop use -Fast or -Smoke; use default / -CiOnly before you push.

.PARAMETER CiOnly
Only clippy x2 + cargo test (exact GitHub CI steps).

.PARAMETER Quick
Fmt + policy + clippy (once); skip all-features clippy and tests.

.PARAMETER Fast
Human-fast local gate: fmt + policy + one clippy (no all-features) + tests with
victory-shader excluded. Fail-fast. Not CI-complete — run default before push.

.PARAMETER Smoke
App/UI loop: fmt + clippy + lib tests for victory, victory-core, victory-gpu only.

.PARAMETER SkipFmt
Skip rustfmt --check.

.PARAMETER SkipPolicy
Skip cargo xtask policy.

.PARAMETER SkipClippyAll
Skip the all-features clippy pass (implied by -Fast / -Quick / -Smoke).

.PARAMETER SkipShader
Exclude victory-shader from clippy and tests (implied by -Fast).

.PARAMETER Lib
Pass --lib to cargo test.

.PARAMETER Package
Limit clippy/tests to these package names (repeatable). Overrides -Smoke list.

.PARAMETER FailFast
Stop on the first failed step (implied by -Fast / -Smoke).

.PARAMETER InstallToolchain
Run rustup toolchain install first.

.PARAMETER Jobs
Sets CARGO_BUILD_JOBS (compile/link parallelism). 0 = logical CPU count.
Test harness threads stay at cargo's default (forced high counts flake GPU tests).

.PARAMETER Log
Write step headers / OK-FAILED lines to this path (UTF-8).
#>
[CmdletBinding()]
param(
    [switch]$CiOnly,
    [switch]$Quick,
    [switch]$Fast,
    [switch]$Smoke,
    [switch]$SkipFmt,
    [switch]$SkipPolicy,
    [switch]$SkipClippyAll,
    [switch]$SkipShader,
    [switch]$Lib,
    [string[]]$Package = @(),
    [switch]$FailFast,
    [switch]$InstallToolchain,
    [ValidateRange(0, 256)]
    [int]$Jobs = 0,
    [string]$Log = ''
)

$ErrorActionPreference = 'Stop'
$Repo = Split-Path $PSScriptRoot -Parent
Set-Location $Repo
$env:CARGO_TERM_COLOR = 'always'
# Local builds: keep incremental artifacts (CI cache is separate).
if (-not $env:CARGO_INCREMENTAL) { $env:CARGO_INCREMENTAL = '1' }

$script:Results = [System.Collections.Generic.List[object]]::new()
$script:LogWriter = $null
$script:LastStepExit = 0

$cpus = [Environment]::ProcessorCount
if ($Jobs -le 0) { $Jobs = $cpus }
# Parallel codegen/link units (cargo-global -j is awkward across subcommands).
$env:CARGO_BUILD_JOBS = "$Jobs"

if ($Fast) {
    $SkipClippyAll = $true
    $SkipShader = $true
    $FailFast = $true
}
if ($Smoke) {
    $SkipClippyAll = $true
    $FailFast = $true
    $Lib = $true
    if ($Package.Count -eq 0) {
        $Package = @('victory', 'victory-core', 'victory-gpu')
    }
}
if ($Quick) {
    $SkipClippyAll = $true
}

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

function Get-ScopeArgs {
    # Workspace selection for clippy/test: -p…, or --workspace [--exclude victory-shader].
    $args = [System.Collections.Generic.List[string]]::new()
    $named = @($Package | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($named.Count -gt 0) {
        foreach ($p in $named) {
            [void]$args.Add('-p')
            [void]$args.Add($p.Trim())
        }
    } else {
        [void]$args.Add('--workspace')
        if ($SkipShader) {
            [void]$args.Add('--exclude')
            [void]$args.Add('victory-shader')
        }
    }
    $args.ToArray()
}

function Invoke-Cargo {
    param([Parameter(Mandatory)][string[]]$CargoArgs)
    $display = 'cargo ' + ($CargoArgs -join ' ')
    Write-Host $display
    Write-Log $display
    # Native stdout must reach the console (test harness `… ok` lines live there).
    & cargo @CargoArgs
    if ($null -eq $LASTEXITCODE) { $code = 0 } else { $code = [int]$LASTEXITCODE }
    $script:LastStepExit = $code
    # Avoid emitting $code into the caller's pipeline (would print a bare number).
    return
}

$total = [Diagnostics.Stopwatch]::StartNew()
Write-Host "verify — $Repo" -ForegroundColor Cyan
Write-Host "Jobs: $Jobs (logical CPUs: $cpus)"
if ($CiOnly) {
    Write-Host "Mode: CiOnly (clippy x2 + cargo test --workspace --locked)."
} elseif ($Smoke) {
    Write-Host "Mode: Smoke (fmt + one clippy + lib tests for $($Package -join ', '))."
} elseif ($Fast) {
    Write-Host "Mode: Fast (fmt + policy + one clippy + tests excluding victory-shader). Not CI-complete." -ForegroundColor Yellow
} elseif ($Quick) {
    Write-Host "Mode: Quick (fmt + policy + one clippy; no tests)."
} else {
    Write-Host "Mode: default (fmt, policy, clippy x2, cargo test --workspace --locked)."
}
if ($SkipShader -and -not $Fast) {
    Write-Host "Skipping victory-shader (-SkipShader)." -ForegroundColor Yellow
}

$doFmt = -not $SkipFmt -and -not $CiOnly
$doPolicy = -not $SkipPolicy -and -not $CiOnly
$doClippy = $true
$doClippyAll = -not $SkipClippyAll
$doTests = -not $Quick
$scopeArgs = @(Get-ScopeArgs)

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
    $clippyArgs = [System.Collections.Generic.List[string]]::new()
    [void]$clippyArgs.Add('clippy')
    foreach ($a in $scopeArgs) { [void]$clippyArgs.Add($a) }
    [void]$clippyArgs.AddRange([string[]]@('--all-targets', '--locked', '--', '-D', 'warnings'))
    Invoke-VerifyStep -Name 'Clippy' -Display ('cargo ' + ($clippyArgs -join ' ')) -Action {
        Invoke-Cargo -CargoArgs $clippyArgs.ToArray()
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
    $testArgs = [System.Collections.Generic.List[string]]::new()
    [void]$testArgs.Add('test')
    foreach ($a in $scopeArgs) { [void]$testArgs.Add($a) }
    [void]$testArgs.Add('--locked')
    if ($Lib) { [void]$testArgs.Add('--lib') }
    Invoke-VerifyStep -Name 'Tests' -Display ('cargo ' + ($testArgs -join ' ')) -Action {
        Invoke-Cargo -CargoArgs $testArgs.ToArray()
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
if ($Fast -or $Smoke -or $SkipShader -or $SkipClippyAll -or $Package.Count -gt 0) {
    Write-Host "Note: this was not a full CI gate. Run .\scripts\verify.ps1 before push." -ForegroundColor Yellow
}
exit 0
