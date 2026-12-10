<#
.SYNOPSIS
  Take new larp commits into Rebar: the sync steps of sync/README.md in one command.

.DESCRIPTION
  1. fetches `upstream` (larpcity/larp), its branches and its tags (larp's releases exist only as tags; a
     larp tag whose name Rebar already uses for another commit is left alone, with a warning), and names
     the tags that are new;
  2. finds the last synced larp commit renamed on main (no long-lived sync branch is needed);
  3. in a temporary work tree outside the repository (%TEMP%) it records larp's real commit as an
     ancestor (`merge -s ours --no-commit`, so GitHub never says "behind"), renames the larp tree with
     sync/larp-sync.py and commits it as "larp <sha> renamed";
  4. merges that commit into the current branch (main) and removes the work tree;
  5. pushes to `origin` each larp tag that origin lacks, under larp's name but at origin's own `main`
     (Rebar's tree, already published); never at larp's own commit, nor at an older Rebar commit: a
     pushed tag runs the workflows of the commit it names, and larp's tree (and Rebar's before
     2026-12-07) has larp's Codeberg and Radicle mirrors. A mainline tag waits until origin's main
     contains that commit (push main, then run this again). A release/channel tag whose commit is not
     on larp's main is mirrored at origin's main as soon as origin has a published tip. Never forced:
     a tag already on origin is not touched. A larp tag whose name the guard of sync/scrub.json
     matches is deleted here after the fetch and never pushed. Tag push runs after every successful
     sync (and on the already-up-to-date path), including when take-downstream finishes a rename via
     -Continue; -NoPushTags turns it off. Branches are never pushed.

  Only those tags are pushed (owner's decision, 2026-12-07); branches never are. Rebar's own engine changes are sync/patches (see sync/README.md).

  With a downstream (sync/downstream.json) this hands the work to sync/take-downstream.ps1, which merges
  larp and the downstream into the combined line and calls this again with -Combined: renaming larp
  alone would drop the downstream's changes.

.PARAMETER Ref
  The larp ref to take: `upstream/main` (default), or a PR head such as `refs/pull/123/head` fetched by hand.

.PARAMETER NoFetch
  Do not fetch first (neither commits nor tags). Tag push still runs unless -NoPushTags.

.PARAMETER NoPushTags
  Do not push any tags to origin.

.PARAMETER NoMerge
  Stop after the renamed commit: print its id and leave the work tree for inspection (no tags pushed).

.PARAMETER Combined
  -Ref is a commit of the combined line (larp with the downstream merged in), made by take-downstream.ps1.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-larp.ps1
#>
param(
    [string]$Ref = 'upstream/main',
    [switch]$NoFetch,
    [switch]$NoPushTags,
    [switch]$NoMerge,
    [switch]$Combined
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
if (-not $Combined -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'downstream.json'))) {
    if ($NoMerge) { throw '-NoMerge is not available with a downstream; run sync	ake-downstream.ps1.' }
    $fwd = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'take-downstream.ps1'), '-LarpRef', $Ref)
    if ($NoFetch) { $fwd += '-NoFetch' }
    if ($NoPushTags) { $fwd += '-NoPushTags' }
    & powershell @fwd
    exit $LASTEXITCODE
}
if ((G rev-parse --abbrev-ref HEAD)[0] -eq 'HEAD') { throw 'Check out a branch first (main, or the branch of a pull request).' }
if ((G status --porcelain --untracked-files=no).Count -gt 0) { throw 'The branch has uncommitted changes to tracked files; commit or discard them first.' }

function Get-NameGuard {
    # The guard of sync/scrub.json (base64, see SCRUB in sync/larp-sync.py): a larp tag whose name it
    # matches names another project, so it is neither kept here nor pushed to origin. $null if unread.
    try {
        $json = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'scrub.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        return [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([string]$json.guard))
    } catch { return $null }
}
$guard = Get-NameGuard
if (-not $guard) { throw 'Could not read the guard of sync\scrub.json.' }
function Test-Hidden([string]$Name) { return $Name.ToLowerInvariant() -match $guard }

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
    foreach ($t in @(G tag --list | Where-Object { Test-Hidden $_ })) { [void](G tag -d $t) }
    $tagsAfter = G tag --list
    $newTags = @($tagsAfter | Where-Object { $tagsBefore -notcontains $_ })
    if ($newTags.Count -gt 0) { Write-Host ('New larp tags: ' + ($newTags -join ', ')) } else { Write-Host 'No new larp tags.' }
}

function Get-RemoteTagCommits([string]$Remote) {
    # name -> peeled commit id of each tag on a remote (ls-remote; no local tags required).
    # Prefer the peeled `^{}` line when present (annotated tags); else the tag ref itself (lightweight).
    $map = @{}
    $lines = & git -C $repo ls-remote --tags $Remote 2>&1
    if ($LASTEXITCODE -ne 0) { return $null }
    foreach ($l in $lines) {
        if ("$l" -match '^([0-9a-f]{40})\s+refs/tags/([^^]+)\^\{\}$') {
            $map[$Matches[2]] = $Matches[1]
        } elseif ("$l" -match '^([0-9a-f]{40})\s+refs/tags/([^^]+)$') {
            if (-not $map.ContainsKey($Matches[2])) { $map[$Matches[2]] = $Matches[1] }
        }
    }
    $map
}

function Push-LarpTags {
    # Step 5: the larp tags origin lacks, each at origin's published main tip (never at larp's commit
    # or an unpushed Rebar one: a tag runs the workflows of the commit it names). Decided from
    # ls-remote alone so a missing or stale local tag cannot block the push. Mainline tags wait
    # until origin's main contains their commit; release/channel tags that never land on larp's main
    # are mirrored as soon as origin has a tip. Returns the note for the last line.
    if ($NoPushTags) { return '' }
    $larpTags = Get-RemoteTagCommits 'upstream'
    $ourTags = Get-RemoteTagCommits 'origin'
    if ($null -eq $larpTags -or $null -eq $ourTags) {
        Write-Warning 'Could not list the tags of upstream or origin; no tags pushed.'
        return ' No tags were pushed (could not list them).'
    }
    $missing = @($larpTags.Keys | Where-Object { -not $ourTags.ContainsKey($_) -and -not (Test-Hidden $_) } | Sort-Object)
    if ($missing.Count -eq 0) { Write-Host 'origin has every larp tag.'; return '' }
    $o = & git -C $repo fetch origin main 2>&1
    if ($LASTEXITCODE -ne 0) { Write-Warning 'Could not fetch origin main; no tags pushed.'; return ' No tags were pushed (origin main not fetched).' }
    $at = (G rev-parse 'refs/remotes/origin/main')[0].Trim()
    $upstreamMain = $null
    try { $upstreamMain = (G rev-parse 'refs/remotes/upstream/main')[0].Trim() } catch { $upstreamMain = $null }
    $waiting = New-Object System.Collections.Generic.List[string]
    $pushed = New-Object System.Collections.Generic.List[string]
    foreach ($t in $missing) {
        $commit = [string]$larpTags[$t]
        if (-not $commit) { Write-Warning ("Not pushing tag {0}: upstream has no peeled commit." -f $t); continue }
        # Need the object locally for merge-base; fetch it if the earlier upstream fetch missed it.
        & git -C $repo cat-file -e ($commit + '^{commit}') 2>$null
        if ($LASTEXITCODE -ne 0) {
            $fo = & git -C $repo fetch upstream $commit 2>&1
            if ($LASTEXITCODE -ne 0) {
                Write-Warning ("Not pushing tag {0}: could not fetch its commit {1}." -f $t, $commit.Substring(0, 8))
                continue
            }
        }
        & git -C $repo merge-base --is-ancestor $commit $at
        $onOriginMain = ($LASTEXITCODE -eq 0)
        if (-not $onOriginMain) {
            # Release/channel tags are not on larp's main; mirror the name at origin's tip now.
            $onUpstreamMain = $false
            if ($upstreamMain) {
                & git -C $repo merge-base --is-ancestor $commit $upstreamMain
                $onUpstreamMain = ($LASTEXITCODE -eq 0)
            }
            if ($onUpstreamMain) { [void]$waiting.Add($t); continue }
        }
        $o = & git -C $repo push origin ('{0}:refs/tags/{1}' -f $at, $t) 2>&1
        if ($LASTEXITCODE -ne 0) {
            Write-Warning ("Pushing tag {0} failed: {1}" -f $t, (($o | ForEach-Object { "$_" }) -join ' ').Trim())
        } else {
            [void]$pushed.Add(('{0} (at {1})' -f $t, $at.Substring(0, 8)))
        }
    }
    $note = ''
    if ($pushed.Count -gt 0) { Write-Host ('Pushed tags to origin at its main: ' + ($pushed -join ', ')); $note += ' Tags pushed: ' + ($pushed -join ', ') + '.' }
    if ($waiting.Count -gt 0) { Write-Host ("Tags waiting for origin's main to contain them (push main, then run this again): " + ($waiting -join ', ')); $note += ' Tags waiting for a push of main: ' + ($waiting -join ', ') + '.' }
    $note
}

function Invoke-VersionBump {
    # Rebar's version follows the newest larp mainline tag (sync\bump-version.ps1 raises it and commits
    # Cargo.toml and Cargo.lock by path). Runs after every sync, merged or already contained.
    $script = Join-Path $PSScriptRoot 'bump-version.ps1'
    if (-not (Test-Path -LiteralPath $script)) { return }
    & powershell -NoProfile -ExecutionPolicy Bypass -File $script
    if ($LASTEXITCODE -ne 0) { Write-Warning 'bump-version.ps1 failed; set the version by hand (sync\README.md, Version).' }
}
$sha = (G rev-parse --verify ($Ref + '^{commit}'))[0].Trim()
$short = $sha.Substring(0, 8)
$subject = (G log -1 --format=%s $sha)[0]

& git -C $repo merge-base --is-ancestor $sha HEAD
if ($LASTEXITCODE -eq 0) { $tagNote = Push-LarpTags; Write-Host ("Already contained: larp {0} ({1}).{2}" -f $short, $subject, $tagNote); Invoke-VersionBump; exit 0 }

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
$mergeOut = @(& git -C $repo merge $new -m ("Merge larp-upstream: larp {0} ({1})" -f $short, $subject) 2>&1 | ForEach-Object { "$_" })
$mergeExit = $LASTEXITCODE
if ($mergeExit -ne 0) {
    $mc = @($mergeOut | Where-Object { $_ -match '^CONFLICT' }).Count
    $mergeOut | ForEach-Object { Write-Host $_ }
    if ($mergeExit -eq 1 -or $mc -gt 0) {
        Write-Host ''
        Write-Host ('Rename merge into the branch stopped with conflicts. Resolve them on the branch, then:')
        if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'downstream.json')) {
            Write-Host '  powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-downstream.ps1 -Continue'
        } else {
            Write-Host '  git add the resolved files; git commit'
        }
        exit 2
    }
    throw ('git merge of the renamed commit failed (exit ' + $mergeExit + '): ' + (($mergeOut | Out-String).Trim()))
}
Write-Host ''
$c = (G rev-list --left-right --count ($sha + '...HEAD'))[0]
Write-Host ("Merged. larp-only / Rebar-only commits: {0}" -f ($c -replace '\s+', ' / '))
$tagNote = Push-LarpTags
Invoke-VersionBump
Write-Host ('Next: scripts\build\verify.ps1 and scripts\build\build.ps1. No branch was pushed.' + $tagNote)
