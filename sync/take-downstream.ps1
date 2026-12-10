<#
.SYNOPSIS
  Take new larp commits and new downstream commits into Rebar in one command (see sync/README.md).

.DESCRIPTION
  Rebar follows larp and one downstream project (sync/downstream.json; its URL is base64 there). The
  "combined line" is larp under larp's names with the downstream's changes merged in; Rebar's main is
  that line renamed (sync/larp-sync.py), exactly as it was larp renamed before.

  1. fetches larp (`upstream`) and the downstream (into refs/downstream/source, no remote, no tags);
  2. mirrors the downstream's new commits (sync/downstream.py mirror): same trees and authors, larp's
     commit it started from as the root's parent, messages cleaned, a Downstream-Commit trailer each;
  3. in a work tree outside the repository, starting at the combined commit main has taken last, merges
     larp's new commits, then the downstream's (git rerere on, so a conflict resolved once is resolved
     again by itself). Paths the downstream never gives (sync/downstream.json "drop") are put back only
     on the downstream step (larp updates under those paths are kept).
     A merge git cannot finish stops here: the work tree is left with the merge staged, the files with
     conflicts are listed, and the exit code is 2. Resolve them in that work tree (edit, no markers
     left), then run this again with -Continue. -Abort drops the merge and the work tree.
  4. hands the new combined commit to sync/take-larp.ps1 (-Ref <it> -Combined), which renames it and
     merges it into main as before (and handles larp's tags). The combined work tree and state stay
     until that rename succeeds, so a patch failure can be fixed and retried without remaking the merge.

  Rerere preimages are imported from %LOCALAPPDATA%\rebar\rr-cache before merges and exported there
  after a conflicted merge finishes (too large to commit; survives across clones on this machine).

.PARAMETER LarpRef
  The larp ref to merge: `upstream/main` (default), or a tag or PR head.

.PARAMETER Continue
  After resolving the listed conflicts in the work tree: finish that merge and go on. Also finishes a
  stopped rename of the combined commit into the branch (take-larp left MERGE_HEAD).

.PARAMETER Abort
  Drop the merge in progress and its work tree.

.PARAMETER NoFetch
  Fetch neither larp nor the downstream, and push no tags.

.PARAMETER NoPushTags
  Passed to take-larp.ps1: fetch larp's tags but push none to origin.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-downstream.ps1
  powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-downstream.ps1 -Continue
#>
param(
    [string]$LarpRef = 'upstream/main',
    [switch]$Continue,
    [switch]$Abort,
    [switch]$NoFetch,
    [switch]$NoPushTags
)

$ErrorActionPreference = 'Continue'   # native git writes progress to stderr; failures are caught by exit code
$repo = Split-Path -Parent $PSScriptRoot
$py = (Get-Command python -ErrorAction Stop).Source
$helper = Join-Path $PSScriptRoot 'downstream.py'

function G {
    # git in the repository; returns the output lines, throws on a non-zero exit
    $out = & git -C $repo @args 2>&1
    if ($LASTEXITCODE -ne 0) { throw ('git ' + ($args -join ' ') + ' failed: ' + (($out | Out-String).Trim())) }
    return ,@($out | ForEach-Object { "$_" })
}

function Invoke-Helper {
    # sync/downstream.py; its output goes to the console, the exit code is returned.
    & $py -I $helper @args 2>&1 | ForEach-Object { Write-Host "$_" }
    return $LASTEXITCODE
}

$gitDir = (G rev-parse --path-format=absolute --git-common-dir)[0].Trim()
$stateFile = Join-Path $gitDir 'rebar-downstream.json'
$rr = @('-c', 'rerere.enabled=true', '-c', 'rerere.autoupdate=true')
$rrCacheLocal = Join-Path $env:LOCALAPPDATA 'rebar\rr-cache'
$rrCacheGit = Join-Path $gitDir 'rr-cache'
$markerPat = '^(<{7} |={7}$|>{7} )'

function Save-State($State) { $State | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $stateFile -Encoding ASCII }
function Read-State { if (Test-Path -LiteralPath $stateFile) { Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json } else { $null } }

function Remove-WorkTree([string]$Dir) {
    if ($Dir -and (Test-Path -LiteralPath $Dir)) { & git -C $repo worktree remove --force $Dir 2>&1 | Out-Null }
    & git -C $repo worktree prune 2>&1 | Out-Null
}

function Import-RrCache {
    if (-not (Test-Path -LiteralPath $rrCacheLocal)) { return }
    New-Item -ItemType Directory -Force -Path $rrCacheGit | Out-Null
    Write-Host ('Importing rerere cache from ' + $rrCacheLocal + '...')
    Copy-Item -Path (Join-Path $rrCacheLocal '*') -Destination $rrCacheGit -Recurse -Force -ErrorAction SilentlyContinue
}

function Export-RrCache {
    if (-not (Test-Path -LiteralPath $rrCacheGit)) { return }
    New-Item -ItemType Directory -Force -Path $rrCacheLocal | Out-Null
    Copy-Item -Path (Join-Path $rrCacheGit '*') -Destination $rrCacheLocal -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host ('Exported rerere cache to ' + $rrCacheLocal)
}

function Test-DownstreamStep($Step) {
    ([string]$Step.label).StartsWith('downstream ') -or ([string]$Step.message).StartsWith('Merge downstream ')
}

function Test-FileHasMarkers([string]$Full) {
    if (-not (Test-Path -LiteralPath $Full)) { return $false }
    return [bool](Select-String -LiteralPath $Full -Pattern $markerPat -Quiet)
}

if ($Abort) {
    $s = Read-State
    if ($null -eq $s) { Write-Host 'No downstream merge in progress.'; exit 0 }
    if ([string]$s.phase -eq 'rename') {
        if (Test-Path -LiteralPath (Join-Path $repo '.git\MERGE_HEAD')) { & git -C $repo merge --abort 2>&1 | Out-Null }
    } elseif ([string]$s.dir -ne '') {
        & git -C $s.dir merge --abort 2>&1 | Out-Null
        Remove-WorkTree $s.dir
    }
    Remove-Item -LiteralPath $stateFile -Force -ErrorAction SilentlyContinue
    & git -C $repo update-ref -d refs/downstream/combined 2>&1 | Out-Null
    Write-Host 'Dropped the merge in progress.'
    exit 0
}

if ((G rev-parse --abbrev-ref HEAD)[0] -eq 'HEAD') { throw 'Check out a branch first (main, or the branch of a pull request).' }
# A stopped rename leaves MERGE_HEAD; -Continue is allowed with that merge in progress.
if ((G status --porcelain --untracked-files=no).Count -gt 0) {
    if (-not ($Continue -and (Test-Path -LiteralPath (Join-Path $gitDir 'MERGE_HEAD')))) {
        throw 'The branch has uncommitted changes to tracked files; commit or discard them first.'
    }
}

function Get-Config {
    $c = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'downstream.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $c | Add-Member -NotePropertyName url -NotePropertyValue ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([string]$c.source)))
    $c
}

function Get-LastCombined {
    # The commit main took last (larp's, or the combined line's): the second parent of the renamed commit
    # merged by the latest "Merge larp-upstream" merge.
    $m = G log --first-parent --merges -n 1 --grep '^Merge larp-upstream' --format=%P HEAD
    if ($m.Count -eq 0 -or -not $m[0].Trim()) { throw 'No "Merge larp-upstream" merge on main.' }
    $renamed = $m[0].Trim().Split(' ')[1]
    $p = (G log -1 --format=%P $renamed)[0].Trim().Split(' ')
    if ($p.Count -lt 2) { throw ('The renamed commit ' + $renamed.Substring(0, 8) + ' has no larp parent.') }
    $p[1]
}

function Test-Ancestor([string]$A, [string]$B) { & git -C $repo merge-base --is-ancestor $A $B; return $LASTEXITCODE -eq 0 }

function Invoke-Rename([string]$Combined, $State) {
    Write-Host ('Combined commit ' + $Combined.Substring(0, 8) + '; renaming it into the branch...')
    [void](G update-ref refs/downstream/combined $Combined)
    $State.phase = 'rename'
    $State.combined = $Combined
    Save-State $State
    $args2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'take-larp.ps1'), '-Ref', $Combined, '-Combined')
    if ($State.noPushTags) { $args2 += '-NoPushTags' }
    if ($State.noFetch) { $args2 += '-NoFetch' }
    & powershell @args2
    $code = $LASTEXITCODE
    if ($code -eq 0) {
        if ([string]$State.dir -ne '') { Remove-WorkTree $State.dir }
        Remove-Item -LiteralPath $stateFile -Force -ErrorAction SilentlyContinue
        & git -C $repo update-ref -d refs/downstream/combined 2>&1 | Out-Null
        return 0
    }
    Write-Host ''
    Write-Host ('Rename failed (exit ' + $code + '). The combined commit is kept at refs/downstream/combined (' + $Combined.Substring(0, 8) + ').')
    Write-Host 'If a patch did not apply: regenerate sync/patches against that combined tip (larp names), then:'
    Write-Host '  powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-downstream.ps1 -Continue'
    Write-Host 'If the rename merge into the branch stopped on conflicts: resolve them on the branch, then -Continue.'
    Write-Host '(or -Abort to drop it).'
    exit 2
}

function Invoke-Steps($State) {
    # Runs the merges from $State.next on; returns when all are done (or exits 2 on stop).
    $dir = [string]$State.dir
    if (-not (Test-Path -LiteralPath $dir)) {
        throw ('The downstream work tree is missing (' + $dir + '). Re-run without -Continue to stage again, or -Abort.')
    }
    while ([int]$State.next -lt @($State.steps).Count) {
        $step = @($State.steps)[[int]$State.next]
        $isDs = Test-DownstreamStep $step
        if (-not $State.started) {
            Write-Host ('Merging ' + $step.label + '...')
            Import-RrCache
            # The whole output first: cutting the pipeline short (Select-Object -First) would stop git mid-merge.
            $mo = @(& git -C $dir @rr merge --no-ff --no-commit -m $step.message $step.ref 2>&1 | ForEach-Object { "$_" })
            $mergeExit = $LASTEXITCODE
            $mc = @($mo | Where-Object { $_ -match '^CONFLICT' }).Count
            $mo | Where-Object { $_ -match 'Resolved|Recorded|Staged' } | ForEach-Object { Write-Host ('  ' + $_) }
            if ($mc -gt 0) { Write-Host ('  git: ' + $mc + ' conflict(s)') }
            if (Test-Path -LiteralPath (Join-Path (& git -C $dir rev-parse --absolute-git-dir) 'index.lock')) { throw 'git left index.lock in the work tree; the merge did not finish.' }
            # 0 = clean, 1 = conflicts; anything else is fatal (do not commit).
            if ($mergeExit -gt 1) {
                throw ('git merge failed (exit ' + $mergeExit + '): ' + (($mo | Out-String).Trim()))
            }
            $State.started = $true
            Save-State $State
            if ($mc -gt 0) { Export-RrCache }
        } else {
            # -Continue: stage each listed file that has no conflict markers left (including =======).
            $u = @(& git -C $dir diff --name-only --diff-filter=U 2>$null | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
            foreach ($f in $u) {
                $full = Join-Path $dir $f
                if (-not (Test-Path -LiteralPath $full)) { & git -C $dir rm -q --cached -- $f 2>&1 | Out-Null; continue }
                if (-not (Test-FileHasMarkers $full)) { & git -C $dir add -- $f 2>&1 | Out-Null }
            }
        }
        if ($isDs) { [void](Invoke-Helper resolve $dir) }
        else { Write-Host 'downstream: skip drop-path resolve on the larp step (larp updates under drop paths are kept)' }
        $code = Invoke-Helper report $dir
        if ($code -ne 0) {
            Export-RrCache
            Write-Host ''
            Write-Host ('Stopped in ' + $step.label + '. Resolve the files above in ' + $dir)
            Write-Host 'then run: powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-downstream.ps1 -Continue'
            Write-Host '(or -Abort to drop it). A file resolved here is resolved again by itself next time (git rerere).'
            exit 2
        }
        $o = & git -C $dir @rr commit -q --no-verify -m $step.message 2>&1
        if ($LASTEXITCODE -ne 0) { throw ('commit of ' + $step.label + ' failed: ' + (($o | Out-String).Trim())) }
        Export-RrCache
        $State.next = [int]$State.next + 1
        $State.started = $false
        Save-State $State
    }
}

$state = Read-State
if ($Continue) {
    if ($null -eq $state) { throw 'No downstream merge in progress (nothing to continue).' }
    if ([string]$state.phase -eq 'rename') {
        $combined = [string]$state.combined
        if ($combined -eq '') { $combined = (G rev-parse refs/downstream/combined)[0].Trim() }
        # Finish a stopped merge of the renamed commit into the branch, or retry the rename.
        if (Test-Path -LiteralPath (Join-Path $gitDir 'MERGE_HEAD')) {
            Write-Host 'Finishing the rename merge into the branch...'
            $u = @(& git -C $repo diff --name-only --diff-filter=U 2>$null | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
            foreach ($f in $u) {
                $full = Join-Path $repo $f
                if (-not (Test-Path -LiteralPath $full)) { & git -C $repo rm -q --cached -- $f 2>&1 | Out-Null; continue }
                if (-not (Test-FileHasMarkers $full)) { & git -C $repo add -- $f 2>&1 | Out-Null }
            }
            $left = @(& git -C $repo diff --name-only --diff-filter=U 2>$null | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
            $marked = @()
            foreach ($f in @(& git -C $repo diff --name-only --cached HEAD 2>$null | ForEach-Object { "$_".Trim() } | Where-Object { $_ })) {
                if (Test-FileHasMarkers (Join-Path $repo $f)) { $marked += $f }
            }
            if ($left.Count -gt 0 -or $marked.Count -gt 0) {
                Write-Host 'Rename merge still has conflicts:'
                foreach ($f in $left) { Write-Host ('  U ' + $f) }
                foreach ($f in $marked) { Write-Host ('  M ' + $f) }
                exit 2
            }
            $subj = (G log -1 --format=%s $combined)[0]
            $o = & git -C $repo commit -q --no-verify -m ('Merge larp-upstream: larp {0} ({1})' -f $combined.Substring(0, 8), $subj) 2>&1
            if ($LASTEXITCODE -ne 0) { throw ('rename merge commit failed: ' + (($o | Out-String).Trim())) }
            if ([string]$state.dir -ne '') { Remove-WorkTree $state.dir }
            Remove-Item -LiteralPath $stateFile -Force
            & git -C $repo update-ref -d refs/downstream/combined 2>&1 | Out-Null
            Write-Host 'Rename merge finished.'
            # take-larp's post-merge tag push was skipped while the rename was stopped; run it now
            # (already-contained path). Branches are never pushed.
            $args2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'take-larp.ps1'), '-Ref', $combined, '-Combined')
            if ([bool]$state.noPushTags) { $args2 += '-NoPushTags' }
            if ([bool]$state.noFetch) { $args2 += '-NoFetch' }
            & powershell @args2
            exit $LASTEXITCODE
        }
        exit (Invoke-Rename $combined $state)
    }
} else {
    if ($null -ne $state) { throw ('A downstream merge is in progress in ' + $state.dir + ': -Continue or -Abort it first.') }
    $cfg = Get-Config
    if (-not $NoFetch) {
        Write-Host 'Fetching upstream (larpcity/larp)...'
        [void](G fetch upstream)
        Write-Host 'Fetching the downstream...'
        [void](G fetch --no-tags $cfg.url ('+refs/heads/' + $cfg.branch + ':refs/downstream/source'))
        # Ask the remote again, on its own, what its branch is now: what was fetched must be exactly that.
        $remote = (& git ls-remote $cfg.url ('refs/heads/' + $cfg.branch) 2>&1 | Out-String).Trim().Split("`t")[0]
        $fetched = (G rev-parse --verify 'refs/downstream/source^{commit}')[0].Trim()
        if ($remote -notmatch '^[0-9a-f]{40}$') { throw 'The downstream''s remote did not answer (ls-remote): not sure the fetch is fresh.' }
        if ($remote -ne $fetched) { throw ('The downstream''s remote is at {0} but {1} was fetched: fetch again.' -f $remote.Substring(0, 8), $fetched.Substring(0, 8)) }
        $when = (G log -1 --format=%ci $fetched)[0]
        Write-Host ('The downstream is at {0} ({1}), the same as its remote: {2} commits.' -f $fetched.Substring(0, 8), $when, (G rev-list --count $fetched)[0])
    }
    if ((Invoke-Helper mirror $repo 'refs/downstream/source' 'refs/downstream/mirror') -ne 0) { throw 'Mirroring the downstream failed.' }
    $larp = (G rev-parse --verify ($LarpRef + '^{commit}'))[0].Trim()
    $mirror = (G rev-parse --verify 'refs/downstream/mirror^{commit}')[0].Trim()
    $start = Get-LastCombined
    $steps = @()
    if (-not (Test-Ancestor $larp $start)) {
        $subj = (G log -1 --format=%s $larp)[0]
        $steps += [pscustomobject]@{ ref = $larp; label = ('larp ' + $larp.Substring(0, 8)); message = ('Merge larp {0} ({1})' -f $larp.Substring(0, 8), $subj) }
    }
    if (-not (Test-Ancestor $mirror $start)) {
        $subj = (G log -1 --format=%s $mirror)[0]
        $steps += [pscustomobject]@{ ref = $mirror; label = ('downstream ' + $mirror.Substring(0, 8)); message = ('Merge downstream {0} ({1})' -f $mirror.Substring(0, 8), $subj) }
    }
    if ($steps.Count -eq 0) {
        Write-Host ('Up to date: main has larp {0} and the downstream {1}.' -f $larp.Substring(0, 8), $mirror.Substring(0, 8))
        # Still fetch/push larp tags via take-larp (combined tip is already an ancestor).
        $args2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'take-larp.ps1'), '-Ref', $start, '-Combined')
        if ($NoPushTags) { $args2 += '-NoPushTags' }
        if ($NoFetch) { $args2 += '-NoFetch' }
        & powershell @args2
        exit $LASTEXITCODE
    }
    $dir = Join-Path $env:TEMP 'rebar-downstream'
    Remove-WorkTree $dir
    [void](G worktree add --detach $dir $start)
    Import-RrCache
    $state = [pscustomobject]@{
        dir = $dir; start = $start; steps = $steps; next = 0; started = $false
        noPushTags = [bool]$NoPushTags; noFetch = [bool]$NoFetch; phase = 'merge'; combined = ''
    }
    Save-State $state
}

Invoke-Steps $state
$combined = (& git -C $state.dir rev-parse HEAD 2>$null | Select-Object -First 1).Trim()
exit (Invoke-Rename $combined $state)
