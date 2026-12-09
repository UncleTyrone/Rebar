<p align="center"><img src="docs/images/readme/hero.jpg" alt="Rebar" width="100%"></p>

<div align="center">

[![CI](https://github.com/UncleTyrone/Rebar/actions/workflows/ci.yml/badge.svg)](https://github.com/UncleTyrone/Rebar/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/UncleTyrone/Rebar?label=latest%20stable)](https://github.com/UncleTyrone/Rebar/releases/latest)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg)](LICENSE)

</div>

**Rebar** is a compatibility layer that runs an Xbox Series title natively on Windows from files the user supplies.

**This repository contains no game files, code or assets.** You need your own
copy of the game. It is not affiliated with or endorsed by the game's
developer or publisher.

> **Questions, Saves & Setup Help:** Use **[GitHub Discussions (Q&A)](https://github.com/UncleTyrone/Rebar/discussions)** or join **[Fluxer](https://fluxer.gg/ujtj7ikc)** (keep **GitHub Issues** for bug reports with `zip-logs`).
>
> **Want to Help Review or Contribute?** Read **[CONTRIBUTING.md](CONTRIBUTING.md)** and check the **[Maintainer & Triage Call (#909)](https://github.com/UncleTyrone/Rebar/discussions/909)**.
>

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
| **Game Settings** | Every `REBAR_*` switch as a named setting with plain choices and a line saying what it does, in categories on one row: Display, Upscaling, Frame gen, Picture, Controls (with the DualSense), Startup, Shaders, Performance, Fixes and Debug. Two more, **In-game** and **Quality**, hold the in-game menu's own options (field of view, vignette, film grain, the quality settings) and save them to `settings.ini`; Quality's 80-odd options are split into topics (General, Light & shadow, Ray tracing, Textures, Texture distance, Water, Detail). **Frame gen** installs, sets up and removes OptiScaler, MFG Unlocker and Streamline. **Recommend for this PC** shows and applies what `rebar.exe recommend` proposes. The first choice names what your profile recommends; **Use recommended** sets it all for this PC. **Shader heap** sets the NVIDIA driver's shader heap (Windows asks for administrator rights). |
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
| **[What's Added in Rebar](#whats-added-in-rebar)** | Everything Rebar has on top of larp: the launcher, the engine patches (uncapped frame rate, frame generation figures, the FPS line), frame generation pacing, packaging |
| **[The Sync Program](#the-sync-program)** | How `sync\take-larp.ps1` takes larp's changes: the rename, DROP/CUT/KEEP/SCRUB, the patches, the version, tags, checks |
| **[Release History](#release-history)** | Every Rebar version and every larp release from v1.1.12 to v1.3.1-rc.3-test1 (NVIDIA, AMD, Linux and Intel Arc), with older ones below |
| **[Setup, Quick Start & Save Migration](docs/setup-and-quickstart.md)** | Required `Rebar\` folder structure, `nv-profile`, VRAM presets (`series-s` vs `series-x`), laptop iGPU fix, save transfers, [MFG Unlocker + Streamline](docs/setup-and-quickstart.md#6-mfg-unlocker-and-streamline-dlss-frame-generation) |
| **[Troubleshooting, Exit Codes & Crash Offsets](docs/troubleshooting-and-crashes.md)** | Instant fixes for `-2005270523`, `-1073741819` (AMD), `-1073740791` (`WaterTarget`), `-2147483645` (`+0x3e42541`, `+0x247af2d`, etc.) |
| **[Controls, Mouse & Keyboard, DualSense & Mods](docs/controls-and-input.md)** | Raw Input mouse capture, default PC action-game keys, custom [`controls.example.ini`](docs/controls.example.ini), native DualSense USB/BT, `mods\` loader |
| **[Community FAQ (Q&A)](docs/faq.md)** | Why RAM/FPS is better (UMA), Ray Tracing & resolution defaults, 5–10 min 8 GB crash fix, Profile Inspector mistakes, building from source |
| **[CLI & Environment Variables Reference](docs/environment-variables.md)** | Every `rebar.exe` command and `REBAR_*` environment switch |

The guides under `docs\` are shared with the upstream project and describe its zipped packages (a `Rebar\` folder with `configure.cmd`, `series-s.cmd`, `series-x.cmd` and `bin\`). With Rebar, the launcher does those steps for you; read the guides for what the switches, controls and crash codes mean.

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
| **Where is `controls.ini`? / How do I move my saves?** | `controls.ini` is optional — copy [`docs/controls.example.ini`](docs/controls.example.ini) to `C:\Rebar\controls.ini` to customize keys. For saves, copy **both** `saves\` and `storage\` into `C:\Rebar\data\7952987A\` (**Settings > Open saves** opens it) ([guide](docs/setup-and-quickstart.md#4-migrating-game-saves)). |
| **Missing voice audio on phone calls** | **Fixed in [`v2026.12.05-enhanced-v5`](https://github.com/UncleTyrone/Rebar/releases/latest) and later releases** — ported `DECODE_CONVERT_OPUS` + `CONVERT_PCM` sample-rate conversion (`xapu.dll`) and XMA2 overlap carry/resume (`acphal.dll`). Replace your `rebar.exe` with the latest release. |

<a name="reporting-bugs-rebar-zip-logs"></a>
<p align="center"><img src="docs/images/readme/banner-bugs.png" alt="Reporting Bugs (rebar zip-logs)" width="100%"></p>

If you hit an issue not covered above, make a log archive: **Logs > Bug zip** in the launcher (it is saved to your Desktop). From a terminal, `rebar.exe zip-logs` does the same. Before sharing, check file names and contents for personal information. The archive masks common Windows and Linux profile paths in text; screenshots are left out unless you tick them in.

Attach the zip along with your GPU, driver version, CPU, RAM, and the console you picked on Play (Series X or Series S) in **[GitHub Issues](https://github.com/UncleTyrone/Rebar/issues)** or our **[Fluxer Community Channel](https://fluxer.gg/ujtj7ikc)**.

<a name="whats-added-in-rebar"></a><a name="whats-added-in-rebar-up-to-v1111--v1111-amd"></a>
<p align="center"><img src="docs/images/readme/banner-added.png" alt="What's Added in Rebar" width="100%"></p>

Rebar's engine is [larp](https://github.com/larpcity/larp) under Rebar's names (see [The Sync Program](#the-sync-program)). Everything below is what Rebar has **on top of larp**, so that it does not exist in a larp release.

### The launcher (Rebar's own)
- **One program for everything.** `rebar.exe` with no arguments (a double-click) or `rebar.exe launcher` opens a WPF launcher packed into the exe. It has pages for Play, Game Settings, Hash Check, Build & Tools, Logs and Settings ([The Launcher](#the-launcher)). It is linked as a Windows app, so a double-click never flashes a console, and the exe carries the Rebar icon and version info.
- **Boots straight into a short dusk intro**, with startup music whose volume is remembered. The launcher never paints before the intro starts. Click or press a key to skip it, or untick **Startup intro**.
- **Game Settings from larp's own switch list.** Every `REBAR_*` switch is read live from larp's `docs/environment-variables.md` and `docs/launchers` (packed in as `reference\`), so a new larp switch appears after the next sync with no Rebar change. Each switch shows plain choices and one line on what it does, in categories that fit one row of chips (Display, Upscaling, Frame gen, Picture, Controls with the DualSense, Startup, Shaders, Performance, Fixes, Debug); a narrow window shrinks the row instead of scrolling it. Every switch that takes a choice or a number has a row, and each is placed in a category, so none is left in Other. Only paths, hex values and the build machine's own switches stay in the raw switch list.
  - The **weather fix** (`REBAR_WEATHER_FIX`) is the first row under Fixes. So are the title watchdog, the residency fix for cards under 10 GB and the session watch. HDR paper white and peak brightness, exposure, sharpening, the DLSS preset, frame pacing, the walk key, haptics gain, DSP reverb and the pipeline and DirectStorage tuning each have a row too.
  - **The in-game menu's options** (`settings.ini`). The F10 options that no switch sets are on two pages: **In-game** (field of view on foot and in vehicles, vignette, film grain, lens flares, motion blur, anti-aliasing, gamma) and **Quality** (shadows, lighting, water, textures, ray tracing, detail distances; marked untested), split into seven topics with a second row of chips so no page is a long scroll. The launcher reads them from `settings.ini` and saves them with F10's own rule: a line keeps its comment, a new key goes at the end of its section, and **Default** gives the option back to the game. Their list (`launcher/lib/GameSettings.json`) is made from `rebar.exe`'s own table by a test, so it always matches the build. While the game runs, the launcher asks before it writes the file.
  - The frame-rate cap row offers 90, 120, 144, 165 and 240, plus **Unlimited**.
  - The frame generation multiplier (`off`, `2x` to `6x`) can be chosen. larp's range syntax used to hide it.
- **Recommendations for this PC.** From the GPU, RAM and CPU threads, the launcher recommends:
  - no frame-rate cap;
  - preload threads (full where memory allows, medium under 16 GB);
  - DLSS upscaling and frame generation on RTX cards (at least 4x on RTX 50, 2x on RTX 40);
  - FSR on AMD.

  They come as a numbered queue of popups. **Apply** does it, **Skip** leaves it, and **Ask later** stops and asks the rest next time. Each is asked once, a new or changed recommendation is asked again, and what you set yourself always wins.
- **Recommend for this PC** (Game Settings, Profile card) runs `rebar.exe recommend`. It shows each proposed in-game option with its current value and its reason. **Apply** runs `rebar.exe recommend --apply`, which writes them to `settings.ini` the same way F10's *Recommend settings for my PC* does, and the pages show the new values.
- **Frame generation add-ons** (Game Settings > Frame gen). A panel says what is installed beside `rebar.exe`: OptiScaler and its frame generation route, MFG Unlocker, and Streamline. Like `rebar.exe`, it identifies each tool by its version resource, never by its file name.
  - **OptiScaler:** **Install** copies it from a folder or a `.zip` you downloaded (as `dxgi.dll`). It keeps your `OptiScaler.ini`, refuses a `dxgi.dll` that belongs to another mod, and records the files it wrote. **Set up for Rebar** writes the guide's `[FrameGen]` lines (DLSS-G input, the multiplier you pick, 2x to 5x) and keeps a backup. **Remove** takes away only OptiScaler's own files.
  - **MFG Unlocker** and **Streamline:** **Fetch** downloads them in the background, as the Runtimes panel does. **Remove** takes the MFG Unlocker out of each folder `rebar.exe` searches.
  - **Guide** opens larp's `frame-generation.md`, packed into the exe with `weather.md` and `recommended-settings.md`.
- **NVIDIA shader heap.**
  - The launcher reads the driver's shader heap with `rebar.exe nv-profile`, which needs no admin rights.
  - **Use recommended** raises the heap (elevated) when it is below the size for your card, then reads it back.
  - **Launch** asks while the heap is still too small: **Raise it**, **Play anyway** or **Cancel**.
- **Runtimes fetched by the launcher.** The launcher downloads the D3D12 Agility SDK, NVIDIA DLSS and Streamline, AMD FSR and the MFG Unlocker itself, in the background. It says when a download starts and when it ends, then refreshes. It keeps asking at start for any runtime your settings use that is still missing. **Build & Tools > Runtimes > Fetch missing** gets them all at any time. Before a launch it warns you what is missing and what that costs, for example that frame generation will not work until Streamline is downloaded.
- **Network containment.** **Play > Block (admin)** adds firewall rules that block the selected build in and out. It runs hidden and reports in launcher popups (blocking, blocked, already blocked, not blocked), the same way the runtime downloads do. **Check** says whether the build is contained.
- **Also in the launcher:**
  - an FPS overlay option, the painted FPS line from the first frame;
  - a run card with run time, memory, free RAM and FPS;
  - **Hash Check** of the game files;
  - save backups before each launch, with **Restore selected**;
  - **Logs** with each run's log, kept even when run logs are switched on mid-run;
  - **Bug zip**, a redacted archive saved to your Desktop;
  - compiling `rebar.exe` from a source folder;
  - **Export .cmd / .ps1** of your settings.

  The first-start "not a stable release" notice is gone.

### Engine patches carried on every sync (`sync/patches/`)
- **`0001` Uncapped frame rate.** larp tells the title it has one 60 Hz display, and the title never asks for a frame interval under 16.7 ms. So in larp, `REBAR_FRAME_RATE` above 60 still rendered at most 60 frames a second. With the patch, a cap above 60 shortens the frame clock to `1 / cap` (`1000` means no cap).
- **`0002` Frame generation figures in release builds.** larp logs frame generation's per-second figures only in a diagnostics build. Rebar writes them to every build's log at info, every five seconds:
  - frames generated by DLSS and by FSR;
  - frames presented;
  - the title's own frames;
  - frames presented as they are, and why.

  It also writes Streamline's line (presents per title frame, frames DLSS-G showed, its status), and a one-time warning when DLSS-G's state cannot be read after a present. With these, a player's log shows whether frame generation really shows its frames.
- **`0003` FPS line.** The painted FPS line (`REBAR_PERF_OVERLAY=mini`) reads `60 FPS 120 FG`, all in white. larp's reads `60 FPS FG 120`, in colour.
- **Frame generation pacing and stutter.** larp's own DLSS-G pacing judders at 3x and above (larp `#1905`, `#2472`). Rebar's launcher therefore recommends Streamline frame generation (`REBAR_FG_BACKEND=streamline`) on RTX 40 and 50 cards. It also puts `REBAR_SL_BUFFERS=8` in every profile's switches: with Streamline's default of 4 swap chain buffers, multi frame generation showed only the rendered frames. The owner tested it on an RTX 5080: 6x, smooth.
  - A patch that switched DLSS-G off and on to clear a stall (larp `#2014`) was taken and then reverted. Rebar fixes causes; it does not toggle features to hide them.

### Rebar 1.3.1-rc.3-test1 compared with larp's v1.3.1-rc.3-test1
larp's `v1.3.1` candidates are built on a release branch (`release/v1.3.1`), and 42 changes on larp's `main` are not in them. Rebar 1.3.1-rc.3-test1 is larp's `main` (`948acdd`) merged with the `v1.3.1-rc.3-test1` tag, so it has both lines:
- **Everything in the tag:** the weather fix, recommended settings, MFG Unlocker and OptiScaler detection, the keyboard and mouse fixes, the residency fix on by default, the phone put away with Ctrl at the wheel, the larger alias pool for 4K at ultra (`#4585`), and the commit figures in the memory lines.
- **From larp's `main` only**, including:
  - the shader translator's CFG simplification pass (`#3758`);
  - f16 interpolation honoured (`#4584`);
  - scalar destination codes of 128 and up refused instead of a panic (`#4293`);
  - XMA voices carry their overlap at full precision (`#4912`);
  - no audio output warnings while the title shuts down (`#4447`);
  - a cached next-page answer forgotten after 4096 uses (`#4362`);
  - a stale heap span snapshot released (`#4726`);
  - DirectStorage keeps realtime priority (`#4014`) and explains common source errors (`#4668`);
  - a fence spin replaced with `WaitOnAddress` (`#4477`);
  - the warm manifest keyed by content (`#3062`, `#3772`);
  - `rebar.exe startup-report` (startup timings from `play.log`, `#4897`);
  - title save paths in `rebar.exe config` (`#4221`);
  - `REBAR_HAPTICS_GAIN_DB` clamped to -24..+24 dB (`#3658`).
- **Shader cache: FULL once**, coming from Rebar 1.3.0 or any larp release. larp keeps `#3758` out of its candidates because it changes about 5,300 translated programs. Rebar takes larp's `main`, so the first start translates and builds every shader again; after that the cache is kept as usual.

The full test suite passes.

### Release and packaging
- **A release is `rebar.exe` alone** ([Releases: One File](#releases)). The launcher, larp's reference launch files, the runtime download scripts and the compiled replacement shaders are packed into the exe and unpacked under `%LOCALAPPDATA%\rebar`. A shader folder that ships beside the exe, a dev tree or an explicit `REBAR_SHADER_REPLACE` still wins.
- **`scripts/build/`:**
  - `build.ps1` builds the release into `builds\rebar-<version>-release\rebar.exe`;
  - `verify.ps1` runs larp's CI steps, the launcher tests, the diagnostics build and the release build;
  - `readme-art.py` makes this README's banners and redacted screenshots.
- **`scripts/get/`** has the runtime fetchers (`get-runtimes.ps1 -Status` / `-Fetch`, and one fetcher each for D3D12 Agility, DLSS and Streamline, FSR and MFG). They are offline-tested and run only when a runtime is not already supplied.
- **`bat/`** (in the repository, not shipped) has a unified `Rebar.bat` and `Runtimes.bat`:
  - guided steps 1-4;
  - KBM or gamepad, with Xbox and PlayStation detection;
  - a runtimes menu;
  - a silent `choice`, so nothing beeps.

### Name, CI and repository
- **Rebar's names everywhere.** `rebar.exe`, `REBAR_*`, the `Rebar` data folder, a window title of `Rebar vX.Y.Z`, and the log line `Rebar ... rebar build vX.Y.Z`. larp's `LarpCity` becomes `Rebar`, never `RebarCity`.
- **Workflows.** larp's Codeberg mirror, Radicle mirror, PR Guardrails and Related PR Grouper workflows are left out. Rebar's own `rebar-mirror.yml` pushes branches, tags and published releases only to its own mirror.
- **No other project is named.** The sync's scrub (`sync/scrub.json`) rewrites the lines of larp's files that name other ports, forks or launchers, and a guard stops the sync, and fails `verify.ps1`, if a name is left anywhere in the repository.
- **This README** is Rebar's own: the logo, section banners themed on it, and launcher screenshots.

<details>
<summary><b>Core features inherited from larp</b></summary>

- **11-language UI** (`--lang` / `REBAR_LANGUAGE` / F10 Language menu): English, Deutsch, Français, Español, Italiano, Polski, Português (Brasil), Русский, Türkçe, 简体中文 and 繁體中文.
- **Full mouse and keyboard, with a live F10 Controls editor** (`REBAR_CONTROLS=auto|mnk|pad`): Raw Input mouse look, a direct 1:1 camera, world-map mouse, full mouse-button bindings, Modern PC, Classic PC and Custom profiles, keyboard driving, and a custom `controls.ini`.
- **Native DualSense, DualSense Edge and DualShock 4 HID** over USB and Bluetooth: rumble, light bar (`REBAR_DS_LIGHTBAR`), adaptive triggers (`REBAR_DS_TRIGGERS=1`), and PlayStation or PC key prompts (`REBAR_PROMPTS=auto|playstation|keys|xbox`).
- **Upscalers and frame generation:**
  - DLSS, FSR, DittoSR and MVFG;
  - NVIDIA Streamline frame generation (`REBAR_FG_BACKEND=streamline`);
  - the built-in MFG Unlocker, 2x-6x on RTX 40 and 50 (`REBAR_MFG_UNLOCKER=1`);
  - Reflex, AMD Anti-Lag 2 and HDR10 (`REBAR_HDR=1`).
- **Built-in tools:** `rebar nv-profile` (the NVIDIA shader heap, without Profile Inspector), `rebar zip-logs` (a redacted log archive), a startup hardware and driver advisor, a `mods\` DLL and ASI loader, and `REBAR_TRAINER=1`.

</details>

<a name="the-sync-program"></a>
<p align="center"><img src="docs/images/readme/banner-sync.png" alt="The Sync Program" width="100%"></p>

Rebar follows larp through a sync that is a pure function of the larp commit it takes. Rebar never edits larp's files by hand. Its own changes are either separate files or patches that are applied again on every sync.

- **One command.** `sync\take-larp.ps1` takes larp's `main`. `-Ref <ref>` takes a tag, a PR head or any larp commit.
  1. It fetches larp's branches and tags. It names the new tags, and leaves alone, with a warning, any tag whose name Rebar already uses.
  2. It finds the last larp commit synced, from the latest `Merge larp-upstream` merge. No long-lived sync branch is needed.
  3. In a temporary work tree under `%TEMP%`, it records larp's real commit as an ancestor (`merge -s ours --no-commit`), so GitHub never shows the fork as "behind".
  4. `sync/larp-sync.py` renames the larp tree, and the result is committed as `larp <sha> renamed`.
  5. That commit is merged into `main` as `Merge larp-upstream: larp <sha> (<subject>)`, and the work tree is removed.
- **What the rename does** (`larp-sync.py`):
  - Text rules turn `larp` into `rebar`, `LARP` into `REBAR`, `Larp` into `Rebar` and `LarpCity` into `Rebar`, and larp's repository URLs into `UncleTyrone/Rebar`. Paths are renamed the same way.
  - `KEEP` protects names that must stay as they are: third-party repositories and credits.
  - `DROP` leaves larp files out entirely: larp's README, its mirror and PR workflows, and the guardrails test.
  - `CUT` removes exact blocks from a larp file. The sync stops if larp changes such a block.
  - `SCRUB` (`sync/scrub.json`) rewrites the lines of larp's files that name other projects. Each rule names its lines by a hash, so the file never spells them out. A guard then stops the sync if any name is left, with its file and line; `sync/scrub-rule.py` adds a rule.
  - Binary files are copied as they are.
- **Engine patches** (`sync/patches/NNNN-*.patch`):
  - Each is a unified diff against larp, in larp's names, applied in order before the renaming.
  - A patch that no longer applies stops the sync with git's message. It is then redone against the new larp; the renamed files are never edited.
  - Patched files keep their line endings.
- **Rebar's own files**, which the sync never touches: `launcher/`, `bat/`, `scripts/build/`, `scripts/get/`, `sync/`, `apps/rebar/build_rebar.rs`, `build_winres.rs`, `src/launcher_ui.rs`, `.github/workflows/rebar-mirror.yml`, this README and `docs/images/`.
  - Only three larp files carry Rebar lines: a few marked lines in `apps/rebar/build.rs` and `apps/rebar/src/main.rs`, and section 0 of `AGENTS.md`. Section 0 goes at the top because larp appends at the end.
  - A merge conflict can therefore only come from larp editing one of those spots.
- **Version.** larp's `Cargo.toml` says `0.1.0`, and its releases exist only as tags. Rebar sets its workspace version to the larp release it has taken (now **1.3.1-rc.3-test1**, tag `v1.3.1-rc.3-test1`). The launcher's status bar, `rebar.exe --version` and the build folder all read that one number.
- **Tags.** Each larp tag origin lacks is pushed under larp's name. It goes at origin's own `main` once that contains larp's tagged commit, and is never forced. It is never put at larp's commit, because a tag runs the workflows of the commit it names, and larp's tree has larp's mirrors.
- **Checks after a sync:**
  - `sync\scrub-check.py` (the first step of `verify.ps1`): no tracked file names another project;
  - `scripts\build\verify.ps1`: larp's tests, the pipeline-cache identity test, the diagnostics build and the release build;
  - `scripts\build\build.ps1`;
  - the launcher's self-test (`launcher\Rebar.ps1 -SelfTest`).

<a name="release-history"></a>
<p align="center"><img src="docs/images/readme/banner-history.png" alt="Release History" width="100%"></p>

### Rebar versions
Rebar's version is the larp release it has taken. Each Rebar version has that larp release's changes plus [What's Added in Rebar](#whats-added-in-rebar). Rebar is built from larp's `main`, the Windows NVIDIA line. The AMD, Linux and Intel Arc releases below come from larp's own branches for those cards and are listed so the history is complete; Rebar has what of them larp has merged into `main`.

| Rebar | Taken from larp | What Rebar added while this was the version |
|---|---|---|
| **1.3.1-rc.3-test1** | `v1.3.1-rc.3-test1` + larp `main` (`948acdd`) | larp's test tag merged with larp's `main` (42 changes the tag lacks, among them `#3758`: FULL shader cache once); a launcher row for every switch, including the weather fix; the in-game options on two pages saved to `settings.ini`; the frame generation add-ons panel (OptiScaler, MFG Unlocker, Streamline); **Recommend for this PC** |
| 1.3.0 | `v1.3.0` + larp `main` (`#2811`, `#432`) | larp's release tag merged with larp's `main`, so the two fixes larp's v1.3.0 lacks are in; the log header keeps its column with the longer name; this README's history and sync sections |
| 1.2.6-rc.2 | `v1.2.6-rc.2` | No first-start "not a stable release" notice; **Block (admin)** and **Check** report in launcher popups; Rebar's own README (logo, banners, screenshots, the one-file release) |
| 1.2.5 | `v1.2.5` | Engine patches `0002` (frame generation figures in release logs) and `0003` (the `60 FPS 120 FG` line); the FPS overlay option; Streamline frame generation with `REBAR_SL_BUFFERS=8` (smooth multi frame generation); frame generation recommended as a floor; runtime downloads run by the launcher itself; Game Settings in plain words |
| 1.2.5-rc.1 | `v1.2.5-rc.1` | Engine patch `0001` (uncapped frame rate); recommendations for this PC as popups; the NVIDIA shader heap raised from the launcher and checked at Launch; Game Settings in categories; the frame-rate row to 240 and Unlimited; the frame generation multiplier; larp's PR and Radicle workflows left out; larp tags pushed by the sync |
| 1.2.4 | `v1.2.4` | Boots straight into the intro; the startup music volume remembered; runtimes fetched from the Tools page; the network block packed into the exe; Rebar's own mirror workflow |
| 1.2.3 | `v1.2.3` | The first version that follows larp's tags. A release is `rebar.exe` alone (launcher, reference files, fetchers and shaders packed in); no console flash on a double-click; the window shows before start-up work; `LarpCity` becomes `Rebar` |
| (before 1.2.3) | larp `3a4c0c7` and later | The first renamed larp; the WPF launcher reading larp's switches live; the icon and version info; `bat\Rebar.bat` / `Runtimes.bat`; `scripts\get\` fetchers; `build.ps1` / `verify.ps1`; `sync\larp-sync.py` and `take-larp.ps1` |

Rebar has not published a GitHub release yet: build `rebar.exe` with `scripts\build\build.ps1` ([Building from Source](#building-from-source)).

### larp releases
`#` numbers are [larp's](https://github.com/larpcity/larp) issues and pull requests. larp's notes write switches as `LARP_*`; in Rebar they are `REBAR_*`. "Cache" is the shader cache impact compared with the release before.

<details open>
<summary><b>v1.3.1-rc.3-test1</b>: Windows NVIDIA [Test build] (2026-12-09). Cache: pipelines rebuilt once (keyed to the exe), no shader change</summary>

- A test build on top of `v1.3.1-rc.2`, for Windows NVIDIA only; it replaces only the exe.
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

- `v1.3.1-linux-rc.1` plus the additions of `v1.3.1-rc.2`. Not run in game on Linux by larp's maintainers; it passed the full test suite (1,323 tests) on Windows.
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

- **Recommended settings for your PC (optional).** larp reads your card, its memory, system memory, processor threads and display, and proposes the F10 settings that players with the same hardware report as working best. Nothing changes unless you say yes. Every line shows its current value, the proposed value and the reason.
  - **On a new install** (no `settings.ini` yet), F10 asks once: **Apply / Not now / Never ask**. An update over an existing install is not asked.
  - **Any time:** F10 > **Recommend settings for my PC** (Display tab), or `rebar.exe recommend` (prints the proposal) and `rebar.exe recommend --apply` (writes it). In Rebar, the launcher's **Recommend for this PC** does the same.
  - Only options you can see in F10 are proposed. The shader heap, OptiScaler, MFG Unlocker and other tools are advice text, never an action. The table rests on the community's settings-by-spec reports (all 170 threads); `docs/recommended-settings.md` has it.
- **Weather fix (experimental, off by default; game build 1.0.2.1 only).** The title's weather can stay on one preset (usually clear and sunny), and its season on the first chapter's winter, for a whole playthrough. That is the title's own behaviour. With the fix on, larp:
  - clears a timed weather hold that the title's own test says is past;
  - lets go of a weather type a script forced and never released, through the title's own release: only when it is still on ten in-game minutes after a save, or has been on for a whole in-game day, and never during a timed transition or hold;
  - asks the title for the season of the furthest story chapter reached: only forward, only at start, after a load or a time skip, or at a new chapter, and never over a season a script has picked since.

  Turn it on with F10 > **Weather fix** (Display > Weather), `weather_fix = on` in `settings.ini`, or `REBAR_WEATHER_FIX=1` (`0` forces it off), then restart. In Rebar, it is the first row of the launcher's **Fixes** page. Expect the sky to start changing within an in-game day or two (a day is about 48 minutes). It places one hook, and only after the title's code compares equal to build 1.0.2.1's. It writes no file and edits no save, but a save made afterwards keeps the season and the released lock. **Back up `saves` and `storage` under `data\7952987A` before turning it on.** Credits: lowbit, ZiZc3, TaPiOn-, idarius, sov87, boludoz (`#4458`), FIocker (`#3744`) and maxdoorman (`#3715`).
- **MFG Unlocker and OptiScaler are found automatically**, by each file's version resource, never by its name:
  - **MFG Unlocker** in `bin\` (as `winmm.dll`), `bin\mfg\` or `<root>\mfg\` is used as with `REBAR_MFG_UNLOCKER=1`: the Streamline backend, and F10 offers up to 6x.
  - **OptiScaler** beside the exe with `[FrameGen] Enabled=true` and `FGInput=dlssg` (or `nukems`) picks the Streamline backend. `play.log` names any missing Streamline file and warns about a DLSS preset forced in `OptiScaler.ini`.
  - "DLSS frame generation could not start on this GPU" (`#4478`) is MFG Unlocker's own message on an RTX 20/30 card without OptiScaler. larp now warns at start and names the fix.
  - `REBAR_MFG_UNLOCKER=0` and/or `REBAR_FG_BACKEND=ngx` keep larp from doing this. The method was worked out by maraciuca and ProcyonVan.
- **Keyboard and mouse fixes:**
  - **Tab + Q at the wheel** switches the weapon / item wheel's panel again.
  - **Classic PC Ctrl** is B again outside the gameplay camera (`#3227`, `#3449`, from `#3247` by guhttps). It can leave the Cinematic Camera, the body / mod shop menus and the Auto Drive prompt.
  - **A mouse button on a movement key** does only that (`#2045` by RussianSanta12).
- **FPS collapse on cards under 10 GB: the residency fix is on by default** (`#3789`, `#3949`, `#4340`, `#4650`). An RTX 3070 Ti 8 GB went from 7.7 fps to 18-20 fps. `REBAR_RESIDENCY_ALIAS_POOL=0` turns it off.

</details>

<details>
<summary><b>v1.3.1-arc-rc.1</b>: Windows Intel Arc [Test] (2026-12-09). Cache: FULL on Arc (67 of 1,110 programs change)</summary>

- The Intel fixes of `v1.3.0-arc-rc.2` (the seven B580 ports) on top of the `v1.3.1` AMD line. Arc now also gets the 30-minute crash fix (`#3844`), the clearer `play.log`, the tiled sun shadow fix (`#432`; Arc is a 32-lane host), `user.ps1`, the session watch and the experimental picture rows. Not run on Arc by larp's maintainers in this form.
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
- **Black and flickering objects on NVIDIA cards** (`#433`, `#2811`), applied when the adapter reports NVIDIA's vendor id. larp has not confirmed that vkd3d-proton reports it.
- FSR frame generation takes over when DLSS frame generation is refused (`#3280`, `#4418`); the stream budget warning (`#4414`); a faster first load (`#4434`); no build-PC paths in the exe.
- Settings stay in `linux.env` under `~/.config`. Everything Linux-specific from `v1.3.0` stays.
- Not run in game on Linux by larp's maintainers; 1,267 tests passed on Windows.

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
  - **"frame generation on, same fps"** (`#3280`, `#4418`): when NGX refuses DLSS frame generation at every size, larp no longer says it is running, and FSR frame generation takes over;
  - **blurry textures with a low stream budget** (`#4320`, `#4414`): one warning in `play.log` when a budget set at launch is below what streaming needs;
  - **faster first load** (`#4434`): pipeline workers no longer compile the same new shader twice (about 14 % less CPU time in a cold world load);
  - **shader heap advice** (`#3281`, `#4313`): the start-up check and `rebar.exe nv-profile` ask the driver about this exe by its full path;
  - ray queries with a negative minimum distance (`#3586`) and typed buffer formats the card does not support (`#4179`);
  - no build-PC paths in the exe.
- **New:**
  - **experimental picture rows in F10 > Display** (also in `settings.ini`; build 1.0.2.1 only): vignette off (`#3953`), film grain off, lens flares off, field of view in four rows from 80 to 120 degrees (`#3929`), and HDR rows (HDR10 output, paper white, peak brightness), where a variable still wins over its row. In Rebar, the launcher's **In-game** page sets them;
  - **session watch:** a line a minute in `play.log` with the frame rate, the wait for the card and each memory pool, a warning when that wait jumps, and a summary at each load or menu (`REBAR_SESSION_WATCH=0` turns it off);
  - **your own launch settings survive updates:** larp's package reads `user.ps1` / `user.env` (Rebar's launcher keeps its own settings and never needed this);
  - `FRAME-GENERATION.md`: what works on which card. RTX 40 needs the built-in MFG Unlocker, RTX 50 works as it is, and RTX 20/30 need OptiScaler plus MFG Unlocker. larp ships none of these tools.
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
  - Linux NVIDIA blocky sun shadows (`#432`) and black flickering textures (`#2811`) are not in larp's v1.3.0, **but both are in Rebar 1.3.0**;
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

### Upstream
- **[larp](https://github.com/larpcity/larp)** (LarpCity) and its contributors (`GPL-3.0-or-later`): Rebar's engine, taken by the sync.

### Community Contributors & Maintainers
Huge thanks to everyone whose PRs, debugging, DRED/RGD captures, and hardware testing made Rebar possible:
- **Core Reviewers, GPU, Shaders, Memory & Stability:** `@vanya890`, `@ZerefDragnee1l`, `@Kal0s-design`, `@weidana678-star`, `@snakeed`, `@erdtreefaithful`, `@yyc160`, `@kadiratesdev`, `@ambrosia-works`, `@Lakanya`, `@smacket-dev`, `@prikhi`, `@SteamEngineAmur`, `@ExzoTikStyle`, `@unluckiestly`, `@mikakod`, `@az1111mb`, `@HolyRoses`, `@DriifterSelf`, `@Logan1h`, `@iws322112`, `@rtho782`, `@kirksw`, `@talfour`, `@Sans0001010`, `@owsware`, `@Bud-Open`, **Mitto** (`drawn-pipelines.txt` hot-PSO residency design).
- **AMD RDNA Debugging & Live-Quads Breakthrough:** `@Dyll-Dot`, `@Skilletz-ttv`, `@Spo7ty`.
- **Linux / SteamOS / Proton:** `@cadae`, `@r32601366`.
- **Controls, Input, Ultrawide, UI & Localisation:** `@greedtv92`, `@IndianStalker`, `@Kassadd`, `@860776819`, `@Logard0`, `@Lynat1k`, `@Wraithstalker90`, `@H-Bole`, `@Magn-coder`, `@SheppardX`, `@Omnicrash`, `@compl3xity1337`.
- **Fluxer Community Moderators:** **Xinsys** (`Xinsys#6772`) and **NotPecunia** (`9soqko#7988`).

Licensed under **GPL-3.0-or-later**. See [LICENSE](LICENSE).

