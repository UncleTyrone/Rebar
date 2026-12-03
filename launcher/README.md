# SandBar Launcher

A Windows launcher for SandBar (`victory.exe`), with optional **AMD** / **NVIDIA** (`victory.exe`) and **NVIDIA GeForce** (`victory.exe`) builds. Point it at your game files and build, block network access with Windows Firewall, pick your settings, and launch.

- Works out of the box on Windows 10 and 11 — no extra runtime installs needed.
- Makes no network calls of its own and blocks every launched build from the network using Windows Firewall (in and out). The one exception is Build & tools > Compile, which runs cargo and may download Rust crates.
- Logging is **off by default** and stays strictly on your PC unless you choose to export and share a redacted log zip yourself.
- Includes no game files, runtime binaries, or saves.


## Important: Two Executables Are Required

Neither this launcher nor the `SandBar` / `SandBar` source zips ship a precompiled `victory.exe` or `victory.exe`. Before the game can launch, you must point the launcher at **both** files in their separate places:

1. **The runtime build exe** — `victory.exe` (AMD) or `victory.exe` (NVIDIA), selected on **Play -> Browse for build exe** (if you only have the source repo zip, compile it first in **Build & tools -> Compile**).
2. **The Xbox game exe** — `game_scarlett_master.exe` inside your own game folder, set in **Settings -> Game folder** (or **Hash Check -> Browse game folder...**).

> Do **not** select `game_scarlett_master.exe` as the Build exe on **Play** — doing so causes a missing-DLL error (`-1073741515` / `0xC0000135`).

## Requirements

- **Windows 10 or 11** with **Direct3D 12** enabled and **Windows Firewall** turned on.
- **Administrator approval (UAC)** once per build `.exe` path so Windows Firewall can block its network access.
- Your own legally obtained game folder containing `game_scarlett_master.exe` and its DLLs.
- Either:
  - An **AMD** build (`victory.exe`, from `SandBar`), **or**
  - An **NVIDIA** build (`victory.exe`, from `SandBar`).
- *(Optional, only if compiling from source inside **Build & tools**)*: Rust (`cargo`) and Visual Studio Build Tools with the **Desktop development with C++** workload (MSVC x64).

## Install & Open

1. Extract the `SandBar-Launcher` folder anywhere on your PC (for example `C:\SandBar-Launcher`).
2. Double-click **`Install-SandBar.exe`** (no admin needed) to add **SandBar Launcher** shortcuts to your **Windows Start Menu** and **Desktop**. Re-run it if you ever move the folder.
3. Open **SandBar Launcher** from the Start Menu, Desktop, or by double-clicking **`SandBar-Launcher.exe`** directly.

*(You can also run `SandBar.ps1` directly from PowerShell with `powershell -NoProfile -ExecutionPolicy Bypass -STA -File .\SandBar.ps1`.)*

## First-Time Setup

1. **Accept the first-run notice:** Read the notice and click **I understand**.
2. **Local metrics & logs (opt-in):** Choose whether to keep local run logs and screenshots **off** (default) or opt in. Everything stays on your PC only.
3. **Check Direct3D 12 (bottom bar):** If **Direct3D 12** shows green (`enabled`), you're ready. If it shows orange (`not enabled`), follow the driver / Windows Update instructions and click **Check again**.
4. **Point to your Game folder:**
   - Open **Settings**.
   - Click **Browse...** next to **Game folder** and select the folder that holds `game_scarlett_master.exe`.
   - *(Optional, recommended once)* Open **Hash Check** and click **Check game files** to verify your game files. The bottom-left **Game files** indicator turns green when all files match.

---

## Using with AMD Radeon (`SandBar` / `victory.exe`)

1. **Get or build `victory.exe`:**
   - If you already have `victory.exe`, go to **Play** and click **Browse for build exe** to select it (pick `target\diag\victory.exe` or `target\release\victory.exe` — avoid `target\debug\` or `deps\`).
   - If you extracted the `SandBar` source folder and want to compile it:
     1. Open **Settings**, set **Branch / Build folder** to your `SandBar` folder, and click **Save folders**.
     2. Open **Build & tools**, pick **diag** or **release**, click **Start compile**, and once finished click **Use this build**.
2. **Block network access (required once per build path):**
   - On **Play**, click **Block (admin)** and accept the Windows UAC prompt. Close the elevated window once it finishes — the status badge turns green (**Contained**).
3. **Choose settings and launch:**
   - Keep **Ray tracing** **ON** (Series X target lighting), select **Resolution** (`1440p -> 4K (default)`, `720p -> 1080p`, `960p -> 1440p`, or native), and **Series X**.
   - Press **LAUNCH**. If shaders are cold, click **Warm up & Launch** so shaders compile before the game starts.
4. *(Optional — AMD FSR 4K only)*: If you use `VICTORY_FSR_4K`, open **Settings -> Advanced folders** and set **FidelityFX folder** to the folder containing `amd_fidelityfx_upscaler_dx12.dll`.

---

## Using with NVIDIA GeForce (`SandBar` / `victory.exe`)

1. **Get or build `victory.exe`:**
   - If you already have `victory.exe`, go to **Play** and click **Browse for build exe** to select it.
   - If you extracted the `SandBar` source folder:
     1. Open **Settings**, set **Branch / Build folder** to your `SandBar` folder, and click **Save folders** (if already built, SandBar automatically detects `target\release\victory.exe` or `target\diag\victory.exe`).
     2. Otherwise open **Build & tools**, pick **release** or **diag**, click **Start compile**, then **Use this build**.
2. **Block network access (required once per build path):**
   - On **Play**, click **Block (admin)** and accept the Windows UAC prompt. Close the elevated window once it finishes — the status badge turns green (**Contained**).
3. **Choose settings and launch:**
   - Choose **Ray tracing**, **Resolution**, and **Console profile** (`Series X` or `Series S`), then press **LAUNCH**.
   - SandBar Launcher launches `victory.exe play "<path to game_scarlett_master.exe>"` with the switch-grid diffs as `--set` — no manual command-line arguments required.

---

## Pages at a Glance

- **Play:** Select your build (`victory.exe`), manage firewall containment, toggle **Ray tracing**, **Resolution**, **Console profile**, **Preset**, **Save run logs**, and press **LAUNCH / STOP**.
- **Hash Check:** Verifies `game_scarlett_master.exe`, `MicrosoftGame.config`, and root DLLs against reference SHA-256 hashes (read-only).

![Hash Check page](docs/game-files.png)

- **Build & tools:** Compile the SandBar source folder (`diag` / `release`) and preload/warm shaders ahead of launch.

![Build & tools page](docs/build-tools.png)

- **Logs:** Opt-in local run logs (off by default). Choose where logs are saved (defaults to `<Game folder>\logs`), click **Save**, and use **Dump logs** to create a redacted zip on your Desktop if you ever want to share a log.

![Logs page](docs/logs.png)

- **Settings:** Set **Game folder** and **Branch / Build folder** (Work, Data, Cache, and optional FidelityFX paths are auto-managed under **Advanced folders**), configure **Memory guard**, automatic **Save backups**, and `VICTORY_*` overrides.

![Settings page](docs/settings.png)

## Bottom Status Bar

- **Game files:** Red (not checked or missing files) · Orange (hash mismatch) · Green (all files verified).
- **Direct3D 12:** Green (enabled) · Orange (not enabled — click for driver / Windows Update steps and re-check).
- **Shaders:** Orange (cold) · Green (warmed for the selected build).

## Quick Tips

- **Keep Advanced logging off during normal play.** On `diag` builds it writes full debug logs and enables DRED breadcrumbs, which heavily drops FPS and writes multi-GB logs.
- **Faster loading after your first run:** Enable **Record pipelines for preload** in **Settings** for one session, then warm shaders once so future launches skip live pipeline compilation stutter.
- **Keep Ray tracing on** for intended lighting — turning it off disables indirect bounce lighting and makes interiors and shaded ground look dark.
