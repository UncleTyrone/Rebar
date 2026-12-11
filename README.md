<p align="center"><img src="docs/images/readme/hero.jpg" alt="Rebar" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

<div align="center">

[![CI](https://github.com/UncleTyrone/Rebar/actions/workflows/ci.yml/badge.svg)](https://github.com/UncleTyrone/Rebar/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/UncleTyrone/Rebar?include_prereleases&filter=Rebar-*&label=latest%20Rebar)](https://github.com/UncleTyrone/Rebar/releases)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg)](LICENSE)

</div>

**Rebar** is a compatibility layer that runs an Xbox Series title natively on Windows from files the user supplies. It maps the title into a host process, binds its console imports, and translates its shaders to PC DXIL — with a performance-tuned GPU, shader, audio and input path that stays on by default. The WPF launcher is Rebar's own.

**This repository contains no game files, code or assets.** You need your own
copy of the game. It is not affiliated with or endorsed by the game's
developer or publisher.

> **Questions, Saves & Setup Help:** Use **[GitHub Discussions (Q&A)](https://github.com/UncleTyrone/Rebar/discussions)** or join **[Fluxer](https://fluxer.gg/ujtj7ikc)** (keep **GitHub Issues** for bug reports with `zip-logs`).
>
> **Want to Help Review or Contribute?** Read **[CONTRIBUTING.md](CONTRIBUTING.md)** and check the **[Maintainer & Triage Call (#909)](https://github.com/UncleTyrone/Rebar/discussions/909)**.
>

<a name="releases"></a><a name="one-file-rebarexe"></a>
<p align="center"><img src="docs/images/readme/banner-release.png" alt="Releases: One File" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

A Rebar release is **one file: `rebar.exe`**. There is no zip, no `.cmd` launcher, and no `bin\`, `dlss\`, `fsr\`, `D3D12\` or `shader-replace\` folder to unpack. Put `rebar.exe` in any folder you like and double-click it: the launcher opens, and it gets everything else the game needs.

**GitHub tag scheme.** Product releases are tagged **`Rebar-v` + the workspace version** (for example `Rebar-v1.3.1`). The launcher's **Check for updates** only considers `Rebar-v*` releases and prefers a `rebar.exe` asset. Plain `v*` tags on this repo are upstream history mirrors, not product downloads.

| What | Where |
|---|---|
| **Release tag** | `Rebar-v` + the workspace version (e.g. `Rebar-v1.3.1-rc.3`). |
| **In the release** | `rebar.exe`, nothing else. |
| **Packed inside `rebar.exe`** | The launcher, the compiled replacement shaders, the reference launch profiles and switch catalog (the launcher's profiles and Game Settings come from them), and the runtime download scripts. |
| **Unpacked at first start** | The launcher into `%LOCALAPPDATA%\rebar\launcher`, the shaders into `%LOCALAPPDATA%\rebar\shader-replace\`. Nothing is written beside `rebar.exe` for this. |
| **Downloaded by the launcher** | Only when you agree, each from its vendor, and verified before use: the **D3D12 Agility SDK** (into `D3D12\` beside `rebar.exe`), **NVIDIA DLSS and Streamline** (`%LOCALAPPDATA%\rebar\dlss`), **AMD FSR** (`%LOCALAPPDATA%\rebar\fsr`) and the **MFG Unlocker** (`%LOCALAPPDATA%\rebar\mfg`). The launcher asks at start for what your settings need; **Build & Tools > Runtimes > Fetch missing** gets the rest at any time. |
| **Your data** | `C:\Rebar` by default (**Settings > Folders** moves it): `data\` (saves and `settings.ini`, under `data\7952987A\`), `cache\`, `options.ini`, `controls.ini`, and the launcher's own `rebar-launcher-settings.json`. |
| **Updating** | Download the new `rebar.exe` from the newest `Rebar-v*` release (or use **Check for updates** in the launcher) and replace the old one. Saves, settings, the shader cache and the downloaded runtimes stay where they are. |

`rebar.exe` needs the [Visual C++ 2015-2022 x64 Redistributable](https://aka.ms/vs/17/release/vc_redist.x64.exe), which most PCs already have; install it if `rebar.exe` does not start.

<a name="the-launcher"></a>
<p align="center"><img src="docs/images/readme/banner-launcher.png" alt="The Launcher" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

The launcher has an option for **everything**: launching, configuration, runtimes, the NVIDIA shader heap, game-file checks, logs and save backups. There is no command line to type and no file to edit. It opens with a short dusk intro (click or press any key to skip it, or untick **Startup intro** to stop it).

<p align="center">
  <img src="docs/images/readme/launcher-play.png" alt="The launcher: Play" width="49%">
  <img src="docs/images/readme/launcher-game-settings.png" alt="The launcher: Game Settings" width="49%">
</p>

| Page | What it does |
|---|---|
| **Play** | Pick the build and your game folder, the console (**Series X**, or **Series S** for 8-12 GB of VRAM) and the profile. **Block (admin)** contains the build (network blocked in and out). Logging, which saves to keep, the FPS overlay, **Preload pipelines**, and **Launch**, **Stop** and **Restart**. While the game runs, the run card shows its run time, memory, free RAM and FPS. **Export .cmd / .ps1** writes a launch script of your settings, if you want one. |
| **PC Setup** | Checks for the usual crash and low-FPS causes: pagefile, GPU and VRAM, NVIDIA driver age, Series S/X preset for your VRAM, NVIDIA shader heap, which GPU Windows assigns to `rebar.exe` on dual-GPU PCs, hardware-accelerated GPU scheduling (HAGS), game files, remappers, overlays, RAM and disk. Each row that can be fixed has a button; **Apply all** runs every auto-fixable check. |
| **Saves** | Import story saves (and storage) from any other install that uses this title's data layout; **Find saves** scans `%LOCALAPPDATA%`, and **Browse** accepts a data folder, title-id folder, or saves folder. Launch backups and restore live here too. |
| **Game Settings** | Every `REBAR_*` switch as a named setting with plain choices and a line saying what it does, in categories on one row: Display, Upscaling, Frame gen, Picture, Controls (with DualSense and MnK / bindings path), Startup, Shaders, Performance, Fixes and Debug. Two more, **In-game** and **Quality**, hold the in-game menu's own options and save them to `settings.ini`. **Frame gen** installs, sets up and removes OptiScaler, MFG Unlocker and Streamline. **Recommend for this PC** shows and applies what `rebar.exe recommend` proposes. **Shader heap** sets the NVIDIA driver's shader heap (Windows asks for administrator rights). Rows include ultrawide, Ray Reconstruction, DLSS INT8, post-process strips (depth of field, vignette, aim vignette, dark edges, heat haze), async audio, heap scatter / cold skip / sweep / view stripes / bury lag, and more. |
| **Hash Check** | Compares the files in your game folder against the known-good list. Read only. |
| **Build & Tools** | The selected build and its **Runtimes** (what is found, **Fetch missing**), compiling `rebar.exe` from a source folder, preloading pipelines, **Prepare shaders** (`rebar.exe prepare-shaders`, with optional `--pipelines`), and other `rebar.exe` commands. |
| **Logs** | Past runs on this PC, each run's log, and **Bug zip**: a redacted archive to attach to a bug report. |
| **Settings** | Folders, safety options, the raw switch list, save backups (taken before each launch; **Restore selected**), and **Import settings.txt**. |

The launcher also tells you, before a launch, what is missing and what it costs (for example: frame generation will not work until Streamline is downloaded), and recommends the settings that suit your card. `rebar.exe <command>` (`run`, `zip-logs`, `nv-profile`, ...) still works from a terminal for anyone who wants it: see the [CLI reference](docs/environment-variables.md).

<a name="documentation-hub"></a>
<p align="center"><img src="docs/images/readme/banner-docs.png" alt="Documentation Hub" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

| Guide | What It Covers |
|---|---|
| **[Releases: One File](#releases)** | What a release contains (`rebar.exe` alone), what the launcher downloads and where, where your data lives, updating |
| **[What's Added in Rebar](#whats-added-in-rebar)** | Launcher (including PC Setup), the combined performance engine line, engine patches, packaging |
| **[The Sync Program](#the-sync-program)** | How upstream engine updates are taken into Rebar (`take-downstream` / `take-larp`): merges, patches, scrub, checks |
| **[Release History](#release-history)** | Every Rebar version from v1.1.12 to **v1.3.1** (NVIDIA, AMD, Linux and Intel Arc), with older ones below |
| **[Setup, Quick Start & Save Migration](docs/setup-and-quickstart.md)** | Required `Rebar\` folder structure, `nv-profile`, VRAM presets (`series-s` vs `series-x`), laptop iGPU fix, save transfers, [MFG Unlocker + Streamline](docs/setup-and-quickstart.md#6-mfg-unlocker-and-streamline-dlss-frame-generation) |
| **[Troubleshooting, Exit Codes & Crash Offsets](docs/troubleshooting-and-crashes.md)** | Instant fixes for `-2005270523`, `-1073741819` (AMD), `-1073740791` (`WaterTarget`), `-2147483645` (`+0x3e42541`, `+0x247af2d`, etc.) |
| **[Controls, Mouse & Keyboard, DualSense & Mods](docs/controls-and-input.md)** | Raw Input mouse capture, default PC action-game keys, custom [`controls.example.ini`](docs/controls.example.ini), native DualSense USB/BT, `mods\` loader |
| **[Community FAQ (Q&A)](docs/faq.md)** | Why RAM/FPS is better (UMA), Ray Tracing & resolution defaults, 5–10 min 8 GB crash fix, Profile Inspector mistakes, building from source |
| **[CLI & Environment Variables Reference](docs/environment-variables.md)** | Every `rebar.exe` command and `REBAR_*` environment switch |

The guides under `docs\` are shared with the upstream project and describe its zipped packages (a `Rebar\` folder with `configure.cmd`, `series-s.cmd`, `series-x.cmd` and `bin\`). With Rebar, the launcher does those steps for you; read the guides for what the switches, controls and crash codes mean.

<a name="5-step-quick-start"></a>
<p align="center"><img src="docs/images/readme/banner-quick-start.png" alt="Quick Start" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

1. **Download `rebar.exe`** from the newest [**`Rebar-v*` release**](https://github.com/UncleTyrone/Rebar/releases) and put it in any folder you like.
2. **Double-click `rebar.exe`.** The launcher opens.
3. **On Play, set your game folder** (**Browse...**: the unpacked folder with `game_scarlett_master.exe` and the `.rpf` files), and pick **Series X** (16 GB+ VRAM) or **Series S** (8-12 GB VRAM) and a profile.
4. **Open PC Setup.** Fix anything yellow or red (**Apply all** does every auto-fixable item). On a laptop or dual-GPU PC, **Use High performance GPU** sets Windows' preference for this `rebar.exe` path.
5. **Say yes to what the launcher asks.** It offers to download the runtimes your settings need (D3D12 Agility SDK, DLSS and Streamline, FSR, MFG Unlocker), to set the NVIDIA shader heap for your card, and to use the settings recommended for your PC.
6. **Press Block (admin), then LAUNCH.** **Wait for the shader compilation counter at the top of the game window to reach 100%**: keyboard, mouse and controller input are held until compilation finishes. **Preload pipelines** on Play (or **Prepare shaders** under Build & Tools) compiles them ahead of time.

**Laptops / CPUs with integrated graphics:** prefer **PC Setup > Use High performance GPU**. Or in **Windows Settings > System > Display > Graphics**, add the same `rebar.exe` and set it to **High Performance**.

<a name="fast-self-diagnosis-most-common-issues"></a>
<p align="center"><img src="docs/images/readme/banner-diagnosis.png" alt="Fast Self-Diagnosis (Most Common Issues)" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

*(Full details and register/offset tables in **[docs/troubleshooting-and-crashes.md](docs/troubleshooting-and-crashes.md)**.)*

| Symptom / Error | Cause & Fix |
|---|---|
| **`exit -2005270523`** (`0x887A0005` after loading screen) | **GPU Device Removed.** On NVIDIA, set **Game Settings > Shader heap** to the size the launcher recommends (2048 MB, or 1024 MB on 8–10 GB cards) and press **Apply**. On 8–12 GB cards, pick **Series S** on Play and set `stream_budget = 2500` in `options.ini` (in `C:\Rebar`). |
| **`exit -1073741819`** (`0xC0000005` on **AMD RX 9060 XT / 9070 / 9070 XT**) | If the fault is in **`amdxc64.dll`** during shader compilation, update your AMD driver and clear the shader cache (**Build & Tools > Open cache**, delete its contents) before relaunching. |
| **`exit -1073740791`** (`WaterTarget: no host copy`) | **Wrong GPU or out of VRAM.** Set `rebar.exe` to **High Performance** in Windows Graphics Settings (fixes laptops/iGPUs), pick **Series S** on Play, and set `stream_budget = 2000` in `options.ini` (in `C:\Rebar`). |
| **`exit -2147483645`** (`+0x3e42541` in `crashes.log` after title screen) | **Missing texture DB file.** Run **Hash Check**, or verify `<game_dir>\data\ttdb\graphics\ttdb_graphics.ttpf` (`34,411,776` bytes) exists — incomplete game dumps sometimes omit the `graphics\` subfolder. |
| **`exit -2147483645`** (`+0x247af2d` at `System Init`, Frame 0) | **Custom output resolution assert.** **Fixed in current [Rebar-v* releases](https://github.com/UncleTyrone/Rebar/releases)** (`2560x1440`, `1920x1080`, `1664x936`, `1280x720` now launch cleanly via legacy UI layout + 2 MiB-aligned UI pool sizing). If it still happens, set **Game Settings > Display > Resolution** to **Default**. |
| **`Error: no replacement shaders: none of these folders exists`** | The shaders packed into `rebar.exe` could not be unpacked into `%LOCALAPPDATA%\rebar\shader-replace\` (disk full, or the folder is not writable), or `REBAR_SHADER_REPLACE` points at a wrong folder. Free some space, and clear `REBAR_SHADER_REPLACE` in **Settings**' switch list. |
| **Keyboard / Mouse / Controller doesn't respond at startup** | Wait for the pipeline compilation bar at the top of the screen to finish! For DualSense/controllers, also **close Steam and DS4Windows** so they don't hijack the controller. |
| **Where is `controls.ini`? / How do I move my saves?** | `controls.ini` is optional — copy [`docs/controls.example.ini`](docs/controls.example.ini) to `C:\Rebar\controls.ini` to customize keys. For saves, copy **both** `saves\` and `storage\` into `C:\Rebar\data\7952987A\` (**Settings > Open saves** opens it) ([guide](docs/setup-and-quickstart.md#4-migrating-game-saves)). |
| **Missing voice audio on phone calls** | **Fixed in current [Rebar-v* releases](https://github.com/UncleTyrone/Rebar/releases)** — ported `DECODE_CONVERT_OPUS` + `CONVERT_PCM` sample-rate conversion (`xapu.dll`) and XMA2 overlap carry/resume (`acphal.dll`). Replace your `rebar.exe` with the latest `Rebar-v*` build. |

<a name="reporting-bugs-rebar-zip-logs"></a>
<p align="center"><img src="docs/images/readme/banner-bugs.png" alt="Reporting Bugs (rebar zip-logs)" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

If you hit an issue not covered above, make a log archive: **Logs > Bug zip** in the launcher (it is saved to your Desktop). From a terminal, `rebar.exe zip-logs` does the same. Before sharing, check file names and contents for personal information. The archive masks common Windows and Linux profile paths in text; screenshots are left out unless you tick them in.

Attach the zip along with your GPU, driver version, CPU, RAM, and the console you picked on Play (Series X or Series S) in **[GitHub Issues](https://github.com/UncleTyrone/Rebar/issues)** or our **[Fluxer Community Channel](https://fluxer.gg/ujtj7ikc)**.

<a name="whats-added-in-rebar"></a><a name="whats-added-in-rebar-up-to-v1111--v1111-amd"></a>
<p align="center"><img src="docs/images/readme/banner-added.png" alt="What's Added in Rebar" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

Everything below is what Rebar ships on top of a plain upstream engine release: the performance path (on by default), the WPF launcher, packaging, and the engine patches carried on every sync.

### Performance engine (on by default)
These behaviours stay on through every sync. They land in Game Settings / F10 / `REBAR_*` and in the binary. They are Rebar's differences from a plain upstream engine release — not changelog entries.

- **Submission & CPU path:** fewer D3D12 submissions (`SubmissionTail`, group planning that skips empty fence signals), city/CPU pack paths that cut open-world CPU cost, lock-friendlier descriptors (view stripes, heap scatter, cold skip, sweep, bury lag), staged-descriptor retirement that clears slots before they return to the heap, write-watch journal fast paths, blob disk index / writers, parallel shader-store hashing, pager refusal counting.
- **Card memory & residency:** tighter reclaim margins (target leaves a sixteenth of the budget, at least 256 MiB); alias-pool residency priority for cards under 10 GiB (`REBAR_RESIDENCY_ALIAS_POOL`); kept-mips / texture retention budget where exposed; RR descriptor ring with tight-budget VRAM headroom.
- **Pipeline compile & warm start:** warm pipeline manifest (`warm-manifest-v1.bin`) for near-instant warm launches; startup compile workers scaled by RAM/cores (`REBAR_PRELOAD_THREADS` / `REBAR_PIPELINE_WORKERS`); commit-headroom / physical-RAM guards so bulk compile does not thrash pagefile; bounded blob-writer queue; optional hide compiling-pipelines banner.
- **Upscaling & frame generation:** Ray Reconstruction (`REBAR_RR`) with moiré/normal fixes; faster RT (`REBAR_RT_FAST_TRACE`); Series S upscaler fallback when DLSS/FSR is off; title denoiser patches when asked (`REBAR_TITLE_DENOISERS`); XeSS SR and XeSS as a frame generator (name or `1..5`, generators `dlss,fsr,mvfg,ditto,xess`); Streamline owning DLSS FG when it comes up (`REBAR_STREAMLINE_DIR` / `REBAR_DLSS_PATH`, beside the exe), NGX-first then Streamline fallback; `REBAR_SL_BUFFERS` (2–8) and FG pacing that prefers Streamline on RTX 40/50; MFG Unlocker / OptiScaler detection; VSync toggle beside tearing; Reflex paused automatically under XeSS FG unless opted in.
- **Host float / shaders:** always-on shader opt passes (including `FAST_MUL` / `FAST_FP`); `REBAR_HOST_FLOAT` opt-in on NVIDIA (default off). Replacement HLSL pack; depth of field / vignette / aim vignette / dark edges / heat haze strips; mip bias; DLSS INT8 on RTX 20/30; offline **`rebar.exe prepare-shaders`** (also in Build & Tools). CFG simplification (`simplify_cfg`) and related emit speedups; foreign `shader-replace` fallback when a PSO refuses an override.
- **Display:** built-in ultrawide (`REBAR_ULTRAWIDE`, `ultrawide\uw-options.ini`; native ultrawide sizes stay upstream's), 16:10 sizes (`3840×2400` … `1280×800`) with any-resolution patches where needed, borderless stretch/exact/composed / letterbox options, dynamic Default resolution label by Series X/S.
- **Audio:** async refill, priority, buffer and XMA hold/cursor/two-thread paths, phone-call Opus converter (`REBAR_AUDIO_*`, `REBAR_XMA_*`); DirectStorage decompression priority kept normal so audio is not starved.
- **Input:** full MnK stack (`REBAR_MNK`, bindings.ini path in Controls), direct mouse camera, map mouse, dedicated raw-mouse thread / atomic pair for smoothness (`REBAR_MOUSE_RAW_THREAD`), turn-limit remove for accurate FG motion vectors, weather fix hooks, screen FX / FOV F10 rows, PlayStation pad path beside Xbox (DualSense touchpad / adaptive triggers / activity), live mid-game prompt style switches.
- **Stability helpers carried with the performance line:** async-compute queue toggle and compute-list barrier sanitization; RT compaction / oversized BLAS slab; deferred-list COM pinning; live F10 frame-rate cap apply; Series S 4K back-buffer sizing; NVIDIA black/flicker and 32-lane tiled-sun-shadow paths where upstream has them.
- **Pack / owned content toggles** and subrender worker count where the title allows them.

No file in the tree names other ports or forks (`sync/scrub.json` + `scrub-check.py`).

### The launcher (Rebar's own)
- **One program for everything.** `rebar.exe` with no arguments (a double-click) or `rebar.exe launcher` opens a WPF launcher packed into the exe. Pages: Play, **PC Setup**, Game Settings, Hash Check, Build & Tools, Logs and Settings ([The Launcher](#the-launcher)). Linked as a Windows app (no console flash); Rebar icon and version info on the exe.
- **Boots straight into a short dusk intro**, with startup music whose volume is remembered. Click or press a key to skip it, or untick **Startup intro**.
- **PC Setup.** Checks pagefile, GPU/VRAM, driver, console preset for VRAM, NVIDIA shader heap, dual-GPU preference for this `rebar.exe` (High performance; works when the path has spaces), HAGS, game files, remappers, overlays, memory/disk. Per-row Fix plus **Apply all**.
- **Saves.** Dedicated page: import story saves and storage from another AppData/data tree (Browse accepts data, title-id, or saves folder), launch backups/restore, open active saves.
- **Game Settings from the switch catalog.** Every documented `REBAR_*` switch is a row with plain choices; new upstream or combined switches appear after sync. Categories fit one chip row (Display, Upscaling, Frame gen, Picture, Controls, Startup, Shaders, Performance, Fixes, Debug). Rows that land before the next docs sync still appear in the UI (ultrawide, RR, screen effects, MnK, audio, RT, lazy pipelines, owned packs, …). Dedicated Performance rows for heap scatter, cold skip, sweep, view stripes and bury lag. **Browse** for `REBAR_MNK_BINDINGS` / bindings.ini.
  - **In-game** and **Quality** pages write `settings.ini` with F10's rules; `launcher/lib/GameSettings.json` is regenerated from `rebar.exe`'s table by test.
  - Frame-rate cap includes 90–240 and **Unlimited**; frame generation multiplier `off` / `2x`–`6x`.
- **Recommendations for this PC** (popup queue + **Recommend for this PC** / `rebar.exe recommend [--apply]`).
- **Frame generation add-ons** (OptiScaler install/setup/remove, MFG Unlocker and Streamline fetch/remove; tools identified by version resource).
- **NVIDIA shader heap** read without admin; raise elevated; Launch warns when too small.
- **Runtimes** fetched in the background; **Fetch missing** any time; pre-launch cost warnings.
- **Prepare shaders** tool row → `rebar.exe prepare-shaders` (optional `--pipelines`).
- **Network containment** (**Block (admin)** / **Check**).
- **Also:** FPS overlay and run card; Hash Check; save backups; Logs / Bug zip; compile from source; **Export .cmd / .ps1**.

  The first-start "not a stable release" notice is gone.

### Engine patches carried on every sync (`sync/patches/`)
Patches are unified diffs against the **combined** tip (upstream + performance line) in upstream names. Dry-check with `sync\check-patches.ps1` before rename; a failure means regenerate against the new combined tip. There are **four** files, one per crate group (not one file per feature):

| Patch | Covers |
|---|---|
| `0001-gpu-post-merge.patch` | `rebar-gpu` |
| `0002-hle-post-merge.patch` | `rebar-hle` |
| `0003-shader-post-merge.patch` | `rebar-shader` |
| `0004-formats-game-apps-docs-post-merge.patch` | formats, game, apps, docs |

Notable Rebar-only engine behaviour (the old standalone `0001`/`0002`/`0003` feature patches) now lives inside **`0001-gpu`**:

- **Uncapped frame rate.** A cap above 60 shortens the frame clock to `1 / cap` (`1000` means no cap). Without the patch the title never asks for an interval under 16.7 ms. Frame-generation output is also capped at 1000 pictures a second.
- **Frame generation figures in release builds.** Per-second FG figures (DLSS/FSR generated, presented, title frames, Streamline line) at info every five seconds in every build, not only diagnostics.
- **FPS line.** Painted overlay reads `60 FPS 120 FG` in white (`REBAR_PERF_OVERLAY=mini`).

Also carried across the four patches: Streamline owning DLSS frame generation when it comes up (folder lookup `REBAR_STREAMLINE_DIR`, `REBAR_DLSS_PATH`, beside the exe), audit restorations, and related fixes. **Frame generation pacing** in the launcher recommends Streamline (`REBAR_FG_BACKEND=streamline`) on RTX 40/50 and puts `REBAR_SL_BUFFERS=8` in profiles so multi-frame generation shows generated frames (owner-tested 6x on an RTX 5080).

### Where this build sits
Workspace version is **1.3.1**. Rebar tracks upstream `main` continuously (not only release tags), with the performance path and launcher above. You get the v1.3.1 release features (weather fix, recommend settings, MFG/OptiScaler detection, MnK fixes, residency fix default, phone-at-wheel Ctrl, alias pool `#4585`, …) plus later `main` fixes already synced (blank start variables leave F10's choice via `env_chooses`, staged-descriptor clear on retire `#5145`, zip-logs pipeline folder, and so on). `verify.ps1` / `build.ps1` / launcher SelfTest are the green bar.

### Release and packaging
- **A release is `rebar.exe` alone** ([Releases: One File](#releases)), published under a **`Rebar-v*`** GitHub tag that matches the workspace version (e.g. `Rebar-v1.3.1-rc.3`). The launcher, the reference launch files, the runtime download scripts and the compiled replacement shaders are packed into the exe and unpacked under `%LOCALAPPDATA%\rebar`. A shader folder that ships beside the exe, a dev tree or an explicit `REBAR_SHADER_REPLACE` still wins.
- **`scripts/build/`:**
  - `build.ps1` builds the release into `builds\rebar-<version>-release\rebar.exe`;
  - `verify.ps1` runs upstream CI steps, the launcher tests, the diagnostics build and the release build;
  - `readme-art.py` makes this README's full-RGB banners, the looping accent strip, and redacted screenshots.
- **`scripts/get/`** has the runtime fetchers (`get-runtimes.ps1 -Status` / `-Fetch`, and one fetcher each for D3D12 Agility, DLSS and Streamline, FSR and MFG). They are offline-tested and run only when a runtime is not already supplied.
- **`bat/`** (in the repository, not shipped) has a unified `Rebar.bat` and `Runtimes.bat`:
  - guided steps 1-4;
  - KBM or gamepad, with Xbox and PlayStation detection;
  - a runtimes menu;
  - a silent `choice`, so nothing beeps.

### Name, CI and repository
- **Rebar's names everywhere.** `rebar.exe`, `REBAR_*`, the `Rebar` data folder, a window title of `Rebar vX.Y.Z`, and the log line `Rebar ... rebar build vX.Y.Z`.
- **Workflows.** Rebar's own `rebar-mirror.yml` pushes branches, tags and published releases only to its own mirror.
- **No other project is named.** A scrub (`sync/scrub.json`) and guard stop the sync — and fail `verify.ps1` — if another port, fork or launcher is named in the tree.
- **This README** is Rebar's own: the logo, section banners themed on it (PNG art + looping accent strip), and launcher screenshots.

<details>
<summary><b>Core features</b></summary>

- **11-language UI** (`--lang` / `REBAR_LANGUAGE` / F10 Language menu).
- **Mouse and keyboard** (`REBAR_CONTROLS`, `REBAR_MNK`, bindings.ini): Raw Input, direct 1:1 camera, map mouse, F10 Controls editor, Classic/Modern/Custom profiles, keyboard driving / flight mouse, walk key, ADS sens.
- **DualSense / DualShock 4 HID** (rumble, light bar, adaptive triggers) and prompt styles (`REBAR_PROMPTS`).
- **Upscalers and frame generation:** DLSS, FSR, DittoSR, MVFG; Streamline FG; built-in MFG Unlocker (2x–6x); Reflex / Anti-Lag 2; HDR10; Ray Reconstruction; DLSS INT8 on RTX 20/30.
- **Ultrawide** (`REBAR_ULTRAWIDE`) with HUD/menu fit; post-process strips (DoF, vignette, aim vignette, dark edges, heat haze).
- **Audio** async / priority / XMA hold paths; weather fix; screen FX and FOV F10 rows.
- **Tools:** `nv-profile`, `zip-logs`, `startup-report`, `recommend`, `prepare-shaders`, `config`, mods loader, trainer.

</details>

<a name="the-sync-program"></a>
<p align="center"><img src="docs/images/readme/banner-sync.png" alt="The Sync Program" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

Upstream engine updates enter Rebar through `sync\take-downstream.ps1` / `take-larp.ps1` (menu entry 3). Rebar-owned paths are never overwritten by the sync; engine deltas Rebar must keep live in `sync/patches` or as merge resolutions on the combined tip.

- **One command.** With `sync/downstream.json` present, `take-larp.ps1` hands off to `take-downstream.ps1`. `-NoPushTags` skips tag push.
  1. Fetch upstream and the performance line; mirror new performance commits onto `refs/downstream/mirror`.
  2. In `%TEMP%\rebar-downstream`, merge new upstream into the last combined tip, then the new mirror tip.
  3. Conflicts stop with exit 2. Resolve in that worktree (performance behaviour on; every upstream change kept; duplicates prefer upstream structure; true conflict → performance behaviour on upstream structure). `-Continue` when markers are gone. Rerere uses `%LOCALAPPDATA%\rebar\rr-cache`.
  4. Combined tip stays at `refs/downstream/combined` until the rename into `main` succeeds (`check-patches.ps1`). Then `take-larp -Combined` finishes the merge.
  5. Up-to-date on both sides still runs the tag fetch/push path.
- **Patches** (`sync/patches/NNNN-*.patch`): against the combined tip; regenerate when `check-patches` fails after a tip move. Four crate-group files — see [Engine patches](#whats-added-in-rebar).
- **Rebar-owned paths** (sync never overwrites): `launcher/`, `bat/`, `scripts/build/`, `scripts/get/`, `sync/`, `apps/rebar/build_rebar.rs`, `build_winres.rs`, `src/launcher_ui.rs`, `.github/workflows/rebar-mirror.yml`, this README and `docs/images/`, plus the marked lines in `build.rs` / `main.rs` and `AGENTS.md` section 0.
- **Version.** Workspace version is **1.3.1** (follows the newest upstream mainline tag via `sync\bump-version.ps1`).
- **Tags.** Plain **`v*`** tags mirror upstream history when origin lacks them; **`Rebar-v*`** tags are product releases (`rebar.exe` only). The updater and the README badge only look at `Rebar-v*`.
- **Checks after a sync:** `scrub-check.py`, `check-patches.ps1`, `verify.ps1`, `build.ps1`, `launcher\Rebar.ps1 -SelfTest`. Confirm `git rev-list --left-right --count upstream/main...main` is `0` on the left. When the version bumps, update this README's [Release History](#release-history) from the upstream release notes (LARP_* → REBAR_*).

Details for contributors: [`sync/README.md`](sync/README.md).

<a name="release-history"></a>
<p align="center"><img src="docs/images/readme/banner-history.png" alt="Release History" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

### Rebar versions
`#` numbers are upstream issues and pull requests. Upstream notes write switches as `LARP_*`; in Rebar they are `REBAR_*`. "Cache" is the shader cache impact compared with the release before.

When you publish, tag the GitHub release **`Rebar-v` + this version** (attach `rebar.exe` only). Example: workspace `1.3.1` → tag **`Rebar-v1.3.1`**.

<details open>
<summary><b>v1.3.1</b>: Windows NVIDIA, AMD, Intel Arc and Linux (2026-12-11). Cache: NONE from rc.4; FULL once from v1.3.0 or older</summary>

- **One release for every platform** (NVIDIA / AMD / Arc / Linux). Last 1.3 release; work now goes into v1.4. Who should update: everyone on v1.3.0 or on a v1.3.1-rc.4 test build.
- **TL;DR:** the fixes tested across the v1.3.1 release candidates — black and flickering objects on NVIDIA, blocky tiled sun shadows on 32-lane cards, FPS collapse on cards under 10 GB much reduced, recommended settings for your PC, automatic MFG Unlocker and OptiScaler detection, keyboard and mouse fixes, F10 options that apply at once, 3840x1200 ultrawide, and the first stable Intel Arc build.

**New since v1.3.1-rc.4**
- System language lookup retries when Windows needs a bigger buffer (#3293).
- Mods: the full `winmm.dll` path is read when it is longer than 520 characters (#3316).
- A very large `SizeMB` in a title manifest no longer overflows (#3327).
- Frame generation size warning names a size `REBAR_RESOLUTION` accepts (#5951).
- `rebar.exe recommend` shows your CPU model (#4870); HDR nits presets listed in the settings warning too.

**What's new against v1.3.0 (all platforms)**
- **Black and flickering objects** (#433, #2811): stale user data in mesh-shader pipelines on NVIDIA.
- **Blocky, stair-stepped tiled sun shadows** on 32-lane hosts (#432): NVIDIA, Linux NVIDIA and Intel Arc.
- **FPS collapse on cards under 10 GB** (#3789, #3949, #4340): residency fix on by default (#4650). `REBAR_RESIDENCY_ALIAS_POOL=0` turns it off.
- **Recommended settings for your PC:** F10 asks once on a new install; any time from F10 → Display, or `rebar.exe recommend`.
- **MFG Unlocker and OptiScaler found automatically** when you installed them yourself.
- **"Frame generation on, same fps"** (#3280, #4418): when NGX refuses DLSS FG, FSR FG takes over.
- **Startup crash on 16 GB+ cards at 3840x2160 ultra** (#4585).
- **Keyboard, mouse and controller:** Tab + Q at the wheel, Classic PC Ctrl outside gameplay camera, mouse-on-movement-key fix, every key through frame hitches, DualSense at 95%, prompts follow last device with `REBAR_PROMPTS=auto`, right-stick keyboard bindings, keyboard driving from F10 without restart.
- **F10:** frame-rate cap, object detail and other options apply at once; 3840x1200 native ultrawide with cinematic bars; quoted `settings.ini` values keep `;` and `#`.
- **EXPERIMENTAL picture rows** (build 1.0.2.1): vignette, film grain, lens flares, FOV, HDR rows.
- **Weather fix** (EXPERIMENTAL, off by default). Back up saves first.
- Blurry textures with a low stream budget (one warning); faster first load; shader heap advice by full path.
- Logs: once-a-minute session watch; process and system commit in `memory:` (#4899).
- Ray queries with a negative minimum distance; typed buffer formats the card does not support.

**Windows Intel Arc (B-series):** first stable Arc build (ray-query guard, typed atomics, empty RT structures, exposure barrier/wait, mesh rest, per-list allocators, LDS wave fence). Package sets `REBAR_D3D12_DRED=1`.

**Known issues:** FPS collapse after 15–90 minutes much reduced, maybe not gone. Keep stream budget at or below default on 8 GB cards.

</details>

<details>
<summary><b>v1.3.1-rc.3</b>: Windows NVIDIA, release candidate (2026-12-09). Cache: NONE from rc.2 (pipelines rebuild once for the new exe)</summary>

- Everything of rc.2, plus one crash fix, more figures in the memory lines, and docs. Against rc.2 every translated program is byte-identical; the first start after updating sets pipelines up again once (keyed to the exe), then is back to normal.
- **Startup crash on RTX 4090 / 5090 class at 3840x2160 with every quality option at ultra** (`#4585`): `0x80000003` at `+0x2473e88` seconds after the first frame, on every start, with Series X, `upscaler_mode = native` and every `[untested]` quality option at `ultra`. The title's render-target alias pool was full (about 2.4 GiB needed, 2 GiB given). The pool now gets the most the title can count (4 GiB less 64 KiB). Address space only (reserved, never committed), so it costs no memory by itself. Confirmed on an RTX 5090.
- **Process and system commit in the memory lines** (`#4899`): the once-a-minute `memory:` line in `play.log` ends with `process commit N MB; system commit N of N MB`, and the session watch lists both. Windows counts VRAM in process commit, so a full card raises it a lot; that is not a leak. On 16 GB RAM PCs, use a system-managed page file (or at least 16 GB) so the commit limit is not hit.
- **Docs:** no more low `stream_budget` advice for 6 GB cards. Leave it at `default` (on cards under 10 GiB it is already a third of card memory). A starved budget can crash with `0x80000003` at `+0x2279daa` during scripted prestreams; use Series S and lower Texture Detail instead.
- AMD / Linux / Arc for this line: `v1.3.1-amd-rc.3`, `v1.3.1-linux-rc.3`, `v1.3.1-arc-rc.3`.

</details>

<details>
<summary><b>v1.3.1-arc-rc.3</b>: Windows Intel Arc [Test] (2026-12-09). Cache: NONE from arc-rc.2</summary>

- `v1.3.1-arc-rc.2` plus the additions of `v1.3.1-rc.3`: the alias-pool size for the 4K ultra startup crash (`#4585`), process and system commit in the memory lines (`#4899`), and the stream-budget / page-file docs. An Arc B580 is unlikely to hit the 4K ultra case; the fix is the same on every card.
- All 1,110 translated programs are byte-identical to arc-rc.2's; the first start rebuilds pipelines once for the new exe.

</details>

<details>
<summary><b>v1.3.1-linux-rc.3</b>: Linux / Proton [Test] (2026-12-09). Cache: NONE from linux-rc.2</summary>

- `v1.3.1-linux-rc.2` plus the additions of `v1.3.1-rc.3`. Not run in game on Linux by upstream maintainers; it passed the full test suite (1,326 tests) on Windows.
- **Commit figures under Proton** are what Wine reports and may not match Linux's own counts; keep enough swap for the game.
- All 1,110 translated programs are byte-identical to linux-rc.2's; the first start rebuilds pipelines once for the new exe.

</details>

<details>
<summary><b>v1.3.1-amd-rc.3</b>: Windows AMD [Test] (2026-12-09). Cache: NONE from amd-rc.2</summary>

- `v1.3.1-amd-rc.2` plus the additions of `v1.3.1-rc.3`: alias-pool size (`#4585`), process and system commit (`#4899`), and docs. On large Radeons (RX 7900 / 9070 XT class), Series X at 3840x2160 native ultra should start and stay up.
- All 1,110 translated programs are byte-identical to amd-rc.2's; the first start rebuilds pipelines once for the new exe.

</details>

<details>
<summary><b>v1.3.1-rc.3-test1</b>: Windows NVIDIA [Test build] (2026-12-09). Cache: pipelines rebuilt once (keyed to the exe), no shader change</summary>

- A test build on top of `v1.3.1-rc.2`, for Windows NVIDIA only; it replaces only the exe. Superseded by `v1.3.1-rc.3` for the alias-pool, commit lines and docs; kept here because it also carried the phone-at-the-wheel fix early.
- **Phone at the wheel:** Ctrl puts the phone away while driving a car or a boat. Before, the phone could stay stuck open in vehicles.
- **RTX 4090/5090 at 4K, every quality option at ultra:** the `0x80000003` crash at `+0x2473e88` during startup is fixed (`#4585`). The title's render-target alias pool gets up to 4 GiB of address space instead of 2 GiB. It is reserved, not committed, so it costs no memory.
- **Memory diagnostics:** the per-minute `memory:` line in `play.log` ends with `process commit ... MB; system commit ... of ... MB`, and the session watch lists both. That shows whether high commit is the exe itself or the whole system.
- **Docs:** a low `stream_budget` is no longer recommended on 6 GB cards. A budget far below the automatic value can cause the `0x80000003` crash at `+0x2279daa` during scripted prestreams.

</details>

<details>
<summary><b>v1.3.1-arc-rc.2</b>: Windows Intel Arc [Test] (2026-12-09). Cache: NONE from arc-rc.1</summary>

- `v1.3.1-arc-rc.1` plus the additions of `v1.3.1-rc.2`: recommended settings, the weather fix, MFG Unlocker / OptiScaler detection, the keyboard and mouse fixes and the residency fix on by default.
- **Recommended settings:** an Arc B-series card gets the row for its memory, marked as having no player reports yet; an A-series card gets advice only.
- **MFG Unlocker and OptiScaler detection** is for NVIDIA cards. On Intel nothing changes unless one of the two tools is in the folder; FSR 2x and MVFG up to 6x stay built in.
- All 1,110 translated programs are byte-identical to arc-rc.1's on every kind of host.

</details>

<details>
<summary><b>v1.3.1-linux-rc.2</b>: Linux / Proton [Test] (2026-12-09). Cache: NONE from linux-rc.1</summary>

- `v1.3.1-linux-rc.1` plus the additions of `v1.3.1-rc.2`. Not run in game on Linux by upstream maintainers; it passed the full test suite (1,323 tests) on Windows.
- **Recommended settings:** under Proton the rows are the same as on Windows; a Steam Deck gets advice only, no proposal.
- **Weather fix:** `weather_fix = on` in `settings.ini`, the F10 row, or `REBAR_WEATHER_FIX=1` in `~/.config/rebar/linux.env`. Back up the `saves` and `storage` folders under `7952987A` first.
- **MFG Unlocker / OptiScaler detection** is in the build but inert: neither tool is part of a Linux setup.
- **Residency fix on by default** on cards under 10 GB; `REBAR_RESIDENCY_ALIAS_POOL=0` in `linux.env` turns it off.

</details>

<details>
<summary><b>v1.3.1-amd-rc.2</b>: Windows AMD [Test] (2026-12-09). Cache: NONE from amd-rc.1</summary>

- `v1.3.1-amd-rc.1` plus the additions of `v1.3.1-rc.2`.
- **Recommended settings:** Radeon cards get the rows for their memory (RX 6000 / 7000 / 9000); a Radeon older than the RX 6000 gets advice only.
- **MFG Unlocker and OptiScaler detection** is for NVIDIA cards. On AMD nothing changes unless one of the two tools is in the folder; FSR 2x and MVFG up to 6x stay built in.
- **FPS collapse** much reduced on cards under 10 GB by the residency fix, on by default.

</details>

<details>
<summary><b>v1.3.1-rc.2</b>: Windows NVIDIA, release candidate (2026-12-09). Cache: NONE from rc.1</summary>

- **Recommended settings for your PC (optional).** Rebar reads your card, its memory, system memory, processor threads and display, and proposes the F10 settings that players with the same hardware report as working best. Nothing changes unless you say yes. Every line shows its current value, the proposed value and the reason.
  - **On a new install** (no `settings.ini` yet), F10 asks once: **Apply / Not now / Never ask**. An update over an existing install is not asked.
  - **Any time:** F10 > **Recommend settings for my PC** (Display tab), or `rebar.exe recommend` (prints the proposal) and `rebar.exe recommend --apply` (writes it). In Rebar, the launcher's **Recommend for this PC** does the same.
  - Only options you can see in F10 are proposed. The shader heap, OptiScaler, MFG Unlocker and other tools are advice text, never an action. The table rests on the community's settings-by-spec reports (all 170 threads); `docs/recommended-settings.md` has it.
- **Weather fix (experimental, off by default; game build 1.0.2.1 only).** The title's weather can stay on one preset (usually clear and sunny), and its season on the first chapter's winter, for a whole playthrough. That is the title's own behaviour. With the fix on, Rebar:
  - clears a timed weather hold that the title's own test says is past;
  - lets go of a weather type a script forced and never released, through the title's own release: only when it is still on ten in-game minutes after a save, or has been on for a whole in-game day, and never during a timed transition or hold;
  - asks the title for the season of the furthest story chapter reached: only forward, only at start, after a load or a time skip, or at a new chapter, and never over a season a script has picked since.

  Turn it on with F10 > **Weather fix** (Display > Weather), `weather_fix = on` in `settings.ini`, or `REBAR_WEATHER_FIX=1` (`0` forces it off), then restart. In Rebar, it is the first row of the launcher's **Fixes** page. Expect the sky to start changing within an in-game day or two (a day is about 48 minutes). It places one hook, and only after the title's code compares equal to build 1.0.2.1's. It writes no file and edits no save, but a save made afterwards keeps the season and the released lock. **Back up `saves` and `storage` under `data\7952987A` before turning it on.** Credits: lowbit, ZiZc3, TaPiOn-, idarius, sov87, boludoz (`#4458`), FIocker (`#3744`) and maxdoorman (`#3715`).
- **MFG Unlocker and OptiScaler are found automatically**, by each file's version resource, never by its name:
  - **MFG Unlocker** in `bin\` (as `winmm.dll`), `bin\mfg\` or `<root>\mfg\` is used as with `REBAR_MFG_UNLOCKER=1`: the Streamline backend, and F10 offers up to 6x.
  - **OptiScaler** beside the exe with `[FrameGen] Enabled=true` and `FGInput=dlssg` (or `nukems`) picks the Streamline backend. `play.log` names any missing Streamline file and warns about a DLSS preset forced in `OptiScaler.ini`.
  - "DLSS frame generation could not start on this GPU" (`#4478`) is MFG Unlocker's own message on an RTX 20/30 card without OptiScaler. Rebar now warns at start and names the fix.
  - `REBAR_MFG_UNLOCKER=0` and/or `REBAR_FG_BACKEND=ngx` keep Rebar from doing this. The method was worked out by maraciuca and ProcyonVan.
- **Keyboard and mouse fixes:**
  - **Tab + Q at the wheel** switches the weapon / item wheel's panel again.
  - **Classic PC Ctrl** is B again outside the gameplay camera (`#3227`, `#3449`, from `#3247` by guhttps). It can leave the Cinematic Camera, the body / mod shop menus and the Auto Drive prompt.
  - **A mouse button on a movement key** does only that (`#2045` by RussianSanta12).
- **FPS collapse on cards under 10 GB: the residency fix is on by default** (`#3789`, `#3949`, `#4340`, `#4650`). An RTX 3070 Ti 8 GB went from 7.7 fps to 18-20 fps. `REBAR_RESIDENCY_ALIAS_POOL=0` turns it off.

</details>

<details>
<summary><b>v1.3.1-arc-rc.1</b>: Windows Intel Arc [Test] (2026-12-09). Cache: FULL on Arc (67 of 1,110 programs change)</summary>

- The Intel fixes of `v1.3.0-arc-rc.2` (the seven B580 ports) on top of the `v1.3.1` AMD line. Arc now also gets the 30-minute crash fix (`#3844`), the clearer `play.log`, the tiled sun shadow fix (`#432`; Arc is a 32-lane host), `user.ps1`, the session watch and the experimental picture rows. Not run on Arc by upstream maintainers in this form.
- **Intel fixes (only on Intel cards under Windows):**
  - committed-hit values of ray queries read only behind a real branch;
  - typed atomics through table-bound integer views;
  - an empty ray-tracing structure settled after its build, and its descriptor heap retired only after running submissions finish;
  - a wider exposure barrier;
  - the mesh rest pipeline bound before non-mesh work (`REBAR_MESH_REST`, default `bind`);
  - per-list command allocators;
  - an LDS wave fence before shared-memory accesses of unsplit compute waves (the 8x8 checkerboard).
- The device-removed report names the command and shader it stopped on (`REBAR_D3D12_DRED=1` is set).
- **A/B switches:** `REBAR_COMMITTED_GUARD=0`, `REBAR_TABLE_ATOMICS=0`, `REBAR_LDS_WAVE_FENCE=0`, `REBAR_NO_LIVE_QUADS=0`, `REBAR_EXPOSURE_WAIT=0`. One tester saw page faults with the LDS fence and FSR together.
- **Known issues:** Arc A-series is still refused (no `SV_Barycentrics`). A B580 runs at about 13-16 fps base with full ray tracing at the Series S profile, about 33 with FSR frame generation 2x.
- Credits: MaxiMaster3557 (the original Intel B580 fixes), vini, HuchenBeluga, davywavyy and rehneh.

</details>

<details>
<summary><b>v1.3.1-linux-rc.1</b>: Linux / Proton [Test] (2026-12-09). Cache: one re-translation, then 6 of 1,110 programs (711 on NVIDIA cards)</summary>

- **Blocky tiled sun shadows on 32-lane hosts fixed** (`#432`): the "Linux NVIDIA blocky sun shadows" known issue of `v1.3.0`.
- **Black and flickering objects on NVIDIA cards** (`#433`, `#2811`), applied when the adapter reports NVIDIA's vendor id. not confirmed that vkd3d-proton reports it.
- FSR frame generation takes over when DLSS frame generation is refused (`#3280`, `#4418`); the stream budget warning (`#4414`); a faster first load (`#4434`); no build-PC paths in the exe.
- Settings stay in `linux.env` under `~/.config`. Everything Linux-specific from `v1.3.0` stays.
- Not run in game on Linux by upstream maintainers; 1,267 tests passed on Windows.

</details>

<details>
<summary><b>v1.3.1-amd-rc.1</b>: Windows AMD [Test] (2026-12-09). Cache: one re-translation, no pipeline rebuilt</summary>

- A low-risk update: all 1,110 translated programs are byte-identical to `v1.3.0`'s on a 64-lane AMD host, so the driver's pipelines are reused.
- The stream budget warning (`#4414`), a faster first load (`#4434`), typed buffer formats checked against the card (`#4179`), the ray-query minimum distance fix (`#3586`), `user.ps1`, the session watch and the experimental picture rows.
- The NVIDIA fixes of this cycle (`#2811`, `#432`) are in the code but change nothing on AMD.
- **Known issues:** black roads and blocky shadows on AMD are not fixed and have another cause; tree flicker, FSR frame generation pacing and the pause menu or map closing by itself are as in `v1.3.0` (AMD).

</details>

<details>
<summary><b>v1.3.1-rc.1</b>: Windows NVIDIA, release candidate (2026-12-09). Cache: one re-translation, then 711 of 1,110 programs</summary>

- **Fixed:**
  - **black and flickering objects** (`#433`, `#2811`, thanks cafeoh): stale user data in mesh-shader pipelines on NVIDIA;
  - **blocky, stair-stepped tiled sun shadows** on 32-lane hosts (`#432`, thanks brunofgmag);
  - **"frame generation on, same fps"** (`#3280`, `#4418`): when NGX refuses DLSS frame generation at every size, Rebar no longer says it is running, and FSR frame generation takes over;
  - **blurry textures with a low stream budget** (`#4320`, `#4414`): one warning in `play.log` when a budget set at launch is below what streaming needs;
  - **faster first load** (`#4434`): pipeline workers no longer compile the same new shader twice (about 14 % less CPU time in a cold world load);
  - **shader heap advice** (`#3281`, `#4313`): the start-up check and `rebar.exe nv-profile` ask the driver about this exe by its full path;
  - ray queries with a negative minimum distance (`#3586`) and typed buffer formats the card does not support (`#4179`);
  - no build-PC paths in the exe.
- **New:**
  - **experimental picture rows in F10 > Display** (also in `settings.ini`; build 1.0.2.1 only): vignette off (`#3953`), film grain off, lens flares off, field of view in four rows from 80 to 120 degrees (`#3929`), and HDR rows (HDR10 output, paper white, peak brightness), where a variable still wins over its row. In Rebar, the launcher's **In-game** page sets them;
  - **session watch:** a line a minute in `play.log` with the frame rate, the wait for the card and each memory pool, a warning when that wait jumps, and a summary at each load or menu (`REBAR_SESSION_WATCH=0` turns it off);
  - **your own launch settings survive updates:** the upstream package reads `user.ps1` / `user.env` (Rebar's launcher keeps its own settings and never needed this);
  - `FRAME-GENERATION.md`: what works on which card. RTX 40 needs the built-in MFG Unlocker, RTX 50 works as it is, and RTX 20/30 need OptiScaler plus MFG Unlocker. upstream ships none of these tools; Rebar's launcher installs them.
- **Opt-in:** `REBAR_RESIDENCY_ALIAS_POOL=1` for the FPS collapse on 8 GB cards (on by default from rc.2).
- **Known issues:** the FPS collapse after 15 to 90 minutes (`#3789`, `#3949`, `#4340`); audio crackle after about an hour (`#4068`); HDR affecting only the HUD and menus for some players; device removed (`0x887A0005`); stutter when aiming (`#3919`); silent 3D positional audio (`#3794`).
- **Not in this release:** the CFG simplification pass (`#3758`, a FULL cache impact; it is in Rebar, see above) and button prompts that follow the device in use (`#2418`, `#3135`).

</details>

<details>
<summary><b>v1.3.0</b>: NVIDIA, AMD and Linux (2026-12-09). Cache: NONE from the v1.3.0 rcs, FULL once from v1.2.x</summary>

- **One release for every platform**, and the first stable AMD and Linux builds since v1.2.1.
- **Scoped shader cache keys** (`#3099`, `#3683`, `#3875`, `#3755`, `#4129`): each shader is keyed only by the translator code it uses. Test, comment and version-only changes no longer clear the cache.
- **Fixed:**
  - a crash after about 30 minutes, "index out of bounds" while building a descriptor table (`#3844`, via `#4031`);
  - a draw with a vertex range past 4 billion passing the bounds check (`#3546`);
  - frame generation flicker on a driven car's bumper and wheels with Streamline DLSS frame generation (`#3838`): DLSS-G gets the game's camera again, and `REBAR_SLFG_NO_CAMERA=1` restores the old behaviour.
- **Graphics:** stair-stepped tiled shadow edges on 32-lane NVIDIA (`#2586`); SSR reflections no longer resolve in 4x4 squares (`#3251`).
- **Faster loading:** archives are read about 4x faster (`#3951`). **Less CPU in the submit path** (`#3986`).
- **Input:** aircraft throttle on W/S with the Classic PC layout (`#3864`).
- **Clearer `play.log`:**
  - it starts with the version, commit, Windows or Wine version, CPU, RAM, GPU, driver and card memory;
  - the 29 harmless "no DXIL part" warnings are one line (`#81`);
  - `zip-logs` also collects the pipeline notes and `BUILD.txt`;
  - an access violation records the faulting instruction and the memory near its registers.
- **Frame generation unavailable:** F10 and `play.log` name the missing runtime folder (`#4191`).
- **Windows NVIDIA:**
  - the shader heap fix command names `rebar.exe` by its full path (`#3378`);
  - pipelines with static samplers from 1.2.2-1.2.6 are passed over once (`#2206`);
  - opt-in float forms with `REBAR_HOST_FLOAT=1` (`#484`, `#3059`, `#3354`).
- **Windows AMD:**
  - small host copies are packed four to a 256 KiB heap on cards under 10 GB: about 430 MB less on an RX 6600 XT (`#3169`; `REBAR_PACK_COPIES=0` turns it off);
  - old `options.ini` settings are skipped with a warning;
  - test switch `REBAR_OWNED_SLAB=0`;
  - all main-line fixes since v1.2.4-amd.
- **Linux / Proton:**
  - FSR frame generation on AMD starts again, because `run.sh` reports Windows 11 to the exe (`REBAR_WIN11=0` turns it off);
  - a start that never shows a frame is reported, with a GE-Proton to try (`#4000`).
- **Known issues:**
  - a hand-made Profile Inspector profile can shrink the shader heap;
  - Linux NVIDIA blocky sun shadows (`#432`) and black flickering textures (`#2811`) are not in the upstream v1.3.0 package alone, **but both are in Rebar 1.3.0**;
  - silent 3D positional audio (`#3794`);
  - OptiScaler with DLSS input can remove the device;
  - stutter when aiming (`#3919`);
  - Intel Arc is not supported (see v1.3.0-arc-rc.1).

</details>

<details>
<summary><b>v1.3.0-arc-rc.1</b>: Windows Intel Arc [Test] (2026-12-09). Cache: FULL</summary>

- The first build for **Arc B-series (B570, B580)**. It is for collecting logs, not for playing through: the device is still likely to be removed seconds to about a minute after entering the world (`#2246`).
- **Shader compiler crash at start fixed** (`#2246`): pixel shaders with discards use the AMD build's form (`REBAR_NO_LIVE_QUADS`, on by default on Intel).
- **Compiler crash on pipelines with a masked-off colour target** (`#3990`, part).
- **All-white picture outdoors** (`#1156`): one wait between two overlapping auto-exposure passes (`REBAR_EXPOSURE_WAIT=0` turns it off).
- DRED is on by default in this package, and the log names the card and driver (`is_intel=true`).
- **Arc A-series cannot run:** it stops with `unsupported GPU: it does not support SV_Barycentrics`. `REBAR_ALLOW_NO_BARYCENTRICS=1` starts it anyway, for logs only.

</details>

<details>
<summary><b>v1.3.0-amd-rc.2</b>: Windows AMD [Test] (2026-12-08). Cache: NONE from amd-rc.1</summary>

- **Less card memory on AMD cards under 10 GB** (`#3169`): small host copies are packed four to a 256 KiB heap, about 430 MB less on an 8 GB RX 6600 XT (`REBAR_PACK_COPIES=0` turns it off).
- **Starts after updating over an older folder:** `options.ini` settings from older AMD builds, such as `wave_lanes`, are skipped with a warning.
- **Test switch `REBAR_OWNED_SLAB=0`:** places each small GPU-owned copy on its own.

</details>

<details>
<summary><b>v1.3.0-linux-rc.1</b>: Linux / Proton [Test] (2026-12-08). Cache: FULL once</summary>

- `v1.2.6-linux-rc.2` plus v1.3.0's scoped shader cache (`#3099`, `#3683`, `#3875`, `#3755`).
- Tiled shadow edges on 32-lane NVIDIA (`#2586`), SSR 4x4 squares (`#3251`), archives read about 4x faster (`#3951`), a lighter submit path (`#3986`), placed-view table fill logged (`#3901`), and aircraft throttle on W/S (`#3864`).
- `REBAR_TITLE_TEXTURES_IN_HEAPS` (`#1181`) and the screen-awake inhibitor (`#1726`) are as in rc.2.

</details>

<details>
<summary><b>v1.3.0-amd-rc.1</b>: Windows AMD [Test] (2026-12-08). Cache: FULL once</summary>

- The first AMD build since v1.2.4-amd, with about 90 main-line changes and the scoped shader cache.
- **Stability:**
  - sparse unmaps ordered after copy-queue writes (`#2378`, `#3219`);
  - fences kept alive while waited on (`#3033`);
  - ray-tracing index buffer sizing (`#2282`);
  - big-block reallocation (`#2537`);
  - barrier scopes (`#2389`).
- **Performance:** `#1230`, `#1557`, `#1448`, `#2338`, `#2226`, `#3986`. **Graphics:** SSR 4x4 squares (`#3251`). **Loading:** about 4x faster (`#3951`).
- **Audio:** Opus on empty drains (`#2036`), spatial audio fallback (`#3179`), `REBAR_DSP_REVERB=0` (`#2023`).
- **Input:** headlights on X (`#2747`), aircraft throttle (`#3864`), flight triggers (`#3212`).
- All AMD workarounds stay: `REBAR_NO_LIVE_QUADS`, `REBAR_HEAP_FIRST_LANE`, coherent views, BVH fences and the `REBAR_DEFER_DISCARDS` opt-in.

</details>

<details>
<summary><b>v1.3.0-rc.1</b>: Windows NVIDIA, release candidate (2026-12-08). Cache: FULL translation once</summary>

- **Scoped shader cache keys** (`#3099`, `#3683`, `#3875`, `#3755`): the same output and the same speed (5.15 s against 5.23 s on `translate --jobs 8`).
- **Opt-in NVIDIA float forms**, `REBAR_HOST_FLOAT=1` (`#484`, `#3059`, `#3354`).
- **Graphics:** tiled shadow edges on 32-lane NVIDIA (`#2586`); SSR 4x4 squares (`#3251`).
- Pipeline blobs with static samplers from 1.2.2-1.2.6-rc.2 are passed over once (`#2206`).
- Archives read about 4x faster (`#3951`); descriptor stage tables swept incrementally (`#3986`); aircraft throttle on W/S (`#3864`); placed-view table fill logged (`#3901`).

</details>

<details>
<summary><b>v1.2.6-rc.2</b>: Windows NVIDIA, release candidate (2026-12-08). Cache: NONE</summary>

- **Mods:** a `.asi` next to `ViceHook.dll` is left to ViceHook, which fixes error 126 and double loading (`#2741`).
- **Settings:** `lod_scale` keeps its value (`#1937`).
- **Frame generation:** the log warns when generated frames are larger than your monitor (`#2480`).
- **Pipelines and shader replacement:**
  - two processes writing the same cache file counts as a hit (`#2219`);
  - shader replacement no longer starts the device (`#3256`);
  - the log names the replacement folder (`#3232`).
- **Audio:** `REBAR_DSP_REVERB=0` bypasses the CPU convolution reverb (`#2023`).
- **Performance:** less per-frame allocation (`#2226`, `#2338`).
- **Loader:** `REBAR_STACKS` times are clamped (`#3250`).
- **Docs:** `#626`, `#1556`, `#1835`.

</details>

<details>
<summary><b>v1.2.6-linux-rc.2</b>: Linux / Proton [Test] (2026-12-08). Cache: NONE from linux-rc.1</summary>

- **Opt-in fix for GPU MMU faults after textures are freed** (`#1181`): `REBAR_TITLE_TEXTURES_IN_HEAPS=1` places sampled textures in long-lived heaps (Xid 13 on NVIDIA).
- **The screen stays awake while the game runs** (`#1726`): `gnome-session-inhibit`, `kde-inhibit` or `xset` (`REBAR_LINUX_INHIBIT_IDLE=0` turns it off).
- The log says why the wide descriptor heap fallback was picked (`#1944`).

</details>

<details>
<summary><b>v1.2.6-linux-rc.1</b>: Linux / Proton [Test] (2026-12-08). Cache: FULL once</summary>

- **Fast warm starts under Wine** (`#3445`): static samplers are made first, in a fixed order (`static-samplers.txt`), so cached pipelines load from cache rather than recompiling on every start.
- Everything in Windows v1.2.5 and v1.2.6-rc.1.

</details>

<details>
<summary><b>v1.2.6-rc.1</b>: Windows NVIDIA, release candidate (2026-12-08). Cache: NONE</summary>

- **GPU:**
  - queue waits keep their fence alive (`#3033`);
  - a sampler record in a view heap becomes a null view (`#3196`);
  - input element offsets saturate (`#3245`);
  - packed RT index buffers are sized from all records (`#2282`);
  - DRED page-fault addresses are read correctly (`#2484`);
  - empty buffer views stay null (`#2493`).
- **Input:** flight-claimed triggers and IJKL no longer leak into throttle and camera fallbacks (`#3212`). **Audio:** spatial audio falls back to a working endpoint (`#3179`).
- **Loader and safety:** `#2274`, `#3180`, `#2310`, `#2317`. `zip-logs` redacts your exact profile folder (`#3202`).

</details>

<details>
<summary><b>v1.2.5</b> and <b>v1.2.5-rc.1</b>: Windows NVIDIA (2026-12-07/08). Cache: NONE</summary>

- The same source (`cb5d7f63`), with only the version string changed. `LARP_HOST_FLOAT` was held back until v1.3.0.
- The NVIDIA shader heap size is in `play.log` (`#2988`).
- **Frame generation:** Streamline reprojection and history resets fixed (`#590`), and Streamline checks the device's card (`#655`, `#617`).
- **DLSS:** missing `REBAR_DLSS_PRESET` numbers fall back to preset M (`#1408`).
- **Input:** headlights on X (`#2747`); presenter window messages and Raw Input on capture (`#2772`).
- **Startup:** cards without barycentrics or mesh shaders are refused with a clear message (`#2761`); the folder variables are trimmed and unquoted (`#2743`).
- **Stability:**
  - `#1774`, `#2378`, `#2389`, `#2154`, `#2251`, `#1825`, `#2537`;
  - Opus `#2036`, XMA `#2428`, watchdog `#2248`, `.tmp` retry `#2161`, headless blobs `#1453`.
- **Performance:** `#1230`, `#1557`, `#1448`. **Reports:** profile paths masked (`#2576`), peak GPU memory (`#2679`), `#2847`, `#2644`, `#2602`.

</details>

<details>
<summary><b>v1.2.4</b>, <b>v1.2.4-amd</b>, <b>v1.2.4-linux</b>: 47 community fixes (2026-12-07). Cache: FULL</summary>

- **The LarpCity name** in the window title, the log and the F10 title (Rebar shows `Rebar`). `update-from-old-folder.cmd` in the FULL zip.
- **Italian**, the 11th language (`#2224`). **Several keys per movement direction** (`move_up = W, NUM8`, `#2045`).
- **Fixes while playing:**
  - a save slot listed twice (`#2293`);
  - stray Opus audio (`#2036`);
  - silent XMA explained (`#1921`);
  - the heap check uses the real exe name (`#2210`).
- **Input:**
  - F10 rows show the values the game uses (`#746`);
  - `controls.ini` is found beside `settings.ini` (`#2090`);
  - W/S help (`#2284`);
  - SDL3 is optional (`#2222`).
- **Stability:**
  - a first-frame hang with a full atom table (`#2322`);
  - DLL load lock (`#2198`);
  - `.tmp` retry (`#2161`);
  - loader bounds (`#2169`, `#2181`, `#2476`, `#2315`);
  - `clwb` overflow (`#2288`);
  - GFX movies (`#2283`);
  - 3D copies (`#2067`);
  - XMA resume (`#2319`);
  - readback count (`#2260`).
- **Performance:** lock-free path lookups and long-path fixes (`#1952`), DirectStorage (`#1984`), range merging (`#2337`), frame pacing (`#2402`).
- **Settings:**
  - a non-UTF-8 `settings.ini` is read and no longer wiped (`#1730`);
  - `REBAR_KEPT_MIPS_MB` (`#2544`), `REBAR_HOST_MAX_WAVE` (`#2417`), `config` (`#2049`);
  - `zip-logs` over 4 GiB is refused (`#2299`);
  - docs (`#2336`).
- **Wine:** host RT under Wine's `d3dcompiler_47` (`#1810`); glass banding with 64-lane waves (`#2257`). Spanish updated (`#2114`). CI and tools: `#1978`, `#2399`, `#2442`, `#2275`, `#2052`, `#2055`, `#2240`, `#2084`, `#2077`, `#2069`, `#2008`, `#2147`.
- **AMD:** based on the NVIDIA release; `fsr_fg_version`, Anti-Lag 2, coherent views (`#1119`), the compiler crash guard (`#208`), the RX 9000 fix (`#1723`), `REBAR_EVEN_PACING` and `REBAR_CORES=ccd` all stay.
- **Linux:**
  - a single return block per function under Wine, for older Protons' vkd3d (`#100`, `#993`, `#1637`);
  - Proton selection (GE-Proton 11-16+, `#2583`);
  - `.sh` files keep their execute bit;
  - Steam Deck and APU work, with small-copy inlining opt-in (`REBAR_INLINE_SMALL_COPIES=1`).

</details>

<details>
<summary><b>v1.2.3-amd.2</b>: Windows AMD [Test] (2026-12-07). Cache: NONE</summary>

- `fsr_fg_version` in `options.ini` (for example `3.1`) pins the FSR frame generation version. The launchers dropped the environment variable.
- The frame generation pacing line works at 2x.

</details>

<details>
<summary><b>v1.2.3-amd.1</b>: Windows AMD, RX 9000 shader crash fix [Test] (2026-12-07). Cache: rebuild</summary>

- **RX 9000 compiler crash** (`amdxc64.dll+0x861b9f`, `#1707`, `#2141`, `#1877`): the optimiser no longer merges a uniform and a non-uniform heap index (`#1723`, by @snakeed). Same-kind values still merge.
- `REBAR_FSR_FG_VERSION`, and a `frame generation shown:` pacing line in `play.log` every 5 s.

</details>

<details>
<summary><b>v1.2.3-linux.1</b>: Linux, FSR 4 under Proton [Test] (2026-12-07). Cache: NONE (scripts only)</summary>

- On AMD, `run.sh` picks the newest Proton that can upgrade to FSR 4 (GE-Proton 11-16+, proton-cachyos) and sets `PROTON_FSR4_UPGRADE=1`. FSR upscaling is on by default.
- The glass prepass is kept on RADV. `setup.sh` fetches AMD's signed FidelityFX DLLs.

</details>

<details>
<summary><b>v1.2.3-amd</b>: Windows AMD [Test] (2026-12-07). Cache: partial rebuild</summary>

- Everything from v1.2.2 and v1.2.3 merged into the AMD build.
- **Dual-CCD Ryzen 9: less stutter** (`#1802`): all cores are used. Pinning gave about 58% more 50 ms frames (`REBAR_CORES=ccd` restores it).
- New `update-from-old-folder.cmd`.

</details>

<details>
<summary><b>v1.2.3</b>: 58 community fixes, Windows NVIDIA (2026-12-07). Cache: NONE from v1.2.2</summary>

- **New:**
  - Russian (`#355`);
  - map zoom with the mouse wheel (`REBAR_MAP_MOUSE=wheel`, `#1580`);
  - DualShock 4 light bar (`#1669`);
  - descriptor lock stripes (`#1064`);
  - the `tools/frame-report` script (`#1060`).
- **Fixes:**
  - launchers with non-English and `[bracketed]` folder names (`#1399`, `#1385`);
  - Alt+Enter remembered (`#1422`);
  - the cursor hidden in gamepad mode (`#1538`);
  - Wine borderless (`#1650`);
  - F9 1% lows (`#1903`);
  - XMA state (`#722`).
- **Input:** melee next to jump (`#990`), DualSense reliability (`#1651`), input scripts (`#991`, `#748`), focus key docs (`#458`), SDL3 note (`#1704`).
- **Stability:** async use-after-free (`#1742`), descriptor slot race (`#1735`), stale heap caches (`#1836`), contention spikes (`#1419`), object bookkeeping (`#1765`), shared shader conversion (`#687`), pipeline history recovery (`#1313`), `#1481`.
- **Settings:** `REBAR_UPSCALER=0` (`#1656`), `REBAR_UPSCALER_SCALE` names (`#686`), trimmed values (`#981`, `#1270`, `#1271`), `REBAR_LEAVE_OUT` `0x` hashes (`#1522`), source-build shader folder (`#1897`), unusable replacements warned (`#1426`), `nv-profile` error -137 explained (`#695`).
- **Polish** updated (`#1673`). **Diagnostics:** `#631`, `#1405`, `#1321`, `#1639`, `#1440`, `#964`, `#965`, `#972`, `#1582`, `#1493`, `#1783`. Docs: `#502`, `#411`, `#494`, `#702`, `#793`, `#1397`, `#1668`, `#958`, `#789`, `#1886`, `#1972`.

</details>

<details>
<summary><b>v1.2.2</b>: square shadows fix for NVIDIA (2026-12-07). Cache: one-time rebuild of about 15,000-17,000 pipelines</summary>

- **Blocky or square shadows and dark patches after a restart** (`#1858`): the driver numbered static samplers in the order threads met them, so cached pipelines could read the wrong sampler. The game's 25 samplers are now given in one fixed order at every start (`#1554`, `#1607`).

</details>

<details>
<summary><b>v1.2.1</b>: compile speedup and reflection squares fix (2026-12-07). Cache: partial</summary>

- **40% faster shader translation** (`#1769`), with bit-exact DXIL. This fixes most of v1.2.0's 3x translation regression, which was bisected to `#1347`.
- **Reflection squares and upscaler camera jitter** fixed on NVIDIA wave32 (`#1691`).
- **Stutter:**
  - no multi-second `quad_mask` inline-compile freezes (`#1640`);
  - DirectStorage head-of-line fix and a RAM-aware worker cap (`#1549`);
  - audio and mip speedups (`#1585`, `#1436`);
  - GPU hot paths (`#1576`, `#1587`, `#1683`, `#1679`, `#1541`, `#1447`);
  - `REBAR_WAIT_SPIN_US` (`#1629`).
- DualSense per-trigger (`#1617`); `REBAR_HOST_NAME` before `winmm.dll` (`#1751`); diagnostics (`#1560`, `#1613`, `#1615`, `#774`).

</details>

<details>
<summary><b>v1.2.0</b>: shader batch release, NVIDIA, Linux and AMD (2026-12-06). Cache: FULL</summary>

- **Shader translation fixes:**
  - integer image loads (`#471`, `#138`);
  - a descriptor joined after a per-lane skip goes wave-wide in one-wave groups (`#1347`);
  - integer buffer atomics;
  - `R32_UINT` shadow classifier tables;
  - RT traced only through real acceleration structures, which fixes the RDNA 2 world entry;
  - `SKIP_PROCEDURAL_PRIMITIVES`;
  - lane pairs on 32-lane hosts;
  - water tile slots;
  - permlane typing.
- **Faster compilation**, with bit-exact output (`#1092`, `#1140`, and `v_perm_b32` / `v_movrels_b32` lowering).
- **Also:**
  - F9 panel options (`#1011`);
  - F10 settings export and import (`#1563`);
  - DualSense adaptive triggers (`#840`, `#1525`, `#1380`);
  - the swap chain rebuilt with its window (`#1329`);
  - queue suspend and resume (`#1492`);
  - `REBAR_TEXTURE_AT_CACHE` (`#1279`) and `REBAR_COPY_MEMO` (`#1291`);
  - trimmed options;
  - puzzle and flight keys (`#1458`).

</details>

<details>
<summary><b>v1.1.12</b>, <b>v1.1.12-amd</b>, <b>v1.1.12-amd.2</b> (2026-12-06). Cache: NONE (NVIDIA), FULL once (AMD)</summary>

- **NVIDIA 616/617 blocky shadows and character corruption** (`#1265`): the full `-O3` shadow replacement on RTX 20/30/40, and an `-Od` sidecar on RTX 50 (`REBAR_NVIDIA_SHADOW_REPLACE`).
- **HDR with a custom resolution** (`#1146`); opt-in FSR exposure (`#1206`).
- **MFG hardening:**
  - the Ada unlock race;
  - NVIDIA App OTA DLSS-G `.bin` modules;
  - native 5x/6x on Blackwell;
  - Streamline step-down fallback;
  - manual `winmm.dll` proxies (`#33`, `#1298`, `#1276`, `#1294`).
- **Input:** Controls profiles (Modern PC, Classic PC, Custom) with horn, radio, headlights, walk, LMB melee and ADS sensitivity (`#1207`); F10 Input mode (Auto, KBM, Gamepad); cursor centre-lock (`#1084`); non-UTF-8 `controls.ini` (`#1018`); wider panels (`#1231`); DPI check (`#1218`).
- **VRAM and RAM:**
  - `#1256`, `#1240`, `#1162`;
  - the stream budget lowered automatically under 10 GiB (`#1122`);
  - dual-CCD Ryzen placement (`#1223`);
  - hot-path speedups (`#1202`, `#1200`, `#1188`, `#1041`).
- **AMD:**
  - the RDNA 2 world-entry crash (`#1042`);
  - descriptors after a per-lane skip (`#1118`);
  - integer atomics (`#1006`);
  - UINT classifier views (`#1198`, `#1033`);
  - integer image loads (`#471`);
  - the staircase shadow fix (`#391`);
  - water tile slots (`#817`).
- **amd.2:**
  - the compiler-crash watchdog stays armed;
  - the guard catches only `amdxc64.dll`;
  - one crash is a strike, not a ban;
  - at most 4 crashes a run;
  - 120 and 240 fps caps work from F10;
  - `REBAR_VIEW_HEAP=uncapped` fixed;
  - coherent views on AMD only.

</details>

<details>
<summary><b>v1.1.11 and earlier</b></summary>

- **v1.1.11** (Windows NVIDIA and Linux/Proton, Cache: NONE from v1.1.7-v1.1.10): **hot drawn-pipeline residency** (`drawn-pipelines.txt`). Only the graphics pipelines that draws use are recorded and kept resident from the second launch. It has a 4 GiB commit-headroom guard, the `REBAR_PRELOAD=1` skip, and `REBAR_KEEP_DRAWN_PIPELINES=0` to turn it off.
- **v1.1.11-amd** [Test]: everything in v1.1.9 to v1.1.11, plus:
  - pixel-shader `WaveReadLaneFirst` heap-index scalarization (`#906`, `REBAR_HEAP_FIRST_LANE=1`);
  - `amdxc64.dll` compiler-crash survival (`#669`, `REBAR_COMPILER_GUARD=1`);
  - opt-in Anti-Lag 2 (`#671`);
  - the `REBAR_NO_LIVE_QUADS` gate (`#1039`).
- **v1.1.10** (Cache: NONE):
  - the direct 1:1 mouse camera on by default;
  - the Series S 4K UI cap (`#1071`) and sub-4K presets (`#1024`);
  - a game TAA bypass, since reverted (`#518`);
  - the Series S 7 to 6 fallback (`#444`);
  - the built-in RTX 40/50 MFG Unlocker (`#640`);
  - the F10 pacing switch (`#503`);
  - warmed pipeline residency (`#915`);
  - bounded DXC builds (`#531`);
  - 14 CPU, memory and stability fixes.
- **v1.1.9** (Cache: NONE): **+12% median FPS** and -20% p95 on an RTX 3070 Ti (`#926`, `#899`, `#820`, `#811`, `#827`, `#868`, `#866`). Also the RTX 5090 world-entry crash (`#819`), VRAM relief (`#887`, `#641`), stale DLSS history (`#590`) and `REBAR_REFLEX_SLEEP=0`.
- **v1.1.8** (Cache: NONE): host RAM leak (`#795`, `#826`), 5-second stutters (`#464`, `#497`), audio crackle (`#515`, `#860`), hybrid-GPU laptops (`#852`), DualSense R2 (`#875`), 240 Hz+ DSC (`#804`), native `5120x1440` (`#508`), the F10 performance preset (`#824`), Linux `#755`/`#738`/`#720`/`#498`, and AMD live quads (`#353`/`#430`).
- **v1.1.7:**
  - driver-scoped PSO blobs (`#376`);
  - the NVIDIA 616.x `ptxas` OOM fix (`#249`/`#452`);
  - RAM-aware pipeline workers;
  - `REBAR_PIPELINE_CACHE_DIR` (`#512`);
  - the MFG Unlocker's automatic Streamline backend (`#492`/`#438`/`#473`);
  - `memory:` diagnostics (`#468`);
  - the Agility SDK loader (`#139`);
  - crash switches (`#140`);
  - full mouse buttons.
- **v1.1.3 to v1.1.6:**
  - BRDF/LUT (`#335`) and d16 views (`#240`);
  - dual-heap shaders (`#227`);
  - vehicle auto-centre (`#153`);
  - the ultrawide HUD (`#296`);
  - AMD loop registers (`#247`);
  - perf (`#320`/`#301`/`#306`);
  - skip intro and Bink (`#309`);
  - the frame-82 audio fix (`#211`);
  - BC7;
  - native `3440x1440`;
  - the tabbed F10 menu with its Controls editor.
- **v1.0.6 to v1.1.2:**
  - FULL zips;
  - the FG UI/HUD exclusion;
  - MVFG, Streamline FG and DittoSR;
  - the direct mouse camera;
  - first person (`F7`);
  - wave64 stall-guard retry;
  - Wine fixes;
  - phone-call Opus/XMA2 audio;
  - custom resolutions;
  - the water mosaic fix;
  - pillarbox;
  - 9 languages.

</details>

<a name="building-from-source"></a>
<p align="center"><img src="docs/images/readme/banner-building.png" alt="Building from Source" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

Requirements: Windows 10/11 x64, Rust (`stable`), Visual Studio 2022 C++ Build Tools, and Windows 10/11 SDK (`dxc.exe`).

```powershell
$env:RUSTUP_TOOLCHAIN = 'stable'
cargo test --workspace
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build\build.ps1
```

`scripts\build\build.ps1` makes `builds\rebar-<version>-release\rebar.exe`: the same single file as a release, with the launcher and the shaders packed in. Double-click it and the launcher fetches the runtimes as it does for a release.

### Running a source build in place

`cargo build --release -p rebar` makes `target\release\rebar.exe` (with the launcher packed in) and compiles the replacement shaders into `target\shader-replace\`, which `target\release\rebar.exe` finds on its own. The other runtime files are redistributable SDK files that are not in this repository. The launcher fetches them (**Build & Tools > Runtimes > Fetch missing**, for the build picked on Play). To give them to `target\release\rebar.exe` by hand instead:

| Runtime piece | Where `rebar.exe` looks | For `target\release\rebar.exe` |
|---|---|---|
| Replacement shaders | `REBAR_SHADER_REPLACE`, else `shader-replace\` beside `rebar.exe`, else the build tree's `target\shader-replace` | Nothing to do: `target\release\rebar.exe` finds `target\shader-replace` on its own (#1897). With a custom `CARGO_TARGET_DIR`, set `REBAR_SHADER_REPLACE` to that folder's `shader-replace`. Do not point it at `shaders\replace\`: those are the HLSL sources, and every file there is refused. |
| Agility SDK (D3D12 runtime) | `D3D12\D3D12Core.dll` beside `rebar.exe` | Let the launcher fetch it (it goes to `target\release\D3D12\`), or take `D3D12Core.dll` and `d3d12SDKLayers.dll` from `build\native\bin\x64\` of the NuGet package [`Microsoft.Direct3D.D3D12` 1.620.2](https://www.nuget.org/packages/Microsoft.Direct3D.D3D12/1.620.2) (the version `apps/rebar/src/agility.rs` asks for). Without it, rebar runs on Windows' own D3D12 runtime, logs `D3D12 runtime: asking Windows for SDK version ... (no D3D12\D3D12Core.dll beside rebar.exe)`, and byte-offset buffer views are off. |
| DLSS | `REBAR_DLSS_PATH`, else `dlss\` beside `rebar.exe` | Let the launcher fetch it, or put a folder with `nvngx_dlss.dll` at `target\release\dlss\`, or set `REBAR_DLSS_PATH` to it. |
| FSR | `REBAR_FSR_PATH`, else `fsr\` beside `rebar.exe` | Let the launcher fetch it, or put the FSR folder at `target\release\fsr\`, or set `REBAR_FSR_PATH` to it. With none of these, FSR is unavailable. |
| SDL3 (pads, optional) | `REBAR_SDL_PATH`'s folder, else `SDL3.dll` beside `rebar.exe` | Not fetched by the launcher. If you want it (Switch Pro, 8BitDo and generic pads), take `SDL3.dll` from an official SDL 3.4.x or newer Windows x64 release, as in [controls-and-input.md §3](docs/controls-and-input.md#3-other-controllers-via-sdl3-switch-pro-8bitdo-generic-bluetoothusb-pads). Put it in `target\release\`, or set `REBAR_SDL_PATH` to its folder. A DualSense read through SDL gets no adaptive triggers or light bar effects. Without it, rebar's own backend reads XInput pads and DualSense / DualShock 4 pads over HID. By default it reads the PlayStation pads only while no XInput pad is connected. `REBAR_DUALSENSE=1` reads both kinds, and `REBAR_DUALSENSE=0` reads no PlayStation pad. |

`rebar.exe` links the Visual C++ runtime dynamically (it imports `MSVCP140.dll` and `VCRUNTIME140.dll`). On a PC without the [Visual C++ 2015-2022 x64 Redistributable](https://aka.ms/vs/17/release/vc_redist.x64.exe), it will not start, so install that first.

With no DLSS or FSR folder, nothing answers the title's upscaler and its own path runs; on NVIDIA with Series S that path can leave the 3D scene black (#81). Give rebar the `dlss\` folder (or `REBAR_UPSCALER=dlss` with `REBAR_DLSS_PATH`) before reporting a black picture from a source build.

A launch from the repository root, in PowerShell:

```powershell
$env:REBAR_DLSS_PATH = 'C:\path\to\dlss'      # folder with nvngx_dlss.dll
$env:REBAR_UPSCALER  = 'dlss'
& .\target\release\rebar.exe run "C:\path\to\game_scarlett_master.exe" --execute --console series-s
```

See **[CONTRIBUTING.md](CONTRIBUTING.md)** for PR rules, CI checks, and how to join our triage/reviewer team.

<a name="credits-contributors--license"></a>
<p align="center"><img src="docs/images/readme/banner-credits.png" alt="Credits, Contributors & License" width="100%"></p>
<p align="center"><img src="docs/images/readme/accent-flow.gif" alt="" width="100%"></p>

### Foundations
People whose work Rebar builds on (no other project names — contributor names only):

- **Marvisak** and contributors — original Xbox Series compatibility layer (`GPL-3.0-or-later`).
- **ivall** and contributors — behavioral reference for title fixes (`GPL-2.0-only`).
- DualSense HID, button prompts, `nv-profile`, HDR10, exposure, AMD `amdxc64` paths, phone audio, direct mouse camera, MnK / map / menu hooks, and post-processing strips (`depth_of_field`, `vignette`, `aim_vignette`, `dark_edges`) — **ZiZc3** and contributors (`GPL-3.0-or-later`).
- **outcome** — ultrawide and any-resolution HUD support (built into the engine).
- **dashdogy** — MFG Unlocker (fetched on demand by the launcher / `scripts/get`).
- **SpaYco** and contributors — async geometry / depth-only / shadow / quad-mask PSO compilation, Series S TAAU fallback, NVIDIA shader-heap profile setup.
- **RicerBoy**, **Androtim**, **CaullenOmdahl** — filled-levels, descriptor remake / host-or-pending fixes, write-watch striping, cold_skip, and frame spin-sleep paths.
- **gamingwithhomie** and upstream engine maintainers — the continuous engine line Rebar tracks.
- **SKUZA** (`@skuza-oss`) and performance-line contributors — submission, descriptors, frame-generation pacing, audio, and related engine speed work merged into Rebar.

### Community Contributors & Maintainers
Huge thanks to everyone whose PRs, debugging, DRED/RGD captures, and hardware testing made this possible:
- **Core Reviewers, GPU, Shaders, Memory & Stability:** `@vanya890`, `@ZerefDragnee1l`, `@Kal0s-design`, `@weidana678-star`, `@snakeed`, `@erdtreefaithful`, `@yyc160`, `@kadiratesdev`, `@ambrosia-works`, `@Lakanya`, `@smacket-dev`, `@prikhi`, `@SteamEngineAmur`, `@ExzoTikStyle`, `@unluckiestly`, `@mikakod`, `@az1111mb`, `@HolyRoses`, `@DriifterSelf`, `@Logan1h`, `@iws322112`, `@rtho782`, `@kirksw`, `@talfour`, `@Sans0001010`, `@owsware`, `@Bud-Open`, **Mitto** (`drawn-pipelines.txt` hot-PSO residency design).
- **AMD RDNA Debugging & Live-Quads Breakthrough:** `@Dyll-Dot`, `@Skilletz-ttv`, `@Spo7ty`, `@Bov3rs`, `@Zelbrad`.
- **Linux / SteamOS / Proton:** `@cadae`, `@r32601366`.
- **Controls, Input, Ultrawide, UI & Localisation:** `@greedtv92`, `@IndianStalker`, `@Kassadd`, `@860776819`, `@Logard0`, `@Lynat1k`, `@Wraithstalker90`, `@H-Bole`, `@Magn-coder`, `@SheppardX`, `@Omnicrash`, `@compl3xity1337`, `@SixEyedVixen`, `@megumiss`, `@outcome`.
- **Performance line, frame generation, audio & visual fixes:** `@SKUZA`, `@skuza-oss`, `@SpaYco`, `@Jaerin`, `@Heyguys34`, `@NAJEMWEHBE`, `@Pharex38`, `@Ioneelll`, `@thesedperson`, `@endcerro`, `@ancodctrl`, `@ghosted111`, `@41437y`, `@zaafonin`, `@dliedke`, `@iPixzl`, `@hasmangreg`, `@ivorycrayon`, `@sov87`, `@maxdoorman`, `@maraciuca`, `@ProcyonVan`, `@cafeoh`, `@brunofgmag`, **Dal Cerro Enzo**, `@Troy`.
- **Intel Arc & channel testing:** `@MaxiMaster3557`, `@vini`, `@HuchenBeluga`, `@davywavyy`, `@rehneh`.
- **Weather fix & related:** `@lowbit`, **TaPiOn-**, `@idarius`, `@boludoz`, `@FIocker`.
- **Fluxer Community Moderators:** **Xinsys** (`Xinsys#6772`) and **NotPecunia** (`9soqko#7988`).

### All contributors (git history + credited handles)
Every author on the upstream and performance-line histories Rebar carries, plus names credited in release notes (scrubbed names omitted):

`@00jackwild00`, `@0nezer0`, `@41437y`, `@860776819`, **ABDULKADİR ATEŞ**, `@Abhishek`, `@Aiden`,
`@al-elessar`, **Alejandro Vega**, `@Allerek`, `@Altroo`, `@amazedturnip`, `@ambrosia-works`, `@ancodctrl`,
`@Andper`, `@Androtim`, **Andy Casafranca**, `@Anon0ne`, **Antoan Peychev**, `@AntoanBG3`, `@aptenstudio`,
`@Arno`, `@arthurbcanfild`, `@Arutemu2099`, `@Assaf112`, **Atef Moazzen**, `@Avttok`, `@az1111mb`, `@Baichuan`,
`@bangforyourbuck-sudo`, `@bar`, `@BeegSchmooze`, **Berkay Muvaffak**, `@biega-dev`, `@boludoz`, `@Bov3rs`,
`@Brandon`, `@BrandonCasa`, `@BronkOnGithub`, **Bruno Maeda**, **Bruno Magalhães**, `@brunofgmag`,
`@brutalizer69`, **Bryan Valverde**, `@Bud-Open`, `@byburak3525`, `@c4k3ss`, `@cadae`, `@cafeoh`,
`@Callimann8`, **Carl Llewellyn**, `@CaullenOmdahl`, `@chrisohearn`, **Christopher Helmbold**,
**Christopher Pearce**, `@cjt42554-crypto`, `@cloph-dsp`, `@compl3xity1337`, **Daan Riegman**,
**Dal Cerro Enzo**, `@DanteP`, `@dashdogy`, `@davywavyy`, `@deebsy`, **Diego Spoleto Couto**, `@dliedke`,
**Dr.Jumbled**, `@DriifterSelf`, `@dtoasted`, `@Dyll-Dot`, `@eaglescoutmaster`, `@egemego`, `@EmberReD`,
`@endcerro`, `@erdtreefaithful`, `@ExzoTikStyle`, `@eyyun`, `@feng`, `@FIocker`, `@gamingwithhomie`, `@gaoxin`,
`@Gauss999`, `@geektechniquestudios`, `@George`, `@ghosted111`, `@GreatJack12`, `@greedtv92`, `@gsucristo`,
`@gunvalk`, `@H-Bole`, `@hasmangreg`, `@hederbrian`, `@Helkio`, `@Heyguys34`, `@hlriffel`, `@HolyRoses`,
`@HuchenBeluga`, `@idarius`, `@Imontlaji`, `@IndianStalker`, `@Ioneelll`, `@iPixzl`, `@ivall`, `@ivorycrayon`,
`@Iván`, `@iws322112`, `@Jaerin`, **James Forrester**, `@java1202`, **Jean-François Morin**, **Jeff Mitchell**,
**Jesse Casco**, `@jfm1894`, **Jonathan Sigg**, `@jonathansigg`, `@Jordan`, **Jordan S**,
**Jose Vizuete Gonzalez**, **Josh Davey**, `@jstBRA`, **Juliano Laranjeira**, `@Jumbled`, **JW.H.**,
**Kaan Koç**, **Kadir Ates**, `@kadiratesdev`, `@Kal0s-design`, `@Kassadd`, `@KelboLive`, **Kevin Rojo**,
`@Kicsizee`, **Kirk Sweeney**, `@kirksw`, `@Kisanae`, `@ktaylor9200`, `@Lakanya`, `@larpcity-admin`,
`@LarperLarpLarpson`, `@larping-clanker`, `@Lee-cher`, `@Lesloo`, `@liam-mcelhaney122`, `@liandraraiane`,
`@Logan`, `@Logan1h`, `@Logard0`, `@lowbit`, `@LuCz`, `@Lynat1k`, `@lysergia25`, `@Magn-coder`, `@Maia`,
`@maraciuca`, `@MariaHomeless`, `@Marvisak`, `@Mathi5`, `@maxdoorman`, `@MaxiMaster3557`, `@megumiss`,
**Mert Bak**, `@mihalij`, `@mikakod`, `@Mike`, `@Mitto`, `@modeape`, `@Molier`, `@monsterlag`, `@MoonYueya`,
`@morphberry`, `@mynzjerko`, `@NAJEMWEHBE`, `@nathan`, `@Neptune`, `@nianqinduoshou`, `@Nicolas`,
**Nicolas Ferreira**, `@niiniiniintje`, `@Noologos`, `@notaxeltv`, `@NotPecunia`, `@nuntax`, `@nvdw1`,
**Oliwier Kulczycki**, `@Omnicrash`, `@Ortomanic`, `@outcome`, `@owsware`, **Oztürk Yunus**, `@P2xe1`,
`@Pablo`, **Pavan Rikhi**, **Pedro Castro**, `@PeppaWutz`, `@Pharex38`, `@Pooldead`, `@Pop993`, `@prikhi`,
`@PrincessStellar`, `@ProcyonVan`, `@qenjuquany`, `@r32601366`, `@ramenbellic`, `@RedactedMule`, `@Reece`,
`@rehneh`, `@Renega91`, `@RiceDee`, `@RicerBoy`, **Robbie Groenewoudt**, **Rodri Mora**, **Roget Benjamin**,
`@rtho782`, `@ruoye`, `@RussianSanta12`, `@s3lverd`, `@sagita88123`, **Samim D.**, **Samuel Henrique**,
**Sanjeev Kumar**, `@Sans0001010`, **Saurabh Bhoir**, `@scratchyone`, **Sergey Shipkov**, `@sh3nw4ld`,
`@SheppardX`, `@SixEyedVixen`, `@skid`, `@Skid-ster`, `@Skilletz-ttv`, `@SKUZA`, `@skuza-oss`, `@smacket`,
`@smacket-dev`, **SnakeD (G. Corrêa)**, `@snakeed`, `@SophieTheDoe`, `@sov87`, `@SpaYco`, `@Spo7ty`, `@Ssionn`,
`@SteamEngineAmur`, `@sulcov`, `@susu`, **Székely Dániel**, `@talfour`, **TaPiOn-**, **Tevan Carrell**,
`@thesedperson`, **Thiago Diogo**, `@timorjay`, `@Troy`, `@turnip`, `@UlisesVoxer`, `@unluckiestly`,
`@ustayemre`, `@vanya890`, `@Vezlin1`, `@viceframe`, `@VicO`, `@vini`, **Vishnu S**, `@volkra`, `@vsf16`,
`@weidana678-star`, `@Wraithstalker90`, `@Xinsys`, `@xinxin`, `@XueRuoMi`, **Yahia Kemari**, `@yaro`,
`@Yoshi-233`, `@YoshiNb`, **Youness El Alami**, `@Yve`, `@yyc160`, `@zaafonin`, `@zackorenberg`, `@Zelbrad`,
`@Zeref`, `@ZerefDragnee1l`, `@ZiZc3`, `@ZOT`.

Licensed under **GPL-3.0-or-later**. See [LICENSE](LICENSE).
