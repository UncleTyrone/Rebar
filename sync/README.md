# Rebar is larp, renamed

Rebar's code is the [larp](https://github.com/larpcity/larp) tree under Rebar's names (`larp` to `rebar`,
`LARP` to `REBAR`, `Larp` to `Rebar`, and larp's repository URLs to `UncleTyrone/Rebar`). The only things
that are Rebar's own are `launcher/` and this `sync/` folder. Nothing else in the tree may differ from the
renamed larp, so that larp's changes merge without conflicts.

## Branches

| Branch | What |
|---|---|
| `larp-upstream` | One commit per synced larp commit: the renamed tree, produced only by `sync/larp-sync.py`. Never edit it by hand |
| `main` | `larp-upstream` merged in, plus `launcher/` and `sync/` |
| tag `rebar-pre-larp` | The previous Rebar (Darner-based) code, kept for reference |

## Taking a larp change (new commits, or a PR)

```powershell
git -C <larp clone> fetch origin                    # or: gh pr checkout <n> in the clone
git worktree add _temp\wt\up larp-upstream          # once
git -C _temp\wt\up merge -s ours --no-commit <ref>      # larp's real commit becomes an ancestor (see below)
python sync\larp-sync.py <larp clone> <ref> _temp\wt\up   # ref: origin/main, or a PR head
git -C _temp\wt\up add -A
git -C _temp\wt\up commit -m "larp <short sha> renamed"
git merge larp-upstream                             # in the main tree
```

The `merge -s ours --no-commit` step matters: it makes larp's own commit an ancestor of `larp-upstream` (and so of
`main`), while the tree stays the renamed one. Without it GitHub shows the fork as "N commits behind larpcity:main"
(the renamed commit is not larp's commit). Check with `git rev-list --left-right --count <ref>...main`: the left
number must be 0.

A PR can go onto `larp-upstream` as a side branch first (`git worktree add -b larp-pr-N ...`, sync the PR
head there) and be merged into `main` alone; because the sync is a pure function of the larp commit, a later
sync of larp's `main` that contains the same PR merges cleanly.

## Rules

- Change larp-owned files only by syncing. A fix Rebar needs goes to larp as a PR first, then comes back.
- Rebar-only code stays out of larp's files. `launcher/` talks to `rebar.exe` through its command line and
  environment only (`REBAR_*`), never by editing larp sources.
- Credit: larp is GPL-3.0-or-later and a modified VIctory; keep `LICENSE` and its README credits as synced.

## Rebar's touch points in larp-owned files

Everything Rebar-specific lives in new files (`launcher/`, `sync/`, `apps/rebar/build_rebar.rs`,
`apps/rebar/build_winres.rs`, `apps/rebar/src/launcher_ui.rs`). Exactly three larp files carry Rebar lines;
a merge conflict can only come from larp editing the same spot:

| File | Rebar lines |
|---|---|
| `apps/rebar/build.rs` | `mod rebar_build;` (path `build_rebar.rs`) and one call, `rebar_build::run()`, at the top of `main` |
| `apps/rebar/src/main.rs` | `mod launcher_ui;` and, first in `main`, `if launcher_ui::wanted() { return launcher_ui::run(); }` |
| `AGENTS.md` | One section appended at the end ("Rebar: renamed larp, and how larp changes are taken (sync)"): these sync steps for agents |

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
