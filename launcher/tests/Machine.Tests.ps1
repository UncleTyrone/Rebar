# tests/Machine.Tests.ps1: builds, hashing, containment rule matching, DPI values, title id,
# saves and the converted-save reset, folder opening, and the two helper scripts. Temp folders
# only; reads the firewall and the registry but never changes them.

# ---------------------------------------------------------------- builds

$root = New-TempDir "machine [b]"
$builds = [IO.Path]::Combine($root, "builds")
foreach ($name in "old", "new [x]", "no-exe") { [void][IO.Directory]::CreateDirectory([IO.Path]::Combine($builds, $name)) }
$oldExe = [IO.Path]::Combine($builds, "old\victory.exe")
$newExe = [IO.Path]::Combine($builds, "new [x]\victory.exe")
[IO.File]::WriteAllText($oldExe, "old build")
[IO.File]::WriteAllText($newExe, "new build")
[IO.File]::SetLastWriteTime($oldExe, (Get-Date).AddDays(-2))
[IO.File]::SetLastWriteTime($newExe, (Get-Date).AddDays(-1))
$freeDir = [IO.Path]::Combine($root, "target [d]\diag")
[void][IO.Directory]::CreateDirectory($freeDir)
$freeExe = [IO.Path]::Combine($freeDir, "victory.exe")
[IO.File]::WriteAllText($freeExe, "free build")

$list = @(Get-VictoryBuilds $builds)
Assert-Equal @("new [x]", "old") @($list | ForEach-Object { $_.Name }) "builds are found newest first, a folder without victory.exe is skipped"
Assert-Equal $newExe $list[0].Exe "a build path with [ ] is kept literally"
$withFree = @(Get-VictoryBuilds $builds $freeExe)
Assert-True ($withFree.Count -eq 3 -and $withFree[2].Exe -eq $freeExe -and -not $withFree[2].Listed) "a free Exe path outside builds is added"
Assert-Equal 2 @(Get-VictoryBuilds $builds $oldExe.ToUpperInvariant()).Count "a free Exe path that is a listed build is not added twice"
Assert-Equal 2 @(Get-VictoryBuilds $builds ([IO.Path]::Combine($root, "gone\victory.exe"))).Count "a missing free Exe path is not added"
Assert-Equal 0 @(Get-VictoryBuilds ([IO.Path]::Combine($root, "nowhere"))).Count "no builds folder lists none"
Assert-Equal "new [x]" (Get-DefaultBuild $withFree).Name "the default build is the newest listed one"
Assert-Equal $freeExe (Get-DefaultBuild @($withFree[2])).Exe "the free Exe is the default when it is the only one"
Assert-True ($null -eq (Get-DefaultBuild @())) "no builds gives no default"

$srcRepo = [IO.Path]::Combine($root, "wt-102-test")
foreach ($p in "target\diag", "target\release") { [void][IO.Directory]::CreateDirectory([IO.Path]::Combine($srcRepo, $p)) }
[IO.File]::WriteAllText([IO.Path]::Combine($srcRepo, "Cargo.toml"), "[workspace]`n")
$srcDiag = [IO.Path]::Combine($srcRepo, "target\diag\victory.exe")
$srcRel = [IO.Path]::Combine($srcRepo, "target\release\victory.exe")
[IO.File]::WriteAllText($srcDiag, "diag build")
[IO.File]::WriteAllText($srcRel, "rel build")
$withSrc = @(Get-VictoryBuilds $builds $srcDiag $srcRepo)
Assert-Equal 4 $withSrc.Count "SourceDir target\diag and target\release builds are discovered without duplicating ExtraExe"
Assert-True ((@($withSrc | Where-Object { $_.Exe -eq $srcDiag })).Count -eq 1 -and (@($withSrc | Where-Object { $_.Exe -eq $srcRel })).Count -eq 1) "both diag and release builds from SourceDir are listed"
Assert-Equal "wt-102-test (diag)" (@($withSrc | Where-Object { $_.Exe -eq $srcDiag })[0].Name) "SourceDir build carries repo name and profile"
Assert-Equal $srcRepo (Find-SourceDirFromExe $srcDiag) "Find-SourceDirFromExe infers repo root from target\diag\victory.exe"
Assert-Equal $srcRepo (Find-SourceDirFromExe $srcRel) "Find-SourceDirFromExe infers repo root from target\release\victory.exe"
Assert-Equal "" (Find-SourceDirFromExe $oldExe) "Find-SourceDirFromExe returns empty for non-target paths"

$nvBuildsDir = [IO.Path]::Combine($root, "nv-builds")
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($nvBuildsDir, "nv-drop"))
$nvDropExe = [IO.Path]::Combine($nvBuildsDir, "nv-drop\victory.exe")
[IO.File]::WriteAllText($nvDropExe, "nv build")
$nvRepo = [IO.Path]::Combine($root, "SandBar")
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($nvRepo, "target\release"))
[IO.File]::WriteAllText([IO.Path]::Combine($nvRepo, "Cargo.toml"), "[workspace]`n")
$nvTargetExe = [IO.Path]::Combine($nvRepo, "target\release\victory.exe")
[IO.File]::WriteAllText($nvTargetExe, "nv release build")
$nvFound = @(Get-VictoryBuilds $nvBuildsDir $nvTargetExe $nvRepo)
Assert-Equal 2 $nvFound.Count "Get-VictoryBuilds discovers victory.exe in builds\ and SourceDir\target\ without duplicates"
Assert-True ((@($nvFound | Where-Object { $_.Exe -eq $nvDropExe })).Count -eq 1 -and (@($nvFound | Where-Object { $_.Exe -eq $nvTargetExe })).Count -eq 1) "both builds\ and target\ victory.exe entries are returned"
Assert-Equal $nvRepo (Find-SourceDirFromExe $nvTargetExe) "Find-SourceDirFromExe infers repo root from target\release\victory.exe"

# ---------------------------------------------------------------- hashing

$abc = [IO.Path]::Combine($root, "abc [h].txt")
[IO.File]::WriteAllText($abc, "abc")
$abcSha = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
Assert-Equal $abcSha (Get-FileSha256 $abc) "SHA-256 of 'abc'"
$cache = [hashtable]::Synchronized(@{})
[void](Get-FileSha256 $abc $cache)
Assert-Equal 1 $cache.Count "the hash is cached"
$key = @($cache.Keys)[0]
Assert-True ($key -match '\|3\|\d+$') "the cache key holds the size and the time"
$cache[$key] = "from-cache"
Assert-Equal "from-cache" (Get-FileSha256 $abc $cache) "an unchanged file is not hashed again"
[IO.File]::WriteAllText($abc, "abcd")
Assert-Equal "88d4266fd4e6338d13b845fcf289579d209c897823b9217da3e161936f031589" (Get-FileSha256 $abc $cache) "a changed file is hashed again"
Assert-Throws { Get-FileSha256 ([IO.Path]::Combine($root, "missing.bin")) } "hashing a missing file throws"

$job = Start-FileHashJob @($oldExe, $newExe, ([IO.Path]::Combine($root, "missing.bin"))) $cache
$waited = [System.Diagnostics.Stopwatch]::StartNew()
while (-not $job.Handle.IsCompleted -and $waited.Elapsed.TotalSeconds -lt 30) { Start-Sleep -Milliseconds 50 }
Assert-True $job.Handle.IsCompleted "the background hash job finishes"
Stop-FileHashJob $job 5000
Assert-Equal (Get-FileSha256 $oldExe) $job.Results[$oldExe] "the background job hashes like the foreground"
Assert-Equal 3 $job.Results.Count "the job reports every file"
Assert-True ([string]$job.Results[([IO.Path]::Combine($root, "missing.bin"))] -like "error:*") "a missing file is an error result, not a crash"
Assert-True ($cache.Count -ge 3) "the job fills the shared cache"

# ---------------------------------------------------------------- containment

$exe = "C:\SandBar\builds\b1\victory.exe"
function New-FakeRule([string]$Name, [int]$Direction, [string]$App = $exe, [int]$Action = 0, [bool]$Enabled = $true, [int]$Profiles = 0x7FFFFFFF) {
    [pscustomobject]@{ Name = $Name; Direction = $Direction; ApplicationName = $App; Action = $Action; Enabled = $Enabled; Profiles = $Profiles }
}
$both = Get-ContainmentFromRules $exe @((New-FakeRule "sandbar-block b1 in" 1), (New-FakeRule "sandbar-block b1 out" 2))
Assert-True ($both.BlockIn -and $both.BlockOut) "sandbar-block rules count"
$oldRules = Get-ContainmentFromRules $exe @((New-FakeRule "cgbj-block b1 in" 1), (New-FakeRule "cgbj-block b1 out" 2 $exe.ToUpperInvariant()))
Assert-True ($oldRules.BlockIn -and $oldRules.BlockOut) "old cgbj-block rules still count, path case does not matter"
$mixed = Get-ContainmentFromRules $exe @((New-FakeRule "cgbj-block b1 in" 1), (New-FakeRule "sandbar-block b1 out" 2))
Assert-True ($mixed.BlockIn -and $mixed.BlockOut) "one old and one new rule together count"
$cases = [ordered]@{
    "another rule name"      = (New-FakeRule "my own rule" 2)
    "an allow rule"          = (New-FakeRule "sandbar-block b1 out" 2 -Action 1)
    "a disabled rule"        = (New-FakeRule "sandbar-block b1 out" 2 -Enabled $false)
    "a rule on another path" = (New-FakeRule "sandbar-block b1 out" 2 "C:\SandBar\builds\b1-diag\victory.exe")
    "a rule on one profile"  = (New-FakeRule "sandbar-block b1 out" 2 -Profiles 4)
}
foreach ($case in $cases.Keys) {
    $c = Get-ContainmentFromRules $exe @($cases[$case])
    Assert-False ($c.BlockIn -or $c.BlockOut) "$case does not count"
}
Assert-True ((Test-ContainmentRuleName "sandbar-block x in") -and (Test-ContainmentRuleName "cgbj-block x out") -and -not (Test-ContainmentRuleName "sandbar-blockx")) "rule names"
$state = Get-ContainmentState $oldExe
Assert-False $state.Contained "a temp build without rules is not contained (read-only firewall check)"
Assert-Equal @("outbound block rule", "inbound block rule") @(Get-ContainmentProblems $state) "what is missing is named"
Assert-Equal "" (Get-ContainmentError $state) "a containment check that ran has no error"
$failedState = & {
    function New-FirewallPolicy { throw "the firewall service is not running (test)" }
    Get-ContainmentState $oldExe
}
Assert-True ($null -ne $failedState -and -not $failedState.Contained -and (Get-ContainmentError $failedState) -eq "the firewall service is not running (test)") "a firewall that cannot be read gives a not-contained state with the reason, not an error"
Assert-Equal @("check failed: the firewall service is not running (test)") @(Get-ContainmentProblems $failedState) "and the reason is the problem named"
Assert-Equal "" (Get-ContainmentError ([pscustomobject]@{ Contained = $true })) "a state without Error has none"
Assert-Equal @("Windows Firewall is off for the current network") @(Get-ContainmentProblems ([pscustomobject]@{ BlockIn = $true; BlockOut = $true; FirewallOn = $false })) "a firewall that is off is named"

# ---------------------------------------------------------------- DPI values (no registry writes)

Assert-Equal "~ HIGHDPIAWARE" (Join-HighDpiValue "") "an empty layer value gets ~ HIGHDPIAWARE"
Assert-Equal "~ RUNASADMIN HIGHDPIAWARE" (Join-HighDpiValue "~ RUNASADMIN") "other layers are kept"
Assert-Equal "~ HIGHDPIAWARE" (Join-HighDpiValue "~ HIGHDPIAWARE") "an existing HIGHDPIAWARE is left alone"
Assert-False (Test-HighDpiValue "~ NOHIGHDPIAWARE") "a longer layer name is not HIGHDPIAWARE"
Assert-False (Test-DpiOverride $oldExe) "a temp build has no DPI override (registry read only)"

# ---------------------------------------------------------------- title id and saves

$game = New-TempDir "game [g]"
$config = [IO.Path]::Combine($game, "MicrosoftGame.config")
Assert-Equal "" (Get-TitleId $game) "no MicrosoftGame.config gives no title id"
foreach ($case in @(
        @('<?xml version="1.0"?><Game configVersion="1"><TitleId>1234ABCD</TitleId></Game>', "1234ABCD"),
        @('<Game xmlns="http://schemas.example/game"><Identity /><TitleId>0x00c0ffee</TitleId></Game>', "00C0FFEE"),
        @('<Game><TitleId>not hex</TitleId></Game>', ""),
        @('<Game><Other>1</Other></Game>', ""),
        @('<Game><TitleId>', ""))) {
    [IO.File]::WriteAllText($config, $case[0])
    Assert-Equal $case[1] (Get-TitleId $game) "title id from: $($case[0])"
}
$data = [IO.Path]::Combine($root, "data [d]")
Assert-Equal ([IO.Path]::Combine($data, "1234ABCD\saves")) (Get-SavesDir $data "1234ABCD") "saves are <DataDir>\<TITLEID>\saves"
Assert-Equal "" (Get-SavesDir $data "") "no title id, no saves folder"
$target = Get-ConvertedSaveTarget $data "1234ABCD"
Assert-Equal ([IO.Path]::Combine($data, "1234ABCD\saves\0009000000000001\00000000-0000-0000-0000-00001234abcd")) $target "the converted save container is derived from the title id"

$source = [IO.Path]::Combine($root, "cgbj-save")
$aside = [IO.Path]::Combine($root, "save-aside")
Assert-Throws { Reset-ConvertedSave $source $target $aside } "no converted save throws"
Assert-False ([IO.Directory]::Exists($target)) "a failed reset creates nothing"
Assert-Throws { Reset-ConvertedSave $source "" $aside } "no title id throws"
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($source, "SARC_A"))
[IO.File]::WriteAllText([IO.Path]::Combine($source, "SARC_A\data.bin"), "pristine")
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($target, "SARC_A"))
[IO.File]::WriteAllText([IO.Path]::Combine($target, "SARC_A\data.bin"), "played")
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($target, "OTHER"))
$lines = @(Reset-ConvertedSave $source $target $aside)
Assert-Equal "pristine" ([IO.File]::ReadAllText([IO.Path]::Combine($target, "SARC_A\data.bin"))) "the pristine save is put in place"
$moved = @([IO.Directory]::GetDirectories($aside))
Assert-True ($moved.Count -eq 1 -and [IO.File]::ReadAllText([IO.Path]::Combine($moved[0], "SARC_A\data.bin")) -eq "played") "the played save is moved aside"
Assert-True ([IO.Directory]::Exists([IO.Path]::Combine($target, "OTHER"))) "non-SARC folders are left alone"
Assert-True ($lines -contains "moved aside: SARC_A" -and ($lines -join " ") -match "in place: .*SARC_A") "the reset says what it did"

# ---------------------------------------------------------------- folders

Assert-Equal '"C:\SandBar\runs"' (Get-ExplorerArgument "C:\SandBar\runs\") "explorer gets one quoted argument without a trailing backslash"
Assert-Equal '"D:\."' (Get-ExplorerArgument "D:\") "a drive root keeps its quote unescaped"
Assert-Equal '"C:\a b [c]"' (Get-ExplorerArgument "C:\a b [c]") "spaces and brackets stay inside the quotes"
$missingDir = [IO.Path]::Combine($root, "not here")
Assert-Throws { Open-Folder -Path $missingDir } "opening a missing folder throws"
Open-Folder -Path $missingDir -Create -WhatIf
Assert-False ([IO.Directory]::Exists($missingDir)) "-WhatIf creates and opens nothing"

# ---------------------------------------------------------------- scripts

foreach ($file in @(Get-ChildItem -LiteralPath $SandBarAppRoot -Recurse -Filter "*.ps1" -File)) {
    $tokens = $null; $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
    Assert-Equal 0 @($errors).Count "$($file.Name) parses ($(@($errors | ForEach-Object { $_.Message }) -join '; '))"
}
foreach ($gone in "Launch-VIctory.ps1", "Install-Launcher.ps1", "Set-CodecContainment.ps1") {
    Assert-False ([IO.File]::Exists([IO.Path]::Combine($SandBarAppRoot, $gone))) "$gone is gone"
}
# Refuses before it touches anything: without admin it stops at the admin check, with admin at
# the relative path. Either way no rule is made.
$contain = [IO.Path]::Combine($SandBarAppRoot, "Set-SandBarContainment.ps1")
$psExe = [IO.Path]::Combine($PSHOME, "powershell.exe")
# Continue here: under Stop, PowerShell 5.1 turns the child's stderr into a terminating error.
$refusal = & {
    $ErrorActionPreference = "Continue"
    $text = & $psExe -NoProfile -ExecutionPolicy Bypass -File $contain -Exe "builds\x\victory.exe" 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Text = $text }
}
Assert-True ($refusal.Code -ne 0 -and $refusal.Text -match "administrator|absolute") "Set-SandBarContainment.ps1 refuses a relative path or a normal user (exit $($refusal.Code))"
$install = [IO.File]::ReadAllText([IO.Path]::Combine($SandBarAppRoot, "Install-SandBar.ps1"))
Assert-True ($install -match 'SandBar Launcher\.lnk' -and $install -match 'SandBar\.ps1' -and $install -match '-WindowStyle Hidden') "the shortcut is 'SandBar Launcher' to SandBar.ps1 with a hidden console"

# ---------------------------------------------------------------- Direct3D 12

$d3d = Test-Direct3D12
Assert-True ($null -ne $d3d) "Test-Direct3D12 returns a result object"
foreach ($prop in "IsWindows", "HasDll", "Enabled", "HResult", "Detail") {
    Assert-True ($null -ne $d3d.PSObject.Properties[$prop]) "Test-Direct3D12 result has $prop"
}
Assert-True ([bool]$d3d.IsWindows) "Test-Direct3D12 detects Windows host"
Assert-True ([string]$d3d.Detail -ne "") "Test-Direct3D12 provides a non-empty Detail"
if ([IO.File]::Exists([IO.Path]::Combine([Environment]::SystemDirectory, "d3d12.dll"))) {
    Assert-True ([bool]$d3d.HasDll) "Test-Direct3D12 detects d3d12.dll in System32"
}
if ($d3d.Enabled) {
    Assert-True ($d3d.HResult -ge 0 -and $d3d.Detail.Contains("Direct3D 12")) "enabled D3D12 reports non-negative HRESULT and feature level detail"
}
$noDllDir = [IO.Path]::Combine($root, "empty-sys32")
[void][IO.Directory]::CreateDirectory($noDllDir)
$d3dMissing = Test-Direct3D12 -SystemDir $noDllDir
Assert-True ($d3dMissing.IsWindows -and -not $d3dMissing.HasDll -and -not $d3dMissing.Enabled -and $d3dMissing.Detail.Contains("d3d12.dll")) "missing d3d12.dll reports disabled with clear reason"
