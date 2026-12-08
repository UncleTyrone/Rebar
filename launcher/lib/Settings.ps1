# lib/Settings.ps1: the launcher's settings model, layered on the live reference (Reference.ps1).
#
# A profile (a larp .bat file) is the recommendation. The launcher keeps only what the user changed
# against it:
#   Preset     the profile id (the .bat file's name without ".bat")
#   Console    the console the run uses ("" in the file = the profile's)
#   Overrides  name -> value: a switch (REBAR_*) or run flag (--name) set or changed by the user
#   Unset      names the profile recommends that the user removed
# In memory Settings.Switches is the effective list (recommendation + deltas) and Settings.Console
# the effective console; Save-RebarSettings writes the deltas and Read-RebarSettings rebuilds the
# effective list from the profile as it is NOW, so a changed larp recommendation reaches every user
# who did not override that switch. Functions only; ASCII only.

# ---------------------------------------------------------------- version, exe, folders

function Get-RebarVersion {
    # Rebar's version (status bar, logs bundle, run records). Preference: EMBED_STAMP.txt or version.txt written
    # into the launcher payload (rebar.exe's version), else the repository's Cargo.toml (running
    # from source), else 0.0.0.
    $roots = New-Object System.Collections.Generic.List[string]
    $here = $null
    try {
        $file = $MyInvocation.MyCommand.ScriptBlock.File
        if ($file) { $here = Split-Path -Parent $file }
    } catch { }
    if ($here) {
        [void]$roots.Add((Split-Path -Parent $here))   # launcher\
        [void]$roots.Add($here)                        # launcher\lib
    }
    if ($PSScriptRoot) { [void]$roots.Add($PSScriptRoot) }
    if ((Test-Path variable:script:RebarApp) -and $script:RebarApp -and $script:RebarApp.ContainsKey("AppRoot") -and [string]$script:RebarApp.AppRoot -ne "") {
        [void]$roots.Add([string]$script:RebarApp.AppRoot)
    }
    foreach ($root in $roots) {
        foreach ($name in @("EMBED_STAMP.txt", "version.txt")) {
            $stamp = [IO.Path]::Combine($root, $name)
            if ([IO.File]::Exists($stamp)) {
                $v = ([IO.File]::ReadAllText($stamp)).Trim()
                if ($v -match '^\d+\.\d+(\.\d+)?') { return $Matches[0] }
            }
        }
        foreach ($cargo in @([IO.Path]::GetFullPath([IO.Path]::Combine($root, "..\Cargo.toml")), [IO.Path]::Combine($root, "Cargo.toml"))) {
            if (-not [IO.File]::Exists($cargo)) { continue }
            $text = [IO.File]::ReadAllText($cargo)
            $m = [regex]::Match($text, '(?ms)\[workspace\.package\][^\[]*?^version\s*=\s*"([^"]+)"')
            if (-not $m.Success) { $m = [regex]::Match($text, '(?m)^version\s*=\s*"([^"]+)"') }
            if ($m.Success) { return $m.Groups[1].Value }
        }
    }
    "0.0.0"
}

function Get-RebarHomeDir {
    # %LOCALAPPDATA%\rebar: where the embedded launcher is extracted and where it keeps its folders file.
    # REBAR_LAUNCHER_HOME overrides it (the self-test points it at a temp folder).
    if ([string]$env:REBAR_LAUNCHER_HOME -ne "") { return [string]$env:REBAR_LAUNCHER_HOME }
    [IO.Path]::Combine([Environment]::GetFolderPath("LocalApplicationData"), "rebar")
}

function Test-EmbeddedLauncherAppRoot([string]$AppRoot) {
    # True when AppRoot is the extract tree (%LOCALAPPDATA%\rebar\launcher), which rebar.exe
    # deletes and rewrites whenever the embedded payload changes.
    if ([string]$env:REBAR_EMBEDDED_LAUNCHER -eq "1") { return $true }
    if ([string]$AppRoot -eq "") { return $false }
    try {
        $homeLaunch = [IO.Path]::GetFullPath([IO.Path]::Combine((Get-RebarHomeDir), "launcher")).TrimEnd('\')
        $app = [IO.Path]::GetFullPath($AppRoot).TrimEnd('\')
        return [string]::Equals($homeLaunch, $app, [StringComparison]::OrdinalIgnoreCase)
    } catch { return $false }
}

function Get-DefaultFoldersConfigPath([string]$AppRoot) {
    # Durable rebar-folders.json: never under the extract tree (wiped on every rebuild).
    if (Test-EmbeddedLauncherAppRoot $AppRoot) { return [IO.Path]::Combine((Get-RebarHomeDir), "rebar-folders.json") }
    [IO.Path]::Combine($AppRoot, "rebar-folders.json")
}

function Resolve-RebarExe([string]$AppRoot = "", [string]$Explicit = "") {
    # The rebar.exe this launcher belongs to: -RebarExe (Explicit), REBAR_LAUNCHER_EXE (set by the
    # process that started the launcher), the old REBAR_BUILD_EXE, then a rebar.exe beside the
    # launcher or in its parent folders (also under bin\). "" when there is none.
    if ($AppRoot -eq "") { $AppRoot = Get-LauncherDir }
    foreach ($cand in @($Explicit, [string]$env:REBAR_LAUNCHER_EXE, [string]$env:REBAR_BUILD_EXE)) {
        if ($cand -ne "" -and [IO.File]::Exists($cand)) { return [IO.Path]::GetFullPath($cand) }
    }
    $dir = $AppRoot
    for ($i = 0; $i -lt 4 -and $dir -ne "" -and $null -ne $dir; $i++) {
        foreach ($rel in @("rebar.exe", "bin\rebar.exe")) {
            $p = [IO.Path]::Combine($dir, $rel)
            if ([IO.File]::Exists($p)) { return $p }
        }
        $dir = [IO.Path]::GetDirectoryName($dir)
    }
    ""
}

function Get-PackageRootForExe([string]$Exe) {
    # X for X\bin\rebar.exe (the runtime folder layout), else "".
    if ($Exe -eq "") { return "" }
    $dir = [IO.Path]::GetDirectoryName($Exe)
    if ($null -eq $dir -or -not [string]::Equals([IO.Path]::GetFileName($dir), "bin", [StringComparison]::OrdinalIgnoreCase)) { return "" }
    $parent = [IO.Path]::GetDirectoryName($dir)
    if ($null -eq $parent) { "" } else { $parent }
}

function Get-DefaultFolders {
    # [IO.Path]::Combine, not Join-Path, for every folder here: Join-Path throws when the drive is
    # not there, and a missing folder is a normal case.
    $root = Get-PackageRootForExe (Resolve-RebarExe)
    if ($root -eq "" -or -not (Test-FullFolderPath $root)) { $root = "C:\Rebar" }
    $game = [IO.Path]::Combine([Environment]::GetFolderPath("Desktop"), "Game Files")
    $file = [IO.Path]::Combine($root, "game-dir.txt")   # the runtime folder's own record of the game folder
    if ([IO.File]::Exists($file)) {
        try {
            $line = Format-FolderPath (([IO.File]::ReadAllLines($file) | Select-Object -First 1))
            if (Test-FullFolderPath $line) { $game = $line }
        } catch { }
    }
    $folders = [ordered]@{ Root = $root; GameDir = $game; SourceDir = ""; FidelityFxDir = ""; DataDir = ""; CacheDir = "" }
    Resolve-FolderDefaults $folders
}

function Resolve-FolderDefaults($Folders) {
    # An empty DataDir or CacheDir is <Root>\data or <Root>\cache, as the larp launchers set them.
    if ([string]$Folders.DataDir -eq "") { $Folders.DataDir = [IO.Path]::Combine($Folders.Root, "data") }
    if ([string]$Folders.CacheDir -eq "") { $Folders.CacheDir = [IO.Path]::Combine($Folders.Root, "cache") }
    $Folders
}

function Get-FolderProblems($Folders) {
    # Every reason the folders cannot be used, as plain sentences; empty when they are fine.
    # SourceDir and FidelityFxDir may be empty (they are optional).
    $problems = New-Object System.Collections.Generic.List[string]
    $labels = @{ Root = "Rebar folder"; GameDir = "Game folder"; SourceDir = "Source folder"; FidelityFxDir = "FSR folder"; DataDir = "Data folder"; CacheDir = "Cache folder" }
    foreach ($key in Get-FolderKeys) {
        $value = [string]$Folders[$key]
        if ($value -eq "" -and $key -in "SourceDir", "FidelityFxDir") { continue }
        if (-not (Test-FullFolderPath $value)) { $problems.Add("$($labels[$key]) '$value' is not a full path on a drive (like C:\Rebar).") }
    }
    $problems
}

function Read-RebarFolders([string]$Path, [string]$LegacyPath = "") {
    # Never throws. Reads rebar-folders.json, or once an older launcher-folders.json when the new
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

function Get-RebarPaths($Folders) {
    # The files and folders that follow from the configured folders. Creates nothing.
    [pscustomobject]@{
        BuildsDir          = [IO.Path]::Combine($Folders.Root, "builds")
        PackageExe         = [IO.Path]::Combine($Folders.Root, "bin", "rebar.exe")
        RunsDir            = [IO.Path]::Combine($Folders.Root, "runs")
        SettingsPath       = [IO.Path]::Combine($Folders.Root, "rebar-launcher-settings.json")
        LegacySettingsPath = [IO.Path]::Combine($Folders.Root, "launcher-settings.json")
        ConvertedSaveDir   = [IO.Path]::Combine($Folders.Root, "cgbj-save")
        SaveAsideDir       = [IO.Path]::Combine($Folders.Root, "save-aside")
        BackupsDir         = [IO.Path]::Combine($Folders.Root, "save-backups")
        OwnLock            = [IO.Path]::Combine($Folders.Root, "rebar.lock")
        GameExe            = [IO.Path]::Combine($Folders.GameDir, (Get-GameExeName))
        GameDirFile        = [IO.Path]::Combine($Folders.Root, "game-dir.txt")
    }
}

function Get-SuggestedLogsDir($Folders, $Settings = $null) {
    # Saved custom LogsDir when set, else <GameDir>\logs when GameDir exists, else <Root>\runs.
    if ($null -ne $Settings -and $Settings.Contains("LogsDir") -and [string]$Settings.LogsDir -ne "") { return [string]$Settings.LogsDir }
    if ($null -ne $Folders -and [string]$Folders.GameDir -ne "" -and [IO.Directory]::Exists([string]$Folders.GameDir)) {
        return [IO.Path]::Combine([string]$Folders.GameDir, "logs")
    }
    [IO.Path]::Combine([string]$Folders.Root, "runs")
}

function Get-RunsDir($Folders, $Settings = $null) {
    # Where run folders/logs are written and read: saved LogsDir when set, else <Root>\runs.
    if ($null -ne $Settings -and $Settings.Contains("LogsDir") -and [string]$Settings.LogsDir -ne "") { return [string]$Settings.LogsDir }
    (Get-RebarPaths $Folders).RunsDir
}

# ---------------------------------------------------------------- small lists

function Get-Consoles {
    # The --console values larp documents and its profiles use (live). Empty when no reference.
    @(Get-ConsoleChoices (Get-Reference))
}

function Get-Players { @("1", "2", "3", "4") }

function Get-LogLevels { @("warn", "info") }

function Get-SaveChoices {
    [ordered]@{
        keep  = "Keep current saves"
        reset = "Continue from the converted save (resets it first)"
    }
}

function Get-LauncherDefaultsVersion {
    # Bump when the launcher's own saved choices must be thrown away (a changed meaning of a field).
    # The live recommendation needs no bump: deltas follow it.
    2
}

function Get-ReservedSwitches {
    # Names the grid may not set, because the launcher owns them.
    [ordered]@{
        REBAR_GAME_DIR     = "is the game folder (set in Settings, Folders)"
        REBAR_CACHE_DIR    = "is the cache folder (set in Settings, Folders)"
        REBAR_DATA_DIR     = "is the data folder (set in Settings, Folders or Player)"
        REBAR_LOG          = "is set by Advanced logging and the Log level list"
        REBAR_D3D12_DRED   = "is set by Advanced logging"
        REBAR_PERF_OVERLAY = "is set by the FPS overlay and F9 panel options"
        REBAR_PRELOAD      = "is a preload run: use Preload in Build & Tools"
    }
}

function Get-SwitchNamePattern { '^(REBAR_[A-Z0-9_]+|--[a-z][a-z0-9-]*)$' }

function Test-SwitchName([string]$Name) { $Name -cmatch (Get-SwitchNamePattern) }

# ---------------------------------------------------------------- profiles and the effective switch list

function Get-ProfileFlagMap($Reference) {
    # name -> catalog flag, for the run flags that take a value ([--stream-budget <MB>]).
    $map = @{}
    foreach ($f in @($Reference.Catalog.CliFlags)) { $map[[string]$f.name] = $f }
    $map
}

function Get-SystemRecommendations($Facts) {
    # What the launcher recommends for this PC, on top of the profile: Key, Value, Why. From the
    # GPU's name, VRAM, RAM and logical processors (Get-HardwareFacts); a fact it does not know
    # recommends nothing.
    $out = New-Object System.Collections.Generic.List[object]
    # AtLeast: a floor, not a value (a frame generation multiplier at or above it is met).
    $add = { param($k, $v, $why, $atLeast = $false) $out.Add([pscustomobject]@{ Key = $k; Value = $v; Why = $why; AtLeast = [bool]$atLeast }) }
    & $add "REBAR_FRAME_RATE" "1000" "No frame-rate cap in place of the title's 30."
    $gpu = [string]$Facts.Gpu
    $ram = [double]$Facts.RamGb
    $cores = 0
    if ($null -ne $Facts.PSObject.Properties["Cores"]) { $cores = [int]$Facts.Cores }
    if ($cores -ge 8 -and $ram -ge 32 -and $ram -ge 16 + 0.5 * [Math]::Min($cores, 32)) {
        & $add "REBAR_PRELOAD_THREADS" "full" "$cores logical processors and $ram GB of RAM: compile shaders on all of them (about 0.5 GB each)."
    } elseif ($ram -gt 0 -and $ram -lt 16) {
        & $add "REBAR_PRELOAD_THREADS" "medium" "Under 16 GB of RAM: half the processors compile shaders, to leave memory for the game."
    }
    if ($gpu -match 'NVIDIA.*RTX|GeForce RTX') {
        & $add "REBAR_UPSCALER" "dlss" "DLSS upscaling is sharper than the game's own upscaler, and it gives DLSS frame generation the depth and motion data it builds frames from."
        if ($gpu -match 'RTX\s*[45]0\d\d') {
            # DLSS frame generation needs an RTX 40 or 50 card; on RTX 20/30 the layer shows frames unchanged.
            & $add "REBAR_FRAME_GENERATOR" "dlss" "NVIDIA's own frame generation, which RTX 40 and 50 cards have the hardware for."
        }
        if ($gpu -match 'RTX\s*50\d\d') { & $add "REBAR_FRAME_GENERATION" "4x" "An RTX 50 card can generate three frames for every frame the game renders. 4x is the minimum worth running; higher is fine." $true }
        elseif ($gpu -match 'RTX\s*40\d\d') { & $add "REBAR_FRAME_GENERATION" "2x" "An RTX 40 card can generate one frame for every frame the game renders." $true }
        if ($gpu -match 'RTX\s*[45]0\d\d') {
            # The layer's own pacing judders at 3x and more (larp #1905, #2472); Streamline paces DLSS-G
            # itself, and needs 8 swap chain buffers for multi frame generation (with 4 it shows 1x).
            & $add "REBAR_FG_BACKEND" "streamline" "NVIDIA Streamline spaces the generated frames out evenly. The layer's own path does not, so at 3x and above motion judders and fast camera turns look choppy."
        }
    } elseif ($gpu -match 'AMD|Radeon') {
        & $add "REBAR_UPSCALER" "fsr" "An AMD card: FSR upscales."
    }
    $out.ToArray()
}

function Get-FrameGenerationMultiplier([string]$Value) {
    # REBAR_FRAME_GENERATION as the frames shown for each rendered one: 1 for off or unset, 2 to 6
    # for 2x..6x; the numbers as the switch reads them (0 off, 1 and 2 2x, n nx).
    $v = $Value.Trim().ToLowerInvariant()
    if ($v -match '^([0-9]+)x?$') { $n = [int]$Matches[1]; if ($n -le 0) { return 1 }; return [Math]::Min([Math]::Max($n, 2), 6) }
    1
}

function Test-SystemRecommendationMet($Rec, [string]$Now) {
    # Whether $Now already does what a Get-SystemRecommendations row asks: the same value, or for
    # a floor (AtLeast, the frame generation multiplier) as much or more.
    if ($Now -ceq [string]$Rec.Value) { return $true }
    if ($null -ne $Rec.PSObject.Properties["AtLeast"] -and [bool]$Rec.AtLeast) {
        return (Get-FrameGenerationMultiplier $Now) -ge (Get-FrameGenerationMultiplier ([string]$Rec.Value))
    }
    $false
}

function Get-CachedHardwareFacts {
    # Get-HardwareFacts once per launcher run ($Global:RebarHardwareFacts; tests set it).
    $f = Get-Variable -Name RebarHardwareFacts -Scope Global -ValueOnly -ErrorAction SilentlyContinue
    if ($null -eq $f) { $f = Get-HardwareFacts; Set-Variable -Name RebarHardwareFacts -Scope Global -Value $f }
    $f
}

function Get-LauncherRecommendations($Facts = $null) {
    # Name -> value: Get-SystemRecommendations for this PC. They win over the profile's value of
    # the same switch; what the user sets wins over both.
    if ($null -eq $Facts) { $Facts = Get-CachedHardwareFacts }
    $map = [ordered]@{}
    foreach ($r in @(Get-SystemRecommendations $Facts)) { $map[[string]$r.Key] = [string]$r.Value }
    foreach ($k in @((Get-LauncherDefaultSwitches).Keys)) { if (-not $map.Contains($k)) { $map[$k] = [string](Get-LauncherDefaultSwitches)[$k] } }
    $map
}

function Get-LauncherDefaultSwitches {
    # Switches every profile gets from the launcher on any PC, without a question: they are in the
    # switch list from the start, and the user can still change or remove them.
    #   REBAR_SL_BUFFERS=8: Streamline's swap chain with room for multi frame generation's frames
    #   (with the default 4 it shows only the rendered ones); used only by the Streamline backend.
    [ordered]@{ REBAR_SL_BUFFERS = "8" }
}

function Get-ProfileRows($Profile, $Reference) {
    # The profile's recommendation as switch rows: its set lines (raw, %REBAR_ROOT% unresolved)
    # and its run flags that take a value (--stream-budget 2500), in file order.
    # The launcher's recommendations for this PC (Get-LauncherRecommendations) replace the
    # profile's value of the same switch, and are added where the profile has none.
    $rows = New-Object System.Collections.Generic.List[object]
    if ($null -eq $Profile) { return @() }
    $own = Get-LauncherRecommendations
    foreach ($k in @($Profile.Env.Keys)) { $v = if ($own.Contains($k)) { [string]$own[$k] } else { [string]$Profile.Env[$k] }; $rows.Add((New-SwitchRow $k $v)) }
    foreach ($k in @($own.Keys)) { if (-not $Profile.Env.Contains($k)) { $rows.Add((New-SwitchRow $k ([string]$own[$k]))) } }
    $flags = Get-ProfileFlagMap $Reference
    $a = @($Profile.Args)
    for ($i = 0; $i -lt $a.Count; $i++) {
        $t = [string]$a[$i]
        if ($t -ne "--console" -and $flags.ContainsKey($t) -and $flags[$t].takesValue -and $i + 1 -lt $a.Count) {
            $rows.Add((New-SwitchRow $t ([string]$a[$i + 1])))
            $i++
        }
    }
    $rows.ToArray()
}

function ConvertTo-RowTable($Rows) {
    $t = [ordered]@{}
    foreach ($r in @($Rows)) {
        $n = ([string]$r.Name).Trim()
        if ($n -ne "") { $t[$n] = ([string]$r.Value).Trim() }
    }
    $t
}

function Get-RecommendedTable($Settings) {
    # name -> value the current profile recommends. Empty when the profile is not known.
    $ref = Get-Reference
    $profile = Get-ReferenceProfile $ref ([string]$Settings.Preset)
    ConvertTo-RowTable (Get-ProfileRows $profile $ref)
}

function Get-OverrideDelta($Settings) {
    # Overrides (name -> value, in grid order: set or changed) and Unset (recommended names removed).
    $base = Get-RecommendedTable $Settings
    $grid = Get-GridTable $Settings
    $over = [ordered]@{}
    foreach ($k in @($grid.Keys)) { if (-not $base.Contains($k) -or [string]$base[$k] -cne [string]$grid[$k]) { $over[$k] = [string]$grid[$k] } }
    $unset = @($base.Keys | Where-Object { -not $grid.Contains($_) })
    [pscustomobject]@{ Overrides = $over; Unset = $unset }
}

function Get-DefaultPresetName {
    # The profile id used when nothing valid is saved.
    [string](Get-Reference).DefaultProfile
}

function Get-RebarPresets {
    # Profile id -> object (Label, Console, Switches (the recommendation as an ordered table), Note, Unrecognised).
    $ref = Get-Reference
    $presets = [ordered]@{}
    foreach ($p in @($ref.Profiles)) {
        $presets[[string]$p.Id] = [pscustomobject]@{
            Id = [string]$p.Id; Label = [string]$p.Label; Console = [string]$p.Console
            Switches = (ConvertTo-RowTable (Get-ProfileRows $p $ref)); Unrecognised = @($p.Unrecognised)
            Note = "$($p.Label) from $([IO.Path]::GetFileName([string]$p.File)) (larp's own recommendation)"
        }
    }
    $presets
}

function Get-PresetLabel([string]$Id) {
    $p = Get-RebarPresets
    if ($p.Contains($Id)) { return [string]$p[$Id].Label }
    $Id
}

function Get-PresetIdForLabel([string]$Label) {
    $p = Get-RebarPresets
    foreach ($k in @($p.Keys)) { if ([string]$p[$k].Label -ceq $Label) { return [string]$k } }
    ""
}

function Get-ProfileWarnings {
    # Everything the reference could not understand (batch lines, missing files), one sentence each.
    @((Get-Reference).Warnings)
}

function Set-SettingsPreset($Settings, [string]$Preset) {
    # Replaces the console and the whole grid with the profile's recommendation. Ask first if
    # Get-CustomSwitchRows is not empty.
    $presets = Get-RebarPresets
    if (-not $presets.Contains($Preset)) { throw "unknown preset '$Preset'" }
    $ref = Get-Reference
    $Settings.Preset = $Preset
    $Settings.Console = [string]$presets[$Preset].Console
    $Settings.Switches = @(Get-ProfileRows (Get-ReferenceProfile $ref $Preset) $ref)
}

function Get-CustomSwitchRows($Settings) {
    # The grid rows that are not the profile's recommendation as it is (added names or changed
    # values): what picking another profile would drop.
    $d = Get-OverrideDelta $Settings
    @($d.Overrides.Keys | ForEach-Object { New-SwitchRow $_ $d.Overrides[$_] })
}

function Test-PresetModified($Settings) {
    # True when the grid, or the console, differs from the profile's recommendation.
    $presets = Get-RebarPresets
    if (-not $presets.Contains([string]$Settings.Preset)) { return $true }
    $d = Get-OverrideDelta $Settings
    if ($d.Overrides.Count -gt 0 -or @($d.Unset).Count -gt 0) { return $true }
    [string]$Settings.Console -cne [string]$presets[[string]$Settings.Preset].Console
}

function Get-SwitchValue($Settings, [string]$Name) {
    $g = Get-GridTable $Settings
    if ($g.Contains($Name)) { return [string]$g[$Name] }
    ""
}

function Set-SwitchValue($Settings, [string]$Name, [string]$Value) {
    # Sets one grid row. "" reverts it to the profile's recommendation (the recommended value, or
    # no row when the profile has none).
    $rows = New-Object System.Collections.Generic.List[object]
    $found = $false
    $base = Get-RecommendedTable $Settings
    $want = $Value
    if ($want -eq "") { if ($base.Contains($Name)) { $want = [string]$base[$Name] } }
    foreach ($r in @($Settings.Switches)) {
        if (([string]$r.Name).Trim() -ceq $Name) {
            if ($want -ne "") { $rows.Add((New-SwitchRow $Name $want)) }
            $found = $true
        } else { $rows.Add($r) }
    }
    if (-not $found -and $want -ne "") { $rows.Add((New-SwitchRow $Name $want)) }
    $Settings.Switches = $rows.ToArray()
}

# ---------------------------------------------------------------- the settings record

function New-RebarSettings {
    # Defaults: the default profile's recommendation, saves kept, run logs off (so evidence too;
    # shots every 30 s once both are on), guard 0.6 GB, no machine locks configured, saves backed
    # up before each launch (newest 10 kept).
    $settings = [ordered]@{
        Exe = ""; Preset = ""; Console = ""; KeepLogs = $false; AdvancedLogging = $false; LogLevel = "warn"
        # Player 1 keeps Folders.DataDir; 2-4 get <DataDir>-profileN.
        Player = "1"
        SaveChoice = "keep"; Evidence = $false; ShotEvery = 30; GuardOn = $true; GuardGB = 0.6
        LockFiles = (Get-DefaultLockFiles); BackupOn = $true; BackupKeep = 10
        # MetricsPrompted stays true: Rebar never pops a metrics/diagnostics opt-in.
        Switches = @(); DisclaimerAccepted = ""; MetricsPrompted = $true; IncludeScreenshots = $false; LogsDir = ""
        # Launcher version the recommended-settings prompt was answered for (empty: not yet).
        RecommendedFor = ""
        # Recommendations answered (Apply or Skip), by Id, "|"-separated: never asked again.
        SeenRecommendations = ""
        # Local-dev: allow launch without firewall containment (warn in UI).
        ContainmentBypass = $false
        # From the start (REBAR_PERF_OVERLAY): the FPS overlay (one painted line: the title's frame
        # rate and, with frame generation, the rate shown) or the full F9 panel; and the post-run log open.
        FpsOverlay = $false; ShowPanel = $false; AutoOpenLog = $false
        ShowIntro = $true
        ShowIntroMusic = $true
        # The startup music's volume (0 to 1), as last set on the music panel's slider.
        IntroMusicVolume = 0.9
        # Version of the launcher's own saved-choice layout (see Get-LauncherDefaultsVersion).
        DefaultsVersion = (Get-LauncherDefaultsVersion)
    }
    $id = Get-DefaultPresetName
    if ($id -ne "") { Set-SettingsPreset -Settings $settings -Preset $id }
    $settings
}

function Get-GameSettingKeys {
    # The saved fields that are choices of the game's run (the ones a defaults-version reset clears).
    @("Preset", "Console", "Switches")
}

function Reset-SettingsToDefaults($Settings) {
    $fresh = New-RebarSettings
    foreach ($key in (Get-GameSettingKeys)) { $Settings[$key] = $fresh[$key] }
    $Settings.DefaultsVersion = $fresh.DefaultsVersion
    $Settings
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

function Get-SettingsProblems($Settings) {
    # Every reason the settings cannot be launched, as plain sentences; empty when they are fine.
    $problems = New-Object System.Collections.Generic.List[string]
    $reserved = Get-ReservedSwitches
    $pattern = Get-SwitchNamePattern
    $ref = Get-Reference
    $flags = Get-ProfileFlagMap $ref
    $seen = @{}
    $row = 0
    foreach ($s in @($Settings.Switches)) {
        $row++
        $name = ([string]$s.Name).Trim(); $value = ([string]$s.Value).Trim()
        if ($name -eq "" -and $value -eq "") { continue }
        if ($name -eq "") { $problems.Add("Switch row ${row}: it has a value but no switch name."); continue }
        if (-not (Test-SwitchName $name)) {
            $problems.Add("Switch row ${row}: '$name' is not a switch name. Names are REBAR_ followed by capital letters, digits or _, or a run flag like --stream-budget (pattern $pattern).")
            continue
        }
        if ($reserved.Contains($name)) { $problems.Add("Switch row ${row}: $name $($reserved[$name]), so it cannot be set here."); continue }
        if ($seen.ContainsKey($name)) { $problems.Add("Switch row ${row}: $name is already set in row $($seen[$name])."); continue }
        $seen[$name] = $row
        if ($name.StartsWith("--")) {
            if (-not $flags.ContainsKey($name) -or -not $flags[$name].takesValue) { $problems.Add("Switch row ${row}: $name is not a run flag with a value that the reference documents ($((@($flags.Keys) | Sort-Object) -join ', '))."); continue }
            if ([string]$flags[$name].spec -match '<MB>' -and $value -notmatch '^[1-9][0-9]{0,6}$') { $problems.Add("Switch row ${row}: $name takes a number of MB.") }
            continue
        }
        if ($value -eq "") { $problems.Add("Switch row ${row}: $name has no value (delete the row to leave it unset).") }
    }
    if (@($ref.Profiles).Count -eq 0) { $problems.Add("No profile was found in the reference files (docs\launchers\*.bat), so there is no recommended command line.") }
    elseif (-not (Get-RebarPresets).Contains([string]$Settings.Preset)) { $problems.Add("Profile '$($Settings.Preset)' is not one of the reference profiles.") }
    $consoles = @(Get-Consoles)
    if ($consoles.Count -gt 0 -and $consoles -notcontains [string]$Settings.Console) { $problems.Add("Console '$($Settings.Console)' is not one of: $($consoles -join ', ').") }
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
    # How each plain loaded field is checked: Kind (bool | int | number | string | choice | path |
    # pathlist) and its range. A value of the wrong kind or out of range falls back to the default.
    # Preset, Console, Overrides and Unset have their own handling in Read-RebarSettings.
    [ordered]@{
        Exe                = @{ Kind = "path" }
        KeepLogs           = @{ Kind = "bool" }
        AdvancedLogging    = @{ Kind = "bool" }
        LogLevel           = @{ Kind = "choice"; Allowed = (Get-LogLevels) }
        Player             = @{ Kind = "choice"; Allowed = (Get-Players) }
        SaveChoice         = @{ Kind = "choice"; Allowed = @((Get-SaveChoices).Keys) }
        Evidence           = @{ Kind = "bool" }
        ShotEvery          = @{ Kind = "int"; Min = 1; Max = 600 }
        GuardOn            = @{ Kind = "bool" }
        GuardGB            = @{ Kind = "number"; Min = 0.1; Max = 16 }
        LockFiles          = @{ Kind = "pathlist"; Max = (Get-MaxLockFiles) }
        BackupOn           = @{ Kind = "bool" }
        BackupKeep         = @{ Kind = "int"; Min = 1; Max = 50 }
        DisclaimerAccepted = @{ Kind = "string" }
        RecommendedFor     = @{ Kind = "string" }
        SeenRecommendations = @{ Kind = "string" }
        MetricsPrompted    = @{ Kind = "bool" }
        IncludeScreenshots = @{ Kind = "bool" }
        LogsDir            = @{ Kind = "path" }
        ContainmentBypass  = @{ Kind = "bool" }
        FpsOverlay         = @{ Kind = "bool" }
        ShowPanel          = @{ Kind = "bool" }
        AutoOpenLog        = @{ Kind = "bool" }
        ShowIntro          = @{ Kind = "bool" }
        ShowIntroMusic     = @{ Kind = "bool" }
        IntroMusicVolume   = @{ Kind = "number"; Min = 0; Max = 1 }
        DefaultsVersion    = @{ Kind = "int"; Min = 0; Max = 1000000 }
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
    # Never throws. Reads rebar-launcher-settings.json, or once an old launcher-settings.json when
    # the new file is missing. Every field is range-checked; a bad one keeps its default. The grid
    # is rebuilt from the profile as it is now plus the saved deltas. A file of another
    # DefaultsVersion (every file of the old launcher) keeps the launcher's housekeeping and
    # gives the game choices back to the recommendation, the file kept as a .bak.
    # Returns Settings, Source (file | legacy | defaults), FellBack, Reset, Backup.
    $settings = New-RebarSettings
    $fellBack = New-Object System.Collections.Generic.List[string]
    $reset = $false
    $backup = ""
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
        foreach ($key in $rules.Keys) {
            $prop = $props[$key]
            if ($null -eq $prop) { continue }
            $checked = ConvertTo-CheckedSetting $prop.Value $rules[$key]
            if ($checked[0]) { $settings[$key] = $checked[1] }
            else { $fellBack.Add("$key '$($prop.Value)' is not valid; the default '$($settings[$key])' is used.") }
        }
        $savedVersion = -1
        if ($null -ne $props["DefaultsVersion"] -and $settings.DefaultsVersion -is [int]) { $savedVersion = [int]$settings.DefaultsVersion }
        if ($savedVersion -ne (Get-LauncherDefaultsVersion)) {
            # Another layout of the saved choices: housekeeping stays, the game choices are the recommendation's.
            if ($source -eq "file") { $backup = Backup-SettingsFile $Path }
            [void](Reset-SettingsToDefaults $settings)
            $reset = $true
        } else {
            $presets = Get-RebarPresets
            $id = ""
            if ($null -ne $props["Preset"] -and $props["Preset"].Value -is [string]) { $id = [string]$props["Preset"].Value }
            if ($presets.Contains($id)) {
                Set-SettingsPreset $settings $id
                if ($null -ne $props["Console"] -and $props["Console"].Value -is [string] -and [string]$props["Console"].Value -ne "") {
                    $c = [string]$props["Console"].Value
                    if ((Get-Consoles) -contains $c) { $settings.Console = $c } else { $fellBack.Add("Console '$c' is not one of: $((Get-Consoles) -join ', '); the profile's is used.") }
                }
                $table = ConvertTo-RowTable $settings.Switches
                if ($null -ne $props["Unset"]) {
                    foreach ($n in @($props["Unset"].Value)) { if ($n -is [string] -and $table.Contains($n)) { $table.Remove($n) } }
                }
                if ($null -ne $props["Overrides"] -and $null -ne $props["Overrides"].Value) {
                    foreach ($o in @($props["Overrides"].Value.PSObject.Properties)) {
                        if ((Test-SwitchName ([string]$o.Name)) -and $o.Value -is [string]) { $table[[string]$o.Name] = [string]$o.Value }
                        else { $fellBack.Add("Override '$($o.Name)' is not valid and was dropped.") }
                    }
                }
                $settings.Switches = @(ConvertTo-SwitchRows $table)
            } elseif ($id -ne "") {
                $fellBack.Add("Profile '$id' is not in the reference files any more; '$(Get-DefaultPresetName)' is used, with its recommendation.")
            }
        }
    }
    [pscustomobject]@{ Settings = $settings; Source = $source; FellBack = $fellBack.ToArray(); Reset = $reset; Backup = $backup }
}

function Save-RebarSettings($Settings, [string]$Path) {
    # Writes the plain fields and the deltas against the profile; the effective grid is not written.
    $out = [ordered]@{}
    foreach ($key in $Settings.Keys) { if ($key -notin "Switches", "Console") { $out[$key] = $Settings[$key] } }
    $presets = Get-RebarPresets
    $profileConsole = ""
    if ($presets.Contains([string]$Settings.Preset)) { $profileConsole = [string]$presets[[string]$Settings.Preset].Console }
    $out.Console = if ([string]$Settings.Console -cne $profileConsole) { [string]$Settings.Console } else { "" }
    $d = Get-OverrideDelta $Settings
    $out.Overrides = $d.Overrides
    $out.Unset = [string[]]@($d.Unset)
    $out.LockFiles = [string[]]@(@($Settings.LockFiles) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ })
    Write-JsonFile $out $Path
}

# ---------------------------------------------------------------- the game process

function Resolve-RowValue([string]$Value, $Folders) {
    $Value.Replace("%REBAR_ROOT%", [string]$Folders.Root).Replace("%REBAR_GAME_DIR%", [string]$Folders.GameDir)
}

function Get-GameEnvironment($Settings, $Folders, [switch]$NoRuntimes) {
    # The child's environment: the launcher's own (paths, log, panel), then the grid's REBAR_* rows
    # (the profile's recommendation with the user's deltas), %REBAR_ROOT% / %REBAR_GAME_DIR%
    # resolved. A row naming a path under those tokens is skipped when the path is not there
    # (rebar.exe finds its own dlss, fsr and shader-replace folders beside itself).
    $envs = [ordered]@{}
    if (-not $Settings.KeepLogs) { $envs["REBAR_LOG"] = "warn" }
    elseif ($Settings.AdvancedLogging) { $envs["REBAR_LOG"] = "info,rebar=debug" }
    else { $envs["REBAR_LOG"] = [string]$Settings.LogLevel }
    $envs["REBAR_GAME_DIR"] = [string]$Folders.GameDir
    $envs["REBAR_CACHE_DIR"] = [string]$Folders.CacheDir
    $envs["REBAR_DATA_DIR"] = [string]$Folders.DataDir
    $player = [string]$Settings.Player
    if ($player -eq "2" -or $player -eq "3" -or $player -eq "4") { $envs["REBAR_DATA_DIR"] = ([string]$Folders.DataDir) + "-profile$player" }
    if ($Settings.KeepLogs -and $Settings.AdvancedLogging) { $envs["REBAR_D3D12_DRED"] = "1" }
    # One overlay at a time (F9 goes through them in game): the full panel when both are on.
    if ($Settings.Contains("ShowPanel") -and [bool]$Settings.ShowPanel) { $envs["REBAR_PERF_OVERLAY"] = "1" }
    elseif ($Settings.Contains("FpsOverlay") -and [bool]$Settings.FpsOverlay) { $envs["REBAR_PERF_OVERLAY"] = "mini" }
    # The FPS overlay is the rates alone, "60 FPS 120 FG": no frame time or 1 % low after them.
    if ($Settings.Contains("FpsOverlay") -and [bool]$Settings.FpsOverlay) { $envs["REBAR_PANEL_SMALL_DETAIL"] = "0" }
    $reserved = Get-ReservedSwitches
    foreach ($r in @($Settings.Switches)) {
        $name = ([string]$r.Name).Trim(); $value = ([string]$r.Value).Trim()
        if ($name -eq "" -or $name.StartsWith("--") -or $reserved.Contains($name)) { continue }
        if ($value -match '%REBAR_(ROOT|GAME_DIR)%') {
            $path = Resolve-RowValue $value $Folders
            if (-not ([IO.File]::Exists($path) -or [IO.Directory]::Exists($path))) { continue }
            $value = $path
        }
        $envs[$name] = $value
    }
    if ([string]$Folders.FidelityFxDir -ne "") { $envs["REBAR_FSR_PATH"] = [string]$Folders.FidelityFxDir }
    # A vendor runtime folder that exists where rebar.exe does not look (%LOCALAPPDATA%\rebar\dlss,
    # <Rebar folder>\bin\fsr, ...) gets its documented switch for this launch; a switch the profile,
    # the grid or the process already sets is left alone. Nothing is copied or downloaded.
    if ($NoRuntimes) { return $envs }   # the status panel asks for the switches before this step
    $status = Get-RuntimeSdkStatus -ExePath ([string]$Settings.Exe) -LaunchEnv $envs -Root ([string]$Folders.Root) -FidelityFxDir ([string]$Folders.FidelityFxDir)
    $auto = Get-RuntimeAutoEnvironment $status
    foreach ($k in @($auto.Keys)) { if (-not $envs.Contains($k)) { $envs[$k] = [string]$auto[$k] } }
    $envs
}

function Test-FpsLogged($Settings) {
    # True when the run's log carries the fps lines the Play page reads: run logs on, and the log
    # at info or above.
    [bool]$Settings.KeepLogs -and ($Settings.LogLevel -eq "info" -or [bool]$Settings.AdvancedLogging)
}

function Get-GameArgumentList($Settings, $Folders) {
    # The argument list after rebar.exe: "run <game exe>" and then the profile's own arguments as
    # parsed from its .bat line, with the console replaced by the effective one and value flags
    # (--stream-budget N) taken from the grid. Empty when there is no profile.
    $ref = Get-Reference
    $profile = Get-ReferenceProfile $ref ([string]$Settings.Preset)
    if ($null -eq $profile) { return @() }
    $flags = Get-ProfileFlagMap $ref
    $grid = Get-GridTable $Settings
    $list = New-Object System.Collections.Generic.List[string]
    [void]$list.Add("run")
    [void]$list.Add([IO.Path]::Combine($Folders.GameDir, (Get-GameExeName)))
    $used = @{}
    $a = @($profile.Args)
    for ($i = 0; $i -lt $a.Count; $i++) {
        $t = [string]$a[$i]
        if ($t -eq "--console" -and $i + 1 -lt $a.Count) {
            [void]$list.Add($t)
            $c = [string]$Settings.Console
            if ($c -eq "") { $c = [string]$a[$i + 1] }
            [void]$list.Add($c)
            $i++
        } elseif ($flags.ContainsKey($t) -and $flags[$t].takesValue -and $i + 1 -lt $a.Count) {
            $used[$t] = $true
            if ($grid.Contains($t)) { [void]$list.Add($t); [void]$list.Add([string]$grid[$t]) }
            $i++
        } else { [void]$list.Add($t) }
    }
    foreach ($k in @($grid.Keys)) {
        if ($k.StartsWith("--") -and -not $used.ContainsKey($k)) { [void]$list.Add($k); [void]$list.Add([string]$grid[$k]) }
    }
    $list.ToArray()
}

function Format-PlayArg([string]$Value) {
    # Quote empty values, whitespace, quotes, and bare drive roots (`D:\.`).
    if ($null -eq $Value) { return '""' }
    if ($Value -eq "" -or $Value -match '[\s"]' -or $Value -match '^[A-Za-z]:\\\.?$') {
        return '"' + ($Value -replace '"', '\"') + '"'
    }
    $Value
}

function Get-GameArguments($Settings, $Folders) {
    # The command line text Launch passes to rebar.exe.
    (@(Get-GameArgumentList $Settings $Folders) | ForEach-Object { Format-PlayArg ([string]$_) }) -join " "
}

function Get-LaunchEnvironmentText($Settings, $Folders) {
    # `set NAME=value` lines of the effective environment, for a batch file or to copy.
    $envs = Get-GameEnvironment $Settings $Folders
    (@($envs.Keys | ForEach-Object { 'set "{0}={1}"' -f $_, $envs[$_] }) -join "`r`n")
}

function Export-LaunchScript($Settings, $Folders, [string]$Path, [ValidateSet("cmd", "ps1")][string]$Kind = "cmd") {
    $exe = [string]$Settings.Exe
    if ($exe -eq "") { $exe = "rebar.exe" }
    $argv = Get-GameArguments $Settings $Folders
    $envs = Get-GameEnvironment $Settings $Folders
    if ($Kind -eq "ps1") {
        $lines = New-Object System.Collections.Generic.List[string]
        $lines.Add("# Generated by Rebar launcher")
        $lines.Add("`$ErrorActionPreference = 'Stop'")
        foreach ($k in $envs.Keys) { $lines.Add(("`$env:{0} = '{1}'" -f $k, ([string]$envs[$k]).Replace("'", "''"))) }
        $lines.Add("& $(Format-PlayArg $exe) $argv")
        $body = $lines -join "`r`n"
    } else {
        $lines = New-Object System.Collections.Generic.List[string]
        $lines.Add("@echo off")
        $lines.Add("REM Generated by Rebar launcher")
        foreach ($k in $envs.Keys) { $lines.Add(('set "{0}={1}"' -f $k, $envs[$k])) }
        $lines.Add("$(Format-PlayArg $exe) $argv")
        $body = $lines -join "`r`n"
    }
    [IO.File]::WriteAllText($Path, $body + "`r`n")
    $Path
}

function Export-SwitchPresetJson($Settings, [string]$Path) {
    $d = Get-OverrideDelta $Settings
    $payload = [ordered]@{
        schema = 2
        profile = [string]$Settings.Preset
        console = [string]$Settings.Console
        overrides = $d.Overrides
        unset = [string[]]@($d.Unset)
    }
    Write-JsonFile $payload $Path
}

# ---------------------------------------------------------------- the Game Settings page rows

function Format-SwitchLabel([string]$Key) {
    # REBAR_DISPLAY_MODE -> "Display mode"
    # Acronyms keep their capitals: REBAR_DS_HAPTICS -> "DS haptics".
    $t = ($Key -replace '^REBAR_', '').ToLowerInvariant() -replace '_', ' '
    $caps = @("hud", "hdr", "dlss", "fsr", "fg", "mfg", "ds", "cvv", "lmb", "ads", "rt", "pix", "gpu", "d3d12", "amd", "nvidia", "cpu", "ui")
    $t = (@($t -split ' ' | ForEach-Object { if ($caps -contains $_) { $_.ToUpperInvariant() } else { $_ } }) -join ' ')
    if ($t.Length -gt 0) { $t = $t.Substring(0, 1).ToUpperInvariant() + $t.Substring(1) }
    $t
}

function Get-ExtraSwitchChoices {
    # Choices the launcher adds to a documented switch whose document gives a numeric range
    # (`<1..1000>`) beside its literal values. Key -> list of value/label pairs, plus a note
    # appended to the row's description.
    @{
        "REBAR_FRAME_RATE" = [pscustomobject]@{
            choices = @(
                [pscustomobject]@{ value = "90"; label = "90" },
                [pscustomobject]@{ value = "120"; label = "120" },
                [pscustomobject]@{ value = "144"; label = "144" },
                [pscustomobject]@{ value = "165"; label = "165" },
                [pscustomobject]@{ value = "240"; label = "240" },
                [pscustomobject]@{ value = "1000"; label = "Unlimited" }
            )
            note = "Unlimited sends 1000, the most the switch takes: no cap, as many frames as the PC renders. Frame generation multiplies what is rendered (3x of 30 is 90, of 60 is 180)."
        }
    }
}

function Get-SwitchChoiceSpec {
    # The Game Settings page's choices, one per meaning: Key -> Help (what it does, in plain words),
    # Default (what an unset switch does) and Choices (Value as stored, Label, Aliases (the other
    # spellings rebar.exe reads the same way), Tip). The document's values list every spelling
    # (0, off, false, no); this table shows each meaning once and reads a stored alias as its
    # choice. A documented switch not named here is shown by Get-GenericSwitchChoices.
    $c = { param([string]$v, [string]$l, [string]$aliases = "", [string]$tip = "") [pscustomobject]@{ value = $v; label = $l; aliases = @($aliases -split ',' | Where-Object { $_ -ne "" }); tip = $tip } }
    $off = & $c "0" "Off" "off,false,no"
    $on = & $c "1" "On" "on,true,yes"
    $s = { param([string]$help, [string]$default, $choices) [pscustomobject]@{ Help = $help; Default = $default; Choices = @($choices) } }
    [ordered]@{
        # Display
        REBAR_RESOLUTION = & $s "The size the game renders its window and picture at. Lower sizes use less video memory." "the game's own" @(
            (& $c "2160p" "3840x2160 (4K)" "4k"), (& $c "1440p" "2560x1440"), (& $c "1080p" "1920x1080"), (& $c "936p" "1664x936"), (& $c "720p" "1280x720"))
        REBAR_DISPLAY_MODE = & $s "Windowed, or a borderless window that covers the whole monitor. There is no separate exclusive full screen: it is the same as borderless." "windowed" @(
            (& $c "windowed" "Windowed"), (& $c "borderless" "Borderless full screen" "fullscreen,exclusive,borderless-fullscreen"))
        REBAR_FRAME_RATE = & $s "The most frames a second the game renders. Frame generation multiplies it: 60 with 3x shows 180." "the game's own (30)" @(
            (& $c "30" "30"), (& $c "40" "40"), (& $c "60" "60"), (& $c "90" "90"), (& $c "120" "120"), (& $c "144" "144"), (& $c "165" "165"), (& $c "240" "240"), (& $c "1000" "Unlimited" "" "No cap: as many frames as the PC renders (sent as 1000)."))
        REBAR_HDR = & $s "HDR10 output. Needs HDR turned on in Windows." "off" @($off, $on)
        REBAR_NO_TEARING = & $s "Tearing is allowed by default, which variable refresh (G-Sync, FreeSync) needs. Turn it off only if you see a tear line." "allowed" @(
            (& $c "1" "Never tear" "on,true,yes"))
        REBAR_STRETCH = & $s "On a window that is not 16:9, keep the picture's shape with black bars, or stretch it to fill." "keep shape (black bars)" @(
            (& $c "0" "Keep shape (black bars)"), (& $c "1" "Stretch to fill"))
        REBAR_DARK_TITLE = & $s "The colour of the window's title bar." "follow Windows" @(
            (& $c "auto" "Follow Windows"), (& $c "1" "Dark"), (& $c "0" "Light"))
        # Upscaling
        REBAR_UPSCALER = & $s "What upscales the picture. DLSS is sharpest on NVIDIA RTX cards, FSR works on any card. Frame generation needs one of them." "DLSS where it can run, else FSR" @(
            (& $c "dlss" "DLSS"), (& $c "fsr" "FSR"), (& $c "dittosr" "DittoSR"), (& $c "off" "The game's own" "0" "No upscaler of the layer's: frame generation cannot run."))
        REBAR_UPSCALER_SCALE = & $s "How large the game renders before the upscaler: lower is faster, higher is sharper." "performance (50%)" @(
            (& $c "native" "Native (100%)"), (& $c "ultra quality" "Ultra quality (77%)"), (& $c "quality" "Quality (67%)"), (& $c "balanced" "Balanced (58%)"), (& $c "performance" "Performance (50%)"), (& $c "ultra performance" "Ultra performance (33%)"))
        REBAR_FSR_AUTO_EXPOSURE = & $s "AMD FSR only, experimental: turns FSR's automatic exposure off. Leave it at the default unless the picture's brightness pumps with FSR." "the game's choice" @(
            (& $c "0" "Off" "off,false,no"))
        # Frame generation
        REBAR_FRAME_GENERATION = & $s "How many frames are shown for each frame the game renders. Higher is smoother; needs an upscaler of the layer's (DLSS, FSR or DittoSR)." "off" @(
            (& $c "off" "Off" "0"), (& $c "2x" "2x" "1,2"), (& $c "3x" "3x" "3"), (& $c "4x" "4x" "4"), (& $c "5x" "5x" "5"), (& $c "6x" "6x" "6"))
        REBAR_FRAME_GENERATOR = & $s "What makes the generated frames. DLSS needs an RTX 40 or 50 card; MVFG is the layer's own and runs on any card." "DLSS where it can, else FSR" @(
            (& $c "dlss" "DLSS (RTX 40/50)" "1"), (& $c "fsr" "FSR" "2"), (& $c "mvfg" "MVFG (any card)" "3"), (& $c "ditto" "DittoSR" "4"))
        REBAR_REFLEX = & $s "NVIDIA Reflex lowers input latency. Boost also keeps the card at its highest clock. Streamline frame generation needs it on." "on" @(
            (& $c "off" "Off"), (& $c "on" "On"), (& $c "boost" "Boost"))
        REBAR_REFLEX_SLEEP = & $s "Reflex's wait before each frame. Turning it off can raise throughput a little at the cost of about one frame more latency; leave it on unless testing." "on" @(
            (& $c "0" "Off" "off,false,no"))
        REBAR_FG_HUDLESS = & $s "Keeps the HUD out of generated frames, so it does not smear. Turn it off only if the HUD looks wrong with frame generation." "on" @(
            (& $c "0" "Off" "off,false,no"))
        REBAR_FG_BACKEND = & $s "How DLSS frame generation runs. NVIDIA Streamline paces the frames evenly (smooth at 3x and more) and needs Streamline downloaded; Rebar's own path judders at high multipliers." "Rebar's own" @(
            (& $c "ngx" "Rebar's own"), (& $c "streamline" "NVIDIA Streamline" "sl"))
        REBAR_SL_BUFFERS = & $s "Swap chain buffers while Streamline runs frame generation. 8 gives multi frame generation (3x and more) room for its frames; with fewer it shows only the rendered ones. Used only with the Streamline backend." "4" @(
            (& $c "4" "4"), (& $c "6" "6"), (& $c "8" "8"))
        REBAR_MFG_UNLOCKER = & $s "Unlocks DLSS multi frame generation (above 2x) on RTX 40 cards, and loads an external MFG unlocker if one is installed." "off" @($off, (& $c "1" "On" "on,true,yes"))
        # Picture
        REBAR_TEXTURE_DETAIL = & $s "Streamed texture detail. One or two levels lower saves video memory on a card that runs out." "full" @(
            (& $c "0" "Full" "full"), (& $c "1" "One level lower" "1 level down"), (& $c "2" "Two levels lower" "2 levels down"))
        REBAR_HUD_PLACEMENT = & $s "Experimental: where the radar sits on an ultrawide screen." "centered" @(
            (& $c "centered" "Centered"), (& $c "screen edges" "Screen edges"))
        REBAR_HUD_SCALE = & $s "Experimental: the radar's size." "100%" @(
            (& $c "50%" "50%"), (& $c "75%" "75%"), (& $c "100%" "100%"), (& $c "125%" "125%"), (& $c "150%" "150%"))
        REBAR_FIRST_PERSON = & $s "The game's own first-person view (F7 in game switches it too)." "off" @($off, $on)
        # Controls
        REBAR_CONTROLS = & $s "Mouse and keyboard, a controller, or automatic (mouse and keyboard until a controller is used)." "automatic" @(
            (& $c "auto" "Automatic"), (& $c "mnk" "Mouse and keyboard"), (& $c "pad" "Controller"))
        REBAR_PROMPTS = & $s "Which button icons the game shows." "automatic" @(
            (& $c "auto" "Automatic"), (& $c "keys" "Keyboard keys"), (& $c "xbox" "Xbox"), (& $c "playstation" "PlayStation"))
        REBAR_MOUSE_SENS = & $s "Mouse look speed, as a multiplier." "1.0" @(
            (& $c "0.5" "0.5"), (& $c "0.75" "0.75"), (& $c "1.0" "1.0"), (& $c "1.25" "1.25"), (& $c "1.5" "1.5"), (& $c "2.0" "2.0"))
        REBAR_ADS_SENS = & $s "Look speed while aiming a weapon, as a multiplier." "1.0" @(
            (& $c "0.25" "0.25"), (& $c "0.5" "0.5"), (& $c "0.75" "0.75"), (& $c "1.0" "1.0"), (& $c "1.5" "1.5"), (& $c "2.0" "2.0"))
        REBAR_MOUSE_INVERT_Y = & $s "Inverts up and down mouse look." "off" @($off, $on)
        REBAR_MOUSE_CAMERA = & $s "Direct moves the camera 1:1 with the mouse, with no dead zone or smoothing. Stick turns the mouse into a right stick, as the game was made for." "direct 1:1" @(
            (& $c "direct" "Direct 1:1" "1,native"), (& $c "stick" "Stick emulation" "0,off"))
        REBAR_WALK_SCALE = & $s "How far the left stick goes while the walk key is held: lower is slower." "0.4" @(
            (& $c "0.25" "0.25"), (& $c "0.4" "0.4"), (& $c "0.6" "0.6"), (& $c "0.8" "0.8"), (& $c "0.95" "0.95"))
        REBAR_LMB_MELEE = & $s "On foot and unarmed, the left mouse button also punches." "off" @($off, $on)
        REBAR_WHEEL_SCROLL_INVERT = & $s "Reverses the mouse wheel when cycling weapons and radio stations." "off" @($off, $on)
        REBAR_MAP_MOUSE = & $s "The mouse on the world map: click for a waypoint, drag to pan, wheel to zoom. Wheel only keeps the cursor hidden and uses the wheel to zoom." "on" @(
            (& $c "wheel" "Wheel only"), (& $c "0" "Off"))
        REBAR_KEYBOARD_DRIVING = & $s "Drive with the keyboard: W and S for gas and brake, A and D to steer, Space for the handbrake." "on in Classic PC, else off" @($off, $on)
        REBAR_VEHICLE_AUTO_CENTER = & $s "Whether the car camera swings back behind the car. After 1.5 s waits that long after you move the mouse." "on" @(
            (& $c "1" "On" "on"), (& $c "auto" "After 1.5 s"), (& $c "0" "Off" "off"))
        REBAR_STICK_DRAG_RANGE = & $s "How far the mouse moves for a full stick in puzzles that drag a stick: lower is more sensitive." "400" @(
            (& $c "100" "100"), (& $c "200" "200"), (& $c "400" "400"), (& $c "800" "800"), (& $c "1600" "1600"))
        # DualSense
        REBAR_DS_TRIGGERS = & $s "PS5 adaptive triggers, light bar and rumble on a DualSense. Automatic turns them on while a PlayStation pad is connected." "automatic" @(
            (& $c "1" "On" "on"), (& $c "0" "Off" "off"), (& $c "2" "Test: fixed strong" "" "A test: a fixed strong trigger effect."), (& $c "3" "Test: PS5 demo" "" "A test: cycles PS5 trigger presets."))
        REBAR_DS_TRIGGER_STRENGTH = & $s "How strong the adaptive trigger effects are." "strong" @(
            (& $c "strong" "Strong"), (& $c "medium" "Medium"), (& $c "weak" "Weak"), (& $c "off" "Off"))
        REBAR_DS_HAPTICS = & $s "DualSense haptic rumble through its actuators (USB). Automatic starts it when a PlayStation pad is connected." "automatic" @(
            (& $c "1" "On" "on"), (& $c "0" "Off" "off"))
        REBAR_DS_LIGHTBAR = & $s "The DualSense light bar's colour. By default it follows the game (police lights, character colours). A colour of your own (#RRGGBB) can be set in the switch list." "the game's colours" @(
            (& $c "blue" "Blue"), (& $c "red" "Red"), (& $c "amber" "Amber"), (& $c "magenta" "Magenta"), (& $c "white" "White"), (& $c "off" "Off"))
        REBAR_DS_TOUCHPAD = & $s "Touchpad gestures: pan and pinch-zoom on the map, and swipes as the D-pad in play. Split also makes a right-half click the Menu button." "map and swipes" @(
            (& $c "auto" "Map and swipes" "on,1"), (& $c "map" "Map only"), (& $c "split" "Map, swipes and split click"), (& $c "0" "Off" "off"))
        # Startup
        REBAR_SKIP_INTRO = & $s "Skips the intro movie and goes straight to the menu." "off" @($off, $on)
        REBAR_SKIP_BINK = & $s "Skips movies: the ones that play once (logos, intros), or all of them, which leaves the menu backgrounds dark." "off" @(
            (& $c "0" "Off"), (& $c "1" "Logos and intros"), (& $c "all" "All (menus go dark)"))
        REBAR_LANGUAGE = & $s "The language of the layer's menu, overlay and messages." "Windows' language" @(
            (& $c "auto" "Windows' language"), (& $c "en" "English"), (& $c "de" "German"), (& $c "fr" "French"), (& $c "es" "Spanish"), (& $c "it" "Italian"), (& $c "pl" "Polish"),
            (& $c "pt-BR" "Portuguese (Brazil)"), (& $c "ru" "Russian"), (& $c "tr" "Turkish"), (& $c "zh-CN" "Chinese (Simplified)"), (& $c "zh-TW" "Chinese (Traditional)"))
        REBAR_NO_MODS = & $s "Loads the .dll and .asi files in the mods folder, or skips them." "load mods" @(
            (& $c "0" "Load mods"), (& $c "1" "Skip mods"))
        REBAR_TRAINER = & $s "Lets the Z-ROX trainer talk to the game." "off" @($off, $on)
        # Shaders
        REBAR_PRELOAD_THREADS = & $s "How many processors compile shaders in the background. More is faster but each uses about 0.5 GB of memory while compiling." "set by your processors and memory" @(
            (& $c "low" "Low (a quarter)"), (& $c "medium" "Medium (half)" "med"), (& $c "high" "High (three quarters)"), (& $c "full" "Full (all)" "max"))
        REBAR_PIPELINE_HOLD_PRIORITY = & $s "Priority of the shader compiling while the game waits at its menu the first time. Normal is about 3% faster but slows everything else on the PC." "below normal" @(
            (& $c "below" "Below normal"), (& $c "normal" "Normal"))
        REBAR_PIPELINE_BLOBS = & $s "Keeps compiled shaders on disk so later starts are fast. Off compiles everything again every run (a workaround for Linux with AMD)." "on" @(
            (& $c "1" "On"), (& $c "0" "Off"))
        REBAR_WARM_MANIFEST = & $s "Remembers which compiled shaders are on disk, so a start skips them without translating first. Verify translates them anyway and repairs wrong entries." "on" @(
            (& $c "0" "Off" "off,false,no"), (& $c "verify" "Verify"))
        REBAR_QUAD_PREWARM = & $s "Also compiles the fade-in version of every shader up front. Fewer hitches the first time things fade in, at the cost of memory." "off" @($off, $on)
        REBAR_KEEP_DRAWN_PIPELINES = & $s "Keeps the shaders that earlier runs drew in memory, so they cause no hitch the first time. Pauses itself when memory runs low." "on" @(
            (& $c "0" "Off" "off,false,no"))
        REBAR_KEEP_GRAPHICS_PIPELINES = & $s "Keeps every warmed shader in memory for even fewer hitches. Only with 64 GB of memory or more." "off" @($off, $on)
        REBAR_NVIDIA_SHADOW_REPLACE = & $s "NVIDIA only: how one shadow shader is compiled. Automatic picks what works for your card; change it only to work around a crash." "automatic" @(
            (& $c "auto" "Automatic"), (& $c "o3" "Optimized (-O3)" "1"), (& $c "od" "Unoptimized (-Od)"), (& $c "0" "Do not replace"))
        # Performance
        REBAR_KEEP_WORLD_LOAD = & $s "Keeps the shaders the game makes while the world loads, which removes a long hitch at world entry." "off" @($off, $on)
        REBAR_TITLE_MEMORY = & $s "What the game is told it uses: everything the process uses, or only its own memory." "everything" @(
            (& $c "process" "Everything"), (& $c "title" "Only the game's own"))
        REBAR_RESIDENCY_PRIORITY = & $s "Tells Windows which video memory matters most, so it moves cold textures out first on 6 to 12 GB cards." "on" @(
            (& $c "0" "Off" "off,false,no"))
        REBAR_TEXTURE_AT_CACHE = & $s "Experimental: a small cache that cuts lock waiting on draws. Tested only on Linux." "off" @(
            (& $c "1" "On" "on,true,yes"))
        REBAR_COPY_MEMO = & $s "Experimental: remembers repeated lookups within a draw list. Tested only on Linux." "off" @(
            (& $c "1" "On" "on,true,yes"))
        REBAR_FAST_HEAP_TABLES = & $s "A faster check of descriptor heaps on each draw. Turn it off only to test." "on" @((& $c "0" "Off" "off"))
        REBAR_OPT_COPY_BATCH = & $s "Merges memory copies into fewer, larger ones. Turn it off only to test." "on" @((& $c "0" "Off" "off"))
        REBAR_OPT_VIEW_MIRROR = & $s "Skips repeated graphics calls that change nothing. Turn it off only to test." "on" @((& $c "0" "Off" "off"))
        REBAR_OPT_LIST_REUSE = & $s "Skips redundant work when command lists are reused. Turn it off only to test." "on" @((& $c "0" "Off" "off"))
        REBAR_OPT_RELEASE_HELD = & $s "Frees finished uploads on a background thread with less locking. Turn it off only to test." "on" @((& $c "0" "Off" "off"))
        REBAR_DESCRIPTOR_STRIPES = & $s "Experimental: how many locks guard descriptor writes. More can help when many threads write at once." "64 locks" @(
            (& $c "0" "64 locks"), (& $c "1" "Up to 1,024"), (& $c "2" "Up to 16,384"))
        # Fixes
        REBAR_CVV = & $s "NVIDIA: lets the processor write video memory directly through Resizable BAR, where Windows does not offer it (RTX 20, or Windows 10 and before 24H2)." "off" @(
            (& $c "0" "Off" "off"), (& $c "1" "On" "on"))
        REBAR_AMD_GLASS_PREPASS = & $s "AMD: keeps the breakable glass shader, which is skipped on AMD because it can crash the driver." "off" @($off, $on)
        REBAR_WINE_NO_SPARSE = & $s "Linux (Wine): makes tiled buffers whole, to avoid an NVIDIA driver fault that took the whole PC down." "on under Wine, off elsewhere" @($off, $on)
        REBAR_AUDIO_LOCK = & $s "Keeps audio memory in RAM, so sound does not stutter after a long session pages it out." "off" @(
            (& $c "0" "Off" "off"), (& $c "1" "On"))
        # Diagnostics
        REBAR_DLSS_LOG = & $s "Writes NVIDIA DLSS's own messages to the log." "off" @($off, $on)
        REBAR_HAPTICS_LOG = & $s "Logs DualSense haptics rates and levels every 5 seconds." "off" @($off, $on)
        REBAR_PAD_EFFECTS_LOG = & $s "Logs the DualSense throttle trigger's changes." "off" @($off, $on)
        REBAR_NO_ADVISOR = & $s "Hides the start-up warnings about the NVIDIA shader heap and memory speed." "show warnings" @(
            (& $c "0" "Show warnings"), (& $c "1" "Hide warnings"))
        REBAR_LOOP_REPORT = & $s "Diagnostics builds: logs shader loops that hit their limit." "off" @($off, (& $c "1" "On"))
        REBAR_GPU_TIMING = & $s "Waits for the card after every submission, which is slow; for finding faults." "off" @($off, $on)
        REBAR_STACKS_AT_KILL = & $s "Logs every thread's stack when the game's watchdog ends a stuck run." "off" @($off, $on)
        REBAR_MEMORY_ORPHANS = & $s "Experimental: frees copies of buffers the game no longer uses." "off" @($off, $on)
        REBAR_D3D12_DEBUG = & $s "Turns on Windows' D3D12 debug layer (needs the Graphics Tools feature). Slow; for finding faults." "off" @($off, $on)
        REBAR_NAME_OBJECTS = & $s "Names graphics objects, for crash reports taken with tools such as Nsight." "off" @($off, $on)
        REBAR_RT_WHOLE = & $s "Makes ray tracing memory whole buffers, for frame captures." "off" @($off, $on)
        REBAR_CAPTURE_WORLD = & $s "With frame capture on, also saves frames while the world loads." "off" @($off, $on)
        REBAR_DUMP_TARGETS = & $s "Diagnostics builds, with frame capture on: saves the render targets of the listed frames." "off" @($off, $on)
        REBAR_PIX = & $s "Loads Microsoft PIX so it can attach to the game." "off" @($off, $on)
        REBAR_PIX_MARKERS = & $s "Passes the game's debug markers to capture tools. Automatic does it when PIX is attached." "automatic" @(
            (& $c "1" "Forward" "on,true,yes"), (& $c "log" "Log only"), (& $c "all" "Forward and log"), (& $c "0" "Off" "off,false,no"))
    }
}

function Get-SwitchRowNames {
    # Plain names for the Game Settings rows whose switch name reads badly as words.
    @{
        REBAR_NO_TEARING = "Tearing"; REBAR_STRETCH = "Picture shape"; REBAR_DARK_TITLE = "Title bar"
        REBAR_UPSCALER_SCALE = "Upscaler quality"; REBAR_FSR_AUTO_EXPOSURE = "FSR auto exposure"
        REBAR_FG_HUDLESS = "HUD out of generated frames"; REBAR_FG_BACKEND = "Frame generation backend"; REBAR_SL_BUFFERS = "Streamline buffers"
        REBAR_MFG_UNLOCKER = "Multi frame generation unlocker"; REBAR_PROMPTS = "Button prompts"; REBAR_MOUSE_SENS = "Mouse sensitivity"
        REBAR_ADS_SENS = "Aiming sensitivity"; REBAR_MOUSE_INVERT_Y = "Invert mouse Y"; REBAR_WALK_SCALE = "Walk speed"; REBAR_LMB_MELEE = "Left click punches"
        REBAR_WHEEL_SCROLL_INVERT = "Invert mouse wheel"; REBAR_MAP_MOUSE = "Mouse on the map"; REBAR_VEHICLE_AUTO_CENTER = "Car camera re-centers"
        REBAR_STICK_DRAG_RANGE = "Puzzle drag range"; REBAR_DS_TRIGGERS = "DualSense triggers"; REBAR_DS_TRIGGER_STRENGTH = "DualSense trigger strength"
        REBAR_DS_HAPTICS = "DualSense haptics"; REBAR_DS_LIGHTBAR = "DualSense light bar"; REBAR_DS_TOUCHPAD = "DualSense touchpad"
        REBAR_SKIP_BINK = "Skip movies"; REBAR_NO_MODS = "Mods"; REBAR_PRELOAD_THREADS = "Shader compile threads"
        REBAR_PIPELINE_HOLD_PRIORITY = "First compile priority"; REBAR_PIPELINE_BLOBS = "Keep compiled shaders on disk"; REBAR_WARM_MANIFEST = "Compiled shader index"
        REBAR_QUAD_PREWARM = "Prewarm fade-in shaders"; REBAR_KEEP_DRAWN_PIPELINES = "Keep drawn shaders in memory"; REBAR_KEEP_GRAPHICS_PIPELINES = "Keep all shaders in memory"
        REBAR_NVIDIA_SHADOW_REPLACE = "NVIDIA shadow shader"; REBAR_KEEP_WORLD_LOAD = "Keep world-load shaders"; REBAR_TITLE_MEMORY = "Memory the game sees"
        REBAR_RESIDENCY_PRIORITY = "Video memory priorities"; REBAR_TEXTURE_AT_CACHE = "Texture lookup cache"; REBAR_COPY_MEMO = "Copy lookup memo"
        REBAR_FAST_HEAP_TABLES = "Fast heap check"; REBAR_OPT_COPY_BATCH = "Batch copies"; REBAR_OPT_VIEW_MIRROR = "Skip redundant calls"
        REBAR_OPT_LIST_REUSE = "Command list reuse"; REBAR_OPT_RELEASE_HELD = "Background release"; REBAR_DESCRIPTOR_STRIPES = "Descriptor locks"
        REBAR_CVV = "CPU-visible video memory (NVIDIA)"; REBAR_AMD_GLASS_PREPASS = "Glass shader (AMD)"; REBAR_WINE_NO_SPARSE = "Whole buffers (Wine)"
        REBAR_AUDIO_LOCK = "Keep audio in memory"; REBAR_NO_ADVISOR = "Start-up warnings"
    }
}

function Get-GenericSwitchChoices($Choices) {
    # Choices for a documented switch the table above does not name: each meaning once (the
    # 0/off/false/no and 1/on/true/yes spellings become Off and On), without placeholders
    # (#RRGGBB) or the names of other switches the document lists among the values.
    $offWords = @("0", "off", "false", "no"); $onWords = @("1", "on", "true", "yes")
    $out = New-Object System.Collections.Generic.List[object]
    $listed = @($Choices | ForEach-Object { [string]$_ })
    $add = { param($v, $l, $a) $out.Add([pscustomobject]@{ value = $v; label = $l; aliases = @($a); tip = "" }) }
    $offs = @($listed | Where-Object { $offWords -contains $_.ToLowerInvariant() })
    $ons = @($listed | Where-Object { $onWords -contains $_.ToLowerInvariant() })
    if ($offs.Count -gt 0) { & $add $offs[0] "Off" @($offs | Select-Object -Skip 1) }
    if ($ons.Count -gt 0) { & $add $ons[0] "On" @($ons | Select-Object -Skip 1) }
    foreach ($v in $listed) {
        if ($offWords -contains $v.ToLowerInvariant() -or $onWords -contains $v.ToLowerInvariant()) { continue }
        if ($v -match '^REBAR_' -or $v -match '#') { continue }
        & $add $v $v @()
    }
    $out.ToArray()
}

function Get-GameSettingRows {
    # The rows of the Game Settings page: every documented switch that lists two or more literal
    # choices, grouped by the document's own sections. Switches the launcher owns are left out.
    # Each row: key, page, label, about (what it does, in plain words: Get-SwitchChoiceSpec's
    # Help, else the document's), tech (the document's text), values (the "" default first, then
    # one choice per meaning: value, label, aliases, tip), defaultText (what unset does).
    $ref = Get-Reference
    $reserved = Get-ReservedSwitches
    $extras = Get-ExtraSwitchChoices
    $specs = Get-SwitchChoiceSpec
    $names = Get-SwitchRowNames
    $groupOf = @{}
    foreach ($g in @(Get-GameGroups)) { foreach ($k in @($g.keys)) { $groupOf[[string]$k] = [string]$g.id } }
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($r in @($ref.Catalog.Rows)) {
        $key = [string]$r.key
        if ($reserved.Contains($key)) { continue }
        $values = New-Object System.Collections.Generic.List[object]
        $values.Add([pscustomobject]@{ value = ""; label = "Default"; aliases = @(); tip = "" })
        $tech = [string]$r.about
        if ($specs.Contains($key)) {
            $spec = $specs[$key]
            foreach ($c in @($spec.Choices)) { $values.Add($c) }
            $about = [string]$spec.Help
            $defaultText = [string]$spec.Default
            # The choice that is what unset does ("strong" for Default: strong), when one is.
            $defaultValue = [string](@($spec.Choices | Where-Object { [string]$_.label -ieq $defaultText }) | Select-Object -First 1 | ForEach-Object { $_.value })
        } else {
            if (@($r.choices).Count -lt 2) { continue }
            $defaultValue = ""
            $seen = @{}
            foreach ($c in @(Get-GenericSwitchChoices @($r.choices))) { $seen[[string]$c.value] = $true; $values.Add($c) }
            $about = $tech
            if ($extras.ContainsKey($key)) {
                $extra = $extras[$key]
                foreach ($e in @($extra.choices)) { if (-not $seen.ContainsKey([string]$e.value)) { $seen[[string]$e.value] = $true; $values.Add([pscustomobject]@{ value = [string]$e.value; label = [string]$e.label; aliases = @(); tip = "" }) } }
                if ([string]$extra.note -ne "") { $about = ($about + " " + [string]$extra.note).Trim() }
            }
            $defaultText = ([string]$r.default) -replace '`', ''
        }
        if ($values.Count -lt 2) { continue }
        $rows.Add([pscustomobject]@{ key = $key; page = $(if ($groupOf.ContainsKey($key)) { $groupOf[$key] } else { "other" }); label = $(if ($names.Contains($key)) { [string]$names[$key] } else { Format-SwitchLabel $key }); about = $about; tech = $tech; values = $values.ToArray(); live = $false; defaultText = $defaultText; defaultValue = [string]$defaultValue })
    }
    # By category, then in the category's own order (what you change most first).
    $order = @{}; $i = 0
    foreach ($g in @(Get-GameGroups)) { foreach ($k in @($g.keys)) { $order[[string]$k] = $i; $i++ } }
    $groupIndex = @{}; $j = 0
    foreach ($g in @(Get-GameGroups)) { $groupIndex[[string]$g.id] = $j; $j++ }
    $n = 0
    $sorted = @($rows.ToArray() | ForEach-Object { $n++; [pscustomobject]@{ row = $_; g = $groupIndex[[string]$_.page]; k = $(if ($order.ContainsKey([string]$_.key)) { $order[[string]$_.key] } else { 100000 + $n }) } } |
        Sort-Object g, k | ForEach-Object { $_.row })
    $sorted
}

function Get-GameGroups {
    # The Game Settings categories, in the order of their chips, each with its switches in the
    # order they are shown. A documented switch named in no category goes to "other", last.
    @(
        [pscustomobject]@{ id = "display"; title = "Display"; blurb = "Output size, window, frame-rate cap and HDR."; keys = @(
                "REBAR_RESOLUTION", "REBAR_DISPLAY_MODE", "REBAR_FRAME_RATE", "REBAR_HDR", "REBAR_NO_TEARING", "REBAR_STRETCH", "REBAR_DARK_TITLE") },
        [pscustomobject]@{ id = "upscaling"; title = "Upscaling"; blurb = "DLSS, FSR or DittoSR and the resolution it renders at."; keys = @(
                "REBAR_UPSCALER", "REBAR_UPSCALER_SCALE", "REBAR_FSR_AUTO_EXPOSURE") },
        [pscustomobject]@{ id = "frame-generation"; title = "Frame gen"; blurb = "Frame generation (DLSS, FSR, MFG), its multiplier, and NVIDIA Reflex latency."; keys = @(
                "REBAR_FRAME_GENERATION", "REBAR_FRAME_GENERATOR", "REBAR_REFLEX", "REBAR_REFLEX_SLEEP", "REBAR_FG_HUDLESS", "REBAR_FG_BACKEND", "REBAR_SL_BUFFERS", "REBAR_MFG_UNLOCKER") },
        [pscustomobject]@{ id = "picture"; title = "Picture"; blurb = "Texture detail, HUD placement and size, first-person view."; keys = @(
                "REBAR_TEXTURE_DETAIL", "REBAR_HUD_PLACEMENT", "REBAR_HUD_SCALE", "REBAR_FIRST_PERSON") },
        [pscustomobject]@{ id = "controls"; title = "Controls"; blurb = "Keyboard and mouse or a pad, button prompts, mouse feel and driving."; keys = @(
                "REBAR_CONTROLS", "REBAR_PROMPTS", "REBAR_MOUSE_SENS", "REBAR_ADS_SENS", "REBAR_MOUSE_INVERT_Y", "REBAR_MOUSE_CAMERA", "REBAR_WALK_SCALE",
                "REBAR_LMB_MELEE", "REBAR_WHEEL_SCROLL_INVERT", "REBAR_MAP_MOUSE", "REBAR_KEYBOARD_DRIVING", "REBAR_VEHICLE_AUTO_CENTER", "REBAR_STICK_DRAG_RANGE") },
        [pscustomobject]@{ id = "dualsense"; title = "DualSense"; blurb = "Adaptive triggers, haptics, light bar and touchpad."; keys = @(
                "REBAR_DS_TRIGGERS", "REBAR_DS_TRIGGER_STRENGTH", "REBAR_DS_HAPTICS", "REBAR_DS_LIGHTBAR", "REBAR_DS_TOUCHPAD") },
        [pscustomobject]@{ id = "startup"; title = "Startup"; blurb = "Intro and videos, language, mods and trainer."; keys = @(
                "REBAR_SKIP_INTRO", "REBAR_SKIP_BINK", "REBAR_LANGUAGE", "REBAR_NO_MODS", "REBAR_TRAINER") },
        [pscustomobject]@{ id = "shaders"; title = "Shaders"; always = $true; blurb = "The NVIDIA driver's shader heap for rebar.exe (set in the driver once, with administrator rights; too small and runs end with 0x887A0005), then how shaders are compiled and kept."; keys = @(
                "REBAR_PRELOAD_THREADS", "REBAR_PIPELINE_HOLD_PRIORITY", "REBAR_PIPELINE_BLOBS", "REBAR_WARM_MANIFEST", "REBAR_QUAD_PREWARM",
                "REBAR_KEEP_DRAWN_PIPELINES", "REBAR_KEEP_GRAPHICS_PIPELINES", "REBAR_NVIDIA_SHADOW_REPLACE") },
        [pscustomobject]@{ id = "performance"; title = "Performance"; blurb = "World loading, memory and copy optimisations."; keys = @(
                "REBAR_KEEP_WORLD_LOAD", "REBAR_TITLE_MEMORY", "REBAR_RESIDENCY_PRIORITY",
                "REBAR_TEXTURE_AT_CACHE", "REBAR_COPY_MEMO", "REBAR_FAST_HEAP_TABLES", "REBAR_OPT_COPY_BATCH", "REBAR_OPT_VIEW_MIRROR",
                "REBAR_OPT_LIST_REUSE", "REBAR_OPT_RELEASE_HELD", "REBAR_DESCRIPTOR_STRIPES") },
        [pscustomobject]@{ id = "workarounds"; title = "Fixes"; blurb = "Fixes for particular cards and systems: NVIDIA, AMD, Wine, memory paging."; keys = @(
                "REBAR_CVV", "REBAR_AMD_GLASS_PREPASS", "REBAR_WINE_NO_SPARSE", "REBAR_AUDIO_LOCK") },
        [pscustomobject]@{ id = "diagnostics"; title = "Debug"; blurb = "Logs, captures and debug layers for reports; leave them off to play."; keys = @(
                "REBAR_DLSS_LOG", "REBAR_HAPTICS_LOG", "REBAR_PAD_EFFECTS_LOG", "REBAR_NO_ADVISOR", "REBAR_LOOP_REPORT", "REBAR_GPU_TIMING",
                "REBAR_STACKS_AT_KILL", "REBAR_MEMORY_ORPHANS", "REBAR_D3D12_DEBUG", "REBAR_NAME_OBJECTS", "REBAR_RT_WHOLE", "REBAR_CAPTURE_WORLD",
                "REBAR_DUMP_TARGETS", "REBAR_PIX", "REBAR_PIX_MARKERS") },
        [pscustomobject]@{ id = "other"; title = "Other"; blurb = "Documented switches not yet in a category."; keys = @() }
    )
}

function Get-GameGroupOf([string]$Key) {
    foreach ($g in @(Get-GameGroups)) { if (@($g.keys) -contains $Key) { return [string]$g.id } }
    "other"
}

function Get-GamePages {
    # Category id -> title, in chip order, only those with rows.
    $have = @{}
    foreach ($r in @(Get-GameSettingRows)) { $have[[string]$r.page] = $true }
    $pages = [ordered]@{}
    foreach ($g in @(Get-GameGroups)) { if ($have.ContainsKey([string]$g.id) -or ($null -ne $g.PSObject.Properties["always"] -and $g.always)) { $pages[[string]$g.id] = [string]$g.title } }
    $pages
}

function Get-GamePageOrder { @((Get-GamePages).Keys) }
function Get-GamePageTitle([string]$Page) { $p = Get-GamePages; if ($p.Contains($Page)) { [string]$p[$Page] } else { $Page } }
function Get-GamePageBlurb([string]$Page) {
    $g = @(Get-GameGroups | Where-Object { [string]$_.id -ceq $Page })
    $lead = if ($g.Count -eq 1) { [string]$g[0].blurb } else { Get-GamePageTitle $Page }
    "$lead A row on Default sends nothing of its own; the profile's recommendation and the in-game F10 menu apply."
}

function Get-CatalogStems {
    # Every documented switch name (the catalog rows) plus the documented run flags.
    $ref = Get-Reference
    @(@($ref.Catalog.Rows | ForEach-Object { [string]$_.key }) + @($ref.Catalog.CliFlags | ForEach-Object { [string]$_.name }))
}

function Get-StemTiers {
    # Filter tiers of the switch grid: all, one per document section, then other.
    @("all") + @((Get-Reference).Catalog.Sections | ForEach-Object { [string]$_.id }) + @("other")
}

function Get-StemInfo([string]$Name) {
    # The catalog row of a switch (key, tier = its section id, default, about); $null when undocumented.
    foreach ($r in @((Get-Reference).Catalog.Rows)) {
        if ([string]$r.key -ceq $Name) {
            return [pscustomobject]@{ stem = [string]$r.key; tier = [string]$r.section; default = [string]$r.default; about = [string]$r.about }
        }
    }
    $null
}

function Get-GameSettingsIniPath($Folders) {
    # The F10 menu's file: <DataDir>\<title id>\settings.ini.
    $id = ""
    try { $id = Get-TitleId ([string]$Folders.GameDir) } catch { }
    if ($id -eq "") { $id = "7952987A" }
    [IO.Path]::Combine([string]$Folders.DataDir, $id, "settings.ini")
}

# ---------------------------------------------------------------- this PC

function Get-HardwareFacts {
    # GPU name and dedicated memory (the display adapter class keys, which carry a 64-bit size),
    # RAM and the name of the first adapter. Best effort; never throws.
    $gpu = ""; $vram = 0.0
    try {
        $class = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}"
        foreach ($k in @(Get-ChildItem -Path $class -ErrorAction SilentlyContinue)) {
            $p = Get-ItemProperty -Path $k.PSPath -ErrorAction SilentlyContinue
            if ($null -eq $p -or $null -eq $p.PSObject.Properties["DriverDesc"]) { continue }
            $desc = [string]$p.DriverDesc
            if ($desc -match 'Basic|Remote|Virtual') { continue }
            $bytes = 0.0
            if ($null -ne $p.PSObject.Properties["HardwareInformation.qwMemorySize"]) { $bytes = [double]$p."HardwareInformation.qwMemorySize" }
            if ($bytes / 1GB -gt $vram) { $vram = $bytes / 1GB; $gpu = $desc }
            elseif ($gpu -eq "") { $gpu = $desc }
        }
    } catch { }
    $ram = 0.0
    try {
        Add-Type -AssemblyName Microsoft.VisualBasic
        $ram = (New-Object Microsoft.VisualBasic.Devices.ComputerInfo).TotalPhysicalMemory / 1GB
    } catch { }
    [pscustomobject]@{ Gpu = $gpu; VramGb = [Math]::Round($vram, 1); RamGb = [Math]::Round($ram, 1); Cores = [Environment]::ProcessorCount }
}

function Get-HwProbeText([string]$Exe) {
    # One status line about this PC (GPU, memory), no process started.
    $f = Get-HardwareFacts
    $gpu = if ($f.Gpu -ne "") { $f.Gpu } else { "GPU unknown" }
    $v = if ($f.VramGb -gt 0) { "$($f.VramGb) GB VRAM" } else { "VRAM unknown" }
    "HW: $gpu | $v | $($f.RamGb) GB RAM"
}

function Get-ProfileMode([string]$Label) {
    # "Series X (Keyboard + Mouse)" -> "Keyboard + Mouse" (the text in the brackets).
    $m = [regex]::Match($Label, '\(([^)]*)\)')
    if ($m.Success) { $m.Groups[1].Value } else { "" }
}

function Get-RecommendedProfile($Reference, $Facts, [string]$CurrentId = "") {
    # The profile this PC suits: a Series X profile from 16 GB of VRAM (README: series-x is 16 GB+,
    # series-s 8-12 GB; a 16 GB card reports about 15.9, so the cut is 15), with the same input mode as the current one.
    # The console names come from the profiles themselves. "" when there is none to choose from.
    $profiles = @($Reference.Profiles)
    if ($profiles.Count -eq 0) { return "" }
    $wantConsole = if ($Facts.VramGb -ge 15 -or $Facts.VramGb -le 0) { "series-x" } else { "series-s" }
    $cur = Get-ReferenceProfile $Reference $CurrentId
    $mode = if ($null -ne $cur) { Get-ProfileMode ([string]$cur.Label) } else { "" }
    foreach ($p in $profiles) { if ($p.Console -eq $wantConsole -and (Get-ProfileMode ([string]$p.Label)) -eq $mode) { return [string]$p.Id } }
    foreach ($p in $profiles) { if ($p.Console -eq $wantConsole) { return [string]$p.Id } }
    [string]$profiles[0].Id
}

function Get-RecommendedHeapChoice($Reference, [double]$VramGb) {
    # The shader heap choice (from the helper .bat's own menu) for this much VRAM: the largest
    # whose minimum VRAM fits, else the smallest. $null when the .bat has none.
    $choices = @($Reference.HeapChoices | Sort-Object MinVramGb)
    if ($choices.Count -eq 0) { return $null }
    $pick = $choices[0]
    foreach ($c in $choices) { if ($VramGb -ge $c.MinVramGb) { $pick = $c } }
    $pick
}

function Test-NvidiaGpu([string]$Gpu) { $Gpu -match 'NVIDIA|GeForce|RTX|GTX|Quadro' }

function ConvertFrom-NvProfileStatus([string]$Text) {
    # The shader heap `rebar.exe nv-profile` reports, in MiB: 0 for the driver's default ("not set"),
    # -1 when the text says neither (no NVIDIA driver, an error). With several exes listed, the smallest.
    $best = -1
    foreach ($line in ($Text -split "`r?`n")) {
        $mb = -1
        $m = [regex]::Match($line, 'shader heap (\d+) MiB')
        if ($m.Success) { $mb = [int]$m.Groups[1].Value }
        elseif ($line -match 'shader heap not set|heap not set \(the driver') { $mb = 0 }
        if ($mb -ge 0 -and ($best -lt 0 -or $mb -lt $best)) { $best = $mb }
    }
    $best
}

function Get-NvHeapMb([string]$Exe) {
    # The NVIDIA driver shader heap rebar.exe gets now, read with `rebar.exe nv-profile` (no
    # administrator rights needed to read). 0 = the driver's default 512 MiB; -1 = unknown.
    if ($Exe -eq "" -or -not [IO.File]::Exists($Exe)) { return -1 }
    try {
        $r = Invoke-RebarToolCapture $Exe "nv-profile" "" 20000
        if ($r.TimedOut -or $r.ExitCode -ne 0) { return -1 }
        return (ConvertFrom-NvProfileStatus ([string]$r.StdOut))
    } catch { return -1 }
}

function Get-NvHeapText([int]$Mb) {
    if ($Mb -eq 0) { return "the driver's default 512 MiB" }
    "$Mb MiB"
}

function Get-ShaderHeapPageKey { "shaders" }   # the Game Settings category that also shows the NVIDIA shader heap panel

function Get-ShaderHeapOptions($Reference, [double]$VramGb) {
    # The sizes the Shader heap category offers: each one larp's shader heap .bat lists (the sizes
    # `nv-profile --mb` takes), largest first, the one for this card marked, then the driver default
    # (Mb 0: removes Rebar's driver profile). Each: Mb, Label, Recommended.
    $choices = @($Reference.HeapChoices | Sort-Object Mb -Descending)
    if ($choices.Count -eq 0) {
        $choices = @([pscustomobject]@{ Mb = 2048; MinVramGb = 12 }, [pscustomobject]@{ Mb = 1024; MinVramGb = 8 })
    }
    $rec = Get-RecommendedHeapChoice ([pscustomobject]@{ HeapChoices = $choices }) $VramGb
    $out = New-Object System.Collections.Generic.List[object]
    foreach ($c in $choices) {
        $isRec = ($null -ne $rec -and [int]$c.Mb -eq [int]$rec.Mb)
        $label = "$($c.Mb) MiB (cards of $($c.MinVramGb) GB VRAM or more)"
        if ($isRec) { $label += " - recommended" }
        $out.Add([pscustomobject]@{ Mb = [int]$c.Mb; Label = $label; Recommended = $isRec })
    }
    $out.Add([pscustomobject]@{ Mb = 0; Label = "512 MiB (the driver's default; removes Rebar's driver profile)"; Recommended = $false })
    $out.ToArray()
}

function Get-ShaderHeapView([string]$Gpu, [double]$VramGb, [int]$NowMb, $Recommended, [bool]$HasExe) {
    # What the Shader heap category shows. NowMb from Get-NvHeapMb (0 default, -1 unknown).
    # Kind: ok (at least the recommended size), warn (smaller), info (cannot tell / not NVIDIA).
    $recMb = if ($null -ne $Recommended) { [int]$Recommended.Mb } else { 0 }
    $recText = if ($recMb -gt 0) { "$recMb MiB for this card ($Gpu, $VramGb GB VRAM)" } else { "-" }
    if (-not (Test-NvidiaGpu $Gpu)) {
        $gpuText = if ($Gpu -ne "") { $Gpu } else { "no GPU found" }
        return [pscustomobject]@{ Now = "Not an NVIDIA card ($gpuText)"; Recommended = "-"; Kind = "info"; CanApply = $false
            Note = "The shader heap is an NVIDIA driver setting. Nothing to set on this card." }
    }
    if (-not $HasExe) {
        return [pscustomobject]@{ Now = "Unknown"; Recommended = $recText; Kind = "info"; CanApply = $false
            Note = "Select a rebar.exe build on Play first: the heap is read and set with rebar.exe nv-profile." }
    }
    if ($NowMb -lt 0) {
        return [pscustomobject]@{ Now = "Could not read it"; Recommended = $recText; Kind = "info"; CanApply = $true
            Note = "rebar.exe nv-profile gave no answer (is the NVIDIA driver installed?). Apply still tries; Windows asks for administrator rights." }
    }
    $nowText = Get-NvHeapText $NowMb
    if ($recMb -gt 0 -and $NowMb -lt $recMb) {
        return [pscustomobject]@{ Now = "$nowText - too small"; Recommended = $recText; Kind = "warn"; CanApply = $true
            Note = "Once the game has loaded its ray-tracing pipelines a small heap fills, and the run ends with 0x887A0005 (device removed). Apply sets the size chosen above (Windows asks for administrator rights once); it stays set for later builds." }
    }
    [pscustomobject]@{ Now = "$nowText - OK"; Recommended = $recText; Kind = "ok"; CanApply = $true
        Note = "Set for rebar.exe in the NVIDIA driver; it stays set for later builds. Any other size can be chosen above." }
}

function Get-ShaderHeapWarning([string]$Gpu, [int]$NowMb, $Recommended) {
    # The before-launch warning for a shader heap below the size for this card; $null when there is
    # nothing to warn of (not NVIDIA, no recommendation, heap unknown, or big enough).
    if (-not (Test-NvidiaGpu $Gpu) -or $null -eq $Recommended -or $NowMb -lt 0 -or $NowMb -ge [int]$Recommended.Mb) { return $null }
    [pscustomobject]@{
        Id = "shader-heap"
        Title = "NVIDIA shader heap too small"
        Message = "The NVIDIA driver gives rebar.exe $(Get-NvHeapText $NowMb) of shader heap; this card ($Gpu) needs $($Recommended.Mb) MiB.`r`n`r`nPossible issues: once the game has loaded its ray-tracing pipelines the heap fills, and the game crashes with 0x887A0005 (device removed), usually a few minutes in.`r`n`r`nTo fix it: Game Settings > Shader heap > Apply, or Use recommended (Windows asks for administrator rights once)."
        Details = "Now: $(Get-NvHeapText $NowMb). Recommended: $($Recommended.Mb) MiB. Same as: rebar.exe nv-profile --mb $($Recommended.Mb) from an administrator PowerShell."
    }
}

function Get-RecommendedSettingsLead([string]$SavedFor, [string]$Version) {
    # The opening line of the once-per-version recommended-settings question; $null when it was
    # already answered for this version.
    if ($SavedFor -ceq $Version) { return $null }
    if ($SavedFor -eq "") { return "Recommended settings for this PC are ready." }
    "Rebar was updated. Recommended settings for this PC are ready again."
}

function Get-RecommendationText($Reference, $Facts, [string]$CurrentId, [int]$HeapMb = -1) {
    # Message and details for the recommended-settings dialog. $HeapMb: the NVIDIA shader heap now
    # (Get-NvHeapMb; -1 unknown). NeedsHeap: Use recommended also raises it to Heap.Mb.
    $id = Get-RecommendedProfile $Reference $Facts $CurrentId
    $label = if ($id -ne "") { (Get-ReferenceProfile $Reference $id).Label } else { "(none found)" }
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("This PC: $($Facts.Gpu), $($Facts.VramGb) GB VRAM, $($Facts.RamGb) GB RAM.")
    $lines.Add("Profile: $label (larp's own recommendation, read from its batch file).")
    $heap = Get-RecommendedHeapChoice $Reference $Facts.VramGb
    $details = New-Object System.Collections.Generic.List[string]
    $needsHeap = $false
    if ($null -ne $heap -and (Test-NvidiaGpu $Facts.Gpu)) {
        if ($HeapMb -ge $heap.Mb) {
            $details.Add("NVIDIA shader heap: already $HeapMb MiB.")
        } else {
            $needsHeap = $true
            $now = if ($HeapMb -ge 0) { " (now $(Get-NvHeapText $HeapMb))" } else { "" }
            $details.Add("NVIDIA: Use recommended also raises the driver shader heap to $($heap.Mb) MiB$now; Windows asks for administrator rights once. Too small a heap ends the game with 0x887A0005 (device removed). $($heap.Text)")
        }
    }
    foreach ($r in @(Get-SystemRecommendations $Facts)) { $details.Add("$($r.Key)=$($r.Value): $($r.Why)") }
    if ($Facts.RamGb -gt 0 -and $Facts.RamGb -lt 16) { $details.Add("Under 16 GB of RAM: close other programs before the first long start.") }
    [pscustomobject]@{ ProfileId = $id; Message = ($lines -join "`r`n"); Details = ($details -join "`r`n"); Heap = $heap; NeedsHeap = $needsHeap }
}
