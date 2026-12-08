<p align="center"><img src="docs/images/readme/hero.jpg" alt="Rebar" width="100%"></p>

<div align="center">

[![CI](https://github.com/UncleTyrone/Rebar/actions/workflows/ci.yml/badge.svg)](https://github.com/UncleTyrone/Rebar/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/UncleTyrone/Rebar?label=latest%20stable)](https://github.com/UncleTyrone/Rebar/releases/latest)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg)](LICENSE)

</div>

**Rebar** is a modified version of [VIctory](https://github.com/Marvisak/VIctory), a
compatibility layer that runs an Xbox Series title natively on Windows from
files the user supplies. Rebar is its own project: it is not CNF's original `rebar` ("CNF-Rebar", the base it started from, see [Credits](#credits-contributors--license)) and not one of the other forks (`larp-amd`, `VIda-LARP`, `larp-amd-linux`, Darner, ...). A current Rebar build shows `Rebar vX.Y.Z` after the game's title in the window's title bar (Rebar releases before v1.2.4 showed `rebar NN fps` with no version; a build you compile yourself shows `Rebar dev`) and writes a `Rebar ... rebar build vX.Y.Z` line to its log at start. The program and its files keep their names: `rebar.exe`, the `Rebar` data folder (`C:\Rebar` by default), `settings.ini` and every `REBAR_*` variable.

**This repository contains no game files, code or assets.** You need your own
copy of the game. It is not affiliated with or endorsed by the game's
developer or publisher.

> **Questions, Saves & Setup Help:** Use **[GitHub Discussions (Q&A)](https://github.com/UncleTyrone/Rebar/discussions)** or join **[Fluxer](https://fluxer.gg/AIsq2bg7)** (keep **GitHub Issues** for bug reports with `zip-logs`).
>
> **Want to Help Review or Contribute?** Read **[CONTRIBUTING.md](CONTRIBUTING.md)** and check the **[Maintainer & Triage Call (#909)](https://github.com/UncleTyrone/Rebar/discussions/909)**.
>
> **Radicle P2P Mirror (backup if GitHub is unavailable):** **`rad:z2nvNqdyYH5xcH1zYiBKDdUS7C2cn`** — browse on **[app.radicle.xyz](https://app.radicle.xyz/nodes/iris.radicle.xyz/rad:z2nvNqdyYH5xcH1zYiBKDdUS7C2cn)** or clone directly via `rad clone rad:z2nvNqdyYH5xcH1zYiBKDdUS7C2cn` / `git clone https://iris.radicle.xyz/z2nvNqdyYH5xcH1zYiBKDdUS7C2cn.git`.

<a name="releases"></a><a name="one-file-rebarexe"></a>
<p align="center"><img src="docs/images/readme/banner-release.png" alt="Releases: One File" width="100%"></p>

A Rebar release is **one file: `rebar.exe`**. There is no zip, no `.cmd` launcher, and no `bin\`, `dlss\`, `fsr\`, `D3D12\` or `shader-replace\` folder to unpack. Put `rebar.exe` in any folder you like and double-click it: the launcher opens, and it gets everything else the game needs.

| What | Where |
|---|---|
| **In the release** | `rebar.exe`, nothing else. |
| **Packed inside `rebar.exe`** | The launcher, the compiled replacement shaders, the reference launch profiles and switch catalog (the launcher's profiles and Game Settings come from them), and the runtime download scripts. |
| **Unpacked at first start** | The launcher into `%LOCALAPPDATA%\rebar\launcher`, the shaders into `%LOCALAPPDATA%\rebar\shader-replace\`. Nothing is written beside `rebar.exe` for this. |
| **Downloaded by the launcher** | Only when you agree, each from its vendor, and verified before use: the **D3D12 Agility SDK** (into `D3D12\` beside `rebar.exe`), **NVIDIA DLSS and Streamline** (`%LOCALAPPDATA%\rebar\dlss`), **AMD FSR** (`%LOCALAPPDATA%\rebar\fsr`) and the **MFG Unlocker** (`%LOCALAPPDATA%\rebar\mfg`). The launcher asks at start for what your settings need; **Build & Tools > Runtimes > Fetch missing** gets the rest at any time. |
| **Your data** | `C:\Rebar` by default (**Settings > Folders** moves it): `data\` (saves and `settings.ini`, under `data\7952987A\`), `cache\`, `options.ini`, `controls.ini`, and the launcher's own `rebar-launcher-settings.json`. |
| **Updating** | Download the new `rebar.exe` and replace the old one. Saves, settings, the shader cache and the downloaded runtimes stay where they are. |

`rebar.exe` needs the [Visual C++ 2015-2022 x64 Redistributable](https://aka.ms/vs/17/release/vc_redist.x64.exe), which most PCs already have; install it if `rebar.exe` does not start.

<a name="the-launcher"></a>
<p align="center"><img src="docs/images/readme/banner-launcher.png" alt="The Launcher" width="100%"></p>

The launcher has an option for **everything**: launching, configuration, runtimes, the NVIDIA shader heap, game-file checks, logs and save backups. There is no command line to type and no file to edit. It opens with a short dusk intro (click or press any key to skip it, or untick **Startup intro** to stop it).

<p align="center">
  <img src="docs/images/readme/launcher-play.png" alt="The launcher: Play" width="49%">
  <img src="docs/images/readme/launcher-game-settings.png" alt="The launcher: Game Settings" width="49%">
</p>

| Page | What it does |
|---|---|
| **Play** | Pick the build and your game folder, the console (**Series X**, or **Series S** for 8-12 GB of VRAM) and the profile. **Block (admin)** contains the build (network blocked in and out). Logging, which saves to keep, the FPS overlay, **Preload pipelines**, and **Launch**, **Stop** and **Restart**. While the game runs, the run card shows its run time, memory, free RAM and FPS. **Export .cmd / .ps1** writes a launch script of your settings, if you want one. |
| **Game Settings** | Every `REBAR_*` switch as a named setting with plain choices and a line saying what it does, in categories: Display, Upscaling, Frame gen, Picture, Controls, DualSense, Startup, Shaders, Performance, Fixes, Debug and Other. The first choice names what your profile recommends; **Use recommended** sets it all for this PC. **Shader heap** sets the NVIDIA driver's shader heap (Windows asks for administrator rights). |
| **Hash Check** | Compares the files in your game folder against the known-good list. Read only. |
| **Build & Tools** | The selected build and its **Runtimes** (what is found, **Fetch missing**), compiling `rebar.exe` from a source folder, preloading pipelines, and running `rebar.exe` commands. |
| **Logs** | Past runs on this PC, each run's log, and **Bug zip**: a redacted archive to attach to a bug report. |
| **Settings** | Folders, safety options, the raw switch list, save backups (taken before each launch; **Restore selected**), and **Import settings.txt**. |

The launcher also tells you, before a launch, what is missing and what it costs (for example: frame generation will not work until Streamline is downloaded), and recommends the settings that suit your card. `rebar.exe <command>` (`run`, `zip-logs`, `nv-profile`, ...) still works from a terminal for anyone who wants it: see the [CLI reference](docs/environment-variables.md).

<a name="documentation-hub"></a>
<p align="center"><img src="docs/images/readme/banner-docs.png" alt="Documentation Hub" width="100%"></p>

| Guide | What It Covers |
|---|---|
| **[Releases: One File](#releases)** | What a release contains (`rebar.exe` alone), what the launcher downloads and where, where your data lives, updating |
| **[Setup, Quick Start & Save Migration](docs/setup-and-quickstart.md)** | Required `Rebar\` folder structure, `nv-profile`, VRAM presets (`series-s` vs `series-x`), laptop iGPU fix, save transfers, AmericasLauncher, [MFG Unlocker + Streamline](docs/setup-and-quickstart.md#6-mfg-unlocker-and-streamline-dlss-frame-generation) |
| **[Troubleshooting, Exit Codes & Crash Offsets](docs/troubleshooting-and-crashes.md)** | Instant fixes for `-2005270523`, `-1073741819` (AMD), `-1073740791` (`WaterTarget`), `-2147483645` (`+0x3e42541`, `+0x247af2d`, etc.) |
| **[Controls, Mouse & Keyboard, DualSense & Mods](docs/controls-and-input.md)** | Raw Input mouse capture, default PC action-game keys, custom [`controls.example.ini`](docs/controls.example.ini), native DualSense USB/BT, `mods\` loader |
| **[Community FAQ (Q&A)](docs/faq.md)** | Why RAM/FPS is better (UMA), Ray Tracing & resolution defaults, 5–10 min 8 GB crash fix, Profile Inspector `victory.exe` mistake, building from source |
| **[CLI & Environment Variables Reference](docs/environment-variables.md)** | Every `rebar.exe` command and `REBAR_*` environment switch |

The guides under `docs\` are shared with the upstream project and describe its zipped packages (a `Rebar\` folder with `configure.cmd`, `series-s.cmd`, `series-x.cmd` and `bin\`). With Rebar, the launcher does those steps for you; read the guides for what the switches, controls and crash codes mean.

<a name="original-stock-source-vs-enhanced-fork"></a><a name="original-stock-source-cnf-vs-rebar"></a>
<p align="center"><img src="docs/images/readme/banner-stock.png" alt="Original Stock Source (CNF) vs. Rebar" width="100%"></p>

Both the **untouched original `rebar` release (`1c2a608`)** and **Rebar** (our enhanced build, the one this README describes) are preserved in this repository:

| Version | Branch / Release | Direct Source ZIP |
|---|---|---|
| **Rebar (Recommended)** | [`main`](https://github.com/UncleTyrone/Rebar/tree/main) / [**Latest Release**](https://github.com/UncleTyrone/Rebar/releases/latest) | [Download Rebar Source (.zip)](https://github.com/UncleTyrone/Rebar/archive/refs/heads/main.zip) |
| **Original Stock `rebar` by CNF (`1c2a608`)** | [`stock-original`](https://github.com/UncleTyrone/Rebar/tree/stock-original) branch / `v1c2a608-stock-original` git tag (archive — not on the Releases page) | [Download Stock Source (.zip)](https://github.com/UncleTyrone/Rebar/archive/refs/tags/v1c2a608-stock-original.zip) |

<a name="5-step-quick-start"></a>
<p align="center"><img src="docs/images/readme/banner-quick-start.png" alt="5-Step Quick Start" width="100%"></p>

1. **Download `rebar.exe`** from [**Releases**](https://github.com/UncleTyrone/Rebar/releases/latest) and put it in any folder you like.
2. **Double-click `rebar.exe`.** The launcher opens.
3. **On Play, set your game folder** (**Browse...**: the unpacked folder with `game_scarlett_master.exe` and the `.rpf` files), and pick **Series X** (16 GB+ VRAM) or **Series S** (8-12 GB VRAM) and a profile.
4. **Say yes to what the launcher asks.** It offers to download the runtimes your settings need (D3D12 Agility SDK, DLSS and Streamline, FSR, MFG Unlocker), to set the NVIDIA shader heap for your card, and to use the settings recommended for your PC.
5. **Press Block (admin), then LAUNCH.** **Wait for the shader compilation counter at the top of the game window to reach 100%**: keyboard, mouse and controller input are held until compilation finishes. **Preload pipelines** on Play compiles them ahead of time.

**Laptops / CPUs with integrated graphics:** in **Windows Settings > System > Display > Graphics**, add `rebar.exe` (from the folder you put it in) and set it to **High Performance** (your dedicated GPU).

<a name="fast-self-diagnosis-most-common-issues"></a>
<p align="center"><img src="docs/images/readme/banner-diagnosis.png" alt="Fast Self-Diagnosis (Most Common Issues)" width="100%"></p>

*(Full details and register/offset tables in **[docs/troubleshooting-and-crashes.md](docs/troubleshooting-and-crashes.md)**.)*

| Symptom / Error | Cause & Fix |
|---|---|
| **`exit -2005270523`** (`0x887A0005` after loading screen) | **GPU Device Removed.** On NVIDIA, set **Game Settings > Shader heap** to the size the launcher recommends (2048 MB, or 1024 MB on 8–10 GB cards) and press **Apply**. On 8–12 GB cards, pick **Series S** on Play and set `stream_budget = 2500` in `options.ini` (in `C:\Rebar`). |
| **`exit -1073741819`** (`0xC0000005` on **AMD RX 9060 XT / 9070 / 9070 XT**) | If the fault is in **`amdxc64.dll`** during shader compilation, update your AMD driver and clear the shader cache (**Build & Tools > Open cache**, delete its contents) before relaunching. |
| **`exit -1073740791`** (`WaterTarget: no host copy`) | **Wrong GPU or out of VRAM.** Set `rebar.exe` to **High Performance** in Windows Graphics Settings (fixes laptops/iGPUs), pick **Series S** on Play, and set `stream_budget = 2000` in `options.ini` (in `C:\Rebar`). |
| **`exit -2147483645`** (`+0x3e42541` in `crashes.log` after title screen) | **Missing texture DB file.** Run **Hash Check**, or verify `<game_dir>\data\ttdb\graphics\ttdb_graphics.ttpf` (`34,411,776` bytes) exists — incomplete game dumps sometimes omit the `graphics\` subfolder. |
| **`exit -2147483645`** (`+0x247af2d` at `System Init`, Frame 0) | **Custom output resolution assert.** **Fixed in [v4+](https://github.com/UncleTyrone/Rebar/releases/latest)** (`2560x1440`, `1920x1080`, `1664x936`, `1280x720` now launch cleanly via legacy UI layout + 2 MiB-aligned UI pool sizing). If it still happens, set **Game Settings > Display > Resolution** to **Default**. |
| **`Error: no replacement shaders: none of these folders exists`** | The shaders packed into `rebar.exe` could not be unpacked into `%LOCALAPPDATA%\rebar\shader-replace\` (disk full, or the folder is not writable), or `REBAR_SHADER_REPLACE` points at a wrong folder. Free some space, and clear `REBAR_SHADER_REPLACE` in **Settings**' switch list. |
| **Keyboard / Mouse / Controller doesn't respond at startup** | Wait for the pipeline compilation bar at the top of the screen to finish! For DualSense/controllers, also **close Steam and DS4Windows** so they don't hijack the controller. |
| **Where is `controls.ini`? / How to transfer Darner saves?** | `controls.ini` is optional — copy [`docs/controls.example.ini`](docs/controls.example.ini) to `C:\Rebar\controls.ini` to customize keys. For saves, copy **both** `saves\` and `storage\` into `C:\Rebar\data\7952987A\` (**Settings > Open saves** opens it) ([guide](docs/setup-and-quickstart.md#4-migrating-game-saves-darner--victory--foxhound--rebar)). |
| **Missing voice audio on phone calls** | **Fixed in [`v2026.12.05-enhanced-v5`](https://github.com/UncleTyrone/Rebar/releases/latest) and later releases** — ported `DECODE_CONVERT_OPUS` + `CONVERT_PCM` sample-rate conversion (`xapu.dll`) and XMA2 overlap carry/resume (`acphal.dll`). Replace your `rebar.exe` with the latest release. |

<a name="reporting-bugs-rebar-zip-logs"></a>
<p align="center"><img src="docs/images/readme/banner-bugs.png" alt="Reporting Bugs (rebar zip-logs)" width="100%"></p>

If you hit an issue not covered above, make a log archive: **Logs > Bug zip** in the launcher (it is saved to your Desktop). From a terminal, `rebar.exe zip-logs` does the same. Before sharing, check file names and contents for personal information. The archive masks common Windows and Linux profile paths in text; screenshots are left out unless you tick them in.

Attach the zip along with your GPU, driver version, CPU, RAM, and the console you picked on Play (Series X or Series S) in **[GitHub Issues](https://github.com/UncleTyrone/Rebar/issues)** or our **[Fluxer Community Channel](https://fluxer.gg/AIsq2bg7)**.

<a name="whats-added-in-rebar-up-to-v1111--v1111-amd"></a>
<p align="center"><img src="docs/images/readme/banner-added.png" alt="What's Added in Rebar (Up to v1.1.11 / v1.1.11-amd)" width="100%"></p>

*Up to v1.1.11 / v1.1.11-amd.*

### Recent Release Highlights
- **v1.1.11 (Current Stable — Windows NVIDIA + Linux/Proton, Cache: NONE from `v1.1.7`–`v1.1.10`):**
  - **Hot Drawn-Pipeline Residency (`drawn-pipelines.txt`):** Records only the graphics pipelines actual draws use (zero hot-path lock contention, saved every 20 s and on exit) and keeps that hot subset resident from your 2nd launch onward — eliminating first-use driving hitches on 16–32 GB PCs without needing 64 GB RAM. Includes a built-in 4 GiB Windows commit-headroom OOM guard, `REBAR_PRELOAD=1` skip, and `REBAR_KEEP_DRAWN_PIPELINES=0` opt-out.
- **v1.1.11-amd (AMD Radeon [Pre-release Test]):**
  - Includes everything from `v1.1.9` + `v1.1.10` + `v1.1.11` (`#819` float null UAV, `drawn-pipelines.txt`, +12% FPS speedups, direct mouse camera, Series S 4K UI cap, auto TAA bypass with FSR, since reverted) **plus**:
  - **Pixel-shader `WaveReadLaneFirst` heap-index scalarization (#906, `REBAR_HEAP_FIRST_LANE=1` on Windows AMD):** targets remaining `0x887A0006` low-VA view-heap page faults on RDNA 2/3/4 (`#151`, `#636`, `#430`) without touching compute shaders.
  - **AMD `amdxc64.dll` compiler-crash survival (#669, `REBAR_COMPILER_GUARD=1`):** catches parallel compiler access violations (`#208`) on worker threads, records bad keys to `warm-bad.txt`, replaces the worker, and caps default AMD workers at 8.
  - **Opt-in AMD Radeon Anti-Lag 2 (#671, `F10 -> antilag2` or `REBAR_ANTILAG2=1`)** and **Windows-only `REBAR_NO_LIVE_QUADS` gate (#1039)** fixing `#1087` rainbow glass/glow on RDNA 4 under Linux/Proton.
- **v1.1.10 (Cache: NONE):**
  - **Direct 1:1 mouse camera ON by default** for KBM (`REBAR_MOUSE_CAMERA=stick` or `0`/`off` to restore right-stick emulation).
  - **Series S 4K UI overlay swapchain cap (#1071)**, **Series X shorthand sub-4K presets & virtual-HUD UI pool fix (#1024)**, **automatic game TAA bypass with DLSS/FSR/DittoSR (#518, `REBAR_KEEP_GAME_TAA=1` opt-out)** (since reverted: under DLSS/FSR/DittoSR the title runs its FidelityFX path instead of TAA2, so there is no second temporal pass to bypass; `taa` at `default` now keeps the title's own value and `REBAR_KEEP_GAME_TAA` is gone), **Series S mode 7→6 TAA2 fallback & auto-detected `dlss\`/`fsr\` folders (#444)**, **built-in RTX 40/50 MFG Unlocker `2x`–`6x` (#640)**, **F10 Streamline/rebar FG pacing switch (#503)**, **opt-in warmed graphics pipeline residency (#915, `REBAR_KEEP_GRAPHICS_PIPELINES=1`, 64 GB+ RAM)**, **bounded parallel DXC builds (#531)**, and 14 maintainer-merged CPU/memory/stability fixes (`#768`, `#778`, `#805`, `#809`, `#911`, `#914`, `#934`, `#939`, `#940`, `#1095`, `#1096`, `#1106`, `#1111`, `#1127`).
- **v1.1.9 (Cache: NONE):**
  - **Measured RTX 3070 Ti A/B speedup:** **+12% median FPS** (`20.9 → 23.4`), **-20% p95** (`60.3 → 48.0 ms`), **-21% p99** (`66.6 → 52.7 ms`), **-41% longest spike** (`714.5 → 420.6 ms`) via once-per-submission buffer uploads, AVX2 shadow diffing, lock-free `RangeSet`, and DirectStorage scratch reuse (`#926`, `#899`, `#820`, `#811`, `#827`, `#868`, `#866`).
  - **RTX 5090 / Blackwell world-entry crash fix (#819)** (typed null UAVs match float channel formats), **8–12 GB VRAM pressure relief (#887, #641 `REBAR_KEPT_MIPS_MB=512`)**, stale DLSS history reset (`#590`), and opt-in `REBAR_REFLEX_SLEEP=0` (`#871`, `#770`).
- **v1.1.8 (Cache: NONE):**
  - Progressive host RAM leak fixed (`#795`, `#826`), 5-second periodic stutters removed (`#464`, `#497`), audio stutter/crackle fixed (`#515`, `#860` `REBAR_AUDIO_LOCK=1`), hybrid-GPU laptop auto-selection (`#852`), DualSense R2 stuck-trigger fix (`#875`), 240Hz+ DSC borderless fix (`#804`), native `5120×1440` (`#508`), reversible F10 performance preset (`#824`), Linux/SteamOS/Proton `#755`/`#738`/`#720`/`#498`, and `v1.1.8-amd` live-quads breakthrough (`#353`/`#430`).
- **v1.1.7:** driver/adapter/PIX-scoped Windows PSO blobs (`#376`), NVIDIA 616.x 40–139 GB `ptxas` OOM leak fix (`#249`/`#452`), RAM-aware 9/12 pipeline workers (~8% faster cold compile) + blob-writer exit flush, configurable `REBAR_PIPELINE_CACHE_DIR` / `pipeline_cache_dir` (`#512`), MFG Unlocker auto-Streamline backend (`#492`/`#438`/`#473`), per-minute `memory:` diagnostics (`#468`), Agility SDK loader (`#139`), crash stack-dump/watchdog switches (`#140`), full mouse button mapping, and optional Defender cache exclusion `.bat`.
- **v1.1.3 – v1.1.6:** `#335` BRDF/LUT drop fix, `#240` d16 integer view fix, `#227` dual-heap (1M + 2M) replacement shaders across all channels, `#153` vehicle auto-center & handbrake, `#296` live ultrawide HUD placement/scale, `#247` AMD loop register reduction, `#320`/`#301`/`#306` cross-page shader/readback/hot-path perf, `#309` `REBAR_SKIP_INTRO`/`REBAR_SKIP_BINK`, `#211` frame-82 audio lock fix, BC7 texture decode fix, native `3440×1440`, tabbed `F10` menu + live Controls editor, black ground tiles & save safety fixes.
- **v1.0.6 – v1.1.2:** FULL ready-to-run zips, FG UI/HUD exclusion, MVFG any-GPU frame gen, Streamline FG, DittoSR, direct 1:1 mouse camera & world-map mouse, first-person view (`F7`), wave64 stall-guard retry, Wine/Proton fixes, phone-call Opus/XMA2 audio fix, custom resolutions (`1440p`/`1080p`/`936p`/`720p`), water mosaic fix, aspect-ratio pillarbox, and 9-language UI localisation.

### Core Built-in Features
- **11-Language UI Localisation (`--lang` / `REBAR_LANGUAGE` / `F10` Language Menu):** English, Deutsch, Français, Español, Italiano, Polski, Português (Brasil), Русский, Türkçe, 简体中文, and 繁體中文.
- **Full Mouse & Keyboard + Live `F10 → Controls` Editor (`REBAR_CONTROLS=auto|mnk|pad`):** Raw Input mouse look, direct 1:1 camera, world-map mouse, full mouse-button bindings, keyboard driving toggle, and custom `controls.ini`.
- **Native DualSense / DualSense Edge / DualShock 4 HID** (USB & Bluetooth) with rumble, lightbar (`REBAR_DS_LIGHTBAR`), adaptive triggers (`REBAR_DS_TRIGGERS=1`), and PlayStation / PC keycap prompts (`REBAR_PROMPTS=auto|playstation|keys|xbox`).
- **Upscalers & Frame Gen:** DLSS, FSR, DittoSR, MVFG, NVIDIA Streamline FG (`REBAR_FG_BACKEND=streamline`, or picked automatically when `REBAR_MFG_UNLOCKER=1` and the Streamline files are present), Reflex, HDR10 (`REBAR_HDR=1`), live Exposure slider, and `REBAR_MFG_UNLOCKER=1`. The multiplier is chosen in the MFG Unlocker menu (Backspace by default), not only in `F10`. Setup: [docs/setup-and-quickstart.md](docs/setup-and-quickstart.md#6-mfg-unlocker-and-streamline-dlss-frame-generation).
- **Built-in Tools:** `rebar nv-profile` (auto NVIDIA shader heap without Profile Inspector), `rebar zip-logs` (sanitized log packager), startup hardware/driver advisor, `mods\` DLL/ASI loader, and `REBAR_TRAINER=1`.

<a name="building-from-source"></a>
<p align="center"><img src="docs/images/readme/banner-building.png" alt="Building from Source" width="100%"></p>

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

### Upstream Foundations
- **CNF (`rebar` commit `1c2a608`, `GPL-3.0-or-later`)** — original `rebar` base preserved untouched on the [`stock-original`](https://github.com/UncleTyrone/Rebar/tree/stock-original) branch.
- **[VIctory](https://github.com/Marvisak/VIctory)** by Marvisak and contributors (`GPL-3.0-or-later`).
- **[Darner](https://github.com/tyr0nsur/Darner)** and contributors (`GPL-3.0-or-later`) for DualSense HID, button prompts, `nv-profile`, HDR10, exposure, AMD `amdxc64` fixes, phone audio, direct mouse camera, and Z-ROX controller hold.
- **[XCL](https://github.com/ivall/xcl)** by ivall and contributors (`GPL-2.0-only`) as behavioral reference.

### Community Contributors & Maintainers
Huge thanks to everyone whose PRs, debugging, DRED/RGD captures, and hardware testing made Rebar possible:
- **Core Reviewers, GPU, Shaders, Memory & Stability:** `@vanya890`, `@ZerefDragnee1l`, `@Kal0s-design`, `@weidana678-star`, `@snakeed`, `@erdtreefaithful`, `@yyc160`, `@kadiratesdev`, `@ambrosia-works`, `@Lakanya`, `@smacket-dev`, `@prikhi`, `@SteamEngineAmur`, `@ExzoTikStyle`, `@unluckiestly`, `@mikakod`, `@az1111mb`, `@HolyRoses`, `@DriifterSelf`, `@Logan1h`, `@iws322112`, `@rtho782`, `@kirksw`, `@talfour`, `@Sans0001010`, `@owsware`, `@Bud-Open`, **Mitto** (`drawn-pipelines.txt` hot-PSO residency design).
- **AMD RDNA Debugging, Live-Quads Breakthrough & Community Forks:** `@Dyll-Dot`, `@Skilletz-ttv`, `@Spo7ty`, `@iceboerg00` (`larp-amd`), `@Bov3rs` (`larp-amd`), `@Zelbrad` (`VIda-LARP`), `@StormicK` (`larp-amd-linux`), `@MrStuffnStuff` ([`MrStuffnStuff/larp-amd-linux`](https://github.com/MrStuffnStuff/larp-amd-linux)).
- **Linux / SteamOS / Proton:** `@cadae`, `@r32601366`.
- **Controls, Input, Ultrawide, UI & Localisation:** `@greedtv92`, `@IndianStalker`, `@Kassadd`, `@860776819`, `@Logard0`, `@Lynat1k`, `@Wraithstalker90`, `@H-Bole`, `@Magn-coder`, `@SheppardX`, `@Omnicrash`, `@compl3xity1337`.
- **Fluxer Community Moderators:** **Xinsys** (`Xinsys#6772`) and **NotPecunia** (`9soqko#7988`).

Licensed under **GPL-3.0-or-later**. See [LICENSE](LICENSE).

