# lib/Core.ps1: folders, settings, presets, switch grid rules, the game environment and JSON I/O.
# Functions only; SandBar.ps1 dot-sources this file. Nothing here touches the UI, the firewall
# or the registry.

function Get-SandBarVersion {
    # The launcher version. The disclaimer is shown again whenever this changes.
    "1.1.0"
}

function Get-GameExeName { "game_scarlett_master.exe" }

function Get-BuildExeNames { @("victory.exe") }

# ---------------------------------------------------------------- JSON I/O

function Read-JsonFile([string]$Path) {
    # The parsed file; throws when it is missing or not JSON (callers decide what that means).
    $text = [IO.File]::ReadAllText($Path)
    if ($text.Trim() -eq "") { throw "$Path is empty" }
    $text | ConvertFrom-Json
}

function Write-JsonFile($Value, [string]$Path) {
    # Writes through a temp file beside the target and swaps it in, so a crash mid-write never
    # leaves half a settings file. .NET file calls take the path literally ([ and ] are fine).
    # [NullString]::Value: a plain $null reaches .NET as "", which Replace takes as a bad path.
    $json = $Value | ConvertTo-Json -Depth 8
    $tmp = "$Path.tmp-$PID"
    [IO.File]::WriteAllText($tmp, $json, (New-Object System.Text.UTF8Encoding $false))
    try {
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($tmp, $Path, [NullString]::Value) } else { [IO.File]::Move($tmp, $Path) }
    } finally {
        if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
    }
}

# ---------------------------------------------------------------- folders

function Get-FolderKeys {
    # Every key of sandbar-folders.json, in file order.
    @("Root", "GameDir", "SourceDir", "FidelityFxDir", "DataDir", "CacheDir")
}

function Format-FolderPath([string]$Path) {
    # Trimmed, without quotes or a trailing backslash (a bare drive root keeps its one).
    $clean = ([string]$Path).Trim().Trim('"').Trim()
    if ($clean.Length -gt 3) { $clean = $clean.TrimEnd("\") }
    $clean
}

function Test-FullFolderPath([string]$Path) {
    # A full path on a drive letter, without characters Windows forbids in a path (control
    # characters among them: [IO.Path]::Combine throws on a tab, so one saved would stop every start).
    $Path -match '^[A-Za-z]:\\[^<>"|?*\x00-\x1F]*$' -and -not $Path.Substring(2).Contains(":")
}

function Find-LegacyRoot([string]$Candidate = "C:\cgbj") {
    # The old launcher's work folder when it holds a builds folder (offered as the work folder on
    # first start), else "".
    if ([IO.Directory]::Exists([IO.Path]::Combine($Candidate, "builds"))) { return $Candidate }
    ""
}

function Get-DefaultFolders {
    # [IO.Path]::Combine, not Join-Path, for every folder here: Join-Path throws when the drive is
    # not there (unplugged, or a letter this PC never had), and a missing folder is a normal case.
    $folders = [ordered]@{
        Root = "C:\SandBar"; GameDir = [IO.Path]::Combine([Environment]::GetFolderPath("Desktop"), "Game Files")
        SourceDir = ""; FidelityFxDir = ""; DataDir = ""; CacheDir = ""
    }
    Resolve-FolderDefaults $folders
}

function Resolve-FolderDefaults($Folders) {
    # Fills an empty DataDir or CacheDir from Root: <Root>\data, and <Root>\cache, except that an
    # existing <Root>\cache-pareto (the old launcher's cache) is kept. Returns $Folders.
    if ([string]$Folders.DataDir -eq "") { $Folders.DataDir = [IO.Path]::Combine($Folders.Root, "data") }
    if ([string]$Folders.CacheDir -eq "") {
        $pareto = [IO.Path]::Combine($Folders.Root, "cache-pareto")
        if ([IO.Directory]::Exists($pareto)) { $Folders.CacheDir = $pareto } else { $Folders.CacheDir = [IO.Path]::Combine($Folders.Root, "cache") }
    }
    $Folders
}

function Get-FolderProblems($Folders) {
    # Every reason the folders cannot be used, as plain sentences; empty when they are fine.
    # SourceDir and FidelityFxDir may be empty (they are optional).
    $problems = New-Object System.Collections.Generic.List[string]
    $labels = @{ Root = "Work folder"; GameDir = "Game folder"; SourceDir = "Source folder"; FidelityFxDir = "FidelityFX folder"; DataDir = "Data folder"; CacheDir = "Cache folder" }
    foreach ($key in Get-FolderKeys) {
        $value = [string]$Folders[$key]
        if ($value -eq "" -and $key -in "SourceDir", "FidelityFxDir") { continue }
        if (-not (Test-FullFolderPath $value)) { $problems.Add("$($labels[$key]) '$value' is not a full path on a drive (like C:\SandBar).") }
    }
    $problems
}

function Read-SandBarFolders([string]$Path, [string]$LegacyPath = "") {
    # Never throws. Reads sandbar-folders.json, or once an old launcher-folders.json when the new
    # file is missing. A missing or unusable value keeps its default. Returns Folders, Source
    # (file | legacy | defaults) and Notes (one sentence per value that fell back).
    $folders = Get-DefaultFolders
    $folders.DataDir = ""; $folders.CacheDir = ""
    $notes = New-Object System.Collections.Generic.List[string]
    $source = "defaults"
    $file = ""
    if ([IO.File]::Exists($Path)) { $file = $Path; $source = "file" }
    elseif ($LegacyPath -ne "" -and [IO.File]::Exists($LegacyPath)) { $file = $LegacyPath; $source = "legacy" }
    if ($file -ne "") {
        $saved = $null
        try { $saved = Read-JsonFile $file } catch { $notes.Add("Could not read $file ($($_.Exception.Message)); default folders used.") }
        if ($null -ne $saved) {
            foreach ($key in Get-FolderKeys) {
                $prop = $saved.PSObject.Properties[$key]
                if ($null -eq $prop -or $null -eq $prop.Value -or ([string]$prop.Value).Trim() -eq "") { continue }
                $value = Format-FolderPath ([string]$prop.Value)
                if (Test-FullFolderPath $value) { $folders[$key] = $value }
                else { $notes.Add("$key '$value' in $file is not a full path on a drive; the default is used.") }
            }
        }
    }
    [pscustomobject]@{ Folders = (Resolve-FolderDefaults $folders); Source = $source; Notes = $notes.ToArray() }
}

function Save-SandBarFolders($Folders, [string]$Path) {
    $out = [ordered]@{}
    foreach ($key in Get-FolderKeys) { $out[$key] = [string]$Folders[$key] }
    Write-JsonFile $out $Path
}

function Get-SandBarPaths($Folders) {
    # The files and folders that follow from the configured folders. Creates nothing.
    [pscustomobject]@{
        BuildsDir          = [IO.Path]::Combine($Folders.Root, "builds")
        RunsDir            = [IO.Path]::Combine($Folders.Root, "runs")
        SettingsPath       = [IO.Path]::Combine($Folders.Root, "sandbar-launcher-settings.json")
        # Older installs used launcher-settings.json; migrate once into sandbar-launcher-settings.json.
        LegacySettingsPath = [IO.Path]::Combine($Folders.Root, "launcher-settings.json")
        ConvertedSaveDir   = [IO.Path]::Combine($Folders.Root, "cgbj-save")
        SaveAsideDir       = [IO.Path]::Combine($Folders.Root, "save-aside")
        BackupsDir         = [IO.Path]::Combine($Folders.Root, "save-backups")
        OwnLock            = [IO.Path]::Combine($Folders.Root, "sandbar.lock")
        GameExe            = [IO.Path]::Combine($Folders.GameDir, (Get-GameExeName))
    }
}

function Get-SuggestedLogsDir($Folders, $Settings = $null) {
    # Saved custom LogsDir when set, else <GameDir>\logs when GameDir exists, else <Root>\runs.
    if ($null -ne $Settings -and $Settings.Contains("LogsDir") -and [string]$Settings.LogsDir -ne "") {
        return [string]$Settings.LogsDir
    }
    if ($null -ne $Folders -and [string]$Folders.GameDir -ne "" -and [IO.Directory]::Exists([string]$Folders.GameDir)) {
        return [IO.Path]::Combine([string]$Folders.GameDir, "logs")
    }
    [IO.Path]::Combine([string]$Folders.Root, "runs")
}

function Get-RunsDir($Folders, $Settings = $null) {
    # Where run folders/logs are written and read: saved LogsDir when set, else <Root>\runs.
    if ($null -ne $Settings -and $Settings.Contains("LogsDir") -and [string]$Settings.LogsDir -ne "") {
        return [string]$Settings.LogsDir
    }
    (Get-SandBarPaths $Folders).RunsDir
}

# ---------------------------------------------------------------- presets and switches

function Get-SwitchNamePattern { '^VICTORY_[A-Z0-9_]+$' }

function Get-Consoles { @("series-x", "series-s") }

function Get-LogLevels { @("warn", "info") }

function Get-SaveChoices {
    [ordered]@{
        keep  = "Keep current saves"
        reset = "Continue from the converted save (resets it first)"
    }
}

function Get-ReservedSwitches {
    # Switches the grid may not set, because they have their own controls.
    [ordered]@{
        VICTORY_GAME_DIR       = "is the game folder (set in Settings, Folders)"
        VICTORY_CACHE_DIR      = "is the cache folder (set in Settings, Folders)"
        VICTORY_DATA_DIR       = "is the data folder (set in Settings, Folders)"
        VICTORY_FIDELITYFX_DIR = "is the FidelityFX folder (set in Settings, Folders)"
        VICTORY_BVH_BUILDER    = "is set by the Ray tracing toggle"
        VICTORY_LOG            = "is set by Advanced logging and the Log level list"
        VICTORY_D3D12_DRED     = "is set by Advanced logging"
    }
}

function Get-PlayDefaults {
    # Same set as apps/victory/src/play.rs `SETTINGS`: upstream SandBar play defaults
    # + foxhound (TEXSPK_PASS_MS / PASSES_HOT / HELPER_PRIORITY / KEEP_SHOWN /
    # TITLE_PRIORITY_MAX) + this fork's cardpool stack. Not Darner's permanent GPU
    # SKIP paths (PAGE_BUFFERS, HEAP_TWIN, CBV_ALIGN, ASK_JOIN_COST,
    # DLSS_WINDOW_HOLD, LEAVE_OUT hashes, selective EXACT64).
    # TEX_PARK=1 is cardpool-safe (block gating only; no PARKED heaps).
    # VICTORY_POOL_MIRROR stays at the Series S size here; `victory play` raises it
    # to 2199 on Series X unless overridden with --set.
    [ordered]@{
        VICTORY_THIN = "1"; VICTORY_JOIN_PARTS = "8"; VICTORY_RELAY = "2"; VICTORY_RELAY_COPY = "1"
        VICTORY_WIDE_BACK = "1"; VICTORY_CARD_REHASH_RUNS = "1"; VICTORY_JOIN_COPIES = "1"; VICTORY_CARD_STEPS = "2"
        VICTORY_CARD_BUFFERS_MIN_KB = "64"; VICTORY_INDIRECT_WINDOW = "1"; VICTORY_INDIRECT_BATCH = "2"
        VICTORY_UPLOAD_AHEAD = "1"; VICTORY_SHOW_AFTER = "1"; VICTORY_KEEP_SHOWN = "2"; VICTORY_MAP_THREADS = "1"
        VICTORY_TEXSPK_PASS_MS = "8"; VICTORY_PASSES_HOT = "1"; VICTORY_HELPER_PRIORITY = "1"
        VICTORY_TITLE_PRIORITY_MAX = "0"
        VICTORY_WC_NO_BACK = "1"; VICTORY_WC_NO_BACK_MIN_KB = "1024"; VICTORY_SOFT_VIEWS = "copies"
        VICTORY_TEXTURE_POOL = "1"; VICTORY_RIPE_BLOCKS = "0"; VICTORY_TEXTURE_NO_WAIT = "1"
        # Darner foliage recipe: POOL_SMALL=0, LEVELS_ON_DEMAND=0, SAMPLED_EVICT=0,
        # NO_NEUTRAL unset (not their tree fix). Fold-before-wave-wide is in victory-shader.
        VICTORY_TEXTURE_CATCHUP = "0"; VICTORY_TEXTURE_STAGE_MS = "32"
        VICTORY_AHEAD_CARD_PCT = "95"; VICTORY_AHEAD_NORMAL = "1"; VICTORY_BUFFERS_KEPT = "2048"
        VICTORY_WAIT_RESIDENT = "textures"; VICTORY_LEVELS_ON_DEMAND = "0"
        VICTORY_TEX_PARK = "1"; VICTORY_TEX_COMPACT = "1"; VICTORY_POOL_TRIM = "1"
        VICTORY_SLOT_EVICT_KEPT = "1"
        VICTORY_PRELUDE_UPLOADS = "1"; VICTORY_SHOW_NEW_LATER = "1"; VICTORY_POOL_SMALL = "0"
        VICTORY_TABLED_REREAD = "1"; VICTORY_QUEUE_HOST_TEXTURES = "0"
        # HEAP_SYNC off here (Darner FIRST/AT_SUBMIT=1); SandBar waits were ~250 ms/frame.
        VICTORY_HEAP_SYNC = "0"; VICTORY_HEAP_SYNC_FIRST = "0"; VICTORY_SYNC_IN_PLACE = "1"
        VICTORY_SPANS_QUICK = "1"; VICTORY_SYNC_FINE = "1"; VICTORY_HEAP_SYNC_AT_SUBMIT = "0"
        VICTORY_AMBIENT = "0.8"; VICTORY_AMBIENT_AIR = "1"; VICTORY_BVH_MISS = "1"; VICTORY_NAN_SCRUB = "1"
        VICTORY_EARLY_DEPTH = "1"; VICTORY_EXACT64 = "1"; VICTORY_PIPELINE_BOOK = "1"
        # Darner: workers not LOWEST-starved; slow list not 1/4-throttled at world entry.
        VICTORY_PIPELINE_LOWEST = "0"; VICTORY_PIPELINE_SLOW = "0"; VICTORY_PIPELINE_WORKERS = "12"
        VICTORY_PIPELINE_COMPUTE_WAIT_MS = "3000"
        VICTORY_RT_BIG_ASIDE = "40000"
        VICTORY_SLOT_EVICT = "1"; VICTORY_SAMPLED_MARKS = "0"; VICTORY_SAMPLED_EVICT = "0"
        VICTORY_ALLOCATOR_TRIM = "1"; VICTORY_BUDGET_PACK = "1"; VICTORY_CARD_ALL = "1"
        VICTORY_WAIT_SHARE = "1"; VICTORY_QUIET_WAITS = "1"; VICTORY_TEXTURE_SOFT_MB = "3000"
        VICTORY_LAZY_COMPARE_MB = "64"; VICTORY_LAZY_NARROW = "1"; VICTORY_TABLE_SAME = "1"
        VICTORY_CARD_CPU_FILE = "1"
        VICTORY_CARD_POOLS = "185:38:47"; VICTORY_HEAP_HOOKS = "1"; VICTORY_CARD_FILLS = "1"
        VICTORY_ARENA_UPLOAD = "1"; VICTORY_LAND_IN_PLACE = "2"; VICTORY_POOL_MIRROR = "1277"
        VICTORY_POOL_MIRROR_TEXTURES = "1"; VICTORY_POOL_BACK = "0"
        VICTORY_POOL_COHERENT = "1"; VICTORY_POOL_COHERENT_DIFF = "1"; VICTORY_POOL_COHERENT_NARROW = "1"
        VICTORY_NO_GUARDS = "1"; VICTORY_COMING_AT_SUBMIT = "1"
        VICTORY_SUBMIT_FRAMES = "2"; VICTORY_SUBMIT_DEPTH = "128"
        VICTORY_WINDOW_KB = "256"; VICTORY_WINDOW_TAILS = "1"; VICTORY_STREAM_BOUND = "1"
        VICTORY_DYNAMIC_CHUNK = "256"
    }
}

function Get-TeamSwitches([switch]$Safe) {
    # Play defaults for the switch grid. -Safe drops the newer submission paths
    # (THIN / JOIN_PARTS / UPLOAD_AHEAD) and forces UNDER_WIDE / LAND_ECHO off.
    $set = Get-PlayDefaults
    if ($Safe) {
        foreach ($k in @("VICTORY_THIN", "VICTORY_JOIN_PARTS", "VICTORY_UPLOAD_AHEAD")) {
            if ($set.Contains($k)) { $set.Remove($k) }
        }
        $set["VICTORY_UNDER_WIDE"] = "0"
        $set["VICTORY_LAND_ECHO"] = "0"
    }
    $set
}

function Get-DefaultPresetName { "SandBar default (Series X, ray tracing on)" }

function Get-SandBarPresets {
    # Game settings only: console, ray tracing and the switch grid. The launcher options (save,
    # evidence, guard, logging) are left as they are when a preset is picked.
    $team = Get-TeamSwitches
    $presets = [ordered]@{}
    $presets[(Get-DefaultPresetName)] = [pscustomobject]@{ Console = "series-x"; RayTracing = $true; Switches = $team; Note = "victory play SETTINGS (SandBar + foxhound + cardpool)" }
    $presets["SandBar safe mode"] = [pscustomobject]@{ Console = "series-x"; RayTracing = $true; Switches = (Get-TeamSwitches -Safe); Note = "Without THIN / JOIN_PARTS / UPLOAD_AHEAD; UNDER_WIDE and LAND_ECHO off" }
    $presets["Ray tracing off (faster)"] = [pscustomobject]@{ Console = "series-x"; RayTracing = $false; Switches = $team; Note = "" }
    $presets["Series S (low memory)"] = [pscustomobject]@{ Console = "series-s"; RayTracing = $true; Switches = $team; Note = "Series S profile; POOL_MIRROR stays 1277" }
    $presets
}

function New-SwitchRow([string]$Name, [string]$Value) {
    [pscustomobject]@{ Name = $Name; Value = $Value }
}

function ConvertTo-SwitchRows($Table) {
    @($Table.Keys | ForEach-Object { New-SwitchRow $_ $Table[$_] })
}

function Get-DefaultLockFiles {
    # The team's PR tester holds this file while it uses the PC. On a PC without it, it is never
    # there, so it never blocks.
    [string[]]@("C:\cgbj\prtest\lock")
}

function Get-MaxLockFiles { 20 }

function Get-SandBarResolutions {
    # Resolution modes. "default" matches `victory play` (--res 1440 → VICTORY_NATIVE_1440P).
    # Other rows set VICTORY_OUTPUT / VICTORY_RENDER_SCALE via --set (play clears non-KEPT env).
    [ordered]@{
        "default"      = [pscustomobject]@{ Key = "default";      Label = "1440p native (play default)"; PlayRes = "1440";       Output = "";          RenderScale = "";    Note = "victory play --res 1440 (VICTORY_NATIVE_1440P)" }
        "1080to1440"   = [pscustomobject]@{ Key = "1080to1440";   Label = "1080p -> 1440p";              PlayRes = "1080to1440"; Output = "";          RenderScale = "";    Note = "victory play --res 1080to1440" }
        "4k"           = [pscustomobject]@{ Key = "4k";           Label = "4K (stock)";                 PlayRes = "4k";         Output = "";          RenderScale = "";    Note = "victory play --res 4k" }
        "720p-1080p"   = [pscustomobject]@{ Key = "720p-1080p";   Label = "720p -> 1080p";              PlayRes = "";           Output = "1920x1080"; RenderScale = "";    Note = "Sets VICTORY_OUTPUT=1920x1080 (2/3 scale)" }
        "960p-1440p"   = [pscustomobject]@{ Key = "960p-1440p";   Label = "960p -> 1440p";              PlayRes = "";           Output = "2560x1440"; RenderScale = "";    Note = "Sets VICTORY_OUTPUT=2560x1440 (2/3 scale)" }
        "480p-720p"    = [pscustomobject]@{ Key = "480p-720p";    Label = "480p -> 720p";               PlayRes = "";           Output = "1280x720";  RenderScale = "";    Note = "Sets VICTORY_OUTPUT=1280x720 (2/3 scale)" }
        "1080p-native" = [pscustomobject]@{ Key = "1080p-native"; Label = "1080p native";               PlayRes = "";           Output = "1920x1080"; RenderScale = "1.0"; Note = "Sets VICTORY_OUTPUT=1920x1080, VICTORY_RENDER_SCALE=1.0" }
        "1440p-native" = [pscustomobject]@{ Key = "1440p-native"; Label = "1440p native";               PlayRes = "";           Output = "2560x1440"; RenderScale = "1.0"; Note = "Sets VICTORY_OUTPUT=2560x1440, VICTORY_RENDER_SCALE=1.0" }
        "4k-native"    = [pscustomobject]@{ Key = "4k-native";    Label = "4K native OUTPUT";           PlayRes = "";           Output = "3840x2160"; RenderScale = "1.0"; Note = "Sets VICTORY_OUTPUT=3840x2160, VICTORY_RENDER_SCALE=1.0" }
    }
}

function New-SandBarSettings {
    # Defaults: the SandBar play preset, saves kept, run logs off (so evidence too; shots every
    # 30 s once both are on), guard 0.6 GB, the PR tester's lock watched, saves backed up before
    # each launch (newest 10 kept).
    $settings = [ordered]@{
        Exe = ""; Preset = ""; Console = ""; RayTracing = $false; Resolution = "default"; KeepLogs = $false; AdvancedLogging = $false; LogLevel = "warn"
        SaveChoice = "keep"; Evidence = $false; ShotEvery = 30; GuardOn = $true; GuardGB = 0.6
        RecordPipelines = $false; LockFiles = (Get-DefaultLockFiles); BackupOn = $true; BackupKeep = 10
        # MetricsPrompted stays true: SandBar never pops a metrics/diagnostics opt-in.
        Switches = @(); DisclaimerAccepted = ""; MetricsPrompted = $true; IncludeScreenshots = $false; LogsDir = ""
    }
    Set-SettingsPreset -Settings $settings -Preset (Get-DefaultPresetName)
    $settings
}

function Set-SettingsPreset($Settings, [string]$Preset) {
    # Replaces console, ray tracing and the whole grid. Ask first if Get-CustomSwitchRows is not empty.
    $presets = Get-SandBarPresets
    if (-not $presets.Contains($Preset)) { throw "unknown preset '$Preset'" }
    $p = $presets[$Preset]
    $Settings.Preset = $Preset
    $Settings.Console = $p.Console
    $Settings.RayTracing = $p.RayTracing
    $Settings.Switches = ConvertTo-SwitchRows $p.Switches
}

function Get-GridTable($Settings) {
    # The grid's non-empty rows as name -> value (trimmed). A repeated name keeps its last value,
    # as the environment would.
    $table = [ordered]@{}
    foreach ($s in @($Settings.Switches)) {
        $name = ([string]$s.Name).Trim()
        if ($name -ne "") { $table[$name] = ([string]$s.Value).Trim() }
    }
    $table
}

function Get-CustomSwitchRows($Settings) {
    # The grid rows that are not part of the settings' preset as it is (added names or changed
    # values): what picking another preset would drop.
    $presets = Get-SandBarPresets
    $base = [ordered]@{}
    if ($presets.Contains([string]$Settings.Preset)) { $base = $presets[[string]$Settings.Preset].Switches }
    $grid = Get-GridTable $Settings
    @($grid.Keys | Where-Object { -not $base.Contains($_) -or $base[$_] -cne $grid[$_] } | ForEach-Object { New-SwitchRow $_ $grid[$_] })
}

function Test-PresetModified($Settings) {
    # True when the grid differs from the preset's switch set (order does not matter).
    $presets = Get-SandBarPresets
    if (-not $presets.Contains([string]$Settings.Preset)) { return $true }
    $base = $presets[[string]$Settings.Preset].Switches
    $grid = Get-GridTable $Settings
    if ($grid.Count -ne $base.Count) { return $true }
    foreach ($k in $base.Keys) { if (-not $grid.Contains($k) -or $grid[$k] -cne $base[$k]) { return $true } }
    $false
}

function Test-SwitchName([string]$Name) {
    $Name -cmatch (Get-SwitchNamePattern)
}

function Get-SettingsProblems($Settings) {
    # Every reason the settings cannot be launched, as plain sentences; empty when they are fine.
    $problems = New-Object System.Collections.Generic.List[string]
    $reserved = Get-ReservedSwitches
    $pattern = Get-SwitchNamePattern
    $seen = @{}
    $row = 0
    foreach ($s in @($Settings.Switches)) {
        $row++
        $name = ([string]$s.Name).Trim(); $value = ([string]$s.Value).Trim()
        if ($name -eq "" -and $value -eq "") { continue }
        if ($name -eq "") { $problems.Add("Switch row ${row}: it has a value but no switch name."); continue }
        if (-not (Test-SwitchName $name)) {
            $problems.Add("Switch row ${row}: '$name' is not a switch name. Names are VICTORY_ followed by capital letters, digits or _ (pattern $pattern).")
            continue
        }
        if ($reserved.Contains($name)) { $problems.Add("Switch row ${row}: $name $($reserved[$name]), so it cannot be set here."); continue }
        if ($seen.ContainsKey($name)) { $problems.Add("Switch row ${row}: $name is already set in row $($seen[$name])."); continue }
        $seen[$name] = $row
        if ($value -eq "") { $problems.Add("Switch row ${row}: $name has no value (delete the row to leave it unset).") }
    }
    if ((Get-Consoles) -notcontains $Settings.Console) { $problems.Add("Console profile '$($Settings.Console)' is not one of: $((Get-Consoles) -join ', ').") }
    if ((Get-LogLevels) -notcontains $Settings.LogLevel) { $problems.Add("Log level '$($Settings.LogLevel)' is not one of: $((Get-LogLevels) -join ', ').") }
    if (-not (Get-SaveChoices).Contains([string]$Settings.SaveChoice)) { $problems.Add("Save choice '$($Settings.SaveChoice)' is unknown.") }
    if ($Settings.ShotEvery -lt 1 -or $Settings.ShotEvery -gt 600) { $problems.Add("Screenshots every $($Settings.ShotEvery) s: pick 1 to 600 seconds.") }
    if ($Settings.GuardGB -lt 0.1 -or $Settings.GuardGB -gt 16) { $problems.Add("Memory guard $($Settings.GuardGB) GB: pick 0.1 to 16 GB.") }
    if ($Settings.BackupKeep -lt 1 -or $Settings.BackupKeep -gt 50) { $problems.Add("Keep $($Settings.BackupKeep) save backups: pick 1 to 50.") }
    foreach ($lock in @($Settings.LockFiles)) {
        if (-not (Test-FullFolderPath ([string]$lock))) { $problems.Add("Machine lock '$lock' is not a full path on a drive (like C:\jobs\busy.lock).") }
    }
    $problems
}

# ---------------------------------------------------------------- settings file

function Get-SettingRules {
    # How each loaded field is checked: Kind (bool | int | number | string | choice | path |
    # pathlist) and its range.
    # A value of the wrong kind or out of range falls back to the default.
    [ordered]@{
        Exe                = @{ Kind = "path" }
        Preset             = @{ Kind = "choice"; Allowed = @((Get-SandBarPresets).Keys) }
        Console            = @{ Kind = "choice"; Allowed = (Get-Consoles) }
        RayTracing         = @{ Kind = "bool" }
        Resolution         = @{ Kind = "choice"; Allowed = @((Get-SandBarResolutions).Keys) }
        KeepLogs           = @{ Kind = "bool" }
        AdvancedLogging    = @{ Kind = "bool" }
        LogLevel           = @{ Kind = "choice"; Allowed = (Get-LogLevels) }
        SaveChoice         = @{ Kind = "choice"; Allowed = @((Get-SaveChoices).Keys) }
        Evidence           = @{ Kind = "bool" }
        ShotEvery          = @{ Kind = "int"; Min = 1; Max = 600 }
        GuardOn            = @{ Kind = "bool" }
        GuardGB            = @{ Kind = "number"; Min = 0.1; Max = 16 }
        RecordPipelines    = @{ Kind = "bool" }
        LockFiles          = @{ Kind = "pathlist"; Max = (Get-MaxLockFiles) }
        BackupOn           = @{ Kind = "bool" }
        BackupKeep         = @{ Kind = "int"; Min = 1; Max = 50 }
        DisclaimerAccepted = @{ Kind = "string" }
        MetricsPrompted    = @{ Kind = "bool" }
        IncludeScreenshots = @{ Kind = "bool" }
        LogsDir            = @{ Kind = "path" }
    }
}

function ConvertTo-CheckedSetting($Value, $Rule) {
    # @(ok, value): the value in the field's own type, or ok = $false when it does not fit.
    $isNumber = $Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]
    switch ($Rule.Kind) {
        "bool" { if ($Value -is [bool]) { return @($true, $Value) } }
        "int" {
            if ($isNumber -and [double]$Value -eq [math]::Floor([double]$Value) -and [double]$Value -ge $Rule.Min -and [double]$Value -le $Rule.Max) { return @($true, [int]$Value) }
        }
        "number" {
            if ($isNumber -and [double]$Value -ge $Rule.Min -and [double]$Value -le $Rule.Max) { return @($true, [double]$Value) }
        }
        "choice" { if ($Value -is [string] -and $Rule.Allowed -ccontains $Value) { return @($true, $Value) } }
        "string" { if ($Value -is [string]) { return @($true, $Value) } }
        "path" { if ($Value -is [string] -and ($Value -eq "" -or (Test-FullFolderPath $Value))) { return @($true, $Value) } }
        "pathlist" {
            # A JSON list of full paths (it may be empty); one bad entry refuses the whole list.
            if ($Value -isnot [array] -or $Value.Count -gt $Rule.Max) { break }
            $paths = New-Object System.Collections.Generic.List[string]
            foreach ($item in $Value) {
                if ($item -isnot [string] -or -not (Test-FullFolderPath $item)) { return @($false, $null) }
                $paths.Add($item)
            }
            return @($true, $paths.ToArray())
        }
    }
    @($false, $null)
}

function Read-SandBarSettings([string]$Path, [string]$LegacyPath = "") {
    # Never throws. Reads sandbar-launcher-settings.json, or once an old launcher-settings.json when the new
    # file is missing. Every field is range-checked; a bad one keeps its default. An unknown preset
    # (every preset of the old launcher) brings the Team default's console, ray tracing and grid.
    # Returns Settings, Source (file | legacy | defaults) and FellBack (one sentence each).
    $settings = New-SandBarSettings
    $fellBack = New-Object System.Collections.Generic.List[string]
    $source = "defaults"
    $file = ""
    if ([IO.File]::Exists($Path)) { $file = $Path; $source = "file" }
    elseif ($LegacyPath -ne "" -and [IO.File]::Exists($LegacyPath)) { $file = $LegacyPath; $source = "legacy" }
    $saved = $null
    if ($file -ne "") {
        try { $saved = Read-JsonFile $file } catch { $fellBack.Add("Could not read $file ($($_.Exception.Message)); default settings used.") }
    }
    if ($null -ne $saved) {
        $props = $saved.PSObject.Properties
        $rules = Get-SettingRules
        $presetName = ""
        if ($null -ne $props["Preset"]) { $presetName = [string]$props["Preset"].Value }
        # SandBar / early SandBar preset titles.
        $presetAliases = @{
            "Team default (Series X, ray tracing on)" = (Get-DefaultPresetName)
            "Team safe mode"                          = "SandBar safe mode"
        }
        if ($presetAliases.ContainsKey($presetName)) { $presetName = $presetAliases[$presetName] }
        $knownPreset = (Get-SandBarPresets).Contains($presetName)
        foreach ($key in $rules.Keys) {
            $prop = $props[$key]
            if ($null -eq $prop) { continue }
            # An unknown preset leaves console and ray tracing to the default preset as well.
            if (-not $knownPreset -and $key -in "Preset", "Console", "RayTracing") { continue }
            $raw = $prop.Value
            if ($key -eq "Preset") { $raw = $presetName }
            $checked = ConvertTo-CheckedSetting $raw $rules[$key]
            if ($checked[0]) { $settings[$key] = $checked[1] }
            else { $fellBack.Add("$key '$($prop.Value)' is not valid; the default '$($settings[$key])' is used.") }
        }
        if (-not $knownPreset) {
            if ($presetName -ne "") { $fellBack.Add("Preset '$presetName' no longer exists; '$(Get-DefaultPresetName)' is used, with its switches.") }
        } elseif ($null -ne $props["Switches"]) {
            $rows = New-Object System.Collections.Generic.List[object]
            $dropped = 0
            foreach ($r in @($props["Switches"].Value)) {
                if ($null -ne $r -and $null -ne $r.PSObject.Properties["Name"] -and $null -ne $r.PSObject.Properties["Value"]) { $rows.Add((New-SwitchRow ([string]$r.Name) ([string]$r.Value))) }
                else { $dropped++ }
            }
            $settings.Switches = $rows.ToArray()
            if ($dropped -gt 0) { $fellBack.Add("$dropped switch row(s) without a Name and Value were dropped.") }
        }
    }
    [pscustomobject]@{ Settings = $settings; Source = $source; FellBack = $fellBack.ToArray() }
}

function Save-SandBarSettings($Settings, [string]$Path) {
    $out = [ordered]@{}
    foreach ($key in $Settings.Keys) { $out[$key] = $Settings[$key] }
    $out.Switches = @(@($Settings.Switches) | ForEach-Object { [ordered]@{ Name = [string]$_.Name; Value = [string]$_.Value } })
    # Always a list in the file, also when it holds one path or none.
    $out.LockFiles = [string[]]@(@($Settings.LockFiles) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ })
    Write-JsonFile $out $Path
}

# ---------------------------------------------------------------- the game process

function Get-GameEnvironment($Settings, $Folders) {
    # Only KEPT paths / log for the child: `victory play` clears every other VICTORY_* and
    # applies play.rs SETTINGS, then --set from Get-GameArguments. Putting the switch grid
    # here would be wiped.
    $envs = [ordered]@{}
    if (-not $Settings.KeepLogs) {
        $envs["VICTORY_LOG"] = "warn"
    } elseif ($Settings.AdvancedLogging) {
        $envs["VICTORY_LOG"] = "debug"
    } else {
        $envs["VICTORY_LOG"] = [string]$Settings.LogLevel
    }
    $envs["VICTORY_GAME_DIR"] = [string]$Folders.GameDir
    $envs["VICTORY_CACHE_DIR"] = [string]$Folders.CacheDir
    $envs["VICTORY_DATA_DIR"] = [string]$Folders.DataDir
    if ([string]$Folders.FidelityFxDir -ne "") { $envs["VICTORY_FIDELITYFX_DIR"] = [string]$Folders.FidelityFxDir }
    $envs
}

function Get-LaunchSetOverrides($Settings) {
    # Diff of the switch grid against play.rs SETTINGS, plus launcher controls that play
    # would otherwise clear (ray tracing, OUTPUT modes, DRED, pipeline book off).
    $base = Get-PlayDefaults
    $grid = Get-GridTable $Settings
    $sets = [ordered]@{}
    foreach ($k in @($grid.Keys)) {
        if (-not $base.Contains($k) -or [string]$base[$k] -cne [string]$grid[$k]) {
            $sets[$k] = [string]$grid[$k]
        }
    }
    # Safe mode drops THIN / JOIN_PARTS / UPLOAD_AHEAD from the grid; force them off so
    # play's SETTINGS cannot put them back.
    foreach ($k in @("VICTORY_THIN", "VICTORY_JOIN_PARTS", "VICTORY_UPLOAD_AHEAD")) {
        if ($base.Contains($k) -and -not $grid.Contains($k)) { $sets[$k] = "0" }
    }
    if ($Settings.RayTracing) { $sets["VICTORY_BVH_BUILDER"] = "1" }
    else { $sets["VICTORY_BVH_BUILDER"] = "0" }
    $resKey = ""
    if ($Settings.Contains("Resolution")) { $resKey = [string]$Settings.Resolution }
    $resModes = Get-SandBarResolutions
    if ($resKey -ne "" -and $resModes.Contains($resKey)) {
        $mode = $resModes[$resKey]
        if ([string]$mode.Output -ne "") { $sets["VICTORY_OUTPUT"] = [string]$mode.Output }
        if ([string]$mode.RenderScale -ne "") { $sets["VICTORY_RENDER_SCALE"] = [string]$mode.RenderScale }
    }
    if ($Settings.KeepLogs -and $Settings.AdvancedLogging) { $sets["VICTORY_D3D12_DRED"] = "light" }
    # RecordPipelines on reinforces PIPELINE_BOOK (already 1 in play SETTINGS). Off leaves the
    # play default alone — do not force 0.
    if ($Settings.Contains("RecordPipelines") -and $Settings.RecordPipelines) {
        $sets["VICTORY_PIPELINE_BOOK"] = "1"
    }
    $sets
}

function Format-PlayArg([string]$Value) {
    # Quote empty values, whitespace, quotes, and bare drive roots (`D:\.`).
    if ($null -eq $Value) { return '""' }
    if ($Value -eq "" -or $Value -match '[\s"]' -or $Value -match '^[A-Za-z]:\\\.?$') {
        return '"' + ($Value -replace '"', '\"') + '"'
    }
    $Value
}

function Test-FpsLogged($Settings) {
    # True when the run's log carries the fps lines the Play page reads: run logs on, and the log
    # at info or above.
    [bool]$Settings.KeepLogs -and ($Settings.LogLevel -eq "info" -or [bool]$Settings.AdvancedLogging)
}

function Get-GameArguments($Settings, $Folders) {
    # `victory play` clears non-KEPT env and applies play.rs SETTINGS, so console / RT /
    # resolution / grid diffs must arrive as CLI flags and --set (not only in the environment).
    $parts = New-Object System.Collections.Generic.List[string]
    [void]$parts.Add("play")
    $gameExe = [IO.Path]::Combine($Folders.GameDir, (Get-GameExeName))
    [void]$parts.Add((Format-PlayArg $gameExe))
    if ([string]$Settings.Console -eq "series-s") { [void]$parts.Add("--series-s") }
    $resKey = ""
    if ($Settings.Contains("Resolution")) { $resKey = [string]$Settings.Resolution }
    $resModes = Get-SandBarResolutions
    if ($resKey -ne "" -and $resModes.Contains($resKey) -and [string]$resModes[$resKey].PlayRes -ne "") {
        [void]$parts.Add("--res")
        [void]$parts.Add((Format-PlayArg ([string]$resModes[$resKey].PlayRes)))
    }
    $overrides = Get-LaunchSetOverrides $Settings
    foreach ($k in @($overrides.Keys)) {
        [void]$parts.Add("--set")
        [void]$parts.Add((Format-PlayArg "$k=$($overrides[$k])"))
    }
    ($parts -join " ")
}
