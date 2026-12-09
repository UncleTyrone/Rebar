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
larp's name at origin's own `main` once that contains larp's tagged commit (never at larp's commit or an older
Rebar one: a pushed tag runs the workflows of the commit it names, and those trees still have larp's Codeberg
and Radicle mirrors; origin's `main` is published already, so nothing unpushed goes out). A tag origin's `main`
lacks waits for the owner's next push of `main`. Never forced; `-NoPushTags` turns it off (owner's decision
2026-12-07). `-NoFetch` skips both fetches and the tag push,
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
## Rules

- Change larp-owned files only by syncing. A fix Rebar needs goes to larp as a PR first, then comes back.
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

## Rebar's touch points in larp-owned files

Everything Rebar-specific lives in new files (`launcher/`, `sync/`, `apps/rebar/build_rebar.rs`,
`apps/rebar/build_winres.rs`, `apps/rebar/src/launcher_ui.rs`). Exactly three larp files carry Rebar lines (plus the version, below);
a merge conflict can only come from larp editing the same spot:

| File | Rebar lines |
|---|---|
| `apps/rebar/build.rs` | `mod rebar_build;` (path `build_rebar.rs`) and one call, `rebar_build::run()`, as the **last** line of `main` (after `replacements()`, so the pack holds the shaders just compiled) |
| `apps/rebar/src/main.rs` | `#![cfg_attr(windows, windows_subsystem = "windows")]` (no console flash on double-click; CLI calls `launcher_ui::attach_console_for_cli()`); `mod launcher_ui;` and, first in `main`, `if launcher_ui::wanted() { return launcher_ui::run(); }` followed by `launcher_ui::attach_console_for_cli();` then `launcher_ui::use_embedded_shaders();` |
| `AGENTS.md` | One section inserted before larp's first section ("0. Rebar: renamed larp, and how larp changes are taken (sync)"): these sync steps for agents. Not at the end, because larp appends there |

**Version.** larp's `Cargo.toml` says `version = "0.1.0"` and its releases exist only as git tags, so Rebar sets
`[workspace.package] version` in `Cargo.toml` (and the matching `rebar*` entries in `Cargo.lock`) to the larp
release it has taken (now `1.3.0`, tag `v1.3.0`). The launcher (status bar), `rebar.exe --version`,
the `builds\rebar-<version>-release` folder and `launcher\tests\Core.Tests.ps1` all read that one number. After taking
a new larp release tag (`git fetch upstream --tags`), set the number, run `cargo build --release -p rebar` once so
`Cargo.lock` follows (`build.ps1` uses `--locked`), then `build.ps1`. A merge can conflict there only if larp edits
that line.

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
