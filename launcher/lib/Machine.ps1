# lib/Machine.ps1: build discovery, file hashing, containment and DPI checks, the title id, the
# saves location, the converted-save reset and opening folders. Functions only.

# ---------------------------------------------------------------- builds

function Get-RunningRuntimeProcesses {
    # Any currently running AMD (victory) or NVIDIA (victory) runtime process.
    @(Get-Process -Name "victory", "victory" -ErrorAction SilentlyContinue)
}

function Find-SourceDirFromExe([string]$ExePath) {
    # If $ExePath is <repo>\target\{diag,release}\{victory.exe,victory.exe} and <repo>
    # looks like a Rust/git checkout (Cargo.toml or .git), returns <repo>; else "".
    if ($ExePath -eq "") { return "" }
    try {
        $profDir = [IO.Path]::GetDirectoryName($ExePath)
        if ([string]::IsNullOrEmpty($profDir)) { return "" }
        $prof = [IO.Path]::GetFileName($profDir)
        if ($prof -ine "diag" -and $prof -ine "release") { return "" }
        $targetDir = [IO.Path]::GetDirectoryName($profDir)
        if ([string]::IsNullOrEmpty($targetDir) -or [IO.Path]::GetFileName($targetDir) -ine "target") { return "" }
        $repoDir = [IO.Path]::GetDirectoryName($targetDir)
        if ([string]::IsNullOrEmpty($repoDir) -or -not [IO.Directory]::Exists($repoDir)) { return "" }
        if ([IO.File]::Exists([IO.Path]::Combine($repoDir, "Cargo.toml")) -or
            [IO.Directory]::Exists([IO.Path]::Combine($repoDir, ".git")) -or
            [IO.File]::Exists([IO.Path]::Combine($repoDir, ".git"))) {
            return $repoDir
        }
    } catch { }
    ""
}

function Get-VictoryBuilds([string]$BuildsDir, [string]$ExtraExe = "", [string]$SourceDir = "") {
    # Every <BuildsDir>\<name>\{victory.exe,victory.exe}, newest first, plus compiled
    # builds under <SourceDir>\target\{diag,release}\, plus $ExtraExe when it exists and is not
    # already listed. No hashing here: that runs off the UI thread.
    $exeNames = Get-BuildExeNames
    $builds = New-Object System.Collections.Generic.List[object]
    if ($BuildsDir -ne "" -and [IO.Directory]::Exists($BuildsDir)) {
        foreach ($dir in [IO.Directory]::GetDirectories($BuildsDir)) {
            foreach ($exeName in $exeNames) {
                $exe = [IO.Path]::Combine($dir, $exeName)
                if (-not [IO.File]::Exists($exe)) { continue }
                $file = New-Object System.IO.FileInfo $exe
                $builds.Add([pscustomobject]@{ Name = $file.Directory.Name; Exe = $file.FullName; Date = $file.LastWriteTime; Size = $file.Length; Listed = $true })
            }
        }
    }
    $sorted = @($builds | Sort-Object Date -Descending)
    if ($SourceDir -ne "" -and [IO.Directory]::Exists($SourceDir)) {
        $srcName = [IO.Path]::GetFileName($SourceDir.TrimEnd("\"))
        foreach ($prof in "diag", "release") {
            foreach ($exeName in $exeNames) {
                $cand = [IO.Path]::Combine($SourceDir, "target", $prof, $exeName)
                if (-not [IO.File]::Exists($cand)) { continue }
                $file = New-Object System.IO.FileInfo $cand
                $known = @($sorted | Where-Object { [string]::Equals($_.Exe, $file.FullName, [StringComparison]::OrdinalIgnoreCase) })
                if ($known.Count -eq 0) {
                    $label = "$srcName ($prof)"
                    $sorted += [pscustomobject]@{ Name = $label; Exe = $file.FullName; Date = $file.LastWriteTime; Size = $file.Length; Listed = $false }
                }
            }
        }
    }
    if ($ExtraExe -ne "" -and [IO.File]::Exists($ExtraExe)) {
        $file = New-Object System.IO.FileInfo $ExtraExe
        $known = @($sorted | Where-Object { [string]::Equals($_.Exe, $file.FullName, [StringComparison]::OrdinalIgnoreCase) })
        if ($known.Count -eq 0) {
            $sorted += [pscustomobject]@{ Name = $file.Directory.Name; Exe = $file.FullName; Date = $file.LastWriteTime; Size = $file.Length; Listed = $false }
        }
    }
    $sorted
}

function Get-DefaultBuild($Builds) {
    # The newest build in the builds folder, else whatever there is, else $null.
    $listed = @($Builds | Where-Object { $_.Listed })
    if ($listed.Count -gt 0) { return $listed[0] }
    if (@($Builds).Count -gt 0) { return @($Builds)[0] }
    $null
}

# ---------------------------------------------------------------- hashing

function Get-FileSha256([string]$Path, $Cache = $null) {
    # The file's SHA-256 as lower-case hex. $Cache (a hashtable, synchronized when shared between
    # threads) keeps results by full path, size and last write time, so an unchanged file is never
    # hashed twice. Uses .NET only, so it also runs in a bare background runspace.
    $info = New-Object System.IO.FileInfo $Path
    if (-not $info.Exists) { throw "no file $Path" }
    $key = "{0}|{1}|{2}" -f $info.FullName.ToLowerInvariant(), $info.Length, $info.LastWriteTimeUtc.Ticks
    if ($null -ne $Cache -and $Cache.ContainsKey($key)) { return $Cache[$key] }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::Open($info.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try { $hash = -join ($sha.ComputeHash($stream) | ForEach-Object { $_.ToString("x2") }) }
    finally { $stream.Dispose(); $sha.Dispose() }
    if ($null -ne $Cache) { $Cache[$key] = $hash }
    $hash
}

function Start-FileHashJob([string[]]$Paths, $Cache) {
    # Hashes $Paths in a background runspace. The returned job's Results (synchronized) fills in
    # path -> hash, or path -> "error: <message>"; Handle.IsCompleted says when all are done.
    # $Cache must be a synchronized hashtable; it is shared with the caller. Stop-FileHashJob after.
    $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    $iss.Commands.Add((New-Object System.Management.Automation.Runspaces.SessionStateFunctionEntry "Get-FileSha256", ${function:Get-FileSha256}.ToString()))
    $runspace = [runspacefactory]::CreateRunspace($iss)
    $runspace.Open()
    $results = [hashtable]::Synchronized(@{})
    $ps = [powershell]::Create()
    $ps.Runspace = $runspace
    [void]$ps.AddScript({
            param([string[]]$Paths, $Cache, $Results)
            foreach ($p in $Paths) {
                try { $Results[$p] = Get-FileSha256 $p $Cache } catch { $Results[$p] = "error: $($_.Exception.Message)" }
            }
        }).AddArgument($Paths).AddArgument($Cache).AddArgument($results)
    [pscustomobject]@{ Shell = $ps; Runspace = $runspace; Handle = $ps.BeginInvoke(); Results = $results; Total = @($Paths).Count }
}

function Stop-FileHashJob {
    # Waits up to $TimeoutMs for the job, stops it if it is still going, and frees it.
    param($Job, [int]$TimeoutMs = 0)
    try {
        if ($Job.Handle.AsyncWaitHandle.WaitOne($TimeoutMs)) { [void]$Job.Shell.EndInvoke($Job.Handle) } else { $Job.Shell.Stop() }
    } finally {
        $Job.Shell.Dispose(); $Job.Runspace.Dispose()
    }
}

# ---------------------------------------------------------------- containment

function Test-ContainmentRuleName([string]$Name) {
    # Ours: "sandbar-block <folder> in|out" (Set-SandBarContainment.ps1) or the old launcher's
    # "cgbj-block <folder> in|out", which still count.
    $Name -like "sandbar-block *" -or $Name -like "cgbj-block *"
}

function Get-ContainmentFromRules([string]$Exe, $Rules) {
    # BlockIn/BlockOut from firewall rule objects (HNetCfg.FwRule shape: Name, ApplicationName,
    # Action 0 = block, Enabled, Direction 1 = in / 2 = out, Profiles). A rule counts when it is
    # one of ours by name, enabled, blocks, covers every profile (7) and names this exact path.
    $in = $false; $out = $false
    foreach ($rule in $Rules) {
        if ($rule.Action -ne 0 -or -not $rule.Enabled) { continue }
        if (-not (Test-ContainmentRuleName ([string]$rule.Name))) { continue }
        if (-not [string]::Equals([string]$rule.ApplicationName, $Exe, [StringComparison]::OrdinalIgnoreCase)) { continue }
        if (($rule.Profiles -band 7) -ne 7) { continue }
        if ($rule.Direction -eq 1) { $in = $true } elseif ($rule.Direction -eq 2) { $out = $true }
    }
    [pscustomobject]@{ BlockIn = $in; BlockOut = $out }
}

function New-FirewallPolicy {
    # The firewall COM object (read-only use). Its own function so tests can stand in a failing one.
    New-Object -ComObject HNetCfg.FwPolicy2
}

function Get-ContainmentState([string]$Exe) {
    # The firewall rules on this exe, whether the firewall is on for the current profile, and the
    # DPI override. Read-only; works unelevated through the firewall COM object. Never throws: when
    # the firewall cannot be read (its service stopped, COM broken), the build counts as not
    # contained and Error says why, so the window still opens and Launch refuses.
    $dpi = $false
    try { $dpi = Test-DpiOverride $Exe } catch [System.Security.SecurityException] { }   # unreadable: added again at launch
    try {
        $fw = New-FirewallPolicy
        $rules = Get-ContainmentFromRules $Exe $fw.Rules
        $firewallOn = $true
        foreach ($bit in 1, 2, 4) {
            if (($fw.CurrentProfileTypes -band $bit) -ne 0 -and -not $fw.FirewallEnabled($bit)) { $firewallOn = $false }
        }
    } catch {
        return [pscustomobject]@{ BlockIn = $false; BlockOut = $false; FirewallOn = $false; Contained = $false; Dpi = $dpi; Error = $_.Exception.Message }
    }
    [pscustomobject]@{
        BlockIn = $rules.BlockIn; BlockOut = $rules.BlockOut; FirewallOn = $firewallOn
        Contained = ($rules.BlockIn -and $rules.BlockOut -and $firewallOn); Dpi = $dpi; Error = ""
    }
}

function Get-ContainmentError($State) {
    # Why the containment check itself failed, or "" (also for a state made without Error).
    if ($null -eq $State -or $null -eq $State.PSObject.Properties["Error"]) { return "" }
    [string]$State.Error
}

function Get-ContainmentProblems($State) {
    # Why a build is not cut off from the network, as short phrases; empty when it is.
    $failed = Get-ContainmentError $State
    if ($failed -ne "") { return @("check failed: $failed") }
    $missing = @()
    if (-not $State.BlockOut) { $missing += "outbound block rule" }
    if (-not $State.BlockIn) { $missing += "inbound block rule" }
    if (-not $State.FirewallOn) { $missing += "Windows Firewall is off for the current network" }
    $missing
}

# ---------------------------------------------------------------- DPI override

function Get-DpiKeyPath { "Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers" }

function Test-HighDpiValue([string]$Value) {
    $Value -match "(^|\s)HIGHDPIAWARE(\s|$)"
}

function Join-HighDpiValue([string]$Value) {
    # The AppCompat layer value with HIGHDPIAWARE added (unchanged when it is there already).
    if (Test-HighDpiValue $Value) { return $Value }
    if ($Value.Trim() -eq "") { return "~ HIGHDPIAWARE" }
    "$($Value.TrimEnd()) HIGHDPIAWARE"
}

function Test-DpiOverride([string]$Exe) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey((Get-DpiKeyPath))
    if ($null -eq $key) { return $false }
    try { $value = [string]$key.GetValue($Exe) } finally { $key.Dispose() }
    Test-HighDpiValue $value
}

function Add-DpiOverride([string]$Exe) {
    # Without it Windows stretches the game window blurry on a scaled (for example 125%) desktop.
    # HKCU only; no admin needed.
    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey((Get-DpiKeyPath))
    try {
        $value = [string]$key.GetValue($Exe)
        $wanted = Join-HighDpiValue $value
        if ($wanted -cne $value) { $key.SetValue($Exe, $wanted, [Microsoft.Win32.RegistryValueKind]::String) }
    } finally { $key.Dispose() }
}

# ---------------------------------------------------------------- title and saves

function Get-TitleId([string]$GameDir) {
    # Game/TitleId from MicrosoftGame.config next to the game exe, as 8 upper-case hex digits, or
    # "" when the file or the value is missing or not hex.
    $config = [IO.Path]::Combine($GameDir, "MicrosoftGame.config")
    if (-not [IO.File]::Exists($config)) { return "" }
    $xml = New-Object System.Xml.XmlDocument
    try { $xml.Load($config) } catch [System.Xml.XmlException] { return "" }
    $node = $xml.SelectSingleNode("/*[local-name()='Game']/*[local-name()='TitleId']")
    if ($null -eq $node) { return "" }
    $id = $node.InnerText.Trim() -replace '^0[xX]', ''
    if ($id -notmatch '^[0-9A-Fa-f]{8}$') { return "" }
    $id.ToUpperInvariant()
}

function Get-SavesDir([string]$DataDir, [string]$TitleId) {
    # <DataDir>\<TITLEID>\saves, or "" without a title id.
    if ($TitleId -eq "") { return "" }
    [IO.Path]::Combine($DataDir, $TitleId, "saves")
}

function Get-ConvertedSaveTarget([string]$DataDir, [string]$TitleId) {
    # The save container the runtime reads for the first local user:
    # <saves>\0009000000000001\00000000-0000-0000-0000-0000<titleid, lower case>.
    $saves = Get-SavesDir $DataDir $TitleId
    if ($saves -eq "") { return "" }
    [IO.Path]::Combine($saves, "0009000000000001", "00000000-0000-0000-0000-0000" + $TitleId.ToLowerInvariant())
}

function Reset-ConvertedSave([string]$SourceDir, [string]$TargetDir, [string]$AsideRoot) {
    # Puts the pristine converted save (every SARC* folder in $SourceDir) in $TargetDir; every
    # SARC* save already there is moved to $AsideRoot\<time>\ first. Call it only once every launch
    # check has passed, right before the start. Returns what it did, one line each.
    if ($TargetDir -eq "") { throw "No title id in MicrosoftGame.config, so the save folder is unknown. Pick 'Keep current saves'." }
    $pristine = @()
    if ([IO.Directory]::Exists($SourceDir)) { $pristine = @([IO.Directory]::GetDirectories($SourceDir, "SARC*")) }
    if ($pristine.Count -eq 0) { throw "No converted save (a SARC* folder) in $SourceDir. Put yours there, or pick 'Keep current saves'." }
    [void][IO.Directory]::CreateDirectory($TargetDir)
    $aside = [IO.Path]::Combine($AsideRoot, (Get-Date -Format "yyyyMMdd-HHmmss"))
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($old in [IO.Directory]::GetDirectories($TargetDir, "SARC*")) {
        [void][IO.Directory]::CreateDirectory($aside)
        $name = [IO.Path]::GetFileName($old)
        $dest = [IO.Path]::Combine($aside, $name)
        # Directory.Move cannot cross drives, and the data folder may sit on another drive.
        if ([string]::Equals([IO.Path]::GetPathRoot($old), [IO.Path]::GetPathRoot($dest), [StringComparison]::OrdinalIgnoreCase)) { [IO.Directory]::Move($old, $dest) }
        else { Copy-Item -LiteralPath $old -Destination $dest -Recurse; Remove-Item -LiteralPath $old -Recurse -Force }
        $lines.Add("moved aside: $name")
    }
    foreach ($save in $pristine) { Copy-Item -LiteralPath $save -Destination ([IO.Path]::Combine($TargetDir, [IO.Path]::GetFileName($save))) -Recurse }
    $lines.Add("in place: " + ((@([IO.Directory]::GetDirectories($TargetDir)) | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ", "))
    $lines
}

# ---------------------------------------------------------------- folders

function Get-ExplorerArgument([string]$Path) {
    # The path as one quoted argument for explorer.exe. A trailing backslash would escape the
    # closing quote, so a drive root gets a "." after it.
    $clean = $Path.TrimEnd("\")
    if ($clean -match '^[A-Za-z]:$') { $clean += "\." }
    '"' + $clean + '"'
}

function Open-Folder {
    # Opens $Path in Explorer; -Create makes it first (runs, cache), else a missing folder throws.
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([Parameter(Mandatory = $true)][string]$Path, [switch]$Create)
    if (-not [IO.Directory]::Exists($Path)) {
        if (-not $Create) { throw "The folder $Path does not exist." }
        if ($PSCmdlet.ShouldProcess($Path, "create folder")) { [void][IO.Directory]::CreateDirectory($Path) }
    }
    if ($PSCmdlet.ShouldProcess($Path, "open in Explorer")) {
        Start-Process -FilePath "explorer.exe" -ArgumentList (Get-ExplorerArgument $Path)
    }
}

# ---------------------------------------------------------------- Direct3D 12

function Test-Direct3D12 {
    # Pure local check for Windows Direct3D 12 (feature level 12_0) support.
    # Uses Microsoft's zero-allocation D3D12CreateDevice(NULL, D3D_FEATURE_LEVEL_12_0, IID_ID3D12Device, NULL)
    # probe (returns S_FALSE = 1 >= 0 when supported). Never makes network calls and never throws.
    param([string]$SystemDir = [Environment]::SystemDirectory)
    $isWindows = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
    if (-not $isWindows) {
        return [pscustomobject]@{ IsWindows = $false; HasDll = $false; Enabled = $false; HResult = -1; Detail = "Direct3D 12 requires Windows 10 or 11." }
    }
    $dllPath = ""
    if ($SystemDir -ne "") { $dllPath = [IO.Path]::Combine($SystemDir, "d3d12.dll") }
    $hasDll = ($dllPath -ne "" -and [IO.File]::Exists($dllPath))
    if (-not $hasDll) {
        return [pscustomobject]@{ IsWindows = $true; HasDll = $false; Enabled = $false; HResult = -1; Detail = "d3d12.dll not found in System32." }
    }
    if (-not ("SandBar.D3d12Native" -as [type])) {
        $code = @'
using System;
using System.Runtime.InteropServices;
namespace SandBar {
    public static class D3d12Native {
        [DllImport("d3d12.dll", ExactSpelling = true)]
        private static extern int D3D12CreateDevice(
            IntPtr pAdapter,
            uint minimumFeatureLevel,
            ref Guid riid,
            IntPtr ppDevice);

        public static int ProbeFeatureLevel12_0() {
            Guid iid = new Guid("189819f1-1db6-4b57-be54-1821339b85f7");
            return D3D12CreateDevice(IntPtr.Zero, 0xC000u, ref iid, IntPtr.Zero);
        }
    }
}
'@
        try { Add-Type -TypeDefinition $code -ErrorAction Stop }
        catch {
            return [pscustomobject]@{ IsWindows = $true; HasDll = $true; Enabled = $false; HResult = -1; Detail = "Could not initialize Direct3D 12 probe: $($_.Exception.Message)" }
        }
    }
    try {
        $hr = [SandBar.D3d12Native]::ProbeFeatureLevel12_0()
        if ($hr -ge 0) {
            return [pscustomobject]@{ IsWindows = $true; HasDll = $true; Enabled = $true; HResult = $hr; Detail = "Direct3D 12 (feature level 12_0)" }
        }
        $hex = "0x{0:X8}" -f ($hr -band 0xFFFFFFFFL)
        return [pscustomobject]@{ IsWindows = $true; HasDll = $true; Enabled = $false; HResult = $hr; Detail = "Direct3D 12 feature level 12_0 not available (HRESULT $hex)." }
    } catch [System.DllNotFoundException] {
        return [pscustomobject]@{ IsWindows = $true; HasDll = $false; Enabled = $false; HResult = -1; Detail = "d3d12.dll could not be loaded: $($_.Exception.Message)" }
    } catch [System.EntryPointNotFoundException] {
        return [pscustomobject]@{ IsWindows = $true; HasDll = $true; Enabled = $false; HResult = -1; Detail = "D3D12CreateDevice entry point not found in d3d12.dll." }
    } catch {
        return [pscustomobject]@{ IsWindows = $true; HasDll = $true; Enabled = $false; HResult = -1; Detail = "Direct3D 12 check failed: $($_.Exception.Message)" }
    }
}
