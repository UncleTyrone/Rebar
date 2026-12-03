# tests/Run.Tests.ps1: the run engine, with cmd.exe and ping standing in for the game. Never
# starts victory.exe; temp folders only.

Assert-Equal "0:00:05" (Format-Elapsed ([TimeSpan]::FromSeconds(5))) "elapsed under a minute"
Assert-Equal "26:03:04" (Format-Elapsed (New-Object TimeSpan 1, 2, 3, 4)) "elapsed over a day"
$sample = "2026-11-26T12:00:00Z $([char]27)[32m INFO$([char]27)[0m victory_gpu::host: 18.0 fps, 55.5 ms/frame (x)`n" +
"2026-11-26T12:00:01Z $([char]27)[32m INFO$([char]27)[0m victory_gpu::host: 19.6 fps, 51.0 ms/frame (draws 3400)`n"
Assert-Equal "19.6 fps, 51.0 ms/frame" (Get-FpsFromLogText $sample) "fps from a log tail"
Assert-Equal "" (Get-FpsFromLogText "nothing here") "no fps line gives empty"

function New-TestFolders([string]$Root) {
    [ordered]@{
        Root = $Root; GameDir = [IO.Path]::Combine($Root, "Game Files"); SourceDir = ""; FidelityFxDir = ""
        DataDir = [IO.Path]::Combine($Root, "data"); CacheDir = [IO.Path]::Combine($Root, "cache")
    }
}

function Wait-RunEnd($State, [int]$Seconds = 30) {
    $limit = [System.Diagnostics.Stopwatch]::StartNew()
    while (-not $State.Completed -and $limit.Elapsed.TotalSeconds -lt $Seconds) { [void](Update-Run $State); Start-Sleep -Milliseconds 250 }
}

# ---------------------------------------------------------------- the child's environment

$root = New-TempDir "run [r]"
$folders = New-TestFolders $root
$env:VICTORY_INHERITED = "x"
try {
    $childEnv = Get-GameEnvironment (New-SandBarSettings) $folders
    $err = [IO.Path]::Combine($root, "err.txt"); $outPath = [IO.Path]::Combine($root, "out.txt")
    $logged = Start-LoggedProcess $env:ComSpec "/u /c set VICTORY_ & echo to-stderr 1>&2" $childEnv $err $outPath
    Assert-True ($logged.Process.WaitForExit(15000)) "child process exits"
    Close-LoggedProcess $logged
    $logged.Process.Dispose()
    # cmd /u writes UTF-16, so a folder with letters outside ASCII reads back as written.
    $out = [IO.File]::ReadAllText($outPath, [Text.Encoding]::Unicode)
    Assert-True ($out -cmatch ("(?m)^VICTORY_GAME_DIR=" + [regex]::Escape($folders.GameDir) + "\r?$") -and $out -cmatch "(?m)^VICTORY_LOG=") "child sees KEPT path and log env"
    Assert-False ($out -match "VICTORY_INHERITED") "child does not inherit the launcher's VICTORY_* variables"
    Assert-Equal $childEnv.Count @(($out -split "`n") | Where-Object { $_ -match "^VICTORY_" }).Count "child has exactly the launcher's switch set"
    Assert-True ([IO.File]::ReadAllText($err, [Text.Encoding]::Unicode) -match "to-stderr") "stderr captured to its file"
    Assert-True ($null -eq [Environment]::GetEnvironmentVariable("VICTORY_LOG", "Process")) "launcher's own environment untouched"
} finally { Remove-Item Env:\VICTORY_INHERITED }

# ---------------------------------------------------------------- launch checks come first

# A converted save waiting and a played save in place: a refused launch must leave both alone.
$checkRoot = New-TempDir "checks [c]"
$cf = New-TestFolders $checkRoot
[void][IO.Directory]::CreateDirectory($cf.GameDir)
[IO.File]::WriteAllText([IO.Path]::Combine($cf.GameDir, "MicrosoftGame.config"), "<Game><TitleId>1234ABCD</TitleId></Game>")
[IO.File]::WriteAllText([IO.Path]::Combine($cf.GameDir, "game_scarlett_master.exe"), "not a game")
$paths = Get-SandBarPaths $cf
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($paths.ConvertedSaveDir, "SARC_A"))
$target = Get-ConvertedSaveTarget $cf.DataDir "1234ABCD"
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($target, "SARC_A"))
[IO.File]::WriteAllText([IO.Path]::Combine($target, "SARC_A\data.bin"), "played")
$fakeExe = [IO.Path]::Combine($checkRoot, "builds\b [1]\victory.exe")
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($fakeExe))
[IO.File]::WriteAllText($fakeExe, "not a build")
$cs = New-SandBarSettings
$cs.Exe = $fakeExe; $cs.SaveChoice = "reset"; $cs.KeepLogs = $true
$prLock = [IO.Path]::Combine($checkRoot, "prtest\lock")   # a stand-in for the PR tester's lock
$cs.LockFiles = [string[]]@($prLock)
$check = Get-LaunchCheck $cs $cf
Assert-True ($check.Problems.Count -eq 1 -and $check.Problems[0] -match "not cut off from the network") "an unblocked build is the one problem ($($check.Problems -join ' | '))"
$refused = Start-Run $cs $cf
Assert-False $refused.Started "an unblocked build does not start"
Assert-True ($refused.Problems.Count -gt 0 -and $null -eq $refused.Process) "the refusal says why and starts nothing"
Assert-Equal "played" ([IO.File]::ReadAllText([IO.Path]::Combine($target, "SARC_A\data.bin"))) "a refused launch does not reset the save"
Assert-False ([IO.Directory]::Exists($paths.SaveAsideDir)) "a refused launch moves nothing aside"
Assert-False ([IO.Directory]::Exists($paths.RunsDir)) "a refused launch makes no run folder"
Assert-False ([IO.Directory]::Exists($paths.BackupsDir)) "a refused launch makes no save backup"
Assert-False ([IO.File]::Exists($paths.OwnLock)) "a refused launch takes no sandbar.lock"
Assert-False (Test-DpiOverride $fakeExe) "a refused launch adds no DPI override"
[void](Update-Run $refused); Stop-Run $refused; [void](Complete-Run $refused)
Assert-False ([IO.Directory]::Exists($paths.RunsDir)) "update, stop and complete do nothing for a run that never started"

# A held machine lock is a launch problem, named with its holder; it changes nothing either.
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($prLock))
[IO.File]::WriteAllText($prLock, "amd-pr-test PR 57$([char]7)`r`nmore")
$busy = @((Get-LaunchCheck $cs $cf).Problems)
Assert-True (@($busy | Where-Object { $_.StartsWith("The PC is busy: $prLock is held by 'amd-pr-test PR 57'") }).Count -eq 1) "a held lock refuses the launch with its path and holder ($($busy -join ' | '))"
$refusedBusy = Start-Run $cs $cf
Assert-True (-not $refusedBusy.Started -and (@($refusedBusy.Problems) -join " ") -match "PC is busy") "Start-Run refuses while the lock is held"
Assert-True (-not [IO.Directory]::Exists($paths.BackupsDir) -and -not [IO.Directory]::Exists($paths.SaveAsideDir) -and ([IO.File]::ReadAllText([IO.Path]::Combine($target, "SARC_A\data.bin")) -eq "played")) "and backs up, moves and resets nothing"
[IO.File]::Delete($prLock)
$otherWindow = Start-Process -FilePath $env:ComSpec -ArgumentList "/c ping -n 60 127.0.0.1 >nul" -WindowStyle Hidden -PassThru
try {
    [IO.File]::WriteAllText($paths.OwnLock, (New-OwnLockLine "run" -ProcessId $otherWindow.Id))   # another SandBar window mid-run
    Assert-True ((@((Get-LaunchCheck $cs $cf).Problems) -join " ") -match "sandbar\.lock is held by 'sandbar $($otherWindow.Id) run") "another window's live sandbar.lock refuses the launch"
} finally {
    if (-not $otherWindow.HasExited) { $otherWindow.Kill() }
    $otherWindow.Dispose()
}
[IO.File]::WriteAllText($paths.OwnLock, (New-OwnLockLine "preload"))   # this window's own preload
Assert-True ((@((Get-LaunchCheck $cs $cf).Problems) -join " ") -match "This window is already running a preload") "our own preload refuses the launch without calling it another job"
[IO.File]::WriteAllText($paths.OwnLock, "sandbar $PID run 1999-01-01T00:00:00")
Assert-False ((@((Get-LaunchCheck $cs $cf).Problems) -join " ") -match "PC is busy") "a stale sandbar.lock does not"
[IO.File]::Delete($paths.OwnLock)

# Past the checks (containment stood in; Dpi on, so no registry write). The start itself is stood in
# too and fails, so nothing is started. The backup must come first and hold the played save, the
# reset after it; a failed start lets sandbar.lock go.
& {
    function Get-ContainmentState([string]$Exe) { [pscustomobject]@{ BlockIn = $true; BlockOut = $true; FirewallOn = $true; Contained = $true; Dpi = $true; Error = "" } }
    function Start-RunProcess { param($State, [string]$FilePath, [string]$Arguments, $Environment, [string]$RunDir) $script:startedWith = $RunDir; throw "stand-in start" }
    $ok = Start-Run $cs $cf
    Assert-True (-not $ok.Started -and $ok.Problems[0] -like "Could not start: stand-in start*") "past every check, Start-Run reaches the start ($($ok.Problems -join ' | '))"
    $made = @(Get-SaveBackups $paths.BackupsDir)
    Assert-Equal 1 $made.Count "the saves were backed up first"
    if ($made.Count -eq 1) {
        Assert-Equal "played" ([IO.File]::ReadAllText([IO.Path]::Combine($made[0].Dir, "0009000000000001\00000000-0000-0000-0000-00001234abcd\SARC_A\data.bin"))) "the backup holds the save as it was before the reset"
        Assert-Equal ([IO.Path]::GetFileName($script:startedWith)) (Read-JsonFile ([IO.Path]::Combine($made[0].Dir, "manifest.json"))).run "the manifest names the run folder the start was given"
        Assert-Equal $made[0].Name $ok.Backup "the run records the backup's folder"
    }
    Assert-True ([IO.Directory]::Exists($paths.SaveAsideDir)) "the reset ran after the backup"
    Assert-True ((@($ok.Notes) -join " ") -match "saves backed up to save-backups") "the notes say a backup was made"
    Assert-False ([IO.File]::Exists($paths.OwnLock)) "a failed start lets sandbar.lock go"

    # A failing backup stops the launch before the reset, and says how to go on without one.
    [IO.Directory]::Delete($paths.SaveAsideDir, $true)
    $savedFile = [IO.Path]::Combine($target, "SARC_A\data.bin")
    [IO.File]::WriteAllText($savedFile, "played again")
    $hold = [IO.File]::Open($savedFile, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try { $stopped = Start-Run $cs $cf } finally { $hold.Dispose() }
    Assert-True (-not $stopped.Started -and $stopped.Problems[0] -match "save backup failed" -and $stopped.Problems[0] -match "turn off Save backups") "a failed backup stops the launch with the reason ($($stopped.Problems -join ' | '))"
    Assert-Equal 1 @(Get-SaveBackups $paths.BackupsDir).Count "no half-written backup is left"
    Assert-False ([IO.Directory]::Exists($paths.SaveAsideDir)) "the save reset did not run"
    Assert-Equal "played again" ([IO.File]::ReadAllText($savedFile)) "the saves are untouched"
    Assert-False ([IO.File]::Exists($paths.OwnLock)) "and sandbar.lock is let go"

    # Save run logs off: the start is given no run folder, and the backup's manifest names none.
    $cs.KeepLogs = $false
    [IO.File]::WriteAllText($savedFile, "played a third time")
    $script:startedWith = "unset"
    $offRun = Start-Run $cs $cf
    Assert-True (-not $offRun.Started -and $offRun.Problems[0] -like "Could not start: stand-in start*") "with run logs off Start-Run still reaches the start ($($offRun.Problems -join ' | '))"
    Assert-Equal "" $script:startedWith "with run logs off the start is given no run folder"
    $newest = @(Get-SaveBackups $paths.BackupsDir)[0]
    Assert-Equal "" ([string](Read-JsonFile ([IO.Path]::Combine($newest.Dir, "manifest.json"))).run) "the backup is still made, and its manifest names no run"
    Assert-False ([IO.Directory]::Exists($paths.RunsDir)) "and no runs folder is made"
    $cs.KeepLogs = $true

    # victory.exe: Start-Run passes play "<GameExe>" and VICTORY_* KEPT env only.
    $vbExe = [IO.Path]::Combine($checkRoot, "builds\vb-1\victory.exe")
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($vbExe))
    [IO.File]::WriteAllText($vbExe, "not a build")
    $vbSettings = New-SandBarSettings
    $vbSettings.Exe = $vbExe; $vbSettings.SaveChoice = "keep"; $vbSettings.KeepLogs = $false; $vbSettings.BackupOn = $false
    $vbSettings.LockFiles = [string[]]@($prLock)
    $script:vbArgs = ""; $script:vbEnv = $null; $script:vbFile = ""
    function Start-RunProcess { param($State, [string]$FilePath, [string]$Arguments, $Environment, [string]$RunDir) $script:vbFile = $FilePath; $script:vbArgs = $Arguments; $script:vbEnv = $Environment; throw "stand-in vb start" }
    $vbRes = Start-Run $vbSettings $cf
    Assert-True (-not $vbRes.Started -and $vbRes.Problems[0] -like "Could not start: stand-in vb start*") "Start-Run reaches start for victory.exe"
    Assert-equal $vbExe $script:vbFile "Start-Run launches victory.exe"
    $gameExe = [IO.Path]::Combine($cf.GameDir, (Get-GameExeName))
    Assert-True ($script:vbArgs.StartsWith('play "' + $gameExe + '"') -and $script:vbArgs -match 'VICTORY_BVH_BUILDER=1') "victory.exe receives play <GameExe> plus --set overrides"
    Assert-True ($null -ne $script:vbEnv -and $script:vbEnv["VICTORY_GAME_DIR"] -eq $cf.GameDir -and $script:vbEnv["VICTORY_CACHE_DIR"] -eq $cf.CacheDir -and $script:vbEnv["VICTORY_DATA_DIR"] -eq $cf.DataDir -and -not $script:vbEnv.Contains("VICTORY_BVH_BUILDER")) "victory.exe receives VICTORY_* KEPT env only"
}


$cs.Exe = ""; $cs.Console = "ps5"
[IO.Directory]::Delete($paths.ConvertedSaveDir, $true)
$many = @((Get-LaunchCheck $cs (New-TestFolders ([IO.Path]::Combine($checkRoot, "empty")))).Problems)
Assert-True (($many -join " ") -match "Console profile" -and ($many -join " ") -match "game is missing" -and ($many -join " ") -match "Pick a build" -and ($many -join " ") -match "No title id") "every failing check is listed ($($many -join ' | '))"
$cs.Console = "series-x"
$noSave = @((Get-LaunchCheck $cs $cf).Problems)
Assert-True (($noSave -join " ") -match "No converted save") "a reset without a converted save is refused before the start"

# ---------------------------------------------------------------- a relaunch is followed

# cmd starts ping as its child on the same pipes and exits at once, like victory.exe on
# XLaunchNewGame. Update-Run must follow ping and complete the run after it.
$runRoot = New-TempDir "runs [x]"
$runLock = [IO.Path]::Combine($runRoot, "prtest\lock")   # never the real PR tester's lock
$rs = New-SandBarSettings
$rs.GuardOn = $false; $rs.KeepLogs = $true; $rs.Evidence = $true; $rs.ShotEvery = 600; $rs.LockFiles = [string[]]@($runLock)
$state = New-RunState $rs (New-TestFolders $runRoot)
Start-RunProcess -State $state -FilePath $env:ComSpec -Arguments "/c start `"`" /b ping -n 4 127.0.0.1" -Environment ([ordered]@{ VICTORY_TEST = "1" })
$state.ExeName = "ping.exe"
$state.LockPath = (Get-SandBarPaths $state.Folders).OwnLock
$state.LockLine = Enter-OwnLock $state.LockPath "run"
$state.Backup = "unchanged"
Assert-True ($state.Started -and [IO.Directory]::Exists($state.Dir) -and $state.Dir.StartsWith([IO.Path]::Combine($runRoot, "runs"))) "the run folder is made under runs, brackets and all"
Assert-Equal @("VICTORY_TEST=1") @([IO.File]::ReadAllLines([IO.Path]::Combine($state.Dir, "env.txt"))) "env.txt lists the environment"
Wait-RunEnd $state
Assert-True $state.Completed "the run completes once the relaunched process ends"
Assert-Equal 1 $state.Relaunches "the run follows a relaunch"
$resultPath = [IO.Path]::Combine($state.Dir, "result.json")
Assert-True ([IO.File]::Exists($resultPath)) "result.json is written"
if ([IO.File]::Exists($resultPath)) {
    $result = Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json
    Assert-True ($result.relaunches -eq 1 -and $result.stop -eq "exited" -and $result.preset_modified -eq $false -and $result.launcher_version -eq (Get-SandBarVersion)) "result.json: relaunches, stop, preset_modified, version"
    Assert-Equal 0 @($result.errors).Count "a clean run has no errors ($(@($result.errors) -join ' | '))"
    Assert-Equal "unchanged" $result.backup "result.json records the backup"
}
Assert-False ([IO.File]::Exists((Get-SandBarPaths $state.Folders).OwnLock)) "Complete-Run lets sandbar.lock go"
Assert-True ([IO.File]::ReadAllText([IO.Path]::Combine($state.Dir, "game.out")) -match "127\.0\.0\.1") "the relaunched process's output reaches the log"
Assert-True ([IO.File]::Exists([IO.Path]::Combine($state.Dir, "game.log"))) "run logs on: game.log is written"
Assert-True (@([IO.File]::ReadAllLines([IO.Path]::Combine($state.Dir, "mem.tsv"))).Count -ge 3) "mem.tsv keeps logging across the relaunch"
# No exit code here: .NET gives one only for a process it started, and ping was started by cmd.
Assert-True ($null -eq $state.Process) "the process is let go"

# ---------------------------------------------------------------- stop ends the whole tree

$ts = New-SandBarSettings
$ts.GuardOn = $false; $ts.KeepLogs = $true; $ts.Evidence = $false; $ts.LockFiles = [string[]]@($runLock)
$ts.Switches = @($ts.Switches) + (New-SwitchRow "VICTORY_EXTRA" "1")
$tree = New-RunState $ts (New-TestFolders $runRoot)
Start-RunProcess -State $tree -FilePath $env:ComSpec -Arguments "/c ping -n 60 127.0.0.1 >nul" -Environment ([ordered]@{})
$parentId = $tree.Process.Id
$child = $null
$limit = [System.Diagnostics.Stopwatch]::StartNew()
while ($null -eq $child -and $limit.Elapsed.TotalSeconds -lt 10) {
    $child = Get-CimInstance -ClassName Win32_Process -Filter "Name = 'PING.EXE' AND ParentProcessId = $parentId" | Select-Object -First 1
    if ($null -eq $child) { Start-Sleep -Milliseconds 100 }
}
Assert-True ($null -ne $child) "the stand-in game has a child process"
$clock = [System.Diagnostics.Stopwatch]::StartNew()
Stop-Run $tree "test stop"
Wait-RunEnd $tree 15
Assert-True ($tree.Completed -and $clock.Elapsed.TotalSeconds -lt 15) "stop ends the run quickly"
if ($null -ne $child) { Assert-True ($null -eq (Get-Process -Id $child.ProcessId -ErrorAction SilentlyContinue)) "stop also ends the child (taskkill /T)" }
$treeResult = Get-Content -LiteralPath ([IO.Path]::Combine($tree.Dir, "result.json")) -Raw | ConvertFrom-Json
Assert-True ($treeResult.stop -eq "test stop" -and $treeResult.preset_modified -eq $true) "result.json: stop reason and preset_modified"
Assert-NoThrow { Stop-Run $tree } "stop after the run ended does nothing"

# ---------------------------------------------------------------- memory guard

$gs = New-SandBarSettings
$gs.KeepLogs = $true; $gs.Evidence = $false; $gs.LockFiles = [string[]]@($runLock); $gs.GuardOn = $true; $gs.GuardGB = 1000000   # always under: the guard fires on the first update
$guard = New-RunState $gs (New-TestFolders $runRoot)
Start-RunProcess -State $guard -FilePath $env:ComSpec -Arguments "/c ping -n 60 127.0.0.1 >nul" -Environment ([ordered]@{})
[void](Update-Run $guard)
Assert-True ($guard.AvailableGB -gt 0 -and $guard.PeakPrivate -ge 0) "update reads memory"
Wait-RunEnd $guard 15
Assert-True ($guard.Completed -and $guard.StopReason -like "memory guard*") "the memory guard stops the game ($($guard.StopReason))"

# ---------------------------------------------------------------- complete never throws

$cr = New-SandBarSettings
$cr.KeepLogs = $true; $cr.Evidence = $false; $cr.GuardOn = $false; $cr.LockFiles = [string[]]@($runLock)
$broken = New-RunState $cr (New-TestFolders $runRoot)
Start-RunProcess -State $broken -FilePath $env:ComSpec -Arguments "/c exit 3" -Environment ([ordered]@{})
[void]$broken.Process.WaitForExit(10000)
$keepLogged = $broken.Logged
$broken.Logged = $null   # a broken step
Assert-NoThrow { [void](Complete-Run $broken) } "complete with a broken step does not throw"
$keepLogged.ErrFile.Dispose(); $keepLogged.OutFile.Dispose()
$brokenResult = Get-Content -LiteralPath ([IO.Path]::Combine($broken.Dir, "result.json")) -Raw | ConvertFrom-Json
Assert-True ($brokenResult.exit_code -eq 3 -and @($brokenResult.errors).Count -ge 1) "result.json is still written, with the exit code and the error"
Assert-NoThrow { [void](Complete-Run $broken) } "complete twice does nothing"

$gone = New-RunState $cr (New-TestFolders $runRoot)
Start-RunProcess -State $gone -FilePath $env:ComSpec -Arguments "/c exit 0" -Environment ([ordered]@{})
[void]$gone.Process.WaitForExit(10000)
Close-LoggedProcess $gone.Logged
[IO.Directory]::Delete($gone.Dir, $true)
Assert-NoThrow { [void](Complete-Run $gone) } "complete with the run folder gone does not throw"
Assert-True ($gone.Completed -and $gone.Errors.Count -ge 1 -and $null -eq $gone.Process) "the failure is recorded and the run still ends"

# ---------------------------------------------------------------- run logs off: nothing on disk

$offRoot = New-TempDir "off [o]"
$os = New-SandBarSettings   # KeepLogs off, as by default
$os.GuardOn = $false; $os.Evidence = $true; $os.ShotEvery = 1; $os.LockFiles = [string[]]@([IO.Path]::Combine($offRoot, "prtest\lock"))
$off = New-RunState $os (New-TestFolders $offRoot)
# About 300 KB on each of stdout and stderr, far more than a pipe buffer holds: if nothing read
# the pipes, cmd would block on a full one and never exit.
$pad = "0123456789abcdefghijklmnopqrstuvwxyz" * 2
Start-RunProcess -State $off -FilePath $env:ComSpec -Arguments "/c for /L %i in (1,1,3000) do @(echo out %i $pad & echo err %i $pad 1>&2)" -Environment ([ordered]@{ VICTORY_TEST = "1" })
Assert-True ($off.Started -and $off.Dir -eq "" -and $off.Name -match '^\d{8}-\d{6}-play$') "run logs off: the run starts with a name and no folder"
Assert-True ($null -eq $off.Evidence) "run logs off: no evidence thread, even with Record evidence on"
Wait-RunEnd $off 60
Assert-True $off.Completed "run logs off: the output is drained, so the game runs to its end"
Assert-Equal 0 ([int]$off.ExitCode) "run logs off: it ended by itself (exit 0)"
Assert-Equal "" $off.ResultPath "run logs off: no result.json"
Assert-Equal 0 @([IO.Directory]::GetFileSystemEntries($offRoot)).Count "run logs off: nothing is written in the work folder"
Assert-True ($null -eq $off.Process) "run logs off: the process is let go"

Assert-True ($null -eq (Get-RelaunchedProcess $PID "no-such-process.exe" ([datetime]::MinValue))) "no relaunched process gives null"
