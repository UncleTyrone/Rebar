# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Thin wrapper: GitHub CI steps only. Prefer scripts\verify.ps1 for a full gate.

.DESCRIPTION
Forwards to verify.ps1 -CiOnly (clippy, clippy --all-features, test --workspace).
#>
[CmdletBinding()]
param(
    [switch]$SkipTests,
    [switch]$InstallToolchain,
    [int]$Jobs = 0,
    [string]$Log = ''
)

$verify = Join-Path $PSScriptRoot 'verify.ps1'
$forward = @{
    FailFast = $true
}
if ($SkipTests) {
    $forward.Quick = $true
    $forward.SkipFmt = $true
} else {
    $forward.CiOnly = $true
}
if ($InstallToolchain) { $forward.InstallToolchain = $true }
if ($Jobs -gt 0) { $forward.Jobs = $Jobs }
if ($Log) { $forward.Log = $Log }

& $verify @forward
exit $LASTEXITCODE
