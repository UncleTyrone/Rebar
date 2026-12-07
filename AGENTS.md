# AGENTS.md — Contributor & AI Agent Rules for `UncleTyrone/Rebar`

Keep work focused, verified, and lightweight. All AI agents (Claude Code, Codex, Cursor, Copilot, custom harnesses) and contributors must follow these rules before creating issues, opening PRs, or posting reviews.

## 1. Hard Invariants (Never Violate)
- **PR #376 PSO blob scoping (`crates/rebar-gpu/src/pipeline/blobs.rs`):** Never weaken native Windows per-adapter / per-driver / per-PIX scoping. `legacy_windows_blobs_are_ignored_and_incomplete_identity_reuses_only_memory` must pass.
- **Platform gating (`CONTRIBUTING.md` Rule 2):** AMD-only and Linux/Wine-only workarounds must be gated behind `is_amd()` / `on_wine()` or target `amd-test` / `linux-test` — never break Windows NVIDIA `main`.
- **No binaries or copyrighted assets:** Never commit `.exe`, `.dll`, `.pdb`, `.zip`, game dumps, proprietary SDKs, or trademarked game titles.
- **Pure LF on `linux/*`:** Every `linux/*.sh` and `linux/*.env` file must be pure LF (`0` CR bytes) and pass `bash -n`.
- **Valid `locales/*.json`:** Every locale file must parse as valid UTF-8 JSON (checked in Hygiene CI).
- **Shader cache & milestones:**
  - `Cache: NONE` (does not touch `crates/rebar-shader/`, `shaders/`, `crates/rebar-gpu/src/shader_cache.rs`, or blob keys) -> target the active `Cache: NONE` milestone.
  - `Cache: PARTIAL` / `Cache: FULL` (touches `crates/rebar-shader/`, `shaders/`, or `crates/rebar-gpu/src/shader_cache.rs`) -> batch into the active `Cache: FULL` milestone. Any new `crates/rebar-shader/src/` module outside `emit/by_hash/*.rs` and `emit/sites/table.rs` must be registered in `rebar_shader::sources()` (`crates/rebar-shader/src/lib.rs`) so stale translations are never silently reused.

## 2. Issues & Bug Reports (NEVER Create Duplicates)
- **Mandatory search before filing:** Before running `gh issue create` (or opening a new issue), **always search** open and recently closed issues (`gh issue list -R UncleTyrone/Rebar --state all --search "<keywords>"`).
- **Append to existing issues instead of opening a new one:** If a matching open issue already exists (same crash code, same GPU/driver symptom, or same feature), **post your hardware, build commit, and logs as a comment (`gh issue comment`) on that existing issue** — do NOT open a duplicate.
- **Required fields for bug reports:** Exact REBAR version/commit, GPU + driver, OS/Proton, profile (`series-s` / `series-x`), env vars/mods, and `bin\rebar.exe zip-logs` (plus `REBAR_D3D12_DRED=1` for `0x887A0005` / `0x887A0006` GPU hangs).
- **Stay strictly on-topic:** No speculative threads, off-topic chat, or logless one-liners.

## 3. Opening Pull Requests
- **Check existing PRs first:** Search open PRs (`gh pr list -R UncleTyrone/Rebar --search "<keywords>"`) before opening a competing PR; contribute to or reference existing work where possible.
- **One focused change per PR:** No unrelated refactors, formatting sweeps, or mega-PR bundles.
- **Before / After evidence required for `perf`, `shader`, and `gpu` PRs:** Include measured numbers (`rebar translate --jobs 8 <path>` wall time — note `translate` requires an explicit `<path>`, with no `REBAR_GAME_DIR` fallback — DXIL byte delta, FPS / frame-time p99, or VRAM/RAM delta). For `rebar-shader/`, confirm both **wave32 (NVIDIA)** and **wave64 (AMD)** impact. For `rebar-gpu/` / RT, check D3D12/Vulkan spec validity (Debug Layer / validation / DRED).
- **Regression test required (code/bugfix PRs):** Add a unit test covering the fixed edge case or invariant (not required for pure `docs/`, `locales/*.json`, or `linux/*.sh` PRs).
- **Honest verification:** Only check build/test/hardware boxes you actually ran.

## 4. Reviewing Pull Requests (Humans & Review Agents)
- **Always read all existing reviews and comments first** so you never repeat already-raised points or miss fixes pushed in later commits.
- **Verify against the exact PR head SHA** and real source lines — never guess line numbers or spec rules.
- **Be concrete and concise:** Cite `file:line`, explain the exact bug/spec rule, and use `COMMENT` (not `APPROVE`) if runtime/hardware checks are still needed.
- **Fork CI safety:** Never click "Approve and run" on a first-time fork PR modifying `.github/workflows/`, `**/build.rs`, or `**/Cargo.toml` without inspecting those changes first.

## 5. Rebar: renamed larp, and how larp changes are taken (sync)
Rebar's code is [larp](https://github.com/larpcity/larp) with its names changed (`larp` to `rebar`, `LARP` to `REBAR`, `Larp` to `Rebar`, larp's repository URLs to `UncleTyrone/Rebar`). The rename is done only by `sync/larp-sync.py`, a pure function of a larp commit, so larp's changes merge into Rebar without conflicts. Full details: `sync/README.md`.

- **Never edit larp-owned files by hand** in `main`. A fix to them goes to larp as a PR first and comes back through the sync. Rebar's own files are `launcher/`, `bat/`, `scripts/build/`, `scripts/get/`, `sync/`, `apps/rebar/build_rebar.rs`, `apps/rebar/build_winres.rs` and `apps/rebar/src/launcher_ui.rs`, plus a few lines in `apps/rebar/build.rs` and `apps/rebar/src/main.rs` (see `sync/README.md`) and this section.
- **Branches:** `larp-upstream` holds one commit per synced larp commit (the renamed tree; written only by the script, never by hand). `main` is `larp-upstream` merged in, plus Rebar's own files. The tag `rebar-pre-larp` is the old Darner-based Rebar. Remotes: `origin` = `UncleTyrone/Rebar`, `upstream` = `larpcity/larp`.
- **Take new larp commits (or a larp PR):** the larp clone is the `upstream` remote of this repository, so no second clone is needed.

```powershell
git fetch upstream                                           # or: gh pr checkout <n> -R larpcity/larp
git worktree add <dir> larp-upstream                         # once; a PR goes on its own branch: git worktree add -b larp-pr-<n> <dir> larp-upstream
git -C <dir> merge -s ours --no-commit upstream/main     # makes larp's real commit an ancestor (tree stays as is), so GitHub never says "behind"
python sync\larp-sync.py . upstream/main <dir>               # ref: upstream/main, or a PR head; prints "larp <sha> -> <dir>: N files"
git -C <dir> add -A
git -C <dir> commit -m "larp <short sha> renamed"
git merge larp-upstream -m "Merge larp-upstream: larp <short sha> (<subject>)"   # from main
git worktree remove <dir>
```

- **Check:** `git rev-list --left-right --count upstream/main...main` prints `0` on the left (nothing "behind" larp), `git status` is clean afterwards, the merge touched only the files larp's commit touched, and a conflict can arise only in the few Rebar lines named in `sync/README.md`. Then run `scripts\build\verify.ps1` and `scripts\build\build.ps1`, and `launcher\Rebar.ps1 -SelfTest` if the launcher's reference files (`docs/launchers`, `docs/environment-variables.md`) changed.
- **If larp's rename rules need a change** (a new name that must not be renamed, a new URL), change `sync/larp-sync.py` (`TEXT_RULES`, `PATH_RULES`, `KEEP`), re-sync, and commit the script change on its own.
- **Do not push** to `origin` or post anything without the owner's approval.
