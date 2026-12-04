# lib/Core.ps1: folders, settings, presets, switch grid rules, the game environment and JSON I/O.
# Functions only; Rebar.ps1 dot-sources this file. Nothing here touches the UI, the firewall
# or the registry.

function Get-RecommendedSettingsLead([string]$SavedFor, [string]$Version) {
    # $null when this launcher version was already answered. The first answer and
    # each later version ask again; the player's settings stay unless they agree.
    if ($SavedFor -eq $Version) { return $null }
    if ([string]$SavedFor -eq "") {
        "Recommended settings for this PC. Nothing changes unless you choose Use recommended."
    } else {
        "Rebar was updated. Here are the recommended settings for this PC now. Nothing changes unless you choose Use recommended."
    }
}

function Format-RecommendedRigDialog([string]$Raw) {
    # Turn `rebar rig` stdout into a short dialog Message + optional Details (why notes).
    # Never dumps the full NAME=VALUE wall into the main message.
    $text = ([string]$Raw).Trim()
    if ($text -eq "") {
        return [pscustomobject]@{ Message = "Could not read hardware recommendations."; Details = "" }
    }
    if ($text -like "rebar rig could not be read:*" -or $text -like "Could not*") {
        return [pscustomobject]@{ Message = $text; Details = "" }
    }

    $pc = New-Object System.Collections.Generic.List[string]
    $picks = New-Object System.Collections.Generic.List[string]
    $why = New-Object System.Collections.Generic.List[string]
    $tierLine = ""
    $section = "hw"
    foreach ($line in ($text -split "`r?`n")) {
        $t = $line.TrimEnd()
        if ($t -eq "") { continue }
        if ($t -match '^why:\s*$') { $section = "why"; continue }
        if ($t -match '^per start') { $section = "skip"; continue }
        if ($t -match '^\(nothing written') { continue }
        if ($section -eq "skip") { continue }
        if ($section -eq "why") {
            $w = $t.Trim()
            if ($w -like "note:*") { $w = $w.Substring(5).Trim() }
            if ($w -ne "") { [void]$why.Add($w) }
            continue
        }
        if ($t -match '^tier\s+(\d+).*preset\s+(\w+)') {
            $tierLine = "Tier $($Matches[1]), preset $($Matches[2].ToUpperInvariant())"
            continue
        }
        if ($t -match '^\s*(REBAR_[A-Z0-9_]+)=([^\s]*)\s+.*\((.+);\s*(.+)\)$') {
            $key = $Matches[1]
            $val = $Matches[2].Trim()
            $labelShown = $Matches[3].Trim()
            # Prefer the human label from rig ("CONSOLE SERIES X") over the stem name.
            $nice = ($labelShown -replace '\s+', ' ').Trim().ToLowerInvariant()
            if ($nice -ne "") {
                $parts = $nice -split '([/ ])'
                $nice = ($(foreach ($p in $parts) {
                    if ($p -match '^(dlss|fsr4|fps|rt|vram|cpu|gpu|bar)$') { $p.ToUpperInvariant() }
                    elseif ($p -match '^\d+x$' -or $p -eq 'x') { $p.ToUpperInvariant() }
                    elseif ($p -match '^[a-z]') { $p.Substring(0, 1).ToUpperInvariant() + $p.Substring(1) }
                    else { $p }
                }) -join '')
            }
            # RT off is a stability pick (device-removed crashes), not "your GPU is too weak".
            if ($key -eq "REBAR_MENU_RT" -and $val -eq "off") {
                $nice = "Ray tracing off for now (still crashy on many cards, high-end included; try Hardware in F1 later)"
            }
            if ($nice -eq "") { continue }
            [void]$picks.Add($nice)
            continue
        }
        if ($t -match '^\s*REBAR_') { continue }
        if ($t -match '^(card|video mem|resize BAR|GPU upload|GPU sched\.?|memory|monitor)\s+(.*)$') {
            $kind = $Matches[1]
            $rest = $Matches[2].Trim()
            switch -Regex ($kind) {
                '^card$' {
                    $card = ($rest -replace '\s+\((NVIDIA|AMD|Intel).*$', '')
                    if ($card -ne "") { [void]$pc.Add([string]$card) }
                }
                '^video mem$' {
                    if ($rest -match 'budget\s+([\d.]+ GB)') { [void]$pc.Add("$($Matches[1]) VRAM budget") }
                }
                '^memory$' {
                    if ($rest -match '^([\d.]+ GB) RAM') { [void]$pc.Add("$($Matches[1]) RAM") }
                }
                '^monitor$' { [void]$pc.Add([string]$rest) }
                '^resize BAR$' {
                    if ($rest -match '^(on|off)') { [void]$pc.Add("Resizable BAR $($Matches[1])") }
                }
                '^GPU sched' {
                    if ($rest -match '^(on|off)') { [void]$pc.Add("GPU scheduling $($Matches[1])") }
                }
            }
        }
    }

    $msg = New-Object System.Collections.Generic.List[string]
    if ($pc.Count -gt 0) { [void]$msg.Add(($pc -join " | ")) }
    if ($tierLine -ne "") { [void]$msg.Add($tierLine) }
    if ($picks.Count -gt 0) {
        [void]$msg.Add("")
        [void]$msg.Add("Would set:")
        $shown = @($picks | Select-Object -First 10)
        foreach ($p in $shown) { [void]$msg.Add("  - $p") }
        if ($picks.Count -gt $shown.Count) { [void]$msg.Add("  - and $($picks.Count - $shown.Count) more") }
    } else {
        [void]$msg.Add("Apply auto-detect picks for this PC (console, resolution, upscaling, frame gen, and related F1 rows).")
    }

    $details = ""
    if ($why.Count -gt 0) {
        $details = (@($why | Select-Object -First 8 | ForEach-Object { "- $_" })) -join "`r`n"
    }
    [pscustomobject]@{ Message = ($msg -join "`r`n"); Details = $details }
}

function Get-DynamicRigRecommendation([string]$Raw, [string]$HwProbe = "") {
    # Parse `rebar rig` output into a compact recommendation object the UI can apply.
    # Values stay conservative when a field is missing.
    $text = ([string]$Raw)
    $card = ""
    $tier = -1
    $preset = ""
    $vramBudgetGb = 0.0
    $menuRt = ""
    $menuConsole = ""
    $menuDlss = ""
    foreach ($line in ($text -split "`r?`n")) {
        $t = $line.Trim()
        if ($t -eq "") { continue }
        if ($t -match '^card\s+(.+?)(\s+\((NVIDIA|AMD|Intel).*)?$') {
            $card = $Matches[1].Trim()
            continue
        }
        if ($t -match '^video mem\s+.*budget\s+([\d.]+)\s*GB') {
            try { $vramBudgetGb = [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture) } catch { }
            continue
        }
        if ($t -match '^tier\s+(\d+).*\bpreset\s+([A-Za-z0-9_]+)\b') {
            $tier = [int]$Matches[1]
            $preset = [string]$Matches[2]
            continue
        }
        if ($t -match '^REBAR_MENU_RT=([a-z]+)') { $menuRt = $Matches[1].ToLowerInvariant(); continue }
        if ($t -match '^REBAR_MENU_CONSOLE=([a-z\-]+)') { $menuConsole = $Matches[1].ToLowerInvariant(); continue }
        if ($t -match '^REBAR_MENU_DLSS=([a-z0-9\-]+)') { $menuDlss = $Matches[1].ToLowerInvariant(); continue }
    }
    $rtCapable = ([string]$HwProbe -match 'HWRT\s+(ok|on|ready|1|true)')
    $highClass = ($card -match 'RTX\s*(5090|5080|5070|4090|4080|4070)')
    $lowBudget = ($vramBudgetGb -gt 0.0 -and $vramBudgetGb -lt 10.0) -or ($tier -ge 0 -and $tier -le 1)
    $preferRt = $false
    if ($rtCapable -and $highClass -and $vramBudgetGb -ge 12.0 -and $tier -ge 2) { $preferRt = $true }
    if ($lowBudget) { $preferRt = $false }
    if ($menuConsole -eq "") { $menuConsole = if ($lowBudget) { "series-s" } else { "series-x" } }
    if ($menuDlss -eq "") {
        if ($lowBudget) { $menuDlss = "performance" }
        elseif ($vramBudgetGb -ge 14.0) { $menuDlss = "quality" }
        else { $menuDlss = "balanced" }
    }
    $profile = "Balanced"
    if ($preferRt) { $profile = "High RT" }
    elseif ($lowBudget) { $profile = "Low VRAM" }
    [pscustomobject]@{
        Card = $card
        Tier = $tier
        Preset = $preset
        VramBudgetGb = $vramBudgetGb
        MenuRt = $menuRt
        MenuConsole = $menuConsole
        MenuDlss = $menuDlss
        RtCapable = [bool]$rtCapable
        PreferRt = [bool]$preferRt
        Profile = $profile
    }
}

function Apply-DynamicRigRecommendation($Settings, $Recommendation) {
    # Apply dynamic defaults derived from `rebar rig` + probe readiness.
    if ($null -eq $Settings -or $null -eq $Recommendation) { return "" }
    $Settings.Console = if ([string]$Recommendation.MenuConsole -eq "series-s") { "series-s" } else { "series-x" }
    $Settings.Dlss = [string]$Recommendation.MenuDlss
    $Settings.Preset = Get-DefaultPresetName
    # Keep the Rebar switch grid stable; dynamic behavior is in launcher/runtime options.
    $Settings.Switches = ConvertTo-SwitchRows (Get-TeamSwitches)
    $note = ""
    if ([bool]$Recommendation.PreferRt) {
        $Settings.RayTracing = $true
        $Settings.Reflex = "boost"
        if ([double]$Recommendation.VramBudgetGb -ge 14.0) {
            $Settings.Resolution = "default"
            $Settings.FrameGen = "2"
            $Settings.FramegenReady = $true
            $note = "High-end profile: RT on, DLSS quality, FG x2."
        } else {
            $Settings.Resolution = "1080to1440"
            $Settings.FrameGen = ""
            $Settings.FramegenReady = $false
            $note = "RT-capable profile: RT on, balanced render budget."
        }
    } else {
        $Settings.RayTracing = $false
        $Settings.Reflex = "on"
        if ([string]$Recommendation.MenuConsole -eq "series-s") {
            $Settings.Resolution = "1080to1440"
            $Settings.FrameGen = ""
            $Settings.FramegenReady = $false
            $note = "Low-VRAM profile: Series S, RT off, leaner resolution."
        } else {
            $Settings.Resolution = "default"
            $Settings.FrameGen = ""
            $Settings.FramegenReady = $false
            $note = "Balanced profile: RT off for stability."
        }
    }
    $note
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

# Catalog from `rebar launcher-catalog` for the selected build (null until Sync-LauncherCatalog).
# Hashtable so StrictMode never treats the holder as "not set" when Catalog is $null.
Set-Variable -Name RebarCatalogBag -Scope Script -Value (@{ Catalog = $null; Exe = ""; Sha = "" }) -Force

function Get-CatalogBag {
    $v = Get-Variable -Name RebarCatalogBag -Scope Script -ErrorAction SilentlyContinue
    if ($null -eq $v) {
        Set-Variable -Name RebarCatalogBag -Scope Script -Value (@{ Catalog = $null; Exe = ""; Sha = "" }) -Force
        $v = Get-Variable -Name RebarCatalogBag -Scope Script
    }
    $v.Value
}

function Get-EmbeddedPlayDefaults {
    # Fallback when the selected build cannot print launcher-catalog (old exe / tests).
    # Keep aligned with apps/rebar/src/play.rs SETTINGS.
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
        REBAR_TEXTURE_CATCHUP = "0"; REBAR_TEXTURE_STAGE_MS = "32"
        REBAR_AHEAD_CARD_PCT = "95"; REBAR_AHEAD_NORMAL = "1"; REBAR_BUFFERS_KEPT = "2048"
        REBAR_WAIT_RESIDENT = "textures"; REBAR_LEVELS_ON_DEMAND = "0"
        REBAR_TEX_PARK = "1"; REBAR_TEX_COMPACT = "1"; REBAR_POOL_TRIM = "1"
        REBAR_SLOT_EVICT_KEPT = "1"
        REBAR_PRELUDE_UPLOADS = "1"; REBAR_SHOW_NEW_LATER = "1"; REBAR_POOL_SMALL = "auto"
        REBAR_TABLED_REREAD = "1"; REBAR_QUEUE_HOST_TEXTURES = "0"
        REBAR_HEAP_SYNC = "0"; REBAR_HEAP_SYNC_FIRST = "0"; REBAR_SYNC_IN_PLACE = "1"
        REBAR_SPANS_QUICK = "1"; REBAR_SYNC_FINE = "1"; REBAR_HEAP_SYNC_AT_SUBMIT = "0"
        REBAR_AMBIENT = "0.8"; REBAR_AMBIENT_AIR = "1"; REBAR_BVH_MISS = "1"; REBAR_NAN_SCRUB = "1"
        REBAR_EARLY_DEPTH = "1"; REBAR_EXACT64 = "71883e40620a567a+7168dd781ca7efb9"; REBAR_PIPELINE_BOOK = "1"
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
        REBAR_HEAP_TEXTURES_ASIDE = "1"; REBAR_TEXTURE_PARTIAL = "1"
        REBAR_DECOMMIT_NOTED = "1"; REBAR_DSTORAGE_SAME = "1"; REBAR_FILE_PHYSICAL = "1"
        REBAR_BVH_STUB = "1"
    }
}

function ConvertFrom-CatalogDefaults($Catalog) {
    $out = [ordered]@{}
    if ($null -eq $Catalog -or $null -eq $Catalog.play -or $null -eq $Catalog.play.defaults) {
        return Get-EmbeddedPlayDefaults
    }
    foreach ($row in @($Catalog.play.defaults)) {
        $n = [string]$row.name
        if ($n -ne "") { $out[$n] = [string]$row.value }
    }
    if ($out.Count -eq 0) { return Get-EmbeddedPlayDefaults }
    $out
}

function Sync-LauncherCatalog([string]$Exe, [string]$CacheDir = "") {
    # Load `rebar launcher-catalog` from $Exe into RebarCatalogBag. Returns $true on success.
    if (-not [IO.File]::Exists($Exe)) { return $false }
    $sha = ""
    try {
        $sha = (Get-FileHash -Algorithm SHA256 -LiteralPath $Exe).Hash
    } catch { }
    $bag = Get-CatalogBag
    if ($sha -ne "" -and $sha -eq [string]$bag.Sha -and [string]$bag.Exe -eq $Exe -and $null -ne $bag.Catalog) {
        return $true
    }
    $cachePath = ""
    if ($CacheDir -ne "" -and $sha -ne "") {
        $cachePath = [IO.Path]::Combine($CacheDir, "launcher-catalog-$sha.json")
        if ([IO.File]::Exists($cachePath)) {
            try {
                $bag.Catalog = Get-Content -LiteralPath $cachePath -Raw -Encoding UTF8 | ConvertFrom-Json
                $bag.Exe = $Exe
                $bag.Sha = $sha
                return $true
            } catch { }
        }
    }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = "launcher-catalog"
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.WorkingDirectory = [IO.Path]::GetDirectoryName($Exe)
    try {
        $p = [Diagnostics.Process]::Start($psi)
        $out = $p.StandardOutput.ReadToEnd()
        [void]$p.StandardError.ReadToEnd()
        if (-not $p.WaitForExit(60000)) { try { $p.Kill() } catch { }; return $false }
        if ($p.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($out)) {
            # Older builds: fall back to play-defaults lines.
            $psi.Arguments = "play-defaults"
            $p2 = [Diagnostics.Process]::Start($psi)
            $lines = $p2.StandardOutput.ReadToEnd()
            [void]$p2.StandardError.ReadToEnd()
            [void]$p2.WaitForExit(30000)
            if ($p2.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($lines)) { return $false }
            $defaults = New-Object System.Collections.ArrayList
            foreach ($line in ($lines -split "`r?`n")) {
                if ($line -match '^(REBAR_[A-Z0-9_]+)=(.*)$') {
                    [void]$defaults.Add([pscustomobject]@{ name = $Matches[1]; value = $Matches[2] })
                }
            }
            $bag.Catalog = [pscustomobject]@{
                schema = 0
                play = [pscustomobject]@{ defaults = @($defaults); args = @() }
                kept_env = @(); f1 = [pscustomobject]@{ rows = @(); presets = @() }
                commands = @(); stems = @()
            }
        } else {
            $bag.Catalog = $out | ConvertFrom-Json
        }
        $bag.Exe = $Exe
        $bag.Sha = $sha
        if ($cachePath -ne "") {
            try {
                [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($cachePath)) | Out-Null
                ($bag.Catalog | ConvertTo-Json -Depth 12) | Set-Content -LiteralPath $cachePath -Encoding UTF8
            } catch { }
        }
        $true
    } catch {
        $false
    }
}

function Get-LauncherCatalog { (Get-CatalogBag).Catalog }

function Get-PlayDefaults {
    # Prefer catalog synced from the selected build; else embedded fallback.
    $cat = (Get-CatalogBag).Catalog
    if ($null -ne $cat) {
        return (ConvertFrom-CatalogDefaults $cat)
    }
    Get-EmbeddedPlayDefaults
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
    # Start with no machine locks configured; players can add their own lock files in Settings.
    [string[]]@()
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
    # 30 s once both are on), guard 0.6 GB, no machine locks configured, saves backed up before
    # each launch (newest 10 kept). Play CLI fields mirror `rebar play` flags.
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
        # `rebar play` CLI (not env — play clears non-KEPT REBAR_*).
        Dlss = "quality"; FrameGen = ""; FramegenReady = $false; FgType = "auto"
        Reflex = "off"; Fps = 60; Preload = $false
        # Local-dev: allow launch without firewall containment (warn in UI).
        ContainmentBypass = $false
        # Extra play toggles (arrive as --set / post-run UX).
        ShowPanel = $false; ShowHud = $false; QuietMode = $false; AutoOpenLog = $false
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
        Dlss               = @{ Kind = "choice"; Allowed = (Get-DlssModes) }
        FrameGen           = @{ Kind = "choice"; Allowed = (Get-FrameGenChoices) }
        FramegenReady      = @{ Kind = "bool" }
        FgType             = @{ Kind = "choice"; Allowed = (Get-FgTypes) }
        Reflex             = @{ Kind = "choice"; Allowed = (Get-ReflexModes) }
        Fps                = @{ Kind = "int"; Min = 1; Max = 1000 }
        Preload            = @{ Kind = "bool" }
        ContainmentBypass  = @{ Kind = "bool" }
        ShowPanel          = @{ Kind = "bool" }
        ShowHud            = @{ Kind = "bool" }
        QuietMode          = @{ Kind = "bool" }
        AutoOpenLog        = @{ Kind = "bool" }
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
    if ($Settings.Contains("ShowPanel") -and [bool]$Settings.ShowPanel) { $sets["REBAR_PANEL"] = "1" }
    if ($Settings.Contains("ShowHud") -and [bool]$Settings.ShowHud) { $sets["REBAR_HUD"] = "1" }
    if ($Settings.Contains("QuietMode") -and [bool]$Settings.QuietMode) {
        $sets["REBAR_THIN"] = "0"
        $sets["REBAR_JOIN_PARTS"] = "0"
        $sets["REBAR_UPLOAD_AHEAD"] = "0"
    }
    $sets
}

function Export-LaunchScript($Settings, $Folders, [string]$Path, [ValidateSet("cmd", "ps1")][string]$Kind = "cmd") {
    $exe = [string]$Settings.Exe
    if ($exe -eq "") { $exe = "rebar.exe" }
    $argv = Get-GameArguments $Settings $Folders
    if ($Kind -eq "ps1") {
        $body = @"
# Generated by Rebar launcher
`$ErrorActionPreference = 'Stop'
& $(Format-PlayArg $exe) $argv
"@
    } else {
        $body = @"
@echo off
REM Generated by Rebar launcher
$(Format-PlayArg $exe) $argv
"@
    }
    [IO.File]::WriteAllText($Path, $body)
    $Path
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
    # resolution / picture flags / grid diffs must arrive as CLI flags and --set.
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
    $dlss = "quality"
    if ($Settings.Contains("Dlss") -and [string]$Settings.Dlss -ne "") { $dlss = [string]$Settings.Dlss }
    [void]$parts.Add("--dlss"); [void]$parts.Add((Format-PlayArg $dlss))
    $fgType = "auto"
    if ($Settings.Contains("FgType") -and [string]$Settings.FgType -ne "") { $fgType = [string]$Settings.FgType }
    [void]$parts.Add("--fg-type"); [void]$parts.Add((Format-PlayArg $fgType))
    $reflex = "off"
    if ($Settings.Contains("Reflex") -and [string]$Settings.Reflex -ne "") { $reflex = [string]$Settings.Reflex }
    [void]$parts.Add("--reflex"); [void]$parts.Add((Format-PlayArg $reflex))
    $fps = 60
    if ($Settings.Contains("Fps")) {
        try { $fps = [int]$Settings.Fps } catch { $fps = 60 }
    }
    if ($fps -lt 1) { $fps = 1 }
    if ($fps -gt 1000) { $fps = 1000 }
    [void]$parts.Add("--fps"); [void]$parts.Add("$fps")
    $frameGen = ""
    if ($Settings.Contains("FrameGen")) { $frameGen = [string]$Settings.FrameGen }
    if ($frameGen -match '^[2-6]$') {
        [void]$parts.Add("--framegen"); [void]$parts.Add($frameGen)
    }
    if ($Settings.Contains("FramegenReady") -and [bool]$Settings.FramegenReady) {
        [void]$parts.Add("--framegen-ready")
    } else {
        [void]$parts.Add("--no-framegen-ready")
    }
    if ($Settings.Contains("Preload") -and [bool]$Settings.Preload) {
        [void]$parts.Add("--preload")
    }
    $overrides = Get-LaunchSetOverrides $Settings
    foreach ($k in @($overrides.Keys)) {
        [void]$parts.Add("--set")
        [void]$parts.Add((Format-PlayArg "$k=$($overrides[$k])"))
    }
    ($parts -join " ")
}

function Get-SteamLaunchOptions($Settings, $Folders) {
    # Steam "Launch Options" text: same as Get-GameArguments without a leading rebar.exe.
    Get-GameArguments $Settings $Folders
}

function Get-CatalogStems {
    $cat = (Get-CatalogBag).Catalog
    if ($null -eq $cat -or $null -eq $cat.stems) { return @() }
    @($cat.stems)
}

function Get-CatalogF1Rows {
    $cat = (Get-CatalogBag).Catalog
    if ($null -eq $cat -or $null -eq $cat.f1) { return @() }
    @($cat.f1.rows)
}

function Get-CatalogCommands {
    $cat = (Get-CatalogBag).Catalog
    if ($null -eq $cat -or $null -eq $cat.commands) { return @() }
    @($cat.commands)
}

function Get-DlssModes { @("off", "dlaa", "quality", "balanced", "performance", "ultraperformance") }
function Get-FgTypes { @("auto", "dlss", "fsr", "fsr4") }
function Get-ReflexModes { @("off", "on", "boost") }
function Get-FrameGenChoices { @("", "2", "3", "4", "5", "6") }
function Get-FrameGenLabels { @("off", "2x", "3x", "4x", "5x", "6x") }
function ConvertTo-FrameGenLabel([string]$Value) {
    if ($Value -eq "" -or $Value -eq "0" -or $Value -eq "1") { return "off" }
    if ($Value -match '^[2-6]$') { return "${Value}x" }
    "off"
}
function ConvertFrom-FrameGenLabel([string]$Label) {
    if ($Label -eq "off" -or $Label -eq "") { return "" }
    if ($Label -match '^([2-6])x$') { return $Matches[1] }
    if ($Label -match '^[2-6]$') { return $Label }
    ""
}

function Get-StemTiers {
    @("all", "play", "graphics", "memory", "hwrt", "dev", "lock")
}

function Get-CatalogProp($Obj, [string]$Name, $Default = $null) {
    # StrictMode-safe property read: ConvertFrom-Json omits serde skip_serializing_if fields.
    if ($null -eq $Obj) { return $Default }
    $p = $Obj.PSObject.Properties[$Name]
    if ($null -eq $p) { return $Default }
    $p.Value
}

function Get-StemInfo([string]$Name) {
    foreach ($s in @(Get-CatalogStems)) {
        if ([string]::Equals([string](Get-CatalogProp $s "name" ""), $Name, [StringComparison]::OrdinalIgnoreCase)) { return $s }
    }
    $null
}

function Get-FilteredSwitchRows($Settings, [string]$Filter = "", [string]$Tier = "all") {
    # Switch rows that match an optional name filter and catalog tier (all = no tier filter).
    $filter = ([string]$Filter).Trim()
    $tier = ([string]$Tier).Trim().ToLowerInvariant()
    if ($tier -eq "") { $tier = "all" }
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($s in @($Settings.Switches)) {
        $name = ([string]$s.Name).Trim()
        if ($name -eq "" -and ([string]$s.Value).Trim() -eq "") { continue }
        if ($filter -ne "" -and $name -notlike "*$filter*") { continue }
        if ($tier -ne "all") {
            $info = Get-StemInfo $name
            $stemTier = if ($null -ne $info) { [string](Get-CatalogProp $info "tier" "dev") } else { "dev" }
            if ($stemTier -cne $tier) { continue }
        }
        $rows.Add($s)
    }
    $rows.ToArray()
}

function Import-SettingsTxt([string]$Path) {
    # Parse REBAR_NAME=VALUE lines (and optional --set NAME=VALUE) from a rebar-settings.txt.
    if (-not [IO.File]::Exists($Path)) { throw "File not found: $Path" }
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        $t = $line.Trim()
        if ($t -eq "" -or $t.StartsWith("#") -or $t.StartsWith(";")) { continue }
        if ($t -match '^--set\s+(.+)$') { $t = $Matches[1].Trim() }
        if ($t -match '^(REBAR_[A-Z0-9_]+)\s*=\s*(.*)$') {
            $rows.Add((New-SwitchRow $Matches[1] $Matches[2].Trim()))
        }
    }
    $rows.ToArray()
}

function Get-RebarMenuHome {
    # Same folder `rebar play` / `rebar rig` use for rebar-settings.txt.
    $override = [string][Environment]::GetEnvironmentVariable("REBAR_HOME")
    if ($override -ne "") { return $override.TrimEnd('\', '/') }
    [IO.Path]::Combine([Environment]::GetFolderPath("LocalApplicationData"), "rebar")
}

function Get-MenuSettingsPath([string]$MenuHome = "") {
    if ($MenuHome -eq "") { $MenuHome = Get-RebarMenuHome }
    [IO.Path]::Combine($MenuHome, "rebar-settings.txt")
}

function Get-MenuRt([string]$MenuHome = "") {
    # F1 RAY TRACING row: off | software | hardware | $null when unset / no file.
    # Play applies this over the launcher Ray tracing checkbox.
    $path = Get-MenuSettingsPath $MenuHome
    if (-not [IO.File]::Exists($path)) { return $null }
    foreach ($line in [IO.File]::ReadAllLines($path)) {
        $t = $line.Trim()
        if ($t -match '^REBAR_MENU_RT\s*=\s*(.*)$') {
            $v = $Matches[1].Trim().ToLowerInvariant()
            if ($v -in @("off", "software", "hardware")) { return $v }
            return $null
        }
    }
    $null
}

function Set-MenuRt([string]$Value, [string]$MenuHome = "") {
    # Write or clear REBAR_MENU_RT so F1 and the launcher checkbox agree at play time.
    # $Value: off | software | hardware | "" (remove the line).
    $path = Get-MenuSettingsPath $MenuHome
    $dir = [IO.Path]::GetDirectoryName($path)
    if (-not [IO.Directory]::Exists($dir)) { [void][IO.Directory]::CreateDirectory($dir) }
    $want = ([string]$Value).Trim().ToLowerInvariant()
    if ($want -ne "" -and $want -notin @("off", "software", "hardware")) {
        throw "MENU_RT must be off, software, hardware, or empty (got '$Value')"
    }
    $lines = New-Object System.Collections.Generic.List[string]
    $found = $false
    if ([IO.File]::Exists($path)) {
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ($line -match '^\s*REBAR_MENU_RT\s*=') {
                $found = $true
                if ($want -ne "") { [void]$lines.Add("REBAR_MENU_RT=$want") }
                continue
            }
            [void]$lines.Add($line)
        }
    } else {
        [void]$lines.Add("# Saved by the F1 menu; applied over the play settings at every start (an empty value: unset).")
    }
    if (-not $found -and $want -ne "") { [void]$lines.Add("REBAR_MENU_RT=$want") }
    [IO.File]::WriteAllLines($path, $lines.ToArray())
}

function Sync-RayTracingFromMenu($Settings, [string]$MenuHome = "") {
    # Align launcher RayTracing with F1 REBAR_MENU_RT when the menu file has a say.
    # Returns $true when Settings.RayTracing changed.
    $rt = Get-MenuRt $MenuHome
    if ($null -eq $rt) { return $false }
    $want = $rt -ne "off"
    if ([bool]$Settings.RayTracing -eq $want) { return $false }
    $Settings.RayTracing = $want
    $true
}

function Sync-MenuRtFromRayTracing($Settings, [string]$MenuHome = "") {
    # Push the launcher checkbox into F1 so play does not keep an old MENU_RT=off.
    if ([bool]$Settings.RayTracing) { Set-MenuRt "software" $MenuHome }
    else { Set-MenuRt "off" $MenuHome }
}

function Export-SwitchPresetJson($Settings, [string]$Path) {
    $payload = [ordered]@{
        schema = 1
        preset = [string]$Settings.Preset
        console = [string]$Settings.Console
        ray_tracing = [bool]$Settings.RayTracing
        dlss = [string]$Settings.Dlss
        framegen = [string]$Settings.FrameGen
        fg_type = [string]$Settings.FgType
        reflex = [string]$Settings.Reflex
        fps = [int]$Settings.Fps
        switches = @(@($Settings.Switches) | ForEach-Object { [ordered]@{ Name = [string]$_.Name; Value = [string]$_.Value } })
    }
    Write-JsonFile $payload $Path
}

function New-BugReportZip {
    # Paths-only bug zip: selected run's game.log (+ game.out/result.json if present), crashes.log,
    # crash.log under data — no game assets. Returns ZipPath.
    param(
        [string]$RunDir = "",
        [Parameter(Mandatory = $true)]$Folders,
        [string]$DestinationDir = ""
    )
    if ($DestinationDir -eq "") { $DestinationDir = [Environment]::GetFolderPath("Desktop") }
    $stamp = (Get-Date).ToString("yyyyMMdd-HHmmss")
    $zipPath = [IO.Path]::Combine($DestinationDir, "rebar-bug-$stamp.zip")
    $stage = [IO.Path]::Combine([IO.Path]::GetTempPath(), "rebar-bug-$stamp-$PID")
    [void][IO.Directory]::CreateDirectory($stage)
    try {
        $copied = 0
        if ($RunDir -ne "" -and [IO.Directory]::Exists($RunDir)) {
            foreach ($name in @("game.log", "game.out", "result.json", "env.txt", "evidence-errors.txt")) {
                $src = [IO.Path]::Combine($RunDir, $name)
                if ([IO.File]::Exists($src)) {
                    [IO.File]::Copy($src, [IO.Path]::Combine($stage, $name), $true)
                    $copied++
                }
            }
        }
        $data = [string]$Folders.DataDir
        if ($data -ne "") {
            foreach ($name in @("crashes.log", "crash.log")) {
                $src = [IO.Path]::Combine($data, $name)
                if ([IO.File]::Exists($src)) {
                    [IO.File]::Copy($src, [IO.Path]::Combine($stage, $name), $true)
                    $copied++
                }
            }
        }
        $list = [IO.Path]::Combine($stage, "PATHS.txt")
        @(
            "Rebar bug zip (paths / logs only - no game assets)"
            "created=$stamp"
            "run=$RunDir"
            "data=$data"
            "files=$copied"
        ) | Set-Content -LiteralPath $list -Encoding UTF8
        if ([IO.File]::Exists($zipPath)) { Remove-Item -LiteralPath $zipPath -Force }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::CreateFromDirectory($stage, $zipPath)
        $zipPath
    } finally {
        try { if ([IO.Directory]::Exists($stage)) { Remove-Item -LiteralPath $stage -Recurse -Force } } catch { }
    }
}

function Get-ToolCommandLine([string]$Exe, [string]$Command, [string]$ExtraArgs = "") {
    $parts = New-Object System.Collections.Generic.List[string]
    [void]$parts.Add((Format-PlayArg $Exe))
    [void]$parts.Add($Command)
    $extra = ([string]$ExtraArgs).Trim()
    if ($extra -ne "") { [void]$parts.Add($extra) }
    ($parts -join " ")
}

function Invoke-RebarToolCapture([string]$Exe, [string]$Command, [string]$ExtraArgs = "", [int]$TimeoutMs = 120000) {
    # Run one rebar tool command and capture stdout/stderr + exit code (no new console window).
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $args = $Command
    if (([string]$ExtraArgs).Trim() -ne "") { $args = "$Command $(([string]$ExtraArgs).Trim())" }
    $psi.Arguments = $args
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.WorkingDirectory = [IO.Path]::GetDirectoryName($Exe)
    $p = [Diagnostics.Process]::Start($psi)
    $out = $p.StandardOutput.ReadToEnd()
    $err = $p.StandardError.ReadToEnd()
    if (-not $p.WaitForExit($TimeoutMs)) {
        try { $p.Kill() } catch { }
        return [pscustomobject]@{ ExitCode = -1; StdOut = $out; StdErr = $err; TimedOut = $true; Argv = (Get-ToolCommandLine $Exe $Command $ExtraArgs) }
    }
    [pscustomobject]@{ ExitCode = $p.ExitCode; StdOut = $out; StdErr = $err; TimedOut = $false; Argv = (Get-ToolCommandLine $Exe $Command $ExtraArgs) }
}

function Get-HwProbeText([string]$Exe) {
    # Short readiness line from hidden rebar probes (best-effort; never throws).
    if ($Exe -eq "" -or -not [IO.File]::Exists($Exe)) { return "HW: pick a build to probe" }
    $bits = New-Object System.Collections.Generic.List[string]
    foreach ($cmd in @("shader-model", "hardware-rt")) {
        try {
            $r = Invoke-RebarToolCapture $Exe $cmd "" 8000
            $line = (@(($r.StdOut -split "`r?`n") | Where-Object { $_.Trim() -ne "" } | Select-Object -First 1) -join "").Trim()
            if ($line -eq "") { $line = if ($r.ExitCode -eq 0) { "ok" } else { "n/a" } }
            if ($cmd -eq "shader-model") { [void]$bits.Add("SM $line") }
            else { [void]$bits.Add("HWRT $line") }
        } catch {
            [void]$bits.Add("$cmd ?")
        }
    }
    try {
        $bar = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Name "HwSchMode" -ErrorAction SilentlyContinue
        if ($null -ne $bar) { [void]$bits.Add("HwSch $($bar.HwSchMode)") }
    } catch { }
    "HW: " + ($bits -join " | ")
}
