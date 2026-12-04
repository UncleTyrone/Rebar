# tests/Core.Tests.ps1: folders, settings, presets, the switch grid and the game environment.
# Works on temp files only.

$folders = [ordered]@{ Root = "Q:\wl work"; GameDir = "Q:\games\Game Files"; SourceDir = ""; FidelityFxDir = ""; DataDir = "Q:\wl work\data"; CacheDir = "Q:\wl work\cache" }

# ---------------------------------------------------------------- presets

$presets = Get-RebarPresets
Assert-Equal @("Rebar default (Series X, ray tracing on)", "Rebar safe mode", "Ray tracing off (faster)", "Series S (low memory)") @($presets.Keys) "four presets, Rebar default first"
$team = Get-PlayDefaults
$safe = Get-TeamSwitches -Safe
function Get-TableText($Table) { (@($Table.Keys | Sort-Object | ForEach-Object { "$_=$($Table[$_])" })) -join ";" }

Assert-True ($team.Count -ge 70) "play defaults cover the Rebar SETTINGS set"
Assert-equal "0" $team["REBAR_TITLE_PRIORITY_MAX"] "foxhound title priority cap"
Assert-False ($team.Contains("REBAR_CARD_AWAKE")) "CARD_AWAKE stays off (not in play defaults)"
Assert-False ($team.Contains("REBAR_PAGE_BUFFERS")) "Darner PAGE_BUFFERS not imported"
Assert-False ($team.Contains("REBAR_HEAP_TWIN")) "Darner HEAP_TWIN not imported"
Assert-equal "8" $team["REBAR_TEXSPK_PASS_MS"] "foxhound TEXSPK_PASS_MS"
Assert-equal "185:38:47" $team["REBAR_CARD_POOLS"] "cardpool stack"
Assert-equal "0" $team["REBAR_TEXTURE_CATCHUP"] "catch-up off (stable frame time)"
Assert-equal "32" $team["REBAR_TEXTURE_STAGE_MS"] "32 ms texture stage"
Assert-False ($team.Contains("REBAR_CHARACTER_WAIT")) "CHARACTER_WAIT stays off (10s skinned waits)"
Assert-False ($team.Contains("REBAR_NO_NEUTRAL")) "Darner: NO_NEUTRAL unset (not the tree fix)"
Assert-False ($team.Contains("REBAR_WAVE_FOLDED")) "WAVE_FOLDED unset so fold-before-wave-wide stays on"
Assert-equal "95" $team["REBAR_AHEAD_CARD_PCT"] "Darner-parity: ahead card pct"
Assert-equal "2048" $team["REBAR_BUFFERS_KEPT"] "Darner-parity: buffers kept"
Assert-equal "textures" $team["REBAR_WAIT_RESIDENT"] "Darner-parity: wait resident textures"
Assert-equal "0" $team["REBAR_PIPELINE_LOWEST"] "Darner-parity: pipeline workers not LOWEST"
Assert-equal "0" $team["REBAR_PIPELINE_SLOW"] "Darner-parity: slow list not throttled"
Assert-equal "12" $team["REBAR_PIPELINE_WORKERS"] "Darner-parity: 12 pipeline workers"
Assert-equal "3000" $team["REBAR_PIPELINE_COMPUTE_WAIT_MS"] "compute wait budget (cull CS)"
Assert-equal "auto" $team["REBAR_POOL_SMALL"] "POOL_SMALL=auto (discrete NVIDIA small textures)"
Assert-equal "0" $team["REBAR_LEVELS_ON_DEMAND"] "Darner foliage: levels on demand off"
Assert-equal "0" $team["REBAR_SAMPLED_EVICT"] "Darner foliage: sampled evict off"
Assert-equal "0" $team["REBAR_HEAP_SYNC"] "heap sync off (SyncedHeaps drop wait)"
Assert-equal "40000" $team["REBAR_RT_BIG_ASIDE"] "drop huge HW-RT resolve CS until made"
Assert-equal "1" $team["REBAR_TEX_PARK"] "cardpool-safe texture park gating"
Assert-equal "1" $team["REBAR_TEX_COMPACT"] "compact texture placements"
Assert-equal "1" $team["REBAR_POOL_TRIM"] "trim empty texture blocks over target"
Assert-equal "1" $team["REBAR_SLOT_EVICT_KEPT"] "slot eviction counts as the queue"
Assert-equal "71883e40620a567a+7168dd781ca7efb9" $team["REBAR_EXACT64"] "play EXACT64_NO_RT (not blanket 1)"
Assert-equal "1" $team["REBAR_DLSS_WINDOW_HOLD"] "Darner-parity: DLSS window hold"
Assert-equal "free" $team["REBAR_TITLE_AFFINITY"] "Darner-parity: title affinity free"
Assert-equal "1" $team["REBAR_ASK_JOIN_COST"] "Darner-parity: ask join cost"
Assert-equal "auto" $team["REBAR_WRITE_SITES"] "Darner-parity: write sites auto"
Assert-equal "1" $team["REBAR_NONCOHERENT_NO_BACK"] "Darner-parity: noncoherent no back"
Assert-False ($team.Contains("REBAR_NO_MIRROR")) "NO_MIRROR stays opt-in (not play default)"
Assert-False ($team.Contains("REBAR_CBV_ALIGN")) "Darner CBV_ALIGN not imported"

# Per preset: console, ray tracing, its switches. Env is KEPT paths only (play clears the rest).
$wantPreset = [ordered]@{
    "Rebar default (Series X, ray tracing on)" = @("series-x", $true, $team)
    "Rebar safe mode"                          = @("series-x", $true, $safe)
    "Ray tracing off (faster)"                   = @("series-x", $false, $team)
    "Series S (low memory)"                      = @("series-s", $true, $team)
}
$s = New-RebarSettings
foreach ($name in $wantPreset.Keys) {
    $w = $wantPreset[$name]
    Set-SettingsPreset -Settings $s -Preset $name
    Assert-equal $w[0] $s.Console "${name}: console"
    Assert-equal $w[1] $s.RayTracing "${name}: ray tracing"
    Assert-equal (Get-TableText $w[2]) (Get-TableText (Get-GridTable $s)) "${name}: switch grid"
    $e = Get-GameEnvironment $s $folders
    Assert-True ($e.Contains("REBAR_LOG") -and $e.Contains("REBAR_GAME_DIR")) "${name}: KEPT env present"
    Assert-False ($e.Contains("REBAR_BVH_BUILDER")) "${name}: BVH goes via --set, not env"
    Assert-False ($e.Contains("REBAR_THIN")) "${name}: grid switches are not in env"
    Assert-False (Test-PresetModified $s) "${name}: a fresh preset is not modified"
    Assert-equal 0 @(Get-SettingsProblems $s).Count "${name}: launchable"
    $args = Get-GameArguments $s $folders
    Assert-True ($args -match '^play ') "${name}: play subcommand"
    if ($w[1]) { Assert-True ($args -match 'REBAR_BVH_BUILDER=1') "${name}: RT on via --set" }
    else { Assert-True ($args -match 'REBAR_BVH_BUILDER=0') "${name}: RT off via --set" }
    if ($w[0] -eq "series-s") { Assert-True ($args -match '--series-s') "${name}: series-s flag" }
}
Assert-equal "Series S profile; POOL_MIRROR stays 1277" $presets["Series S (low memory)"].Note "Series S note"
Assert-Throws { Set-SettingsPreset -Settings (New-RebarSettings) -Preset "Recommended (ray tracing on)" } "an unknown preset name throws"

# Safe mode forces THIN off so play SETTINGS cannot restore it
$sSafe = New-RebarSettings
Set-SettingsPreset -Settings $sSafe -Preset "Rebar safe mode"
$over = Get-LaunchSetOverrides $sSafe
Assert-equal "0" $over["REBAR_THIN"] "safe mode forces THIN=0"
Assert-equal "0" $over["REBAR_UNDER_WIDE"] "safe mode sets UNDER_WIDE"
Assert-False ((Get-GridTable $sSafe).Contains("REBAR_THIN")) "safe grid omits THIN"

# ---------------------------------------------------------------- defaults and environment

$d = New-RebarSettings
Assert-equal (Get-DefaultPresetName) $d.Preset "default preset"
Assert-equal "series-x" $d.Console "Series X is the default"
Assert-True ($d.RayTracing -and -not $d.AdvancedLogging -and $d.LogLevel -eq "warn") "defaults: ray tracing on, advanced logging off, log warn"
Assert-True ($d.KeepLogs -eq $false -and $d.Evidence -eq $false) "run logs and evidence are off by default"
Assert-True ($d.SaveChoice -eq "keep" -and $d.ShotEvery -eq 30 -and $d.GuardOn -and $d.GuardGB -eq 0.6 -and $d.DisclaimerAccepted -eq "") "default launcher options"
Assert-equal 0 @($d.LockFiles).Count "no machine lock files are configured by default"
Assert-True ($d.BackupOn -eq $true -and $d.BackupKeep -eq 10) "saves are backed up by default, the newest 10 kept"
$e = Get-GameEnvironment $d $folders
Assert-equal "warn" $e["REBAR_LOG"] "log level reaches REBAR_LOG"
Assert-equal $folders.GameDir $e["REBAR_GAME_DIR"] "REBAR_GAME_DIR is the game folder"
Assert-equal $folders.CacheDir $e["REBAR_CACHE_DIR"] "REBAR_CACHE_DIR is the cache folder"
Assert-equal $folders.DataDir $e["REBAR_DATA_DIR"] "REBAR_DATA_DIR is the data folder"
Assert-False ($e.Contains("REBAR_FIDELITYFX_DIR")) "no FIDELITYFX_DIR while the folder is empty"
Assert-False ($e.Contains("REBAR_PIPELINE_BOOK")) "PIPELINE_BOOK is not a KEPT env (comes from play SETTINGS / --set)"
$withFx = [ordered]@{}; foreach ($k in $folders.Keys) { $withFx[$k] = $folders[$k] }
$withFx.FidelityFxDir = "Q:\fx [sdk]"
Assert-equal "Q:\fx [sdk]" (Get-GameEnvironment $d $withFx)["REBAR_FIDELITYFX_DIR"] "FIDELITYFX_DIR when the folder is set"
$d.AdvancedLogging = $true; $d.LogLevel = "info"
$e = Get-GameEnvironment $d $folders
Assert-True ($e["REBAR_LOG"] -eq "warn" -and -not $e.Contains("REBAR_D3D12_DRED")) "run logs off: Advanced logging and Log level info do not raise REBAR_LOG"
Assert-False (Test-FpsLogged $d) "run logs off: no fps from the log"
$d.AdvancedLogging = $false
Assert-equal "warn" (Get-GameEnvironment $d $folders)["REBAR_LOG"] "run logs off: Log level info alone does not either"
$d.KeepLogs = $true; $d.AdvancedLogging = $true
$e = Get-GameEnvironment $d $folders
Assert-equal "debug" $e["REBAR_LOG"] "Advanced logging: LOG=debug"
Assert-True ((Get-LaunchSetOverrides $d).Contains("REBAR_D3D12_DRED")) "DRED arrives via --set"
Assert-True (Test-FpsLogged $d) "run logs on with Advanced logging: fps from the log"
$d.AdvancedLogging = $false; $d.RecordPipelines = $true
$e = Get-GameEnvironment $d $folders
Assert-equal "info" $e["REBAR_LOG"] "Log level info with run logs on"
Assert-False ($e.Contains("REBAR_D3D12_DRED")) "no DRED without Advanced logging"
Assert-True (Test-FpsLogged $d) "run logs on at info: fps from the log"
$d.RecordPipelines = $false
Assert-False ((Get-LaunchSetOverrides $d).Contains("REBAR_PIPELINE_BOOK")) "RecordPipelines off leaves play SETTINGS PIPELINE_BOOK alone"
$d.RecordPipelines = $true
Assert-equal "1" (Get-LaunchSetOverrides $d)["REBAR_PIPELINE_BOOK"] "RecordPipelines on sets PIPELINE_BOOK=1"
$d.RecordPipelines = $false
$argsDefault = Get-GameArguments $d $folders
Assert-True ($argsDefault -match '--res 1440') "default resolution is play --res 1440"

$d.Exe = "Q:\builds\rebar.exe"
$playArgs = Get-GameArguments $d $folders
Assert-True ($playArgs -match '^play "Q:\\games\\Game Files\\game_scarlett_master\.exe"') "play takes the game exe path"

# ---------------------------------------------------------------- settings I/O (abbreviated; rest of file keeps prior coverage)

$path = Join-Path $env:TEMP "rebar-core-settings-$PID.json"
$legacy = Join-Path $env:TEMP "rebar-core-legacy-$PID.json"
try {
    $none = Read-RebarSettings $path $legacy
    Assert-equal "defaults" $none.Source "missing files use defaults"
    Assert-equal (Get-DefaultPresetName) $none.Settings.Preset "default preset name"

    $mod = New-RebarSettings
    $mod.RayTracing = $false
    $mod.Switches = @(New-SwitchRow "REBAR_AMBIENT" "0.5")
    Save-RebarSettings $mod $path
    $back = Read-RebarSettings $path
    Assert-equal "file" $back.Source "round-trip source"
    Assert-False $back.Settings.RayTracing "ray tracing saved"
    Assert-equal "0.5" (Get-GridTable $back.Settings)["REBAR_AMBIENT"] "custom ambient saved"

    # Old Rebar preset title remaps
    $old = New-RebarSettings
    $old.Preset = "Team default (Series X, ray tracing on)"
    Save-RebarSettings $old $path
    # Force the raw name into the file
    $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    $json.Preset = "Team default (Series X, ray tracing on)"
    $json | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $path -Encoding UTF8
    $migrated = Read-RebarSettings $path
    Assert-equal (Get-DefaultPresetName) $migrated.Settings.Preset "Team default remaps to Rebar default"
} finally {
    Remove-Item -LiteralPath $path, $legacy -Force -ErrorAction SilentlyContinue
}

# ---------------------------------------------------------------- folders

$defaults = Get-DefaultFolders
Assert-Equal (Get-FolderKeys) @($defaults.Keys) "default folders have every key"
Assert-Equal "C:\Rebar" $defaults.Root "default work folder"
Assert-Equal ([IO.Path]::Combine([Environment]::GetFolderPath("Desktop"), "Game Files")) $defaults.GameDir "default game folder is 'Game Files' on the desktop"
Assert-True ($defaults.SourceDir -eq "" -and $defaults.FidelityFxDir -eq "") "source and FidelityFX folders start empty"
Assert-True ($defaults.DataDir -eq "C:\Rebar\data" -and $defaults.CacheDir -match '^C:\\Rebar\\cache(-pareto)?$') "data and cache follow the work folder"
Assert-Equal "D:\work" (Format-FolderPath ' "D:\work\" ') "folder paths are trimmed"
Assert-Equal "D:\" (Format-FolderPath "D:\") "a drive root keeps its backslash"
Assert-Equal 0 @(Get-FolderProblems $defaults).Count "default folders are usable"
$badFolders = [ordered]@{ Root = "wl"; GameDir = ""; SourceDir = "rel"; FidelityFxDir = ""; DataDir = "D:\a|b"; CacheDir = "D:\x:y" }
Assert-Equal 5 @(Get-FolderProblems $badFolders).Count "relative, empty and forbidden-character folders are refused; empty optional ones are not"
Assert-False (Test-FullFolderPath "Q:\games`tx\Game Files") "a folder with a tab in it is refused ([IO.Path]::Combine throws on it)"
Assert-False (Test-FullFolderPath "Q:\games$([char]1)") "a folder with any control character is refused"

$fdir = New-TempDir "folders"
$root = [IO.Path]::Combine($fdir, "work [a]")
[void][IO.Directory]::CreateDirectory($root)
$fresh = Resolve-FolderDefaults ([ordered]@{ Root = $root; DataDir = ""; CacheDir = "" })
Assert-Equal ([IO.Path]::Combine($root, "cache")) $fresh.CacheDir "a new work folder gets cache"
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($root, "cache-pareto"))
$kept = Resolve-FolderDefaults ([ordered]@{ Root = $root; DataDir = ""; CacheDir = "" })
Assert-Equal ([IO.Path]::Combine($root, "cache-pareto")) $kept.CacheDir "an existing cache-pareto is kept"
Assert-Equal "D:\own cache" (Resolve-FolderDefaults ([ordered]@{ Root = $root; DataDir = "D:\d"; CacheDir = "D:\own cache" })).CacheDir "a set cache folder is kept"

$fpath = [IO.Path]::Combine($fdir, "rebar-folders.json")
$flegacy = [IO.Path]::Combine($fdir, "launcher-folders.json")
$nf = Read-RebarFolders $fpath $flegacy
Assert-True ($nf.Source -eq "defaults" -and $nf.Notes.Count -eq 0 -and $nf.Folders.Root -eq "C:\Rebar") "no folders file gives the defaults"
$all = [ordered]@{ Root = $root; GameDir = "Q:\games [x]\Game Files"; SourceDir = "Q:\src\belo-amd"; FidelityFxDir = "Q:\fx"; DataDir = "Q:\data"; CacheDir = "Q:\cache" }
Save-RebarFolders $all $fpath
$rt = Read-RebarFolders $fpath $flegacy
Assert-Equal ($all | ConvertTo-Json) ($rt.Folders | ConvertTo-Json) "folders round trip"
Assert-True ($rt.Source -eq "file" -and $rt.Notes.Count -eq 0) "the folders file is read without notes"
[IO.File]::WriteAllText($fpath, '{ "Root": "relative\\path", "GameDir": "Q:\\g" }')
$half = Read-RebarFolders $fpath
Assert-True ($half.Folders.Root -eq "C:\Rebar" -and $half.Folders.GameDir -eq "Q:\g" -and $half.Notes.Count -eq 1) "an unusable folder falls back on its own and is reported"
[IO.File]::WriteAllText($fpath, '{ "Root": "Q:\\wl\tx", "GameDir": "Q:\\g\tames" }')
$tabbed = $null
Assert-NoThrow { $script:tabbed = Read-RebarFolders $fpath } "a folders file with a tab in a path is read without throwing"
Assert-True ($null -ne $tabbed -and $tabbed.Folders.Root -eq "C:\Rebar" -and $tabbed.Folders.GameDir -eq (Get-DefaultFolders).GameDir -and $tabbed.Notes.Count -eq 2) "and those folders fall back to the defaults, each reported"
[IO.File]::WriteAllText($fpath, "{ not json")
$bf = Read-RebarFolders $fpath
Assert-True ($bf.Folders.Root -eq "C:\Rebar" -and $bf.Notes.Count -eq 1) "an unreadable folders file gives the defaults and says so"
Remove-Item -LiteralPath $fpath -Force
[IO.File]::WriteAllText($flegacy, ((@{ Root = "$root\"; GameDir = "Q:\old\Game Files" }) | ConvertTo-Json))
$lf = Read-RebarFolders $fpath $flegacy
Assert-Equal "legacy" $lf.Source "launcher-folders.json is read when the new file is missing"
Assert-True ($lf.Folders.Root -eq $root -and $lf.Folders.GameDir -eq "Q:\old\Game Files" -and $lf.Folders.CacheDir -eq [IO.Path]::Combine($root, "cache-pareto") -and $lf.Folders.DataDir -eq [IO.Path]::Combine($root, "data")) "an old folders file keeps its folders and its cache-pareto"

$wp = Get-RebarPaths $all
Assert-True ($wp.BuildsDir -eq "$root\builds" -and $wp.RunsDir -eq "$root\runs" -and $wp.SettingsPath -eq "$root\rebar-launcher-settings.json" -and $wp.LegacySettingsPath -eq "$root\launcher-settings.json") "builds, runs and settings follow the work folder"
Assert-Equal "Q:\games [x]\Game Files\game_scarlett_master.exe" $wp.GameExe "the game exe follows the game folder"
Assert-True ($wp.OwnLock -eq "$root\rebar.lock" -and $wp.BackupsDir -eq "$root\save-backups") "rebar.lock and save-backups sit in the work folder"
Assert-Equal "" (Find-LegacyRoot ([IO.Path]::Combine($fdir, "nothing"))) "no old work folder found"
[void][IO.Directory]::CreateDirectory([IO.Path]::Combine($root, "builds"))
Assert-Equal $root (Find-LegacyRoot $root) "an old work folder with builds is offered"

$existingGame = [IO.Path]::Combine($fdir, "ExistingGame")
[void][IO.Directory]::CreateDirectory($existingGame)
$missingGame = [IO.Path]::Combine($fdir, "MissingGame")
$fExist = [ordered]@{ Root = $root; GameDir = $existingGame; SourceDir = ""; FidelityFxDir = ""; DataDir = ""; CacheDir = "" }
$fMiss = [ordered]@{ Root = $root; GameDir = $missingGame; SourceDir = ""; FidelityFxDir = ""; DataDir = ""; CacheDir = "" }
$sDefault = New-RebarSettings
Assert-Equal ([IO.Path]::Combine($existingGame, "logs")) (Get-SuggestedLogsDir $fExist $sDefault) "Get-SuggestedLogsDir suggests <GameDir>\logs when GameDir exists and LogsDir is unset"
Assert-Equal ([IO.Path]::Combine($root, "runs")) (Get-SuggestedLogsDir $fMiss $sDefault) "Get-SuggestedLogsDir falls back to <Root>\runs when GameDir does not exist"
Assert-Equal ([IO.Path]::Combine($root, "runs")) (Get-RunsDir $fExist $sDefault) "Get-RunsDir uses <Root>\runs while LogsDir is unset"
$sCustom = New-RebarSettings
$sCustom.LogsDir = "Q:\custom\logs"
Assert-Equal "Q:\custom\logs" (Get-SuggestedLogsDir $fExist $sCustom) "Get-SuggestedLogsDir respects saved custom LogsDir"
Assert-Equal "Q:\custom\logs" (Get-RunsDir $fExist $sCustom) "Get-RunsDir uses saved custom LogsDir"

$resModes = Get-RebarResolutions
Assert-Equal 9 $resModes.Count "nine resolution modes are defined"
Assert-Equal "default" @($resModes.Keys)[0] "default is the first resolution mode"
$sRes = New-RebarSettings
Assert-Equal "default" $sRes.Resolution "Resolution defaults to 'default'"
$eDefault = Get-GameEnvironment $sRes $folders
Assert-False ($eDefault.Contains("REBAR_OUTPUT") -or $eDefault.Contains("REBAR_RENDER_SCALE")) "default resolution adds neither REBAR_OUTPUT nor REBAR_RENDER_SCALE"
$sRes.Resolution = "720p-1080p"
Assert-True ((Get-GameArguments $sRes $folders) -match "REBAR_OUTPUT=1920x1080") "720p-1080p sets REBAR_OUTPUT via --set"
$sRes.Resolution = "1440p-native"
Assert-True ((Get-GameArguments $sRes $folders) -match "REBAR_OUTPUT=2560x1440" -and (Get-GameArguments $sRes $folders) -match "REBAR_RENDER_SCALE=1.0") "1440p-native sets OUTPUT and RENDER_SCALE via --set"
$sRes.Resolution = "4k-native"
Assert-True ((Get-GameArguments $sRes $folders) -match "REBAR_OUTPUT=3840x2160" -and (Get-GameArguments $sRes $folders) -match "REBAR_RENDER_SCALE=1.0") "4k-native sets OUTPUT and RENDER_SCALE via --set"
[IO.File]::WriteAllText($path, '{ "Resolution": "1440p-native" }')
Assert-Equal "1440p-native" (Read-RebarSettings $path).Settings.Resolution "valid Resolution loads from settings"
[IO.File]::WriteAllText($path, '{ "Resolution": "8k-invalid" }')
Assert-Equal "default" (Read-RebarSettings $path).Settings.Resolution "invalid Resolution falls back to default"

# ---------------------------------------------------------------- launch args and KEPT env

$playSet = New-RebarSettings
$playSet.Exe = "Q:\builds\rebar\rebar.exe"
Assert-True ((Get-GameArguments $playSet $folders) -match '^play "Q:\\games\\Game Files\\game_scarlett_master\.exe"') "rebar.exe uses play <GameExe>"
Assert-True ((Get-GameArguments $playSet $folders) -match 'REBAR_BVH_BUILDER=1') "play gets RT via --set"
Assert-True ((Get-LaunchSetOverrides $playSet)["REBAR_FULLSCREEN"] -eq "0") "borderless fullscreen off by default"
$playSet.BorderlessFullscreen = $true
Assert-equal "1" (Get-LaunchSetOverrides $playSet)["REBAR_FULLSCREEN"] "borderless fullscreen sets REBAR_FULLSCREEN=1"
Assert-True ((Get-GameArguments $playSet $folders) -match 'REBAR_FULLSCREEN=1') "play gets fullscreen via --set"
$playSet.BorderlessFullscreen = $false

$plainEnv = Get-GameEnvironment $playSet $folders
Assert-equal $folders.GameDir $plainEnv["REBAR_GAME_DIR"] "REBAR_GAME_DIR is set"
Assert-equal $folders.CacheDir $plainEnv["REBAR_CACHE_DIR"] "REBAR_CACHE_DIR is set"
Assert-equal $folders.DataDir $plainEnv["REBAR_DATA_DIR"] "REBAR_DATA_DIR is set"
$keptOnly = @("REBAR_LOG", "REBAR_GAME_DIR", "REBAR_CACHE_DIR", "REBAR_DATA_DIR", "REBAR_FIDELITYFX_DIR", "REBAR_LAUNCHER_DIR")
Assert-equal 0 @($plainEnv.Keys | Where-Object { $_ -clike "REBAR_*" -and $_ -notin $keptOnly }).Count "Get-GameEnvironment emits only KEPT path/log keys"
Assert-True ($plainEnv.Contains("REBAR_LAUNCHER_DIR") -and (Test-Path -LiteralPath (Join-Path $plainEnv["REBAR_LAUNCHER_DIR"] "Rebar.ps1"))) "REBAR_LAUNCHER_DIR is the launcher folder"
Assert-False ($plainEnv.Contains("REBAR_BVH_BUILDER")) "BVH is not in env (passed via --set)"
Assert-False ($plainEnv.Contains("REBAR_THIN")) "play SETTINGS are not in env (passed via play/--set)"

Assert-True ((Get-RebarVersion) -match '^\d+\.\d+\.\d+') "the launcher version is a version string"
Assert-equal "0.3.2" (Get-RebarVersion) "launcher version matches workspace Cargo.toml"

# ---------------------------------------------------------------- recommended-settings dialog copy

$rigSample = @"
card        NVIDIA GeForce RTX 5080 (NVIDIA, vendor 0x10de)
            RTX 50 series
video mem   15.6 GB own, budget 14.9 GB
resize BAR  on: CPU window into video memory 15977 MB
GPU sched.  on
memory      61.7 GB RAM, commit 71.2 GB of 109.7 GB free
monitor     2560x1440 at 240 Hz

tier 3 (the budget alone: tier 3), preset HIGH (from HIGH): 14.9 GB
  REBAR_MENU_CONSOLE=series-x    (CONSOLE SERIES X; now `"series-x`", yours)
  REBAR_MENU_DLSS=quality    (DLSS/FSR4 QUALITY; now `"dlaa`", yours)
  REBAR_MENU_RT=off    (RAY TRACING OFF; now `"off`", yours)
why:
  RTX 50 series: DLSS
  note: expect about 12-30 fps before frame generation
(nothing written: --write sets these as your base settings once)
"@
$rigFmt = Format-RecommendedRigDialog $rigSample
Assert-True ($rigFmt.Message -match 'RTX 5080') "summary names the card"
Assert-True ($rigFmt.Message -match 'Would set:') "summary lists picks"
Assert-True ($rigFmt.Message -match 'Console Series X|DLSS/FSR4 Quality') "summary uses human labels"
Assert-True ($rigFmt.Message -match 'Ray tracing off for now') "RT off is explained as stability, not a weak GPU"
Assert-False ($rigFmt.Message.Contains("REBAR_MENU_")) "summary omits raw stem dump"
Assert-True ($rigFmt.Details -match 'RTX 50 series: DLSS') "details keep why notes"
Assert-False ($rigFmt.Details.Contains("nothing written")) "details omit CLI footer"

$dynRec = Get-DynamicRigRecommendation $rigSample "HW: SM 6.9 | HWRT ok"
Assert-True $dynRec.PreferRt "RTX 5080 with budget + HWRT prefers RT"
Assert-equal "series-x" $dynRec.MenuConsole "high-tier recommendation stays Series X"
Assert-equal "quality" $dynRec.MenuDlss "high-tier recommendation keeps quality upscaling"
$dynSettings = New-RebarSettings
[void](Apply-DynamicRigRecommendation $dynSettings $dynRec)
Assert-True $dynSettings.RayTracing "dynamic high-tier profile turns RT on"
Assert-equal "2" $dynSettings.FrameGen "dynamic high-tier profile enables FG x2"

$lowRig = @"
card        NVIDIA GeForce RTX 2060 (NVIDIA, vendor 0x10de)
video mem   6.0 GB own, budget 5.8 GB
tier 1 (the budget alone: tier 1), preset LOW (from LOW): 5.8 GB
  REBAR_MENU_RT=off    (RAY TRACING OFF; now `"off`", yours)
"@
$lowRec = Get-DynamicRigRecommendation $lowRig "HW: SM 6.6 | HWRT n/a"
Assert-False $lowRec.PreferRt "low-budget recommendation keeps RT off"
Assert-equal "series-s" $lowRec.MenuConsole "low-budget recommendation uses Series S"

# F1 MENU_RT sync with the launcher Ray tracing checkbox
$menuHome = Join-Path $env:TEMP ("rebar-menu-rt-" + [guid]::NewGuid().ToString("n"))
[void][IO.Directory]::CreateDirectory($menuHome)
try {
    Assert-True ($null -eq (Get-MenuRt $menuHome)) "no menu file -> no MENU_RT"
    Set-MenuRt "off" $menuHome
    Assert-equal "off" (Get-MenuRt $menuHome) "MENU_RT off round-trips"
    $syncSet = New-RebarSettings
    Assert-True $syncSet.RayTracing "fresh settings still default RT on"
    Assert-True (Sync-RayTracingFromMenu $syncSet $menuHome) "MENU_RT=off clears launcher RayTracing"
    Assert-False $syncSet.RayTracing "launcher RayTracing follows F1 off"
    $syncSet.RayTracing = $true
    Sync-MenuRtFromRayTracing $syncSet $menuHome
    Assert-equal "software" (Get-MenuRt $menuHome) "checking Ray tracing writes F1 software"
    Assert-False (Sync-RayTracingFromMenu $syncSet $menuHome) "already matched: no change"
} finally {
    Remove-Item -LiteralPath $menuHome -Recurse -Force -ErrorAction SilentlyContinue
}

# ---------------------------------------------------------------- play CLI flags + catalog helpers

$cli = New-RebarSettings
$cli.Dlss = "balanced"
$cli.FrameGen = "3"
$cli.FgType = "dlss"
$cli.Reflex = "boost"
$cli.Fps = 120
$cli.FramegenReady = $true
$cli.Preload = $true
$cliArgs = Get-GameArguments $cli $folders
Assert-True ($cliArgs -match '--dlss balanced') "play --dlss"
Assert-True ($cliArgs -match '--framegen 3') "play --framegen"
Assert-True ($cliArgs -match '--fg-type dlss') "play --fg-type"
Assert-True ($cliArgs -match '--reflex boost') "play --reflex"
Assert-True ($cliArgs -match '--fps 120') "play --fps"
Assert-True ($cliArgs -match '--framegen-ready') "play --framegen-ready"
Assert-True ($cliArgs -match '--preload') "play --preload"
Assert-True ($cliArgs -notmatch '--no-framegen-ready') "framegen-ready omits --no-framegen-ready"
Assert-equal (Get-SteamLaunchOptions $cli $folders) $cliArgs "Steam options match argv"
$cli.ShowPanel = $true; $cli.ShowHud = $true; $cli.QuietMode = $true
$featArgs = Get-GameArguments $cli $folders
Assert-True ($featArgs -match 'REBAR_PANEL=1') "ShowPanel sets REBAR_PANEL via --set"
Assert-True ($featArgs -match 'REBAR_HUD=1') "ShowHud sets REBAR_HUD via --set"
Assert-True ($featArgs -match 'REBAR_THIN=0') "QuietMode forces THIN=0"
$cliOff = New-RebarSettings
Assert-True ((Get-GameArguments $cliOff $folders) -match '--no-framegen-ready') "default emits --no-framegen-ready"
Assert-True ((Get-GameArguments $cliOff $folders) -match '--dlss quality') "default dlss quality"
Assert-equal '""' (Format-PlayArg "") "empty play arg is quoted"
Assert-True ((Get-ToolCommandLine "Q:\b\rebar.exe" "get-dlss" "") -match 'get-dlss') "tool argv names the command"

$fakeCatalog = [pscustomobject]@{
    play = [pscustomobject]@{ defaults = @([pscustomobject]@{ name = "REBAR_THIN"; value = "1" }, [pscustomobject]@{ name = "REBAR_AMBIENT"; value = "0.5" }) }
}
Assert-equal "0.5" (ConvertFrom-CatalogDefaults $fakeCatalog)["REBAR_AMBIENT"] "catalog defaults map"
Assert-equal (Get-EmbeddedPlayDefaults)["REBAR_THIN"] (ConvertFrom-CatalogDefaults $null)["REBAR_THIN"] "null catalog falls back"

$impPath = Join-Path $env:TEMP "rebar-settings-import-$PID.txt"
try {
    @"
# comment
REBAR_AMBIENT=0.4
--set REBAR_PANEL=1
"@ | Set-Content -LiteralPath $impPath -Encoding UTF8
    $imported = @(Import-SettingsTxt $impPath)
    Assert-equal 2 $imported.Count "settings.txt import finds two rows"
    Assert-equal "0.4" ($imported | Where-Object { $_.Name -eq "REBAR_AMBIENT" }).Value "ambient from settings.txt"
} finally {
    Remove-Item -LiteralPath $impPath -Force -ErrorAction SilentlyContinue
}

$expPath = Join-Path $env:TEMP "rebar-preset-export-$PID.json"
try {
    Export-SwitchPresetJson $cli $expPath
    $exp = Get-Content -LiteralPath $expPath -Raw | ConvertFrom-Json
    Assert-equal "balanced" $exp.dlss "exported preset keeps dlss"
    Assert-True ($exp.switches.Count -ge 1) "exported preset has switches"
} finally {
    Remove-Item -LiteralPath $expPath -Force -ErrorAction SilentlyContinue
}

