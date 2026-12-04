# Optional Foxhound-parity memory / fault presets (opt-in). Does not turn on contested play defaults:
# REBAR_HEAP_SYNC, REBAR_HEAP_SYNC_FIRST, REBAR_SUBMIT_SPLIT, or REBAR_CARD_AWAKE stay off unless you set them.
#
#   .\scripts\play-foxhound-presets.ps1 -Exe 'D:\Games\...\game_scarlett_master.exe'
#   .\scripts\play-foxhound-presets.ps1 -Exe ... -More @{REBAR_FAULT_UNLOCKED='0'}   # override one preset
#
# Presets (REBAR_ or VICTORY_ stems; see README):
#   FAULT_UNLOCKED=1   write faults open watched memory without the guards' lock (default on in code; set here to compare)
#   STORE_BESIDE=1     title writes beside watched copies instead of reopening blocks
#   GUARD_HOT=50       hot-written blocks rest unguarded for 50 ms
param(
    [Parameter(Mandatory)][string]$Exe,
    [object[]]$More = @(),
    [Parameter(ValueFromRemainingArguments = $true)]
    [object[]]$Rest
)
$presets = [ordered]@{
    REBAR_FAULT_UNLOCKED = '1'
    REBAR_STORE_BESIDE   = '1'
    REBAR_GUARD_HOT      = '50'
}
foreach ($pair in $More) {
    if ($pair -is [hashtable]) {
        foreach ($k in $pair.Keys) { $presets[$k] = [string]$pair[$k] }
    } elseif ($pair -is [string] -and $pair -match '^([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
        $presets[$Matches[1]] = $Matches[2]
    }
}
$merged = @($presets.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" })
if ($Rest) { & (Join-Path $PSScriptRoot 'play-nvidia.ps1') -Exe $Exe -More (@($merged) + $More + $Rest) }
else { & (Join-Path $PSScriptRoot 'play-nvidia.ps1') -Exe $Exe -More (@($merged) + $More) }