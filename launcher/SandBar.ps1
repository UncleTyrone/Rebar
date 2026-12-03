# SandBar.ps1: the SandBar Launcher for locally built VIctory runtime builds. Windows
# PowerShell 5.1 only; nothing is compiled or installed.
#
#   SandBar.ps1                 show the window (the desktop shortcut runs this with a hidden console)
#   SandBar.ps1 -SelfTest       run every tests\*.Tests.ps1 headless; prints SELFTEST OK and exits 0,
#                                or lists the failures and exits 1. Never starts victory.exe.
#   SandBar.ps1 -Shots <dir>    passed on (to the window, and to the tests with -SelfTest) for
#                                rendering the window to PNG files in <dir>
#
# Every lib\*.ps1 is dot-sourced here, in name order; they hold functions only.
[CmdletBinding()]
param([switch]$SelfTest, [string]$Shots = "")

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

foreach ($lib in @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot "lib") -Filter "*.ps1" -File | Sort-Object Name)) {
    . $lib.FullName
}

if ($SelfTest) {
    . (Join-Path $PSScriptRoot "tests\TestHelpers.ps1")
    $SandBarShotsDir = $Shots
    $summary = Invoke-SandBarTests -TestsDir (Join-Path $PSScriptRoot "tests") -AppRoot $PSScriptRoot
    if ($summary.Failed -eq 0) { exit 0 } else { exit 1 }
}

if (Get-Command -Name Show-SandBarWindow -CommandType Function -ErrorAction SilentlyContinue) {
    $windowArgs = @{ AppRoot = $PSScriptRoot }
    if ($Shots -ne "") { $windowArgs.Shots = $Shots }
    try {
        Show-SandBarWindow @windowArgs
    } catch {
        # A failure before the window's own error handler exists. The shortcut hides the console,
        # so say it in a message box too (not with -Shots, which runs where nobody can answer one).
        $problem = "SandBar could not start: $($_.Exception.Message)`r`n`r`nline $($_.InvocationInfo.ScriptLineNumber): $($_.InvocationInfo.Line.Trim())"
        [Console]::Error.WriteLine($problem)
        if ($Shots -eq "") {
            try { Add-Type -AssemblyName PresentationFramework; [void][System.Windows.MessageBox]::Show($problem, "SandBar") }
            catch { [Console]::Error.WriteLine("The message box failed too: $($_.Exception.Message)") }
        }
        exit 1
    }
    exit 0
}
"The SandBar window is not built yet (no Show-SandBarWindow in lib\). Run with -SelfTest to check the rest."
exit 1
