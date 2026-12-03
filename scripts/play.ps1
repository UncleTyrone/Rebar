# Starts the title with the settings this fork is played with (README.md, "How to run it").
# It runs as the Series S, at 1280x720.
#   scripts\play.ps1 -Exe <path of your own copy's executable>
# -Safe         without the newer, faster ways (the first thing to try when something is wrong)
# -RayTracing   the title's own ray-traced indirect light: lit interiors, about a third slower
# -Build        target\diag (the default, the build all measurements are of) or target\release
# -More         other settings: -More @{REBAR_PANEL='1'}
# Device-removed data keeps page faults only (REBAR_D3D12_DRED=faults): the runtime's breadcrumbs
# after every command (=light) cost an RTX 2080 Ti about 37 ms of card time a frame. For a device
# loss: -More @{REBAR_D3D12_DRED='light'}
# Run it from a normal window, not as administrator: the driver then keeps its shader cache elsewhere.
# These are the settings docs\findings.md was measured with. scripts\play-nvidia.ps1 and rebar.exe play set
# more since (the heaps' records at the submit, write-combined copies left on the card, the texture pool's): to
# compare with those, pass them with -More.
param(
    [Parameter(Mandatory)][string]$Exe,
    [switch]$Safe,
    [switch]$RayTracing,
    [ValidateSet('diag', 'release')][string]$Build = 'diag',
    [hashtable]$More = @{}
)
$settings = @{
    REBAR_TEXTURE_NO_WAIT = '1'; REBAR_RELAY = '2'; REBAR_WIDE_BACK = '1'; REBAR_CARD_REHASH_RUNS = '1'
    REBAR_JOIN_COPIES = '1'; REBAR_INDIRECT_WINDOW = '1'; REBAR_RELAY_COPY = '1'; REBAR_CARD_STEPS = '2'
    REBAR_INDIRECT_BATCH = '2'; REBAR_MAP_THREADS = '1'; REBAR_TITLE_PRIORITIES = '0'; REBAR_CARD_AWAKE = '0'
    REBAR_SHOW_AFTER = '1'; REBAR_AMBIENT = '0.8'; REBAR_D3D12_DRED = 'faults'; REBAR_SKIP_PIPELINES = 'none'
    REBAR_DISPLAY_MODE = '1280x720'
}
if ($Safe) {
    $settings.REBAR_UNDER_WIDE = '0'; $settings.REBAR_LAND_ECHO = '0'
} else {
    $settings.REBAR_THIN = '1'; $settings.REBAR_JOIN_PARTS = '8'; $settings.REBAR_UPLOAD_AHEAD = '1'
}
if ($RayTracing) { $settings.REBAR_BVH_BUILDER = '1' }
foreach ($k in $More.Keys) { $settings[$k] = $More[$k] }

$rebar = Join-Path $PSScriptRoot "..\target\$Build\rebar.exe"
if (-not (Test-Path $rebar)) { Write-Host "No $rebar. Build it first (README.md)."; exit 1 }
if (-not (Test-Path $Exe)) { Write-Host "No $Exe."; exit 1 }
# (Other settings left over in this window go; where your files are, and which card, stay: the launcher's KEPT,
# apps\rebar\src\play.rs. Without REBAR_HOME here the files went to %LOCALAPPDATA%, #751.)
$paths = 'REBAR_MENU_PAD', 'REBAR_HOME', 'REBAR_ADAPTER', 'REBAR_CONFIG', 'REBAR_GAME_DIR', 'REBAR_CACHE_DIR', 'REBAR_DATA_DIR', 'REBAR_STREAMLINE_DIR', 'REBAR_FIDELITYFX_DIR', 'REBAR_LOG'
Get-ChildItem Env:REBAR_* | Where-Object { $_.Name -notin $paths } | ForEach-Object { Remove-Item "Env:$($_.Name)" }
foreach ($k in $settings.Keys) { Set-Item "Env:$k" $settings[$k] }
$Exe = (Resolve-Path $Exe).Path
Push-Location (Join-Path $PSScriptRoot '..')   # rebar.toml is looked for here
try { & $rebar run $Exe --console series-s --execute } finally { Pop-Location }
exit $LASTEXITCODE
