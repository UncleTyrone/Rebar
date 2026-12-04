# Rebar launcher (source)

WPF / Windows PowerShell 5.1 UI for Rebar. **Players do not need this folder:**
`rebar.exe` embeds these scripts at build time (`apps/rebar/build.rs`) and unpacks
them under `%LOCALAPPDATA%\rebar\launcher` on first double-click.

Keep this tree in the repository so builds can embed it. Optional standalone
wrappers: `Build-Exe.ps1` → `Rebar-Launcher.exe` / `Install-Rebar.exe`
(packaged only with `scripts\build.ps1 -IncludeLauncher`).

## Host environment (set by `rebar.exe`)

| Variable | Meaning |
|---|---|
| `REBAR_BUILD_EXE` | This `rebar.exe` (always the build; no Browse) |
| `REBAR_GAME_DIR` | Set when `game_scarlett_master.exe` is beside the build |
| `REBAR_EMBEDDED_LAUNCHER` | `1` when started from the embedded host |

## Catalog sync

On build pick the UI runs `rebar launcher-catalog` (JSON: play args, SETTINGS
defaults, kept env, F1 rows, tool commands, curated stems) and caches it by
SHA beside the work folder. `Get-PlayDefaults` prefers that catalog so the
switch grid cannot drift from `play.rs`. Older builds fall back to
`play-defaults` plus an embedded table. Play CLI flags (`--dlss`, `--framegen`,
`--fg-type`, `--reflex`, `--fps`, `--preload`, …) are built into argv with
`--set` overrides — never wiped env. See also
[docs/launcher.md](../docs/launcher.md).

## Dev run

```powershell
$env:REBAR_BUILD_EXE = (Resolve-Path ..\target\release\rebar.exe)
powershell -NoProfile -ExecutionPolicy Bypass -STA -File .\Rebar.ps1
```
