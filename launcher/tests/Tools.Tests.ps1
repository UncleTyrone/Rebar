# tests/Tools.Tests.ps1: compile prerequisites and command lines, Use this build naming, the
# preload command line, checks and marker. Never starts cargo or victory.exe: the console tests run
# a small fake exe compiled into a temp folder. Temp folders only; reads the firewall but never
# changes it, and never writes the registry.

# ---------------------------------------------------------------- cmd-safe paths

Assert-True (Test-CmdSafePath "C:\SandBar\builds\a [b] & c\victory.exe") "[ ] & and spaces are fine inside quotes"
Assert-False (Test-CmdSafePath "C:\100%\victory.exe") "a % is refused"
Assert-False (Test-CmdSafePath "") "an empty path is refused"

# ---------------------------------------------------------------- compile command

Assert-Equal @("diag", "release") @(Get-CompileProfiles) "the profiles, diag first"
Assert-Equal "build --locked --profile diag -p victory --features diagnostics" (Get-CompileArguments "diag") "diag arguments"
Assert-Equal "build --locked --release -p victory" (Get-CompileArguments "release") "release arguments"
Assert-Equal (Get-CompileArguments "diag") (Get-CompileArguments) "diag is the default"
Assert-Throws { Get-CompileArguments "debug" } "an unknown profile throws"
Assert-Throws { Get-CompileArguments "Release" } "profile names are exact"
Assert-Equal "C:\src\sandbar\target\diag\victory.exe" (Get-CompileOutput "C:\src\sandbar" "diag") "diag output"
Assert-Equal "C:\src\sandbar\target\release\victory.exe" (Get-CompileOutput "C:\src\sandbar" "release") "release output"
$line = Get-CompileCommandLine "C:\tools\rust [x]\cargo.exe" "release"
Assert-True ($line.Contains('& "C:\tools\rust [x]\cargo.exe" build --locked --release -p victory &')) "the compile command quotes cargo and carries the release arguments"
Assert-True ((Get-CompileCommandLine "C:\c\cargo.exe" "diag").Contains('"C:\c\cargo.exe" build --locked --profile diag -p victory --features diagnostics')) "the compile command carries the diag arguments"

# ---------------------------------------------------------------- compile prerequisites (fake folders)

$fake = New-TempDir "tools [p]"
$userProfile = [IO.Path]::Combine($fake, "profile")
$cargoBin = [IO.Path]::Combine($userProfile, ".cargo\bin")
[void][IO.Directory]::CreateDirectory($cargoBin)
$cargo = [IO.Path]::Combine($cargoBin, "cargo.exe")
[IO.File]::WriteAllText($cargo, "")
$pf86 = [IO.Path]::Combine($fake, "pf86")
$installer = [IO.Path]::Combine($pf86, "Microsoft Visual Studio\Installer")
[void][IO.Directory]::CreateDirectory($installer)
$vswhere = [IO.Path]::Combine($installer, "vswhere.exe")
[IO.File]::WriteAllText($vswhere, "")
$vsInstall = [IO.Path]::Combine($fake, "vs [b]")
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($vsInstall, "VC\Tools\MSVC\14.44.35207"))
$src = [IO.Path]::Combine($fake, "sandbar")
[void][IO.Directory]::CreateDirectory($src)
foreach ($f in "Cargo.toml", "rust-toolchain.toml") { [IO.File]::WriteAllText([IO.Path]::Combine($src, $f), "") }
$emptyPath = [IO.Path]::Combine($fake, "empty-path")
[void][IO.Directory]::CreateDirectory($emptyPath)
$queried = New-Object System.Collections.Generic.List[string]
$msvcFound = { param([string]$Vswhere) $queried.Add($Vswhere); $vsInstall }
$msvcNone = { param([string]$Vswhere) "" }

$ok = @(Get-CompileMissing -SourceDir $src -UserProfile $userProfile -PathVar $emptyPath -ProgramFilesX86 $pf86 -MsvcQuery $msvcFound)
Assert-Equal 0 $ok.Count "nothing is missing when every prerequisite is there"
Assert-Equal $vswhere $queried[0] "vswhere is found in the installer folder and asked"
Assert-Equal $cargo (Find-Cargo $userProfile $emptyPath) "cargo is found in .cargo\bin"
$pathOnly = [IO.Path]::Combine($fake, "on path")
[void][IO.Directory]::CreateDirectory($pathOnly)
[IO.File]::WriteAllText([IO.Path]::Combine($pathOnly, "cargo.exe"), "")
Assert-Equal ([IO.Path]::Combine($pathOnly, "cargo.exe")) (Find-Cargo ([IO.Path]::Combine($fake, "nobody")) "$emptyPath;`"$pathOnly`";;") "cargo is found on PATH (quoted and empty entries are fine)"
Assert-Equal "" (Find-Cargo ([IO.Path]::Combine($fake, "nobody")) $emptyPath) "no cargo anywhere gives empty"
Assert-Equal ([IO.Path]::Combine($pathOnly, "cargo.exe")) (Find-Cargo "" "bad<>|path;$pathOnly") "a PATH entry with bad characters is skipped"

$noCargo = @(Get-CompileMissing -SourceDir $src -UserProfile ([IO.Path]::Combine($fake, "nobody")) -PathVar $emptyPath -ProgramFilesX86 $pf86 -MsvcQuery $msvcFound)
Assert-True ($noCargo.Count -eq 1 -and $noCargo[0] -like "cargo:*") "a missing cargo is named"
$noVs = @(Get-CompileMissing -SourceDir $src -UserProfile $userProfile -PathVar $emptyPath -ProgramFilesX86 ([IO.Path]::Combine($fake, "nopf")) -MsvcQuery $msvcFound)
Assert-True ($noVs.Count -eq 1 -and $noVs[0] -like "vswhere.exe:*") "a missing vswhere is named"
$noMsvc = @(Get-CompileMissing -SourceDir $src -UserProfile $userProfile -PathVar $emptyPath -ProgramFilesX86 $pf86 -MsvcQuery $msvcNone)
Assert-True ($noMsvc.Count -eq 1 -and $noMsvc[0] -like "MSVC C++ build tools:*") "an install without the C++ tools is named"
$bareVs = [IO.Path]::Combine($fake, "vs-bare")
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($bareVs, "VC\Tools\MSVC"))
Assert-False (Test-MsvcTools $bareVs) "an MSVC folder without a toolset version does not count"
Assert-True (Test-MsvcTools $vsInstall) "an MSVC folder with a toolset version counts"
$noToolchain = [IO.Path]::Combine($fake, "half")
[void][IO.Directory]::CreateDirectory($noToolchain)
[IO.File]::WriteAllText([IO.Path]::Combine($noToolchain, "Cargo.toml"), "")
$half = @(Get-CompileMissing -SourceDir $noToolchain -UserProfile $userProfile -PathVar $emptyPath -ProgramFilesX86 $pf86 -MsvcQuery $msvcFound)
Assert-True ($half.Count -eq 1 -and $half[0] -like "rust-toolchain.toml in *") "a source folder without rust-toolchain.toml is named"
$unset = @(Get-CompileMissing -SourceDir "" -UserProfile ([IO.Path]::Combine($fake, "nobody")) -PathVar $emptyPath -ProgramFilesX86 ([IO.Path]::Combine($fake, "nopf")) -MsvcQuery $msvcFound)
Assert-Equal 3 $unset.Count "an unset source folder, no cargo and no vswhere are all named"
Assert-True ($unset[0] -like "Source folder: not set*") "an unset source folder is named first"
$gone = @(Get-CompileMissing -SourceDir ([IO.Path]::Combine($fake, "gone")) -UserProfile $userProfile -PathVar $emptyPath -ProgramFilesX86 $pf86 -MsvcQuery $msvcFound)
Assert-True ($gone.Count -eq 1 -and $gone[0] -like "*does not exist.") "a missing source folder is named"
Assert-NoThrow { [void](Get-CompileMissing -SourceDir $src) } "the real lookups on this PC (read-only) do not throw"
$noStart = Start-Compile ([ordered]@{ SourceDir = "" }) "diag"
Assert-True ($noStart.Problems.Count -gt 0 -and $null -eq $noStart.Process) "Start-Compile without a source folder starts nothing"

# ---------------------------------------------------------------- git short hash and build names

$sha1 = "0123456789abcdef0123456789abcdef01234567"
$sha2 = "fedcba9876543210fedcba9876543210fedcba98"
$repo = [IO.Path]::Combine($fake, "clone [c]")
$gitDir = [IO.Path]::Combine($repo, ".git")
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($gitDir, "refs\heads\feature"))
[IO.File]::WriteAllText([IO.Path]::Combine($gitDir, "HEAD"), "ref: refs/heads/main`n")
[IO.File]::WriteAllText([IO.Path]::Combine($gitDir, "refs\heads\main"), "$sha1`n")
Assert-Equal "0123456" (Get-GitShortHash $repo) "HEAD through a loose ref"
[IO.File]::Delete([IO.Path]::Combine($gitDir, "refs\heads\main"))
[IO.File]::WriteAllText([IO.Path]::Combine($gitDir, "packed-refs"), "# pack-refs with: peeled fully-peeled sorted`n$sha2 refs/heads/main`n^$sha1`n")
Assert-Equal "fedcba9" (Get-GitShortHash $repo) "HEAD through packed-refs"
[IO.File]::WriteAllText([IO.Path]::Combine($gitDir, "HEAD"), "$($sha1.ToUpperInvariant())`n")
Assert-Equal "0123456" (Get-GitShortHash $repo) "a detached HEAD, lower-cased"
[IO.File]::WriteAllText([IO.Path]::Combine($gitDir, "HEAD"), "ref: refs/heads/nowhere`n")
Assert-Equal "" (Get-GitShortHash $repo) "a ref that is not there gives empty"
$wt = [IO.Path]::Combine($fake, "worktree")
$wtGit = [IO.Path]::Combine($gitDir, "worktrees\wt")
[void][IO.Directory]::CreateDirectory($wt)
[void][IO.Directory]::CreateDirectory($wtGit)
[IO.File]::WriteAllText([IO.Path]::Combine($wt, ".git"), "gitdir: $wtGit`n")
[IO.File]::WriteAllText([IO.Path]::Combine($wtGit, "HEAD"), "ref: refs/heads/main`n")
[IO.File]::WriteAllText([IO.Path]::Combine($wtGit, "commondir"), "../..`n")
Assert-Equal "fedcba9" (Get-GitShortHash $wt) "a worktree's .git file and commondir are followed"
Assert-Equal "" (Get-GitShortHash ([IO.Path]::Combine($fake, "not-a-clone"))) "no .git gives empty"

$when = New-Object DateTime 2026, 11, 28, 9, 5, 0
[IO.File]::WriteAllText([IO.Path]::Combine($gitDir, "HEAD"), "ref: refs/heads/main`n")
Assert-Equal "clone [c]-fedcba9-diag" (Get-CompiledBuildName $repo "diag" $when) "build name: source folder, short hash and profile"
$plain = [IO.Path]::Combine($fake, "plain src")
[void][IO.Directory]::CreateDirectory($plain)
Assert-Equal "plain src-20261128-0905-release" (Get-CompiledBuildName "$plain\" "release" $when) "build name falls back to the time without a clone"

$buildsDir = [IO.Path]::Combine($fake, "builds [w]")
Assert-Throws { Import-CompiledBuild $repo "diag" $buildsDir $when } "importing before cargo made the exe throws"
$targetDir = [IO.Path]::Combine($repo, "target\diag")
[void][IO.Directory]::CreateDirectory($targetDir)
[IO.File]::WriteAllText([IO.Path]::Combine($targetDir, "victory.exe"), "build one")
$first = Import-CompiledBuild $repo "diag" $buildsDir $when
Assert-Equal "clone [c]-fedcba9-diag" $first.Name "the imported build is named after the clone, its commit and the profile"
Assert-Equal ([IO.Path]::Combine($buildsDir, "clone [c]-fedcba9-diag\victory.exe")) $first.Exe "the exe is copied into builds\<name>\victory.exe"
Assert-Equal "build one" ([IO.File]::ReadAllText($first.Exe)) "the copy holds the compiled exe"
Assert-False $first.Reused "a new build is not a reuse"
$again = Import-CompiledBuild $repo "diag" $buildsDir $when
Assert-True ($again.Reused -and $again.Exe -eq $first.Exe) "importing the same exe again reuses its folder"
[IO.File]::WriteAllText([IO.Path]::Combine($targetDir, "victory.exe"), "build two")
$second = Import-CompiledBuild $repo "diag" $buildsDir $when
Assert-Equal "clone [c]-fedcba9-diag" $second.Name "a different exe overwrites the same build folder"
Assert-Equal "build two" ([IO.File]::ReadAllText($second.Exe)) "the folder holds the new exe"
Assert-False $second.Reused "an overwritten build is not a reuse"
Assert-Equal "clone [c]-fedcba9-diag" (@(Get-VictoryBuilds $buildsDir) | Where-Object { $_.Exe -eq $second.Exe }).Name "the imported build is listed by Get-VictoryBuilds"
Assert-False (Get-ContainmentState $second.Exe).Contained "a freshly imported build is not blocked yet (read-only firewall check)"

$nvSrc = [IO.Path]::Combine($fake, "nv-clone")
$nvTarget = [IO.Path]::Combine($nvSrc, "target\release")
[void][IO.Directory]::CreateDirectory($nvTarget)
$nvOut = [IO.Path]::Combine($nvTarget, "victory.exe")
[IO.File]::WriteAllText($nvOut, "nv release binary")
Assert-Equal $nvOut (Get-CompileOutput $nvSrc "release") "Get-CompileOutput finds victory.exe when built"
$nvImported = Import-CompiledBuild $nvSrc "release" $buildsDir $when
Assert-Equal "victory.exe" ([IO.Path]::GetFileName($nvImported.Exe)) "Import-CompiledBuild preserves victory.exe filename"

# ---------------------------------------------------------------- preload marker

$cache = [IO.Path]::Combine($fake, "cache [k]")
[void][IO.Directory]::CreateDirectory($cache)
$folders = [ordered]@{ Root = $fake; GameDir = [IO.Path]::Combine($fake, "Game Files [g] & x"); SourceDir = ""; FidelityFxDir = ""; DataDir = [IO.Path]::Combine($fake, "data"); CacheDir = $cache }
$markerPath = Get-PreloadMarkerPath $folders
Assert-Equal ([IO.Path]::Combine($cache, "sandbar-preload.json")) $markerPath "the marker sits in the cache folder"
Assert-Equal @("shaders", "warm") @(Get-PreloadSteps) "the preload steps, in order"
$shaA = "a" * 64; $shaB = "b" * 64
Assert-Equal 0 (Read-PreloadMarker $markerPath).Count "a missing marker is empty"
Assert-False (Get-PreloadDone (Read-PreloadMarker $markerPath) $shaA).Done "nothing is done without a marker"
Write-PreloadStep $markerPath "shaders" $shaA
$m = Read-PreloadMarker $markerPath
Assert-Equal $shaA $m["shaders"].Sha256 "the shaders step is recorded with the build's SHA-256"
Assert-True ($m["shaders"].At -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d$') "the step's time is recorded"
$half = Get-PreloadDone $m $shaA
Assert-True ($half.Shaders -and -not $half.Warm -and -not $half.Done) "one step is not done for the build"
Write-PreloadStep $markerPath "warm" $shaA.ToUpperInvariant()
$m = Read-PreloadMarker $markerPath
Assert-True (Get-PreloadDone $m $shaA).Done "both steps make it done for this build"
Assert-True (Get-PreloadDone $m $shaA.ToUpperInvariant()).Done "SHA-256 case does not matter"
Assert-False (Get-PreloadDone $m $shaB).Shaders "another build is not done"
Write-PreloadStep $markerPath "shaders" $shaB
$m = Read-PreloadMarker $markerPath
Assert-True ($m["shaders"].Sha256 -eq $shaB -and $m["warm"].Sha256 -eq $shaA) "writing one step keeps the other"
$json = [IO.File]::ReadAllText($markerPath) | ConvertFrom-Json
Assert-Equal $shaB $json.shaders.sha256 "the marker file holds shaders.sha256"
Assert-Throws { Write-PreloadStep $markerPath "compile" $shaA } "an unknown step throws"
[IO.File]::WriteAllText($markerPath, "{ not json")
Assert-Equal 0 (Read-PreloadMarker $markerPath).Count "a broken marker reads as empty"
[IO.File]::WriteAllText($markerPath, '{ "shaders": { "sha256": "short" }, "warm": 5 }')
Assert-Equal 0 (Read-PreloadMarker $markerPath).Count "bad entries are ignored"
[IO.File]::WriteAllText($markerPath, '[1, 2]')
Assert-Equal 0 (Read-PreloadMarker $markerPath).Count "a marker that is not an object reads as empty"
[IO.File]::Delete($markerPath)

# ---------------------------------------------------------------- preload command and checks

$exeDir = [IO.Path]::Combine($fake, "pre [p] & q")
[void][IO.Directory]::CreateDirectory($exeDir)
$status = Get-PreloadStatusPath $folders
$pre = Get-PreloadCommandLine "C:\b [1]\victory.exe" "D:\Game Files\" "C:\c\sandbar-preload.status"
Assert-True ($pre.Contains('("C:\b [1]\victory.exe" shaders "D:\Game Files" && echo shaders>>"C:\c\sandbar-preload.status" && "C:\b [1]\victory.exe" warm --used && echo warm>>"C:\c\sandbar-preload.status")')) "preload runs shaders <GameDir>, then warm --used only when shaders succeeded"
Assert-True ((Get-PreloadCommandLine "C:\v.exe" "D:\" "C:\s").Contains('shaders "D:\."')) "a drive root game folder does not end in a backslash before the quote"

$gameExe = [IO.Path]::Combine($folders.GameDir, (Get-GameExeName))
[void][IO.Directory]::CreateDirectory($folders.GameDir)
$buildExe = [IO.Path]::Combine($exeDir, "victory.exe")
[IO.File]::WriteAllText($buildExe, "not run")
$settings = New-SandBarSettings
$settings.Exe = $buildExe
$settings.LockFiles = [string[]]@()   # never the real PR tester lock in a test
$contained = [pscustomobject]@{ BlockIn = $true; BlockOut = $true; FirewallOn = $true; Contained = $true; Dpi = $true }
$open = [pscustomobject]@{ BlockIn = $true; BlockOut = $false; FirewallOn = $true; Contained = $false; Dpi = $true }
$noGame = @(Get-PreloadProblems $settings $folders $contained)
Assert-True ($noGame.Count -eq 1 -and $noGame[0] -like "The game is missing*") "a missing game is named"
[IO.File]::WriteAllText($gameExe, "")
Assert-Equal 0 @(Get-PreloadProblems $settings $folders $contained).Count "a contained build with the game present may preload"
$notBlocked = @(Get-PreloadProblems $settings $folders $open)
Assert-True ($notBlocked.Count -eq 1 -and $notBlocked[0] -like "Not preloading*outbound block rule*") "a build without its block rules is refused, naming what is missing"
Assert-True (@(Get-PreloadProblems $settings $folders $null)[0] -like "Not preloading*not checked*") "an unchecked build is refused"
Assert-True (@(Get-PreloadProblems $settings $folders $contained $true)[0] -like "A victory.exe is already running*") "a running game is refused"
$held = @([pscustomobject]@{ Path = "Q:\prtest\lock"; Holder = "amd-pr-test PR 57"; Mine = $false; Kind = "" })
$busyPre = @(Get-PreloadProblems $settings $folders $contained $false $held)
Assert-True ($busyPre.Count -eq 1 -and $busyPre[0] -eq "The PC is busy: Q:\prtest\lock is held by 'amd-pr-test PR 57'. Wait for that job to end, then preload again.") "a held machine lock refuses the preload, naming it"
$noExe = New-SandBarSettings
Assert-True (@(Get-PreloadProblems $noExe $folders $contained)[0] -like "Pick a build*") "no build selected is refused"
$pct = [ordered]@{ GameDir = $folders.GameDir; CacheDir = "C:\100%cache" }
Assert-True (@(Get-PreloadProblems $settings $pct $contained | Where-Object { $_ -like "*% in it*" }).Count -eq 1) "a % in a path is refused"
$realStart = Start-Preload $settings $folders
Assert-True ($realStart.Problems.Count -gt 0 -and $null -eq $realStart.Process -and $realStart.Problems[0] -like "Not preloading*") "Start-Preload refuses an uncontained build and starts nothing"
Assert-False ([IO.File]::Exists($markerPath)) "a refused preload writes no marker"
$ownLock = (Get-SandBarPaths $folders).OwnLock
Assert-False ([IO.File]::Exists($ownLock)) "a refused preload takes no sandbar.lock"
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($ownLock))
$otherWindow = Start-Process -FilePath $env:ComSpec -ArgumentList "/c ping -n 60 127.0.0.1 >nul" -WindowStyle Hidden -PassThru
try {
    [IO.File]::WriteAllText($ownLock, (New-OwnLockLine "run" -ProcessId $otherWindow.Id))   # a run in another SandBar window
    $busyStart = Start-Preload $settings $folders
    Assert-True ((@($busyStart.Problems) -join " ") -match "sandbar\.lock is held by 'sandbar $($otherWindow.Id) run" -and $null -eq $busyStart.Process) "Start-Preload refuses while sandbar.lock is held"
} finally {
    if (-not $otherWindow.HasExited) { $otherWindow.Kill() }
    $otherWindow.Dispose()
}
[IO.File]::WriteAllText($ownLock, (New-OwnLockLine "run"))   # this window's own run
$ownStart = Start-Preload $settings $folders
Assert-True ((@($ownStart.Problems) -join " ") -match "This window is already running the game" -and $null -eq $ownStart.Process) "Start-Preload refuses during our own run without calling it another job"
[IO.File]::Delete($ownLock)
$lockState = @{ Process = $null; Sha256 = $shaA; MarkerPath = $markerPath; StatusPath = (Get-PreloadStatusPath $folders); Done = $null; LockPath = $ownLock; LockLine = (Enter-OwnLock $ownLock "preload") }
[void](Update-Preload $lockState)
Assert-True (-not [IO.File]::Exists($ownLock) -and $lockState.LockLine -eq "") "once the preload console has closed, sandbar.lock is let go"

# ---------------------------------------------------------------- the visible console, with a fake exe

# A stand-in for victory.exe: records its arguments and two variables, and fails the step named
# in FAKE_FAIL. It is not called victory.exe, so nothing mistakes it for the game.
# Add-Type takes -OutputAssembly as a wildcard path, so it is built in a plain folder and moved.
$fakeExe = [IO.Path]::Combine($exeDir, "fake-victory.exe")
$plainExe = [IO.Path]::Combine((New-TempDir "fakeexe"), "fake-victory.exe")
Add-Type -OutputType ConsoleApplication -OutputAssembly $plainExe -TypeDefinition @"
using System;
using System.IO;
public static class FakeVictory {
    public static int Main(string[] args) {
        string log = Path.Combine(Path.GetDirectoryName(System.Reflection.Assembly.GetExecutingAssembly().Location), "calls.txt");
        File.AppendAllText(log, string.Join("|", args) + "|cache=" + Environment.GetEnvironmentVariable("VICTORY_CACHE_DIR") +
            "|inherited=" + Environment.GetEnvironmentVariable("VICTORY_INHERITED") + "|cwd=" + Environment.CurrentDirectory + "\r\n");
        return args.Length > 0 && args[0] == Environment.GetEnvironmentVariable("FAKE_FAIL") ? 3 : 0;
    }
}
"@
[IO.File]::Move($plainExe, $fakeExe)
$calls = [IO.Path]::Combine($exeDir, "calls.txt")

function Invoke-FakePreload([string]$FailStep) {
    # Runs the real preload command line with the fake exe in a console (closed at the end with
    # "exit") and returns Update-Preload's answer.
    if ([IO.File]::Exists($calls)) { [IO.File]::Delete($calls) }
    if ([IO.File]::Exists($status)) { [IO.File]::Delete($status) }
    $envs = Get-GameEnvironment $settings $folders
    $envs["FAKE_FAIL"] = $FailStep
    $command = (Get-PreloadCommandLine $fakeExe $folders.GameDir $status) + " & exit"
    $p = Start-SandBarConsole $exeDir $command $envs
    $state = @{ Process = $p; Sha256 = $shaA; MarkerPath = $markerPath; StatusPath = $status; Done = $null }
    if (-not $p.WaitForExit(30000)) { $p.Kill() }
    Update-Preload $state
}

$env:VICTORY_INHERITED = "from the launcher"
try {
    $done = Invoke-FakePreload "none"
    $lines = @([IO.File]::ReadAllLines($calls))
    Assert-Equal 2 $lines.Count "both steps ran"
    Assert-Equal "shaders|$($folders.GameDir)|cache=$cache|inherited=|cwd=$exeDir" $lines[0] "shaders gets the game folder as one argument, the run's cache folder, no inherited VICTORY_*, and runs in the exe's folder"
    Assert-True ($lines[1] -like "warm|--used|cache=*") "then warm --used"
    Assert-True ($done.Done.Done -and -not $done.Running) "both steps are recorded in the marker for the build"
    Assert-Equal "from the launcher" $env:VICTORY_INHERITED "the launcher's own VICTORY_* variables are put back"
    Assert-True ($null -eq $env:FAKE_FAIL -and $null -eq $env:VICTORY_CACHE_DIR) "variables set only for the child are removed again"

    [IO.File]::Delete($markerPath)
    $failed = Invoke-FakePreload "shaders"
    Assert-Equal 1 @([IO.File]::ReadAllLines($calls)).Count "a failed shaders step stops before warm"
    Assert-False ($failed.Done.Shaders -or $failed.Done.Warm) "a failed step is not recorded"
    $warmFail = Invoke-FakePreload "warm"
    Assert-True ($warmFail.Done.Shaders -and -not $warmFail.Done.Warm) "a failed warm step keeps shaders recorded"
} finally {
    Remove-Item -LiteralPath Env:VICTORY_INHERITED -ErrorAction SilentlyContinue
}

# ---------------------------------------------------------------- background warm-up helpers

Assert-Equal 'shaders "D:\Game Files"' (Get-WarmupStepArguments "shaders" "D:\Game Files\") "shaders step trims trailing backslash"
Assert-Equal 'shaders "D:\."' (Get-WarmupStepArguments "shaders" "D:\") "shaders step escapes drive root"
Assert-Equal "warm --used" (Get-WarmupStepArguments "warm" "D:\Game Files") "warm step passes --used"
Assert-Throws { Get-WarmupStepArguments "bad" "D:\Game Files" } "unknown warm-up step throws"

$pShaders = Get-WarmupProgressFromLine "3000 shaders in the cache, 12 s"
Assert-True ($null -ne $pShaders -and $pShaders.Kind -eq "shaders" -and $pShaders.Done -eq 3000 -and $pShaders.Total -eq 0) "parses shaders progress line"
$pInit = Get-WarmupProgressFromLine "420 pipelines known, 10 made before (abc123), 0 bad; 410 to make, 8 processes"
Assert-True ($null -ne $pInit -and $pInit.Kind -eq "pipelines-init" -and $pInit.Total -eq 410) "parses warm header total"
$pWarm = Get-WarmupProgressFromLine "$([char]27)[32m200 of 410, 5 s$([char]27)[0m"
Assert-True ($null -ne $pWarm -and $pWarm.Kind -eq "pipelines" -and $pWarm.Done -eq 200 -and $pWarm.Total -eq 410) "parses warm count/total line and strips ANSI"
Assert-True ($null -eq (Get-WarmupProgressFromLine "   ")) "blank warm-up line gives null"
