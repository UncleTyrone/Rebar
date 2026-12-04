# lib/Core.ps1: folders, settings, presets, switch grid rules, the game environment and JSON I/O.
# Functions only; Rebar.ps1 dot-sources this file. Nothing here touches the UI, the firewall
# or the registry.

function Get-RecommendedSettingsLead([string]$SavedFor, [string]$Version) {
    # $null when this launcher version was already answered. The first answer and
    # each later version ask again; the player's settings stay unless they agree.
    if ($SavedFor -eq $Version) { return $null }
    if ([string]$SavedFor -eq "") {
        "These are the recommended settings for this PC (rebar rig). Your settings stay unless you agree."
    } else {
        "Rebar was updated. These are the recommended settings for this PC now (rebar rig); your settings stay unless you agree."
    }
}

function Get-RebarVersion {
    # Same number as rebar.exe (`CARGO_PKG_VERSION` / workspace package). Disclaimer
    # shows again whenever this changes. Prefer the stamp written into the embedded
    # launcher; fall back to the repo Cargo.toml when running from source.
    $roots = New-Object System.Collections.Generic.List[string]
    $here = $null
    try {
        $file = $MyInvocation.MyCommand.ScriptBlock.File
        if ($file) { $here = Split-Path -Parent $file }
    } catch { }
    if (-not $here) {
        try {
            $cmd = Get-Command Get-RebarVersion -CommandType Function -ErrorAction Stop
            if ($cmd.ScriptBlock.File) { $here = Split-Path -Parent $cmd.ScriptBlock.File }
        } catch { }
    }
    if ($here) {
        [void]$roots.Add((Split-Path -Parent $here)) # launcher\
        [void]$roots.Add($here) # launcher\lib
    }
    if ($PSScriptRoot) { [void]$roots.Add($PSScriptRoot) }
    if ((Test-Path variable:script:RebarApp) -and $script:RebarApp -and $script:RebarApp.ContainsKey("AppRoot") -and [string]$script:RebarApp.AppRoot -ne "") {
        [void]$roots.Add([string]$script:RebarApp.AppRoot)
    }
    foreach ($root in $roots) {
        $stamp = [IO.Path]::Combine($root, "EMBED_STAMP.txt")
        if ([IO.File]::Exists($stamp)) {
            $v = ([IO.File]::ReadAllText($stamp)).Trim()
            if ($v -match '^\d+\.\d+(\.\d+)?') { return $Matches[0] }
        }
        foreach ($cargo in @(
            [IO.Path]::GetFullPath([IO.Path]::Combine($root, "..\Cargo.toml")),
            [IO.Path]::Combine($root, "Cargo.toml")
        )) {
            if (-not [IO.File]::Exists($cargo)) { continue }
            $text = [IO.File]::ReadAllText($cargo)
            $m = [regex]::Match($text, '(?ms)\[workspace\.package\][^\[]*?^version\s*=\s*"([^"]+)"')
            if (-not $m.Success) { $m = [regex]::Match($text, '(?m)^version\s*=\s*"([^"]+)"') }
            if ($m.Success) { return $m.Groups[1].Value }
        }
    }
    "0.0.0"
}

function Get-GameExeName { "game_scarlett_master.exe" }

function Get-BuildExeNames { @("rebar.exe") }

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
    # Every key of rebar-folders.json, in file order.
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
        Root = "C:\Rebar"; GameDir = [IO.Path]::Combine([Environment]::GetFolderPath("Desktop"), "Game Files")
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
        if (-not (Test-FullFolderPath $value)) { $problems.Add("$($labels[$key]) '$value' is not a full path on a drive (like C:\Rebar).") }
    }
    $problems
}

function Read-RebarFolders([string]$Path, [string]$LegacyPath = "") {
    # Never throws. Reads rebar-folders.json, or once an old launcher-folders.json when the new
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

function Save-RebarFolders($Folders, [string]$Path) {
    $out = [ordered]@{}
    foreach ($key in Get-FolderKeys) { $out[$key] = [string]$Folders[$key] }
    Write-JsonFile $out $Path
}

function Get-RebarPaths($Folders) {
    # The files and folders that follow from the configured folders. Creates nothing.
    [pscustomobject]@{
        BuildsDir          = [IO.Path]::Combine($Folders.Root, "builds")
        RunsDir            = [IO.Path]::Combine($Folders.Root, "runs")
        SettingsPath       = [IO.Path]::Combine($Folders.Root, "rebar-launcher-settings.json")
        # Older installs used launcher-settings.json; migrate once into rebar-launcher-settings.json.
        LegacySettingsPath = [IO.Path]::Combine($Folders.Root, "launcher-settings.json")
        ConvertedSaveDir   = [IO.Path]::Combine($Folders.Root, "cgbj-save")
        SaveAsideDir       = [IO.Path]::Combine($Folders.Root, "save-aside")
        BackupsDir         = [IO.Path]::Combine($Folders.Root, "save-backups")
        OwnLock            = [IO.Path]::Combine($Folders.Root, "rebar.lock")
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
    (Get-RebarPaths $Folders).RunsDir
}

# ---------------------------------------------------------------- presets and switches

function Get-SwitchNamePattern { '^REBAR_[A-Z0-9_]+$' }

function Get-Consoles { @("series-x", "series-s") }

function Get-Players { @("1", "2", "3", "4") }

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
        REBAR_GAME_DIR       = "is the game folder (set in Settings, Folders)"
        REBAR_CACHE_DIR      = "is the cache folder (set in Settings, Folders)"
        REBAR_DATA_DIR       = "is the data folder (set in Settings, Folders or Player)"
        REBAR_GAMERTAG       = "is set by the Player (saves) row"
        REBAR_FIDELITYFX_DIR = "is the FidelityFX folder (set in Settings, Folders)"
        REBAR_BVH_BUILDER    = "is set by the Ray tracing toggle"
        REBAR_LOG            = "is set by Advanced logging and the Log level list"
        REBAR_D3D12_DRED     = "is set by Advanced logging"
    }
}

function Get-PlayDefaults {
    # Same set as apps/rebar/src/play.rs `SETTINGS`: upstream Rebar play defaults
    # + foxhound (TEXSPK_PASS_MS / PASSES_HOT / HELPER_PRIORITY / KEEP_SHOWN /
    # TITLE_PRIORITY_MAX) + this fork's cardpool stack. Not Darner's permanent GPU
    # SKIP paths (PAGE_BUFFERS, HEAP_TWIN, CBV_ALIGN, LEAVE_OUT hashes,
    # selective EXACT64, HEAP_SYNC at Darner values, TEXTURE_CATCHUP=1, NO_MIRROR).
    # TEX_PARK=1 is cardpool-safe (block gating only; no PARKED heaps).
    # REBAR_POOL_MIRROR stays at the Series S size here; `rebar play` raises it
    # to 2199 on Series X unless overridden with --set.
    [ordered]@{
        REBAR_THIN = "1"; REBAR_JOIN_PARTS = "8"; REBAR_RELAY = "2"; REBAR_RELAY_COPY = "1"
        REBAR_WIDE_BACK = "1"; REBAR_CARD_REHASH_RUNS = "1"; REBAR_JOIN_COPIES = "1"; REBAR_CARD_STEPS = "2"
        REBAR_CARD_BUFFERS_MIN_KB = "64"; REBAR_INDIRECT_WINDOW = "1"; REBAR_INDIRECT_BATCH = "2"
        REBAR_UPLOAD_AHEAD = "1"; REBAR_SHOW_AFTER = "1"; REBAR_KEEP_SHOWN = "2"; REBAR_MAP_THREADS = "1"
        REBAR_ASK_JOIN_COST = "1"
        REBAR_TEXSPK_PASS_MS = "8"; REBAR_PASSES_HOT = "1"; REBAR_HELPER_PRIORITY = "1"
        REBAR_TITLE_PRIORITY_MAX = "0"; REBAR_TITLE_AFFINITY = "free"
        REBAR_WC_NO_BACK = "1"; REBAR_WC_NO_BACK_MIN_KB = "1024"
        REBAR_NONCOHERENT_NO_BACK = "1"; REBAR_SOFT_VIEWS = "copies"; REBAR_WRITE_SITES = "auto"
        REBAR_TEXTURE_POOL = "1"; REBAR_RIPE_BLOCKS = "0"; REBAR_TEXTURE_NO_WAIT = "1"
        # Darner foliage recipe: POOL_SMALL=0, LEVELS_ON_DEMAND=0, SAMPLED_EVICT=0,
        # NO_NEUTRAL unset (not their tree fix). Fold-before-wave-wide is in rebar-shader.
        REBAR_TEXTURE_CATCHUP = "0"; REBAR_TEXTURE_STAGE_MS = "32"
        REBAR_AHEAD_CARD_PCT = "95"; REBAR_AHEAD_NORMAL = "1"; REBAR_BUFFERS_KEPT = "2048"
        REBAR_WAIT_RESIDENT = "textures"; REBAR_LEVELS_ON_DEMAND = "0"
        REBAR_TEX_PARK = "1"; REBAR_TEX_COMPACT = "1"; REBAR_POOL_TRIM = "1"
        REBAR_SLOT_EVICT_KEPT = "1"
        REBAR_PRELUDE_UPLOADS = "1"; REBAR_SHOW_NEW_LATER = "1"; REBAR_POOL_SMALL = "0"
        REBAR_TABLED_REREAD = "1"; REBAR_QUEUE_HOST_TEXTURES = "0"
        # HEAP_SYNC off here (Darner FIRST/AT_SUBMIT=1); Rebar waits were ~250 ms/frame.
        REBAR_HEAP_SYNC = "0"; REBAR_HEAP_SYNC_FIRST = "0"; REBAR_SYNC_IN_PLACE = "1"
        REBAR_SPANS_QUICK = "1"; REBAR_SYNC_FINE = "1"; REBAR_HEAP_SYNC_AT_SUBMIT = "0"
        REBAR_AMBIENT = "0.8"; REBAR_AMBIENT_AIR = "1"; REBAR_BVH_MISS = "1"; REBAR_NAN_SCRUB = "1"
        # Match play.rs EXACT64_NO_RT (two reflection CS). play upgrades to "1" when RT is on;
        # a hard "1" here would fold TemporalResolve1_Alpha with RT off (glass wash-out).
        REBAR_EARLY_DEPTH = "1"; REBAR_EXACT64 = "71883e40620a567a+7168dd781ca7efb9"; REBAR_PIPELINE_BOOK = "1"
        # Darner: workers not LOWEST-starved; slow list not 1/4-throttled at world entry.
        REBAR_PIPELINE_LOWEST = "0"; REBAR_PIPELINE_SLOW = "0"; REBAR_PIPELINE_WORKERS = "12"
        REBAR_PIPELINE_COMPUTE_WAIT_MS = "3000"
        REBAR_RT_BIG_ASIDE = "40000"
        REBAR_SLOT_EVICT = "1"; REBAR_SAMPLED_MARKS = "0"; REBAR_SAMPLED_EVICT = "0"
        REBAR_ALLOCATOR_TRIM = "1"; REBAR_BUDGET_PACK = "1"; REBAR_CARD_ALL = "1"
        REBAR_WAIT_SHARE = "1"; REBAR_QUIET_WAITS = "1"; REBAR_TEXTURE_SOFT_MB = "3000"
        REBAR_LAZY_COMPARE_MB = "64"; REBAR_LAZY_NARROW = "1"; REBAR_TABLE_SAME = "1"
        REBAR_CARD_CPU_FILE = "1"
        REBAR_CARD_POOLS = "185:38:47"; REBAR_HEAP_HOOKS = "1"; REBAR_CARD_FILLS = "1"
        REBAR_ARENA_UPLOAD = "1"; REBAR_LAND_IN_PLACE = "2"; REBAR_POOL_MIRROR = "1277"
        REBAR_POOL_MIRROR_TEXTURES = "1"; REBAR_POOL_BACK = "0"
        REBAR_POOL_COHERENT = "1"; REBAR_POOL_COHERENT_DIFF = "1"; REBAR_POOL_COHERENT_NARROW = "1"
        REBAR_NO_GUARDS = "1"; REBAR_COMING_AT_SUBMIT = "1"
        REBAR_SUBMIT_FRAMES = "2"; REBAR_SUBMIT_DEPTH = "128"
        REBAR_WINDOW_KB = "256"; REBAR_WINDOW_TAILS = "1"; REBAR_STREAM_BOUND = "1"
        REBAR_DYNAMIC_CHUNK = "256"; REBAR_DLSS_WINDOW_HOLD = "1"
    }
}

function Get-TeamSwitches([switch]$Safe) {
    # Play defaults for the switch grid. -Safe drops the newer submission paths
    # (THIN / JOIN_PARTS / UPLOAD_AHEAD) and forces UNDER_WIDE / LAND_ECHO off.
    $set = Get-PlayDefaults
    if ($Safe) {
        foreach ($k in @("REBAR_THIN", "REBAR_JOIN_PARTS", "REBAR_UPLOAD_AHEAD")) {
            if ($set.Contains($k)) { $set.Remove($k) }
        }
        $set["REBAR_UNDER_WIDE"] = "0"
        $set["REBAR_LAND_ECHO"] = "0"
    }
    $set
}

function Get-DefaultPresetName { "Rebar default (Series X, ray tracing on)" }

function Get-RebarPresets {
    # Game settings only: console, ray tracing and the switch grid. The launcher options (save,
    # evidence, guard, logging) are left as they are when a preset is picked.
    $team = Get-TeamSwitches
    $presets = [ordered]@{}
    $presets[(Get-DefaultPresetName)] = [pscustomobject]@{ Console = "series-x"; RayTracing = $true; Switches = $team; Note = "rebar play SETTINGS (Rebar + foxhound + cardpool)" }
    $presets["Rebar safe mode"] = [pscustomobject]@{ Console = "series-x"; RayTracing = $true; Switches = (Get-TeamSwitches -Safe); Note = "Without THIN / JOIN_PARTS / UPLOAD_AHEAD; UNDER_WIDE and LAND_ECHO off" }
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

function Get-RebarResolutions {
    # Resolution modes. "default" matches `rebar play` (--res 1440 → REBAR_NATIVE_1440P).
    # Other rows set REBAR_OUTPUT / REBAR_RENDER_SCALE via --set (play clears non-KEPT env).
    [ordered]@{
        "default"      = [pscustomobject]@{ Key = "default";      Label = "1440p native (play default)"; PlayRes = "1440";       Output = "";          RenderScale = "";    Note = "rebar play --res 1440 (REBAR_NATIVE_1440P)" }
        "1080to1440"   = [pscustomobject]@{ Key = "1080to1440";   Label = "1080p -> 1440p";              PlayRes = "1080to1440"; Output = "";          RenderScale = "";    Note = "rebar play --res 1080to1440" }
        "4k"           = [pscustomobject]@{ Key = "4k";           Label = "4K (stock)";                 PlayRes = "4k";         Output = "";          RenderScale = "";    Note = "rebar play --res 4k" }
        "720p-1080p"   = [pscustomobject]@{ Key = "720p-1080p";   Label = "720p -> 1080p";              PlayRes = "";           Output = "1920x1080"; RenderScale = "";    Note = "Sets REBAR_OUTPUT=1920x1080 (2/3 scale)" }
        "960p-1440p"   = [pscustomobject]@{ Key = "960p-1440p";   Label = "960p -> 1440p";              PlayRes = "";           Output = "2560x1440"; RenderScale = "";    Note = "Sets REBAR_OUTPUT=2560x1440 (2/3 scale)" }
        "480p-720p"    = [pscustomobject]@{ Key = "480p-720p";    Label = "480p -> 720p";               PlayRes = "";           Output = "1280x720";  RenderScale = "";    Note = "Sets REBAR_OUTPUT=1280x720 (2/3 scale)" }
        "1080p-native" = [pscustomobject]@{ Key = "1080p-native"; Label = "1080p native";               PlayRes = "";           Output = "1920x1080"; RenderScale = "1.0"; Note = "Sets REBAR_OUTPUT=1920x1080, REBAR_RENDER_SCALE=1.0" }
        "1440p-native" = [pscustomobject]@{ Key = "1440p-native"; Label = "1440p native";               PlayRes = "";           Output = "2560x1440"; RenderScale = "1.0"; Note = "Sets REBAR_OUTPUT=2560x1440, REBAR_RENDER_SCALE=1.0" }
        "4k-native"    = [pscustomobject]@{ Key = "4k-native";    Label = "4K native OUTPUT";           PlayRes = "";           Output = "3840x2160"; RenderScale = "1.0"; Note = "Sets REBAR_OUTPUT=3840x2160, REBAR_RENDER_SCALE=1.0" }
    }
}

function New-RebarSettings {
    # Defaults: the Rebar play preset, saves kept, run logs off (so evidence too; shots every
    # 30 s once both are on), guard 0.6 GB, the PR tester's lock watched, saves backed up before
    # each launch (newest 10 kept).
    $settings = [ordered]@{
        Exe = ""; Preset = ""; Console = ""; RayTracing = $false; Resolution = "default"; BorderlessFullscreen = $false; KeepLogs = $false; AdvancedLogging = $false; LogLevel = "warn"
        # Player 1 keeps Folders.DataDir / %LOCALAPPDATA%\rebar\data; 2-4 get data-profileN + REBAR_GAMERTAG.
        Player = "1"
        SaveChoice = "keep"; Evidence = $false; ShotEvery = 30; GuardOn = $true; GuardGB = 0.6
        RecordPipelines = $false; LockFiles = (Get-DefaultLockFiles); BackupOn = $true; BackupKeep = 10
        # MetricsPrompted stays true: Rebar never pops a metrics/diagnostics opt-in.
        Switches = @(); DisclaimerAccepted = ""; MetricsPrompted = $true; IncludeScreenshots = $false; LogsDir = ""
        # Launcher version the recommended-settings prompt was answered for (empty: not yet).
        RecommendedFor = ""
    }
    Set-SettingsPreset -Settings $settings -Preset (Get-DefaultPresetName)
    $settings
}

function Set-SettingsPreset($Settings, [string]$Preset) {
    # Replaces console, ray tracing and the whole grid. Ask first if Get-CustomSwitchRows is not empty.
    $presets = Get-RebarPresets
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
    $presets = Get-RebarPresets
    $base = [ordered]@{}
    if ($presets.Contains([string]$Settings.Preset)) { $base = $presets[[string]$Settings.Preset].Switches }
    $grid = Get-GridTable $Settings
    @($grid.Keys | Where-Object { -not $base.Contains($_) -or $base[$_] -cne $grid[$_] } | ForEach-Object { New-SwitchRow $_ $grid[$_] })
}

function Test-PresetModified($Settings) {
    # True when the grid differs from the preset's switch set (order does not matter).
    $presets = Get-RebarPresets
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
            $problems.Add("Switch row ${row}: '$name' is not a switch name. Names are REBAR_ followed by capital letters, digits or _ (pattern $pattern).")
            continue
        }
        if ($reserved.Contains($name)) { $problems.Add("Switch row ${row}: $name $($reserved[$name]), so it cannot be set here."); continue }
        if ($seen.ContainsKey($name)) { $problems.Add("Switch row ${row}: $name is already set in row $($seen[$name])."); continue }
        $seen[$name] = $row
        if ($value -eq "") { $problems.Add("Switch row ${row}: $name has no value (delete the row to leave it unset).") }
    }
    if ((Get-Consoles) -notcontains $Settings.Console) { $problems.Add("Console profile '$($Settings.Console)' is not one of: $((Get-Consoles) -join ', ').") }
    if ((Get-Players) -notcontains [string]$Settings.Player) { $problems.Add("Player '$($Settings.Player)' is not one of: $((Get-Players) -join ', ').") }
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
        Preset             = @{ Kind = "choice"; Allowed = @((Get-RebarPresets).Keys) }
        Console            = @{ Kind = "choice"; Allowed = (Get-Consoles) }
        RayTracing         = @{ Kind = "bool" }
        Player             = @{ Kind = "choice"; Allowed = (Get-Players) }
        Resolution         = @{ Kind = "choice"; Allowed = @((Get-RebarResolutions).Keys) }
        BorderlessFullscreen = @{ Kind = "bool" }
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
        RecommendedFor     = @{ Kind = "string" }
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

function Read-RebarSettings([string]$Path, [string]$LegacyPath = "") {
    # Never throws. Reads rebar-launcher-settings.json, or once an old launcher-settings.json when the new
    # file is missing. Every field is range-checked; a bad one keeps its default. An unknown preset
    # (every preset of the old launcher) brings the Team default's console, ray tracing and grid.
    # Returns Settings, Source (file | legacy | defaults) and FellBack (one sentence each).
    $settings = New-RebarSettings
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
        # Rebar / early Rebar preset titles.
        $presetAliases = @{
            "Team default (Series X, ray tracing on)" = (Get-DefaultPresetName)
            "Team safe mode"                          = "Rebar safe mode"
        }
        if ($presetAliases.ContainsKey($presetName)) { $presetName = $presetAliases[$presetName] }
        $knownPreset = (Get-RebarPresets).Contains($presetName)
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

function Save-RebarSettings($Settings, [string]$Path) {
    $out = [ordered]@{}
    foreach ($key in $Settings.Keys) { $out[$key] = $Settings[$key] }
    $out.Switches = @(@($Settings.Switches) | ForEach-Object { [ordered]@{ Name = [string]$_.Name; Value = [string]$_.Value } })
    # Always a list in the file, also when it holds one path or none.
    $out.LockFiles = [string[]]@(@($Settings.LockFiles) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ })
    Write-JsonFile $out $Path
}

# ---------------------------------------------------------------- the game process

function Get-GameEnvironment($Settings, $Folders) {
    # Only KEPT paths / log for the child: `rebar play` clears every other REBAR_* and
    # applies play.rs SETTINGS, then --set from Get-GameArguments. Putting the switch grid
    # here would be wiped.
    $envs = [ordered]@{}
    if (-not $Settings.KeepLogs) {
        $envs["REBAR_LOG"] = "warn"
    } elseif ($Settings.AdvancedLogging) {
        $envs["REBAR_LOG"] = "debug"
    } else {
        $envs["REBAR_LOG"] = [string]$Settings.LogLevel
    }
    $envs["REBAR_GAME_DIR"] = [string]$Folders.GameDir
    $envs["REBAR_CACHE_DIR"] = [string]$Folders.CacheDir
    $envs["REBAR_DATA_DIR"] = [string]$Folders.DataDir
    # Players 2-4: saves and settings in a data folder of their own (beside Player 1's data).
    $player = [string]$Settings.Player
    if ($player -eq "2" -or $player -eq "3" -or $player -eq "4") {
        $local = [Environment]::GetFolderPath("LocalApplicationData")
        $envs["REBAR_DATA_DIR"] = [IO.Path]::Combine($local, "rebar", "data-profile$player")
        $envs["REBAR_GAMERTAG"] = "Player $player"
    }
    if ([string]$Folders.FidelityFxDir -ne "") { $envs["REBAR_FIDELITYFX_DIR"] = [string]$Folders.FidelityFxDir }
    # Profile search root: this launcher's folder (rebar.exe's folder is searched too).
    $launcherDir = Split-Path -Parent $PSScriptRoot
    if ($launcherDir) { $envs["REBAR_LAUNCHER_DIR"] = [string]$launcherDir }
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
    foreach ($k in @("REBAR_THIN", "REBAR_JOIN_PARTS", "REBAR_UPLOAD_AHEAD")) {
        if ($base.Contains($k) -and -not $grid.Contains($k)) { $sets[$k] = "0" }
    }
    if ($Settings.RayTracing) { $sets["REBAR_BVH_BUILDER"] = "1" }
    else { $sets["REBAR_BVH_BUILDER"] = "0" }
    if ($Settings.Contains("BorderlessFullscreen") -and $Settings.BorderlessFullscreen) {
        $sets["REBAR_FULLSCREEN"] = "1"
    } else {
        $sets["REBAR_FULLSCREEN"] = "0"
    }
    $resKey = ""
    if ($Settings.Contains("Resolution")) { $resKey = [string]$Settings.Resolution }
    $resModes = Get-RebarResolutions
    if ($resKey -ne "" -and $resModes.Contains($resKey)) {
        $mode = $resModes[$resKey]
        if ([string]$mode.Output -ne "") { $sets["REBAR_OUTPUT"] = [string]$mode.Output }
        if ([string]$mode.RenderScale -ne "") { $sets["REBAR_RENDER_SCALE"] = [string]$mode.RenderScale }
    }
    if ($Settings.KeepLogs -and $Settings.AdvancedLogging) { $sets["REBAR_D3D12_DRED"] = "light" }
    # RecordPipelines on reinforces PIPELINE_BOOK (already 1 in play SETTINGS). Off leaves the
    # play default alone — do not force 0.
    if ($Settings.Contains("RecordPipelines") -and $Settings.RecordPipelines) {
        $sets["REBAR_PIPELINE_BOOK"] = "1"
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
    # `rebar play` clears non-KEPT env and applies play.rs SETTINGS, so console / RT /
    # resolution / grid diffs must arrive as CLI flags and --set (not only in the environment).
    $parts = New-Object System.Collections.Generic.List[string]
    [void]$parts.Add("play")
    $gameExe = [IO.Path]::Combine($Folders.GameDir, (Get-GameExeName))
    [void]$parts.Add((Format-PlayArg $gameExe))
    if ([string]$Settings.Console -eq "series-s") { [void]$parts.Add("--series-s") }
    $resKey = ""
    if ($Settings.Contains("Resolution")) { $resKey = [string]$Settings.Resolution }
    $resModes = Get-RebarResolutions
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
