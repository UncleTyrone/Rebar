<#
.SYNOPSIS
  Dry-check that sync/patches/*.patch apply to the last combined tip (larp names).

.DESCRIPTION
  Extracts the combined commit (second parent of the renamed commit of the latest
  "Merge larp-upstream" merge, or -Ref) into a temp directory and runs
  `git apply --check` on every patch. Exit 0 when all apply; exit 1 with the failures.

.PARAMETER Ref
  Combined-line commit to check against (default: last combined tip on HEAD).

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File sync\check-patches.ps1
#>
param(
    [string]$Ref = ''
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot

function G {
    $out = & git -C $repo @args 2>&1
    if ($LASTEXITCODE -ne 0) { throw ('git ' + ($args -join ' ') + ' failed: ' + (($out | Out-String).Trim())) }
    return ,@($out | ForEach-Object { "$_" })
}

function Get-LastCombined {
    $m = G log --first-parent --merges -n 1 --grep '^Merge larp-upstream' --format=%P HEAD
    if ($m.Count -eq 0 -or -not $m[0].Trim()) { throw 'No "Merge larp-upstream" merge on HEAD.' }
    $renamed = $m[0].Trim().Split(' ')[1]
    $p = (G log -1 --format=%P $renamed)[0].Trim().Split(' ')
    if ($p.Count -lt 2) { throw ('The renamed commit ' + $renamed.Substring(0, 8) + ' has no combined parent.') }
    $p[1]
}

if ($Ref -eq '') { $Ref = Get-LastCombined }
$sha = (G rev-parse --verify ($Ref + '^{commit}'))[0].Trim()
Write-Host ('Checking patches against combined ' + $sha.Substring(0, 8) + '...')

$tmp = Join-Path $env:TEMP ('rebar-check-patches-' + $PID)
$idx = Join-Path $env:TEMP ('rebar-check-patches-' + $PID + '.index')
if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
New-Item -ItemType Directory -Path $tmp | Out-Null
$env:GIT_INDEX_FILE = $idx
try {
    Remove-Item -LiteralPath $idx -Force -ErrorAction SilentlyContinue
    [void](G read-tree $sha)
    $o = & git -C $repo checkout-index -a -f --prefix="$tmp/" 2>&1
    if ($LASTEXITCODE -ne 0) { throw ('checkout-index failed: ' + (($o | Out-String).Trim())) }
} finally {
    Remove-Item Env:GIT_INDEX_FILE -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $idx -Force -ErrorAction SilentlyContinue
}

$failed = New-Object System.Collections.Generic.List[string]
foreach ($p in @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'patches') -Filter '*.patch' | Sort-Object Name)) {
    Push-Location $tmp
    try {
        $err = & git apply --check --whitespace=nowarn -p1 -- $p.FullName 2>&1
        if ($LASTEXITCODE -ne 0) {
            [void]$failed.Add($p.Name)
            Write-Host ('FAIL ' + $p.Name)
            $err | ForEach-Object { Write-Host ('  ' + $_) }
        } else {
            Write-Host ('OK   ' + $p.Name)
        }
    } finally { Pop-Location }
}

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
if ($failed.Count -gt 0) {
    Write-Host ('Patches that do not apply: ' + ($failed -join ', ') + '. Regenerate them against the combined tip (larp names).')
    exit 1
}
Write-Host 'All patches apply.'
exit 0
