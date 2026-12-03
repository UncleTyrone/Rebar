<p align="center"><img src="docs/images/memory-model.png" alt="SandBar" width="520"></p>

# SandBar

**SandBar (VIctory-SandBar) is an emulator for Xbox Series X|S games on Windows PCs.** It runs a
game's own code natively and emulates the console's system and graphics, from files **you**
supply. It continues the [VIctory](https://github.com/Marvisak/VIctory) line (DLSS, frame
generation, the F1 menu), and its own focus is the **memory model**: the title's memory placed
in the card's memory over resizable BAR ("ReBar"), instead of copied there every frame. It is
in early development: one game runs so far, and compatibility with others varies.

> [!IMPORTANT]
> **Requires Windows 11 version 24H2 or newer, a GeForce RTX 30 series or newer card, and
> resizable BAR enabled** for the memory model.
>
> SandBar puts the title's memory in the card's memory through ReBar, using Direct3D 12 GPU
> upload heaps. Microsoft's runtime offers them only on Windows 11 24H2 (build 26100) and newer,
> and only when the **whole** of the card's memory is visible through ReBar. Windows 10 and
> Windows 11 23H2 or older never offer them, even with ReBar on. **GeForce RTX 20 and GTX 16
> cards have no ReBar support from NVIDIA**, so they cannot use it at all.
>
> - Check your Windows version with `winver`: it must say 24H2 or newer.
> - Update your graphics driver (NVIDIA 531.41 or newer; use the latest).
> - In the motherboard BIOS: UEFI with **CSM off**, **Above 4G Decoding** and **Re-Size BAR
>   Support** on. An old BIOS may need an update.
> - NVIDIA Control Panel → Help → System Information should show **Resizable BAR: Yes**
>   (or GPU-Z: Enabled).
> - Still "No" on an **RTX 3060 Ti / 3070 / 3080 / 3090**? Many cards made before spring 2021
>   need a VBIOS update: NVIDIA's
>   [Resizable BAR Firmware Update Tool](https://nvidia.custhelp.com/app/answers/detail/a_id/5165)
>   for Founders Edition, or your card maker's page. Never flash firmware for another card.
> - Without all of this, the game still runs, without the card pools and a little slower, and
>   says so in a message box at start. Details: [docs/memory.md](docs/memory.md).

> **Legally obtained games only.** This repository contains no game files, code or assets. You
> need a game you own, dumped by you from your own console. We only give help for legally
> obtained and dumped games, and we don't say where to get games. SandBar is not affiliated with
> or endorsed by Microsoft, by any game's developer or publisher, or by NVIDIA. See
> [docs/asset-policy.md](docs/asset-policy.md).

> **Reporting a problem?** Please attach **both** logs from the run that went
> wrong. Without them we can only guess. Paste `%LOCALAPPDATA%` into the address
> bar of File Explorer for the default paths below. With `VICTORY_HOME` set,
> look for `logs` there. `victory.exe config` shows the active `data_dir` for crash logs.
>
> 1. **The play log**, in `%LOCALAPPDATA%\victory\logs\`: the newest
>    `victory-sandbar-play-<date>-<time>-<number>.log` (from `victory.exe`) or
>    `victory-nvidia-<date>-<time>.log` (from the script launcher). The window
>    shows its path at the start, on the line `Log: ...`.
> 2. **The crash log**: `%LOCALAPPDATA%\VIctory\data\<title id>\crashes.log`, and,
>    if there is one from that run, the newest `victory-<date>-<time>-<number>.crash.log`
>    in `%LOCALAPPDATA%\VIctory\data\<title id>\temp\`.
>
> Also say which GPU, Windows version (10 or 11) and release you used.
>
> Many errors already have an answer in
> [docs/troubleshooting.md](docs/troubleshooting.md): look there first.

## Frame generation: what your card supports

| Your card | Frame generation | Limits |
| --- | --- | --- |
| GeForce RTX 40 and RTX 50 | **DLSS frame generation** | 2x on RTX 40; more than 2x (up to 6x) needs an RTX 50 |
| GeForce RTX 20 and RTX 30 | **AMD FSR 3 frame generation**, or **DLSS multi frame generation (MFG) through the [MFG Unlocker](https://github.com/dashdogy/MFG-Unlocker) mod** (F1, MFG UNLOCKER; see [docs/dlss.md](docs/dlss.md)) | FSR 3: **2x at most**. MFG Unlocker: a third-party mod, not made or supported by NVIDIA or by this fork; NVIDIA itself offers DLSS frame generation only on RTX 40 and later. DLSS upscaling works on these cards either way, so the Series X profile is fine |
| Other cards (no DLSS) | **None** | FSR 3 frame generation needs DLSS upscaling on, on both consoles |

- **At every start the game tells you** which one your card runs, and why
  not if it can't, at the top of the picture for the first 30 seconds (and
  in the console window).
- **F1 menu, FRAME GEN TYPE**: AUTO (DLSS where the card has it, else FSR 3),
  DLSS, or FSR 3 (also on an RTX 40/50, if you prefer it). FRAME GENERATION
  switches it off or on.
- FSR 3 needs DLSS upscaling on, on both consoles (so does a Series S picture
  other than 1280x720; with DLSS off the start says what was turned off).
- FSR 3 needs AMD FidelityFX DLLs (~30 MB); first start can fetch them (`victory get-fsr`). Details / MFG Unlocker: [docs/dlss.md](docs/dlss.md).

## Quick start: how to run it

**The easy way: one file, nothing to build**

1. Download a package from the
   [latest release](https://github.com/SandBar-developer/VIctory-SandBar/releases/latest),
   **or** build one with `.\scripts\build.ps1` (lands in
   `builds\sandbar-<version>-release\`, e.g. `sandbar-0.3.2-release`).
2. Double-click `victory.exe` (or `launcher\SandBar-Launcher.exe`). The
   **SandBar launcher** opens (Play / Hash Check / Build & tools / Logs /
   Settings): set the **Game folder**, pick the build, **Block (admin)** once,
   then **LAUNCH**.
   Windows may say the publisher is unknown (the file is not signed):
   "More info", then "Run anyway".

**In the game:** **F1** settings (full guide below), **F3** stats, **F2** advisor.
Pads, mouse/keyboard, DualSense: [docs/settings.md](docs/settings.md).

## The F1 menu: every setting explained

Press **F1** while playing to open the settings menu. Use the arrow keys and
Enter, or the mouse. **Left and right** change the highlighted setting. On the
PAGE row they turn the page. The three lines at the bottom of the menu say what
the highlighted row does.

- **Changes are saved as you make them** to
  `%LOCALAPPDATA%\victory\sandbar-settings.txt` (or `VICTORY_HOME`).
- **Most settings apply at the next start.** Use **SAVE AND RESTART NOW** to
  apply them right away. The ones marked *live* below change at once.
- **A value in amber** is one you changed from the default.
- This guide is for **v2026.11.30.04 and later**. That version split the menu
  into pages and added PRESETS and the STATS PANEL page. Older releases have
  most of the same rows in one long list.

**Default** is what a fresh install starts with, and what RESET ALL TO PLAY DEFAULTS
brings back. A preset changes the rows it sets.

How to read the **Performance** column:

- **Faster** or **slower** is the effect on frame rate.
- **GPU** means the setting changes work done by the graphics card.
- **CPU** means it changes work done by the processor.
- **RAM** and **VRAM** mean it changes memory use.

To see what holds back *your* frame rate, turn on **WHAT LIMITS FPS (F2)**. It
names the bottleneck (the card, the CPU, or shaders still being built) and
suggests what to change.

### On every page

| Setting | Options | Default | What it does | Performance |
| --- | --- | --- | --- | --- |
| **PRESETS** | CUSTOM, ULTRA PERFORMANCE, LOW, MEDIUM, HIGH, VERY HIGH, MAX (HIGHEST QUALITY) | **CUSTOM** | Sets resolution, console, DLSS, ray tracing and the lighting rows at once (see the table below). Changing any of those rows afterwards turns it back to CUSTOM. Needs a restart. | The biggest single lever. ULTRA PERFORMANCE gives the most fps and uses the least memory. MAX is the heaviest by far. |
| **PAGE** | PICTURE, LIGHTING, MEMORY, FRAME GENERATION, DISPLAY AND INFO, STATS PANEL, CONTROLS, TOOLS, ADVANCED | **PICTURE** | Which group of settings is shown. Never saved. The menu always opens on PICTURE. | None. |

What each preset sets:

| Preset | Console | Resolution | DLSS | Ray tracing | Lighting rows | Repainted textures |
| --- | --- | --- | --- | --- | --- | --- |
| ULTRA PERFORMANCE | Series S | 960x540 | Performance | Off | Off (light estimate, reflection estimate, fog cap and gray shadow lift all off) | Off |
| LOW | Series S | 960x540 | Performance | Off | On | Off |
| MEDIUM | Series S | 1280x720 | Quality | Off | On | Off |
| HIGH | Series X | 1920x1080 to 2560x1440 | Quality | Off | On | Off |
| VERY HIGH | Series X | 2560x1440 | DLAA (native) | Software | On | Off |
| MAX | Series X | 3840x2160 | DLAA (native) | Hardware | On | Every 4 frames |

ULTRA PERFORMANCE also keeps memory use low. Water light and the two left-out
passes (see LIGHTING) stay at their defaults in every preset.

### PICTURE

| Setting | Options | Default | What it does | Performance |
| --- | --- | --- | --- | --- |
| **RESOLUTION** (Series X) | 2560X1440, 1920X1080 TO 2560X1440, 3840X2160 | **2560X1440** | The size the game draws at. "1920x1080 to 2560x1440" draws at 1080p and shows the result at 1440p. | One of the largest GPU costs. 1440p draws about 1.8 times the pixels of 1080p. 4K draws 2.25 times the pixels of 1440p and uses much more VRAM. |
| **RESOLUTION** (Series S) | 1280X720 (THE GAME), 1113X626, 960X540, 640X360 (ARMS FLICKER) | **1280X720 (THE GAME)** | Series S sizes; the picture shown is 1920x1080. Anything other than 720 needs DLSS (720 = Quality, 626 = Balanced, 540 = Performance, 360 = Ultra Performance). No DLAA on Series S: it stops the game during boot. | Smaller is faster. Avoid 640x360: the character's arms flicker. |
| **CONSOLE** | SERIES X, SERIES S (FASTER) | **SERIES X** | Which Xbox the game believes it runs on. Series X has more detail, longer view distance and larger textures. Series S is the cut-down version. | **Series S is much lighter** on GPU, CPU, RAM and VRAM. Use it on 8 GB cards or slower PCs. Series X looks better. |
| **DLSS** | QUALITY, BALANCED, PERFORMANCE, ULTRA PERFORMANCE, DLAA (NATIVE), OFF | **QUALITY** | NVIDIA upscaling. The game draws a smaller picture and DLSS rebuilds it at full size. DLAA draws at full size and uses DLSS only to smooth edges. Needs an RTX card. OFF shows the picture exactly as the game draws it. | Quality > Balanced > Performance > Ultra Performance, from best looking to fastest. DLAA is the slowest DLSS mode (native resolution) and the sharpest. OFF costs nothing extra but has no upscaling. |
| **DLSS MODEL** | DEFAULT, AUTO (BY MODE), K, J, M, L | **DEFAULT** | Which DLSS model does the upscaling. DEFAULT is the one the game ships with. AUTO uses NVIDIA's recommendation for the mode: M for Performance, L for Ultra Performance, K otherwise. | Small differences in sharpness and ghosting. The newer models (K, M, L) cost a little more GPU time. |
| **RAY TRACING** | OFF, SOFTWARE, HARDWARE | **OFF** | The game's ray-traced light, shadows and reflections. SOFTWARE runs them in shaders. HARDWARE runs them on the card's RT cores and is still a trial. With OFF, the LIGHT ESTIMATE stands in for them. | **Big GPU cost** either way. HARDWARE also uses a lot more VRAM (above 10 GB at Max). OFF is by far the fastest. |
| **GPU** | AUTO, then each graphics card in the PC | **AUTO** | Which card runs the game on a PC with more than one. AUTO uses the card the monitor is plugged into, otherwise the one with the most memory. | Pick your fastest card if AUTO picks wrong. |
| **FRAME RATE CAP** | NONE, 120, 60, 30 (THE GAME) | **NONE** | The most frames per second shown. 30 is what the console runs at. | A cap that your PC can always reach keeps frame pacing even, the card cooler and quieter. It never raises fps. |

### LIGHTING

These settings exist because, without ray tracing, the game would leave
some places unlit. They make up for what ray tracing would have provided.

| Setting | Options | Default | What it does | Performance |
| --- | --- | --- | --- | --- |
| **LIGHT ESTIMATE** | 0.8, 1, 0.5, OFF | **0.8** | Light for places the game normally lights with ray tracing, made without it. Higher is brighter in shade and indoors. With OFF, rooms and shadows get much darker. | Very small. |
| **GRAY SHADOW LIFT** *(live)* | 0% (OFF) to 100% (MAX), in steps of 10% | **0% (OFF)** | Brightens the darkest pixels of the picture, before the HUD is drawn. For scenes that look too dark on your screen. | None. |
| **NEUTRAL PROBE LIGHT** | ON, OFF | **OFF** | Where the light estimate finds no light, use plain gray light instead of a colored tint. No effect with ray tracing on, or with LIGHT ESTIMATE off. | None. |
| **REFLECTION ESTIMATE** | ON, OFF | **OFF** | Reflections show a stand-in for what they would reflect, instead of just the sky. It can produce odd colors: turn it off if reflections look wrong. | Very small. |
| **FOG CAP** | 0.5, 0.6, 0.75, 1, 1.5, 2, NONE | **1** | The brightest fog and haze may get. Lower keeps fog from glowing. NONE leaves fog as the game makes it. | None. |
| **WATER LIGHT** | OFF, ON | **OFF** | ON lights the water by its depth. OFF makes the water darker and bluer. It is off by default because ON showed dark blocks underwater on some cards. | OFF is a little faster. |
| **FACE RELOCATION AND HEAT HAZE** | LEFT OUT, RUN (SLOWER, SMEARS) | **LEFT OUT** | Two passes of the game: one adjusts faces, the other draws heat shimmer. They are skipped by default because they broke the picture (smears) on some cards. | LEFT OUT is faster. |
| **REPAINTED TEXTURES** | OFF, EVERY FRAME, EVERY 4 FRAMES | **OFF** | How often to look for textures the game redraws without saying so (screens, dynamic signs). More often shows changes sooner. | **Costs CPU time**: EVERY FRAME is the most expensive. OFF uses the normal checks. |

### MEMORY

| Setting | Options | Default | What it does | Performance |
| --- | --- | --- | --- | --- |
| **VIDEO MEMORY LIMIT** | AUTO, 4 GB, 6 GB, 8 GB, 10 GB, 12 GB | **AUTO** | The most video memory (VRAM) the game aims to use. AUTO is what Windows says the card can give. A lower limit leaves room for other programs (browser, recording, Discord), but textures may load later. | Set it **below** your card's size if you get stutters or "out of memory" crashes with apps open. Setting it higher than the card has does not help. |
| **SOFT VIEWS (NO CUT FREEZES)** | ON, OFF | **ON** | Memory that the game maps at two addresses is kept as copies rather than as Windows views, which froze the game at cutscene cuts. | ON avoids freezes. It uses a little more RAM. |
| **TEXTURE NO WAIT** | ON, OFF | **ON** | A texture that is still loading is shown with whatever has arrived instead of the game waiting for all of it. | ON gives **fewer stalls**. A texture may look blurry for a moment. |
| **SKIP BIG COPY-BACKS** | ON, OFF | **ON** | What shaders write into big buffers stays on the card instead of being copied back to the PC every frame. | ON is **faster**. Turn it OFF only to test whether part of the picture is missing. |

### FRAME GENERATION

Frame generation adds frames that are made between the game's own frames.
Motion looks smoother, but the game itself does not run faster, and your
input gets slightly more delay.

| Setting | Options | Default | What it does | Performance |
| --- | --- | --- | --- | --- |
| **FRAME GENERATION** | OFF, 2X, 3X, 4X, 5X, 6X (MOST) | **OFF** | How many frames are shown for each frame the game makes. 2X needs an RTX 40 or later (or FSR 3 or the mod on older cards). 3X and more need an RTX 50. | Raises the **shown** fps, not the game's own fps. It costs some GPU time and VRAM. Works best when the game already reaches 30 fps or more. |
| **FRAME GEN TYPE** | AUTO, DLSS, FSR 3 (OLDER CARDS), FSR 4 (EXPERIMENTAL) | **AUTO** | Which frame generation is used. AUTO picks DLSS on RTX 40 and later, and AMD FSR 3 (2x only) on older cards. FSR 3 needs DLSS upscaling on. | DLSS frame generation paces frames better. FSR 3 works on RTX 20 and 30 cards. |
| **FRAME GEN PAUSED IN MOVIES** | OFF, ON | **OFF** | ON pauses frame generation while the game plays a video. In the open world the game handles a video almost every frame, so ON can leave frame generation off the whole time. | Leave it OFF unless videos look wrong. |
| **MFG UNLOCKER (MOD, RTX 20/30)** | OFF, ON | **OFF** | A third-party mod, not ours, that lets RTX 20 and 30 cards run DLSS frame generation. With ON, it is downloaded from its GitHub at the next start. NVIDIA does not support it: if the game fails, turn it off. | Like DLSS frame generation, on cards NVIDIA does not offer it for. |
| **FORCE 3X ON RTX 40 (MOD)** | OFF, ON | **OFF** | 3x DLSS frame generation on RTX 40 through the same mod. RTX 40 has no flip metering, so pacing is less even than 2x. | More shown frames, less even pacing. |

### DISPLAY AND INFO

| Setting | Options | Default | What it does | Performance |
| --- | --- | --- | --- | --- |
| **WHAT LIMITS FPS (F2)** *(live)* | OFF, ON | **OFF** | A line at the top says what holds your frame rate back (the card, the CPU, or shaders still being built) and what may help. **F2** turns it on or off while playing. | Negligible. The best first step when the game runs slowly. |
| **FPS AT THE TOP** *(live)* | ON, OFF | **ON** | The line at the top of the screen with the frame rate and how long each frame takes. | Negligible. |
| **FPS AND STATS POSITION** *(live)* | TOP LEFT, TOP RIGHT | **TOP LEFT** | Which top corner the fps line and the stats panel sit in. | None. |
| **HDR (TURN ON WINDOWS HDR)** | OFF, ON | **OFF** | ON: the game renders HDR for your screen's brightness. Turn on HDR in Windows first (Win+Alt+B). The menu says what this display can do. OFF: SDR. | Needs HDR on in Windows; otherwise the game stays SDR. |
| **FULLSCREEN (NO BORDER)** | OFF, ON | **OFF** | ON fills the screen with a borderless window. OFF is a normal window you can move and resize. | No real difference. |

### STATS PANEL

**F3** shows or hides the panel while playing. Every row on this page is
*live*.

| Setting | Options | Default | What it does |
| --- | --- | --- | --- |
| **STATS PANEL (F3)** | OFF, ON | **OFF** | The panel of numbers in the top corner. |
| **SEE-THROUGH** | OFF (SOLID), 25%, 50%, 75% | **OFF (SOLID)** | How much of the game shows through the panel's background. The text stays solid. |
| **FPS AND FRAME TIME** | SHOWN, HIDDEN | **SHOWN** | Frames per second, how long a frame takes, and the longest recent frame (stutters show up there). |
| **CONSOLE AND BUILD** | SHOWN, HIDDEN | **SHOWN** | Which console the game runs as, and which build of this program. |
| **RESOLUTION, DLSS, RAYS** | SHOWN, HIDDEN | **SHOWN** | The size drawn and shown, DLSS and its model, frame generation, and which ray tracing runs. |
| **GPU TIME AND DRAWS** | SHOWN, HIDDEN | **SHOWN** | How long the card works on a frame, and how long the game waits for it. A busy GPU means the card limits your fps. Also draws per frame, and draws skipped. |
| **GAME RAM AND VRAM** | SHOWN, HIDDEN | **SHOWN** | Game memory, local GPU memory in use against the Windows budget, and shared GPU memory. **VRAM LIMIT** appears when SandBar is using a lower limit. |
| **CPU USE AND FREE RAM** | SHOWN, HIDDEN | **SHOWN** | How busy the CPU is (the game and the whole PC), free RAM, and how much more can be committed. |
| **PC SPECS (CPU, RAM, GPU)** | SHOWN, HIDDEN | **SHOWN** | Your CPU and its current clock, your RAM (size, speed, sticks), and your GPU and its video memory. Handy for screenshots in bug reports. |
| **GRAPHS** | SHOWN, HIDDEN | **SHOWN** | The last two minutes as graphs: fps, CPU use, RAM, VRAM. |
| **WHAT THE PANEL COSTS** | OFF, ON | **OFF** | How many microseconds the panel itself takes per frame. For testing. |


### CONTROLS

| Setting | Options | Default | What it does |
| --- | --- | --- | --- |
| **CONTROLS** | AUTO, KEYBOARD, GAMEPAD, DUALSENSE (NATIVE) | **AUTO** | AUTO shows controller prompts, or keyboard prompts when MOUSE AND KEYBOARD is on. KEYBOARD makes the game always see keyboard and mouse. GAMEPAD and DUALSENSE are controllers only; DUALSENSE reads a PlayStation 5 controller directly, over USB or Bluetooth. |
| **MOUSE CAPTURE** | OFF, ON | **OFF** | ON keeps the mouse inside the game window and hides the pointer while you play. |
| **MOUSE AND KEYBOARD** | OFF, ON | **OFF** | ON lets you play with keyboard and mouse, with keyboard prompts. The keys are set in KEY BINDINGS (saved in `%LOCALAPPDATA%\victory\bindings.ini`). |
| **KEY BINDINGS** | ENTER OPENS | **(no setting: a button)** | Opens the list of actions and their keys. Pick one, press Enter, then press the new key or mouse button. Needs MOUSE AND KEYBOARD on (and a restart after turning it on). |
| **VEHICLE AUTO-CENTER** *(live)* | OFF, ON | **OFF** | ON swings the camera back behind a vehicle you drive. OFF leaves the camera where you turned it. |
| **ENGLISH KEYBOARD** | OFF, ON | **OFF** | ON uses an English keyboard layout in the game window, so another language's input method does not take the keys. |

None of these change performance.

### TOOLS (SHADERS, SAVES, RESET)

| Setting / action | What it does |
| --- | --- |
| **VICTORY FOLDER** | Where settings, saves, logs and downloads are kept (`VICTORY_HOME`). Default is `%LOCALAPPDATA%\victory`. Pick a drive folder; the next start copies them over and moves the shader cache. A `VICTORY_HOME` set in Windows wins over this. |
| **SHADER CACHE FOLDER** | Where translated shaders and pipelines are kept (`VICTORY_CACHE_DIR`). Default is inside the Victory folder. The next start moves the cache there. |
| **PRELOAD SHADERS (RESTARTS THE GAME)** | Saves, closes the game and builds every shader it knows of before starting again (progress window with Play now / Quit). That can take a while, but afterwards there are far fewer stutters while you play. Press Enter twice to confirm. |
| **CLEAR SHADER CACHE (RESTARTS THE GAME)** | Deletes the built shaders and starts again. Use it if the picture is broken after an update. Expect stutters until the shaders are built again (or preload them). |
| **RESET ALL TO PLAY DEFAULTS** | Deletes your saved settings: the defaults return at the next start. Your game saves are kept. |
| **EXPORT SAVE** | Copies your game save into the `Saves` folder next to the game, as a zip you can share. Your settings are never included. |
| **IMPORT SAVE** | Loads a save from that `Saves` folder. |

These rows are on every page:

| Action | What it does |
| --- | --- |
| **CLOSE** | Closes the menu. Changes are already saved. |
| **SAVE AND CLOSE GAME** | Saves the settings and quits. Progress since your last in-game save is lost. |
| **SAVE AND RESTART NOW** | Saves the settings and restarts the game so they apply now. Progress since your last in-game save is lost. |
| **SAVE FOR NEXT START** | Saves the settings for the next start (changes are saved as you make them anyway). |

### ADVANCED (FOR TESTS)

These rows switch parts of how the console's work is translated for your PC.
**The defaults are the tested, fastest settings for most PCs.** Change one
only to test a problem, and change it back if nothing improves.

| Setting | Options | Default | What it does | Performance |
| --- | --- | --- | --- | --- |
| **EARLY DEPTH TEST** | ON, OFF | **ON** | Pixels hidden behind others are dropped before they are colored, as on the console. | ON is **faster**. OFF is only for tests. |
| **RELAY (SPEED, TRIANGLES)** | 2, 1, 0 OFF | **2** | Sends the game's drawing work to the card from a separate thread. Higher stages are faster. On some PCs they can show broken triangles: lower it if they do. | 2 has the least **CPU** time. |
| **CARD STEPS** | 2, 1, 0 OFF | **2** | Steps that used to make the CPU wait for the card are done on the card, in order. Lower it if the picture breaks. | 2 is **faster** (less CPU waiting). |
| **CONSTANTS AFTER PLACED COPIES** | OFF, ON | **OFF** | A fill that reads what a copy just wrote takes it from the card instead of waiting. | Faster on some PCs. A test. |
| **NARROW GPU BARRIERS** | OFF, ON | **OFF** | The waits between pieces of GPU work cover only what is used instead of everything. | Can be faster. Turn it OFF if the picture breaks. |
| **INDIRECT BATCH** | 2, 1, 0 OFF | **2** | Draws the game lets the card work out are sent in batches. Higher stages batch more. Lower it if parts of the picture go missing. | 2 is **faster** (less CPU). |
| **CARD COMPARES FROM (KB)** | 64, 1024 | **64** | The smallest game buffer whose changes are checked on the card instead of the CPU. 64 checks more buffers on the card. | 64 uses **less CPU**, a little more **VRAM**. |
| **CONSTANTS HEAP IN PLACE** | OFF, ON | **OFF** | The game's small graphics heap lives in card memory directly instead of as copies. | A test. Turn it OFF if the picture breaks. |
| **THIN LISTS** | ON, OFF | **ON** | The game's drawing calls are recorded on this program's own threads. Frame generation needs this or ASYNC SUBMIT. | Usually **faster**. |
| **JOIN PARTS** | 8, 1 (OFF) | **8** | How many parts of the game's work are sent to the card as one. 8 sends fewer, bigger pieces. | 8 uses **less CPU**. |
| **ASYNC SUBMIT (FRAME GEN WITHOUT THIN)** | OFF, ON | **OFF** | Work for the card is sent from a separate thread, in order. Lets frame generation run with THIN LISTS off. | Only needed with THIN LISTS off. |

### Quick advice

- **Slow?** Turn on WHAT LIMITS FPS (F2) first.
  - If it says **the card (GPU)**: turn RAY TRACING off, then lower RESOLUTION or use DLSS QUALITY/PERFORMANCE, then try SERIES S.
  - If it says **the CPU**: SERIES S helps the most. Resolution and DLSS help little, and frame generation smooths the motion without speeding up the game.
- **Stutters in the first minutes of a new version**: TOOLS > PRELOAD SHADERS.
- **Stutters or crashes with an 8 GB card**: use SERIES S, keep RAY TRACING off, and set VIDEO MEMORY LIMIT a little under your card's size.
- **Too dark**: raise LIGHT ESTIMATE to 1, or use GRAY SHADOW LIFT.
- **Odd colors in reflections**: turn REFLECTION ESTIMATE off.
- **Picture broken after an update**: TOOLS > CLEAR SHADER CACHE, then RESET ALL TO PLAY DEFAULTS if it is still broken.

## VICTORY_ settings (advanced)

Everything F1 changes, and much more, is a `VICTORY_...` line. **Most players only need F1.**

**How to change one:**

- Add `VICTORY_NAME=value` to `%LOCALAPPDATA%\victory\sandbar-settings.txt`, or
- `victory.exe --set VICTORY_NAME=value` (repeat `--set` for more).
- A Windows environment variable wins over both. Restart after changing.

Memory-model switches (card pools, mirrors, coherent ranges) and how to turn
one off: [docs/memory.md](docs/memory.md). DLSS / frame gen:
[docs/dlss.md](docs/dlss.md). Broader control notes: [docs/settings.md](docs/settings.md).

## What SandBar brings

- **Launcher** — SandBar WPF app (`launcher/`): game folder, firewall
  containment, launch settings. Double-click `victory.exe` opens it.
  In-game settings / saves / caches under `%LOCALAPPDATA%\victory`.
- **Cardpool / ReBar** — title memory on the card over resizable BAR (Win11 24H2+,
  RTX 30+, ReBar). Without that, the game still runs without the pools.
- **DLSS and frame generation** — including FSR 3 and optional MFG Unlocker on older RTX.
- **F1 / F3** — full settings menu and stats panel (guide above).
- **Preload UI**, folder picks, save export/import, mouse/keyboard and pads.

## Where it stands

One PC: **RTX 3080 10 GB with ReBar**, Ryzen 9 7900X3D.
Details: [docs/memory.md](docs/memory.md#measured-results).

| Profile | Before | Now |
| --- | --- | --- |
| Series S, 720p, no DLSS | 21.7–22.7 fps | **28.9 fps** |
| Series X, DLSS Perf → 1440p | | ~**21 fps** |
| Series X, DLSS Quality → 1440p | hang risk in 0.3.0 | **23–24 fps** |

~7.1 GB VRAM / 18.5 GB RAM in that scene. Please report your card and fps.

**Known issues:** ReBar placement still new; some faces may load gray; smeared /
sky-only reflections being looked into; no RT by default; first run of a new
build stutters until shaders build; `victory.exe` unsigned (AV false positives).
More: [docs/troubleshooting.md](docs/troubleshooting.md).

## Building from source

Needs [Rust](https://rustup.rs) and VS Build Tools with "Desktop development with C++".

```powershell
git clone https://github.com/SandBar-developer/VIctory-SandBar
cd VIctory-SandBar
cargo build --release --locked -p victory
.\Get-NVIDIA-DLSS.cmd   # once: NVIDIA Streamline / DLSS (~70 MB)
.\Get-D3D12.cmd         # once, Windows 10 only
.\target\release\victory.exe play 'D:\Games\MyDump\game_scarlett_master.exe'
.\scripts\verify.ps1 -Fast     # local loop (skips victory-shader + 2nd clippy)
.\scripts\verify.ps1 -Smoke    # app crates only (~lib tests)
.\scripts\verify.ps1           # full gate before you push
```

Script launcher options, Steam, rig launcher:
[docs/launcher.md](docs/launcher.md), [docs/rig-launcher.md](docs/rig-launcher.md).

## Docs

| Doc | What |
| --- | --- |
| [docs/settings.md](docs/settings.md) | F1 / controls / pads |
| [docs/memory.md](docs/memory.md) | Cardpool / ReBar model |
| [docs/dlss.md](docs/dlss.md) | DLSS, FG, MFG Unlocker |
| [docs/troubleshooting.md](docs/troubleshooting.md) | Common errors |
| [docs/launcher.md](docs/launcher.md) | Steam, script launcher |
| [docs/architecture.md](docs/architecture.md) · [docs/findings.md](docs/findings.md) · [docs/windows-memory.md](docs/windows-memory.md) · [docs/crash-addresses.md](docs/crash-addresses.md) · [docs/linux-proton.md](docs/linux-proton.md) | Deeper notes |

## Credits

A tree of other people's work with a little on top.

- **trustno1-coder** / [VIctory-NVIDIA / Darner](https://codeberg.org/TrustNo1-Coder/VIctory-NVIDIA) — play app and settings surface this fork continues.
- **[foxhound](https://github.com/readmet3xt-lab/foxhound)** → **[VIctory](https://github.com/Marvisak/VIctory)** and the forks foxhound names (fxceless, 7900XTX, cool_fox, DexNom, Belobug, …).
- **[lobomfz/VIctory-xmem](https://github.com/lobomfz/VIctory-xmem)** — inspiration for SandBar's cardpool / ReBar model (no code reused).
- Save-sharing testers: [DueTonight](https://github.com/DueTonight), [mikan123pro](https://github.com/mikan123pro).
- Detail of what carried over: [docs/findings.md](docs/findings.md#what-victory-sandbar-carries-from-earlier-victory-forks).
- NVIDIA Streamline / DLSS / Reflex are NVIDIA's, loaded at run time.
- Much of this fork was written with [Claude Code](https://claude.com/claude-code).

## License

GPL-3.0-or-later, as VIctory and foxhound. See [LICENSE](LICENSE);
[docs/asset-policy.md](docs/asset-policy.md) names the one file not covered.
NVIDIA's, AMD's and Microsoft's files are fetched at run time under their own
licences and are not part of this repository or its releases.
