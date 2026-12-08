<#
.SYNOPSIS
  Take new larp commits into Rebar: the sync steps of sync/README.md in one command.

.DESCRIPTION
  1. fetches `upstream` (larpcity/larp), its branches and its tags (larp's releases exist only as tags; a
     larp tag whose name Rebar already uses for another commit is left alone, with a warning), and names
     the tags that are new; then pushes to `origin` every larp tag that origin lacks (the tag as larp has
     it, never forced: a tag already on origin is not touched), so Rebar's releases page sees larp's tags;
  2. finds the last synced larp commit renamed on main (no long-lived sync branch is needed);
  3. in a temporary work tree outside the repository (%TEMP%) it records larp's real commit as an
     ancestor (`merge -s ours --no-commit`, so GitHub never says "behind"), renames the larp tree with
     sync/larp-sync.py and commits it as "larp <sha> renamed";
  4. merges that commit into the current branch (main) and removes the work tree.

  Only those tags are pushed (owner's decision, 2026-12-07); branches never are. A fix that Rebar needs in larp's files goes to larp as a PR first and comes back here.

.PARAMETER Ref
  The larp ref to take: `upstream/main` (default), or a PR head such as `refs/pull/123/head` fetched by hand.

.PARAMETER NoFetch
  Do not fetch first (neither commits nor tags), and push no tags.

.PARAMETER NoPushTags
  Fetch larp's tags but do not push any to origin.

.PARAMETER NoMerge
  Stop after the renamed commit: print its id and leave the work tree for inspection.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-larp.ps1
#>
param(
    [string]$Ref = 'upstream/main',
    [switch]$NoFetch,
    [switch]$NoPushTags,
    [switch]$NoMerge
)

$ErrorActionPreference = 'Continue'   # native git writes progress to stderr; failures are caught by exit code
$repo = Split-Path -Parent $PSScriptRoot

function G {
    # git in the repository; returns the output lines, throws on a non-zero exit
    $out = & git -C $repo @args 2>&1
    if ($LASTEXITCODE -ne 0) { throw ('git ' + ($args -join ' ') + ' failed: ' + (($out | Out-String).Trim())) }
    return ,@($out | ForEach-Object { "$_" })
}

if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'larp-sync.py'))) { throw 'sync\larp-sync.py not found.' }
if ((G rev-parse --abbrev-ref HEAD)[0] -ne 'main') { throw 'Check out main first.' }
if ((G status --porcelain --untracked-files=no).Count -gt 0) { throw 'main has uncommitted changes to tracked files; commit or discard them first.' }

$newTags = @()
if (-not $NoFetch) {
    Write-Host 'Fetching upstream (larpcity/larp): branches and tags...'
    $tagsBefore = G tag --list
    [void](G fetch upstream)
    # Tags without --force: an existing tag is never moved. git exits non-zero when it refuses one
    # ("would clobber existing tag"); say so and go on, the commits are fetched already.
    $tagOut = & git -C $repo fetch upstream --tags 2>&1
    if ($LASTEXITCODE -ne 0) {
        $tagOut | ForEach-Object { "$_".Trim() } | Where-Object { $_ } | ForEach-Object { Write-Warning ('tag fetch: ' + $_) }
    }
    $tagsAfter = G tag --list
    $newTags = @($tagsAfter | Where-Object { $tagsBefore -notcontains $_ })
    if ($newTags.Count -gt 0) { Write-Host ('New larp tags: ' + ($newTags -join ', ')) } else { Write-Host 'No new larp tags.' }
}

function Get-RemoteTags([string]$Remote) {
    # name -> object id of each tag on a remote (the tag's own id, as `refs/tags/<name>` holds it locally)
    $map = @{}
    $lines = & git -C $repo ls-remote --tags $Remote 2>&1
    if ($LASTEXITCODE -ne 0) { return $null }
    foreach ($l in $lines) { if ("$l" -match '^([0-9a-f]{40})\s+refs/tags/([^^]+)$') { $map[$Matches[2]] = $Matches[1] } }
    $map
}

$tagNote = ''
if (-not $NoFetch -and -not $NoPushTags) {
    # Push the larp tags origin lacks, each as larp has it. No --force: a tag already on origin is never moved.
    $larpTags = Get-RemoteTags 'upstream'
    $ourTags = Get-RemoteTags 'origin'
    if ($null -eq $larpTags -or $null -eq $ourTags) {
        Write-Warning 'Could not list the tags of upstream or origin; no tags pushed.'
        $tagNote = ' No tags were pushed (could not list them).'
    } else {
        $missing = @($larpTags.Keys | Where-Object { -not $ourTags.ContainsKey($_) } | Sort-Object)
        $pushed = New-Object System.Collections.Generic.List[string]
        foreach ($t in $missing) {
            $local = & git -C $repo rev-parse -q --verify ('refs/tags/' + $t) 2>$null
            if ($LASTEXITCODE -ne 0 -or "$local".Trim() -ne $larpTags[$t]) {
                Write-Warning ("Not pushing tag {0}: the local tag is not larp's." -f $t)
                continue
            }
            $o = & git -C $repo push origin ('refs/tags/{0}:refs/tags/{0}' -f $t) 2>&1
            if ($LASTEXITCODE -ne 0) {
                Write-Warning ("Pushing tag {0} failed: {1}" -f $t, (($o | ForEach-Object { "$_" }) -join ' ').Trim())
            } else {
                [void]$pushed.Add($t)
            }
        }
        if ($pushed.Count -gt 0) { Write-Host ('Pushed larp tags to origin: ' + ($pushed -join ', ')) }
        elseif ($missing.Count -eq 0) { Write-Host 'origin has every larp tag.' }
        $tagNote = if ($pushed.Count -gt 0) { ' Tags pushed: ' + ($pushed -join ', ') + '.' } else { '' }
    }
}
$sha = (G rev-parse --verify ($Ref + '^{commit}'))[0].Trim()
$short = $sha.Substring(0, 8)
$subject = (G log -1 --format=%s $sha)[0]

& git -C $repo merge-base --is-ancestor $sha HEAD
if ($LASTEXITCODE -eq 0) { Write-Host ("Already contained: larp {0} ({1}).{2}" -f $short, $subject, $tagNote); exit 0 }

# The last synced larp commit as renamed on main: the second parent of the latest "Merge larp-upstream" merge,
# or (first sync ever) the initial rename commit.
$tip = $null
$m = (G log --first-parent --merges -n 1 --grep '^Merge larp-upstream' --format=%P HEAD)
if ($m.Count -gt 0 -and $m[0].Trim()) { $p = $m[0].Trim().Split(' '); if ($p.Count -ge 2) { $tip = $p[1] } }
if (-not $tip) {
    $r = (G log --first-parent -n 1 --grep '^larp [0-9a-f]* renamed' --format=%H HEAD)
    if ($r.Count -gt 0 -and $r[0].Trim()) { $tip = $r[0].Trim() }
}
if (-not $tip) { throw 'Cannot find the last synced larp commit on main (no "Merge larp-upstream" or "larp <sha> renamed" commit).' }

$dir = Join-Path $env:TEMP ('rebar-sync-' + $PID)
Write-Host ("Syncing larp {0} ({1}) on top of {2}" -f $short, $subject, $tip.Substring(0, 8))
[void](G worktree add --detach $dir $tip)
try {
    function W { $o = & git -C $dir @args 2>&1; if ($LASTEXITCODE -ne 0) { throw ('git ' + ($args -join ' ') + ' failed: ' + (($o | Out-String).Trim())) }; return ,@($o | ForEach-Object { "$_" }) }
    & git -C $dir merge-base --is-ancestor $sha $tip
    if ($LASTEXITCODE -ne 0) { [void](W merge -s ours --no-commit $sha) }
    $py = (Get-Command python -ErrorAction Stop).Source
    & $py (Join-Path $PSScriptRoot 'larp-sync.py') $repo $sha $dir
    if ($LASTEXITCODE -ne 0) { throw 'larp-sync.py failed.' }
    [void](W add -A)
    [void](W commit -q -m ("larp {0} renamed" -f $short))
    $new = (W rev-parse HEAD)[0].Trim()
    $touched = (W diff --stat $tip $new)
    Write-Host ("Renamed commit {0}:" -f $new.Substring(0, 8))
    $touched | Select-Object -Last 12 | ForEach-Object { Write-Host ('  ' + $_) }
} catch {
    & git -C $repo worktree remove --force $dir 2>&1 | Out-Null
    throw
}

if ($NoMerge) { Write-Host ("Left the work tree at {0}; merge it with: git merge {1}" -f $dir, $new); exit 0 }

& git -C $repo worktree remove --force $dir 2>&1 | Out-Null
[void](G merge $new -m ("Merge larp-upstream: larp {0} ({1})" -f $short, $subject))
Write-Host ''
$c = (G rev-list --left-right --count ($sha + '...HEAD'))[0]
Write-Host ("Merged. larp-only / Rebar-only commits: {0}" -f ($c -replace '\s+', ' / '))
Write-Host ('Next: scripts\build\verify.ps1 and scripts\build\build.ps1. No branch was pushed.' + $tagNote)
