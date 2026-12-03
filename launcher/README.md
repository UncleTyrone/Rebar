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

## Dev run

```powershell
$env:REBAR_BUILD_EXE = (Resolve-Path ..\target\release\rebar.exe)
powershell -NoProfile -ExecutionPolicy Bypass -STA -File .\Rebar.ps1
```
