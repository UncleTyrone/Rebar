# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Thin wrapper: exact GitHub CI steps (clippy x2 + cargo test).

.DESCRIPTION
Forwards to verify.ps1 -CiOnly.
#>
[CmdletBinding()]
param(
    [switch]$InstallToolchain,
    [int]$Jobs = 0,
    [string]$Log = ''
)

$verify = Join-Path $PSScriptRoot 'verify.ps1'
$forward = @{
    CiOnly = $true
    FailFast = $true
}
if ($InstallToolchain) { $forward.InstallToolchain = $true }
if ($Jobs -gt 0) { $forward.Jobs = $Jobs }
if ($Log) { $forward.Log = $Log }

& $verify @forward
exit $LASTEXITCODE
