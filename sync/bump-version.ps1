<#
.SYNOPSIS
  Sets Rebar's version to the newest larp release tag (the "version follows the larp tag" rule).

.DESCRIPTION
  larp's releases exist only as git tags. Rebar's workspace version (Cargo.toml [workspace.package] and the
  matching rebar* entries of Cargo.lock) is the larp release line it has taken, so whenever a newer larp
  mainline tag exists the version is raised to match it, and the change is committed by path:

    version: <semver> (larp tag v<semver>)

  Mainline tags are v<major>.<minor>.<patch> or v<major>.<minor>.<patch>-rc.<n>. Channel and test tags
  (v1.3.1-amd-rc.4, v1.3.1-rc.3-test1, v2026.12.05-...) are ignored. A release outranks its own release
  candidates. The version is only ever raised, never lowered. The tags are read from `upstream` with
  ls-remote (larp's release tags need not be fetched locally); if that fails, the local tags are used.

  take-larp.ps1 runs this after every sync (merged or already contained), so a new larp tag bumps the
  version by itself. It can also be run alone.

.PARAMETER Check
  Only report: print the current version and the newest larp tag; change nothing.

.PARAMETER NoCommit
  Edit Cargo.toml and Cargo.lock but do not commit.

.PARAMETER Tags
  Tag names to consider instead of asking upstream (for tests).
#>
param(
    [switch]$Check,
    [switch]$NoCommit,
    [string[]]$Tags
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot

function ConvertTo-Key([string]$Version) {
    # major, minor, patch, then 1 + a release (outranks every candidate) or 0 + the candidate number.
    if ($Version -notmatch '^(\d+)\.(\d+)\.(\d+)(?:-rc\.(\d+))?$') { return $null }
    $rc = if ($Matches[4]) { [int]$Matches[4] } else { -1 }
    return @([int]$Matches[1], [int]$Matches[2], [int]$Matches[3], $(if ($rc -lt 0) { 1 } else { 0 }), $(if ($rc -lt 0) { 0 } else { $rc }))
}

function Compare-Key($a, $b) {
    for ($i = 0; $i -lt 5; $i++) {
        if ($a[$i] -lt $b[$i]) { return -1 }
        if ($a[$i] -gt $b[$i]) { return 1 }
    }
    return 0
}

function Get-LarpTagNames {
    if ($Tags) { return @($Tags | ForEach-Object { $_ -split ',' } | Where-Object { $_ }) }
    $names = @()
    $lines = & git -C $repo ls-remote --tags upstream 2>$null
    if ($LASTEXITCODE -eq 0 -and $lines) {
        foreach ($l in $lines) {
            if ("$l" -match 'refs/tags/([^^\s]+)$') { $names += $Matches[1] }
        }
    }
    if ($names.Count -eq 0) { $names = @(& git -C $repo tag --list 'v*' 2>$null) }
    return $names
}

function Get-NewestVersion {
    $best = $null
    $bestKey = $null
    foreach ($t in (Get-LarpTagNames)) {
        if ($t -notmatch '^v(.+)$') { continue }
        $key = ConvertTo-Key $Matches[1]
        if (-not $key) { continue }
        if (-not $bestKey -or (Compare-Key $key $bestKey) -gt 0) { $best = $Matches[1]; $bestKey = $key }
    }
    return $best
}

$cargoToml = Join-Path $repo 'Cargo.toml'
$cargoLock = Join-Path $repo 'Cargo.lock'
$toml = [IO.File]::ReadAllText($cargoToml)
if ($toml -notmatch '(?ms)^\[workspace\.package\]\s*\r?\n(?:[^\[]*?\r?\n)?version\s*=\s*"([^"]+)"') { throw 'Cannot read [workspace.package] version from Cargo.toml.' }
$current = $Matches[1]
$newest = Get-NewestVersion
if (-not $newest) { Write-Host ('bump-version: no larp mainline tag found; the version stays ' + $current); exit 0 }
$curKey = ConvertTo-Key $current
if (-not $curKey) { Write-Host ("bump-version: the current version {0} is not a larp release line; left alone." -f $current); exit 0 }

if ((Compare-Key (ConvertTo-Key $newest) $curKey) -le 0) {
    Write-Host ("bump-version: version {0} is at or ahead of the newest larp tag (v{1})." -f $current, $newest)
    exit 0
}
if ($Check) { Write-Host ("bump-version: version {0} would become {1} (larp tag v{1})." -f $current, $newest); exit 0 }

$enc = New-Object Text.UTF8Encoding($false)
$pattern = '(?ms)(^\[workspace\.package\]\s*\r?\n(?:[^\[]*?\r?\n)?version\s*=\s*")' + [regex]::Escape($current) + '(")'
$toml = [regex]::Replace($toml, $pattern, ('${1}' + $newest + '${2}'), 1)
[IO.File]::WriteAllText($cargoToml, $toml, $enc)

if (Test-Path -LiteralPath $cargoLock) {
    $lock = [IO.File]::ReadAllText($cargoLock)
    $blocks = [regex]::new('(?ms)^\[\[package\]\]\r?\nname = "(rebar[^"]*)"\r?\nversion = "' + [regex]::Escape($current) + '"')
    $count = $blocks.Matches($lock).Count
    $lock = $blocks.Replace($lock, { param($m) $m.Value.Replace('version = "' + $current + '"', 'version = "' + $newest + '"') })
    [IO.File]::WriteAllText($cargoLock, $lock, $enc)
    Write-Host ("bump-version: Cargo.lock: {0} rebar package entries moved." -f $count)
}
Write-Host ("bump-version: version {0} -> {1} (larp tag v{1})." -f $current, $newest)

if (-not $NoCommit) {
    & git -C $repo add -- Cargo.toml Cargo.lock
    & git -C $repo commit -q -m ("version: {0} (larp tag v{0})" -f $newest) -- Cargo.toml Cargo.lock
    if ($LASTEXITCODE -ne 0) { throw 'bump-version: the commit failed.' }
    Write-Host 'bump-version: committed. Update README.md Release History from the upstream release notes (LARP_* -> REBAR_*), then run scripts\build\verify.ps1 and scripts\build\build.ps1; a release is tagged Rebar-v<version>.'
}
