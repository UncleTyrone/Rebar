# Rebar is larp, renamed

Rebar's code is the [larp](https://github.com/larpcity/larp) tree under Rebar's names (`larp` to `rebar`,
`LARP` to `REBAR`, `Larp` to `Rebar`, and larp's repository URLs to `UncleTyrone/Rebar`). The only things
that are Rebar's own are `launcher/`, `bat/`, `scripts/`, this `sync/` folder, `.github/workflows/rebar-mirror.yml`, `README.md` and `docs/images/` (plus the few lines listed below). Nothing else in the tree may differ from the
renamed larp, so that larp's changes merge without conflicts.

## Branches

| Branch | What |
|---|---|
| `main` | The renamed larp, with larp's own commits recorded as ancestors, plus Rebar's own files (`launcher/`, `bat/`, `scripts/`, `sync/`) |
| remote `upstream` | `larpcity/larp` (read only) |
| remote `origin` | `UncleTyrone/Rebar` |

There is no long-lived sync branch. Each larp commit that is taken becomes two commits on `main`: the renamed tree
(`larp <sha> renamed`, produced only by `sync/larp-sync.py`, never edited by hand; it also has larp's real commit as
a second parent) and the merge of it (`Merge larp-upstream: larp <sha> (<subject>)`). The next sync starts from the
renamed commit of the latest `Merge larp-upstream` merge, which `take-larp.ps1` finds by itself.

## Taking a larp change (new commits, or a PR)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-larp.ps1                 # larp's main
powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-larp.ps1 -Ref <ref>      # a PR head or another larp ref
```

`take-larp.ps1` needs a clean `main`. It fetches `upstream`, branches and tags (larp's releases exist only as
tags; it names the new ones, and leaves alone, with a warning, any larp tag whose name Rebar already uses for
another commit), and builds the renamed commit in a temporary work tree under
`%TEMP%` (outside the repository), merges it into `main` and removes the work tree. Then it pushes to `origin` each larp tag origin lacks, under
larp's name at origin's own `main` (never at larp's commit or an older Rebar one: a pushed tag runs the
workflows of the commit it names, and those trees still have larp's Codeberg and Radicle mirrors; origin's
`main` is published already, so nothing unpushed goes out). A mainline tag waits until origin's `main`
contains that commit; a release/channel tag that never lands on larp's main is mirrored at origin's tip as
soon as origin has one. Tag push also runs when `take-downstream.ps1 -Continue` finishes a stopped rename
merge (the path that used to skip it). Never forced; `-NoPushTags` turns it off (owner's decision
2026-12-07). `-NoFetch` skips fetches only (tag push still runs unless `-NoPushTags`);
`-NoMerge` stops after the renamed commit and leaves the work tree. No branch is pushed. By hand, the same steps are:

```powershell
git fetch upstream; git fetch upstream --tags         # or fetch a PR: git fetch upstream refs/pull/<n>/head:refs/remotes/upstream/pr-<n>
git worktree add --detach <dir> <last renamed commit> # second parent of the latest "Merge larp-upstream" merge
git -C <dir> merge -s ours --no-commit <ref>          # larp's real commit becomes an ancestor (see below)
python sync\larp-sync.py . <ref> <dir>                # prints "larp <sha> -> <dir>: N files"
git -C <dir> add -A
git -C <dir> commit -m "larp <short sha> renamed"
git merge <new commit> -m "Merge larp-upstream: larp <short sha> (<subject>)"   # on main
git worktree remove <dir>
```

The `merge -s ours --no-commit` step matters: it makes larp's own commit an ancestor of `main`, while the tree stays the
renamed one. Without it GitHub shows the fork as "N commits behind larpcity:main" (the renamed commit is not larp's
commit). Check with `git rev-list --left-right --count upstream/main...main`: the left number must be 0.

A PR can be taken on its own (`-Ref` its head); because the sync is a pure function of the larp commit, a later sync
of larp's `main` that contains the same PR merges cleanly.
## The downstream (larp plus a second source)

Rebar also follows one downstream project of larp: a fork that changes the engine for speed (submission path,
descriptors, shader translation, replacement shaders, audio, input). `sync/downstream.json` says which (its URL is
base64 there, as the guard is, so no file names it). Since 2026-12-09 Rebar's `main` is not larp renamed but the
**combined line** renamed: larp under larp's names with the downstream merged in.

| Ref | What |
|---|---|
| `refs/downstream/source` | the downstream's branch as fetched (local only, never pushed) |
| `refs/downstream/mirror` | its history mirrored by `sync/downstream.py mirror`: every commit with the same tree, author, committer and dates, the root's parent set to `base` (larp's initial import, the snapshot the downstream started from, so git finds a merge base with larp), the message cleaned by `message_rules` and ended with `Downstream-Commit: <sha>`. A pure function of the source: mirroring again gives the same ids, and a clone without the ref finds the copies in `main`'s history by their trailers. |
| combined line | merges, in larp's names: `Merge larp <sha>` and `Merge downstream <sha>`. Each is an ordinary git merge, so the downstream's commits and larp's are both ancestors. |

One command takes both sources:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-downstream.ps1                 # larp's main + the downstream's main
powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-downstream.ps1 -LarpRef v1.3.2  # another larp ref
powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-downstream.ps1 -Continue       # after resolving conflicts
powershell -NoProfile -ExecutionPolicy Bypass -File sync\take-downstream.ps1 -Abort          # drop a stopped merge
```

`take-larp.ps1` hands over to it whenever `sync/downstream.json` exists, so menu entry 3 does the same; renaming larp
alone would drop the downstream's changes.

1. It fetches larp and the downstream and mirrors the downstream's new commits.
2. It finds the combined commit `main` took last (second parent of the renamed commit of the latest
   `Merge larp-upstream` merge) and, in a work tree at `%TEMP%\rebar-downstream`, merges larp's ref into it, then the
   mirror's tip (each only if new). Paths under `drop` are never taken from the **downstream** step only (larp
   updates under those paths, including `.github/workflows/` and `scripts/`, are kept). The downstream's own
   launcher, scripts, workflows, issue forms, changelog and README are put back as the combined line has them.
3. **A merge git cannot finish stops the command** (exit 2) with the merge staged in that work tree and the list of
   files with conflicts (`U`) or with markers left (`M`, including a lone `=======` line). Resolve them there by the
   rules below, then run it again with `-Continue`: it stages the files whose markers are gone, checks again,
   commits the merge and goes on. git rerere is on; preimages are also copied to
   `%LOCALAPPDATA%\rebar\rr-cache` so the next run on this machine imports them (the cache is too large to commit).
4. The new combined commit is kept at `refs/downstream/combined` until rename succeeds, then goes to
   `take-larp.ps1 -Ref <it> -Combined`: renamed by `larp-sync.py` (with `sync/patches`, CUT, SCRUB), recorded with
   `merge -s ours` and merged into the checked-out branch. A patch failure or a rename-merge conflict leaves that
   state; fix the patches (or resolve the branch) and `-Continue`. When both sides are already up to date the
   command still runs the tag fetch/push path through `take-larp`.
5. Before renaming, `sync/check-patches.ps1` can dry-check every patch against the combined tip (larp names).

Resolving the combined line (the owner's decisions, 2026-12-09; full brief: `D:\GTA 6\handoff\port\BRIEF.md`):

- Everything the downstream does goes in and is on, as it ships it (the owner: it is consistently faster than larp).
- Every larp change stays. Where both did the same thing (the downstream ported a larp PR that larp merged its own
  way), larp's version stays and the downstream's copy goes, unless the downstream's change is a clear superset
  (then combine, larp's structure first).
- Where the two truly conflict in behaviour: keep the downstream's behaviour on larp's current code structure.
- Replacement shaders: start from the downstream file and carry larp's later interface (`view_heap_layout.hlsli`,
  heap-2097152, static samplers). Do not resurrect mesh replacements the downstream later retired.
- Not taken: its branding (larp's names stay, so the rename makes them Rebar's), its updater, download mirror,
  links, launcher, scripts and issue forms. Its launcher's features are ported into Rebar's own `launcher/`.
- Credit is by authorship: the mirrored commits keep their authors. No file names the downstream or the projects it
  credits (the guard of `sync/scrub.json` covers them; `sync/scrub-check.py` fails on any).
- The resolutions are in the combined line's merge commits, which are Rebar's own; the renamed files are still
  never edited by hand. Patches in `sync/patches` are against the **combined** tree in larp's names (regenerate
  with `check-patches.ps1` after a tip that drifts).

## Rules

- Change larp-owned files only by syncing (larp's, the downstream's, and the combined line's merge resolutions). A fix
  Rebar needs goes to larp as a PR first, then comes back, or is carried as a `sync/patches` patch (owner's fork).
- Rebar-only code stays out of larp's files. `launcher/` talks to `rebar.exe` through its command line and
  environment only (`REBAR_*`), never by editing larp sources.
- Licence: larp is GPL-3.0-or-later; keep `LICENSE` as synced.

## Files kept or left out

Four rule tables in `larp-sync.py` (and `sync/scrub.json`) are about single larp files, by larp's path:

- `FILE_KEEP`: names that stay larp's in one file. Empty now.
- `DROP`: larp files that Rebar does not take at all, so a later larp change to them can never conflict:
  - `.github/workflows/mirror.yml` (pushes to larp's Codeberg repository with larp's `CODEBERG_TOKEN`), replaced by
    Rebar's `.github/workflows/rebar-mirror.yml`, which pushes the branches and tags, and copies each published
    GitHub release (notes and assets), only to `MIRROR2_URL` with `MIRROR2_TOKEN` (repository secrets; without both
    it skips);
  - `.github/workflows/radicle-mirror.yml` (Radicle P2P Mirror: larp's Radicle repository, larp's node identity);
  - `.github/workflows/pr-guardrails.yml` (PR Guardrails) and `.github/workflows/pr-group-related.yml` (Related PR
    Grouper), removed by the owner on 2026-12-07, with the guardrails test `.github/tests/pr-guardrails-cache.test.cjs`.
    `tools/pr-groups/` stays (larp's), unused.
  - `README.md`: Rebar writes its own (owner's request, 2026-12-08): the logo, section banners themed on it and the
    launcher's screenshots, all in `docs/images/readme/` (made by `scripts/build/readme-art.py`; the owner's original
    screenshots stay out of git, `docs/images/.gitignore`). larp edits its README almost daily, so a patch would not
    hold. The text began as larp's README of `d0522978`; larp's later README changes are not taken.
- `CUT`: exact blocks removed from one larp file, before renaming. Each must occur exactly once, or the sync stops
  with an error naming the block (larp changed it: update the rule). It removes the `ci.yml` step that ran the
  guardrails test.
- `SCRUB` (`sync/scrub.json`): other projects are never named in Rebar (owner's decision, 2026-12-08). Each rule
  replaces a block of whole lines of one larp file (larp's text, after the patches and `CUT`, before renaming); it
  names the block by a hash of its lines, so the file never spells out what it removes. Then a guard (a pattern kept
  base64-encoded in the same file) reads every text file, and a name still there stops the sync with its file and
  line: add a rule with `python -I sync/scrub-rule.py <larp ref> <larp path> <first> <last> [<replacement file>]`
  and run the sync again. A rule whose lines larp changed matches nothing; the sync counts those. `verify.ps1`
  runs the same guard over every tracked file of the repository.
- `sync/patches/*.patch`: Rebar's own engine changes, as unified diffs against larp's tree in larp's names (make
  one with `git diff` in a larp worktree). Applied in name order, before `CUT` and the renaming, so every sync
  carries them; one that no longer applies stops the sync with git's message (larp changed those lines: redo the
  patch against the new larp, never edit the renamed files). Kept LF (`sync/patches/.gitattributes`).
  - `0001-uncapped-frame-rate.patch`: a frame-rate cap above 60 (`REBAR_FRAME_RATE`, up to 1000 = no cap)
    shortens the frame clock's interval to `1 / cap`. The title is told of one 60 Hz display and never asks
    for less than 16.7 ms itself (owner's request, 2026-12-07).
  - `0002-frame-generation-line-in-release.patch`: frame generation's figures (frames generated and presented a
    second, the title's own frames, what was presented as it is and why) go in every build's log at info, with
    the frame line every five seconds; larp gives them only in a diagnostics build (2026-12-07, to see whether
    DLSS frame generation shows its frames in a player's log). Streamline's line too (presents a title frame,
    frames DLSS-G showed, its status), and a warning once when DLSS-G's state cannot be read after a present.
  - `0003-fps-line-fg-after-its-rate.patch`: the painted FPS line (`REBAR_PERF_OVERLAY=mini`) reads
    "60 FPS 120 FG", the rate frame generation shows before its label as the title's rate is, all of it in
    white (larp: "60 FPS FG 120", labels and the shown rate in colour; owner's request, 2026-12-08).
  - `0004-streamline-module-frame-generation.patch`: when the Streamline module comes up it owns DLSS
    frame generation (init, the factory proxy, the frame's tags and Reflex markers). The interposer path
    stays for an explicit backend when the module did not come up, and keeps frame generation on
    through a short untagged stretch so a fade does not turn it off on the first present. The module
    looks for its files in `REBAR_STREAMLINE_DIR`, then `REBAR_DLSS_PATH`, then `streamline` beside
    the program. The combined tree had started both and let the interposer drive frame generation
    (2026-12-10).
  - `0005-unmake-shown-takes-the-slot-lock-once.patch`: `HostHeap::unmake_shown` took the slot's lock twice
    (larp's stripe lock and the downstream's slot lock merged side by side), and a world entry that released
    a texture hung the submitting thread on it for good (2026-12-10; found from the stall watcher's stacks).
  - `0006-frame-generation-output-ceiling.patch`: with frame generation on, the title's frame clock slows so
    that the pictures shown (the title's frame and what is generated to it) stay within 1000 a second, the
    menus included (owner's request, 2026-12-10).
  - `0007-merge-losses-restored.patch`: what the audit of the combined line found lost between the two sides:
    a retired resource's views are forgotten (`let_go`, `drop_retired`), a list with draws or dispatches recorded
    is not skipped as empty, open PIX events are closed before a list closes, the fill wait's counters, the
    `timing_on` gate, `REBAR_SKIP_PIPELINES` leaves culled shaders alone, DLSS's card names, the vignette,
    aim-vignette and dark-edges rows with their variables, `REBAR_MODS_DIR` and `REBAR_PROMPTS=0`, and vehicle
    setup once (2026-12-10).
  - `0008-audit-restorations.patch`: the rest of the audit (`handoff/audit`) of the combined line against both
    sides, as a diff of the files it touches from the combined tree with 0001-0007 applied to what main holds
    (so it also carries the post-merge fixes main had made directly in those files): the write-watch journal's
    cold-skip marks, epoch/clean-span skips, dirty 4 KiB sub-pages and published-block bitmap; the pipeline-blob
    disk index and writer threads; the interleaved copy-run path and the fed-heap queue spare; small pages that
    starve; the XMA dry hold, frame cursor, two decoder threads and the 60 ms lead; dstorage's staging variable;
    boats and wheelchairs as seats, env over bindings.ini for vehicles, the map owned by mouselook; the
    DualSense touchpad on the map; shader: LDS init of thread (0,0), perm lowering, the mbcnt lane number,
    signaling NaN constants, lane-varying ops never uniform, threading before split joins; DLSS: model folder,
    preset range, jitter word, NGX log level, result names, first-evaluation reset, card row; six frame-input
    copy slots (2026-12-10). Not carried: sharded journals and off-lock VirtualProtect (a design of their own),
    the medium overlay panel's worker.
  - `0009-opus-converter-and-simplify-cfg.patch`: the phone-call Opus converter (`Stream`, `Converter`,
    `XApuConnect` processes 2 and 3, the #2036 guard) in `apu.rs` and the `simplify_cfg` pass in
    `bitcode/opt.rs` (2026-12-10).

## Rebar's touch points in larp-owned files

Everything Rebar-specific lives in new files (`launcher/`, `sync/`, `apps/rebar/build_rebar.rs`,
`apps/rebar/build_winres.rs`, `apps/rebar/src/launcher_ui.rs`). Exactly three larp files carry Rebar lines (plus the version, below);
a merge conflict can only come from larp editing the same spot:

| File | Rebar lines |
|---|---|
| `apps/rebar/build.rs` | `mod rebar_build;` (path `build_rebar.rs`) and one call, `rebar_build::run()`, as the **last** line of `main` (after `replacements()` and `build_id()`, so the pack holds the shaders just compiled) |
| `apps/rebar/src/main.rs` | `#![cfg_attr(windows, windows_subsystem = "windows")]` (no console flash on double-click; CLI calls `launcher_ui::attach_console_for_cli()`); `mod launcher_ui;` and, first in `main`, `if launcher_ui::wanted() { return launcher_ui::run(); }` followed by `launcher_ui::attach_console_for_cli();` then `launcher_ui::use_embedded_shaders();` |
| `AGENTS.md` | One section inserted before larp's first section ("0. Rebar: renamed larp, and how larp changes are taken (sync)"): these sync steps for agents. Not at the end, because larp appends there |

**Version.** larp's `Cargo.toml` says `version = "0.1.0"` and its releases exist only as git tags, so Rebar sets
`[workspace.package] version` in `Cargo.toml` (and the matching `rebar*` entries in `Cargo.lock`) to the larp
release it has taken (now `1.3.1-rc.4`, larp tag `v1.3.1-rc.4`). The launcher (status bar), `rebar.exe --version`,
the `builds\rebar-<version>-release` folder and `launcher\tests\Core.Tests.ps1` all read that one number. After taking
a new larp release tag the number is set **automatically**: `take-larp.ps1` runs `sync\bump-version.ps1` after every sync
(merged or already contained). It reads larp's tags from `upstream` (ls-remote, so release tags that are not on larp's
main count), takes the newest mainline one (`vX.Y.Z` or `vX.Y.Z-rc.N`; channel and test tags such as `v1.3.1-amd-rc.4`
or `v1.3.1-rc.3-test1` are ignored; a release outranks its candidates), and if it is newer than the workspace version
edits `Cargo.toml` and the `rebar*` entries of `Cargo.lock` and commits them by path as
`version: <semver> (larp tag v<semver>)`. It only ever raises the version. Run it alone with `sync\bump-version.ps1`
(`-Check` only reports). Then run `build.ps1` (`--locked` finds `Cargo.lock` already in step). A merge can conflict
there only if larp edits that line.

**Two tag kinds.** (1) Plain **`v*`** tags: what `take-larp.ps1` pushes when origin lacks them (larp history mirrors;
never a product download). (2) **`Rebar-v*`** tags: what you create when publishing a Rebar release
(`Rebar-v` + workspace version, e.g. `Rebar-v1.3.1-rc.3`). The updater and README only look at `Rebar-v*`.

**A release is `rebar.exe` alone.** `build_rebar.rs` packs into the exe the launcher, larp's `docs/launchers` files (as `reference/`), `scripts/get/get-*.ps1` (flat, where the launcher looks for `get-runtimes.ps1`) and the compiled replacement shaders (`target/shader-replace`, all subfolders). The launcher unpacks to `%LOCALAPPDATA%\rebar\launcher`; `use_embedded_shaders` unpacks the shaders to `%LOCALAPPDATA%\rebar\shader-replace\<stamp>` and sets `REBAR_SHADER_REPLACE`, but only when that variable is unset and no `shader-replace` folder sits beside the exe (or one or two folders above it), so a shipped folder, a dev tree and an explicit setting all win. `build.ps1` leaves only `rebar.exe` in `builds\rebar-<version>-release`. The `.bat` launchers stay in `bat\` of the repository and are not shipped. Two owner-supplied files are packed when present at build time and never committed (`launcher/.gitignore`): `launcher/data/known-good.json` (the game file list for the launcher's Hash Check; a copy is in `sources\key\Whiplash\Whiplash-Launcher\data\`) and `launcher/ui/intro/media/startup-music.mp3`. Without them the launcher says so and goes on. Never run `cargo fmt` on `apps/rebar`: larp's files are not rustfmt-formatted.

What they give: `rebar.exe` with no arguments (a double-click) or `rebar.exe launcher` opens the launcher
that is packed into the exe (extracted to `%LOCALAPPDATA%\rebar\launcher`), and the exe carries the Rebar
icon (`launcher/ui/Rebar.ico`) and version info. The pack also includes larp's own recommendation files
(`docs/launchers/*.bat`, `docs/environment-variables.md`) under `reference\`, which the launcher reads for
its startup flags, so those follow larp after every sync.

## Launchers and scripts

- larp's own `.bat` launchers stay exactly where larp keeps them (`docs/launchers/`, untouched by the sync apart
  from the rename). Rebar adds ONE unified launcher in `bat/` (`Rebar.bat`, `Runtimes.bat`, `lib/`), which reads
  larp's flags from `docs/launchers/` at run time (from `reference\` in a package), as does the WPF launcher. When
  larp changes one of those files, the next sync updates the flags with no Rebar edit.
- `scripts/` is Rebar's: `scripts/build/` (`build.ps1`, `verify.ps1`: larp's CI steps) and `scripts/get/`
  (`get-*.ps1`: fetch D3D12 Agility, DLSS, FSR, MFG only when they are not already supplied). `build.ps1` packages
  `bat/`, `docs/launchers/` (as `reference\`) and `scripts/get/` next to `rebar.exe`.
