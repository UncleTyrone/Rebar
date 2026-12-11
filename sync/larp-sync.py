#!/usr/bin/env python3
"""larp-sync: turn an upstream (larp) commit into the same tree with Rebar names.

    python sync/larp-sync.py <larp-clone> <ref> <dest>

Extracts `git archive <ref>` of the larp clone, renames paths and text with the one fixed rule set
below, and makes <dest> (a git worktree, usually of the `larp-upstream` branch) match it exactly
(files that no longer exist in larp are removed; `.git` is never touched).

The rule set is the whole interface between the two projects. Keep it small and mechanical so that
the renamed tree of any larp commit is a pure function of that commit; then `git merge larp-upstream`
into `main` merges larp's changes (and a PR's changes, as a snapshot diff) like any other branch.
Never hand-edit files on `larp-upstream`.

Rebar's own engine changes are patches in sync/patches/*.patch (unified diffs against larp's tree,
in larp's names, applied in name order before CUT and the renaming). A patch that does not apply
stops the sync: update the patch, never the renamed files.
"""
import base64, hashlib, io, json, os, pathlib, re, shutil, subprocess, sys, tarfile, tempfile

# Fixed text rules, applied in order. URLs first so the identifier rule cannot mangle them.
# Literals whose byte length matters (fixed-size arrays and slices): the replacement has the same
# length as the original, so the rename cannot break them.
TEXT_RULES = [
    ('b"larp dstorage\\0\\0\\0"', 'b"rebar dstorage\\0\\0"'),
    ('id[..4].copy_from_slice(b"larp")', 'id[..4].copy_from_slice(b"rbar")'),
    ("https://github.com/larpcity/larp", "https://github.com/UncleTyrone/Rebar"),
    ("https://github.com/gamingwithhomie/larp", "https://github.com/UncleTyrone/Rebar"),
    ("larpcity/larp", "UncleTyrone/Rebar"),
    ("gamingwithhomie/larp", "UncleTyrone/Rebar"),
    # Before the general Larp->Rebar rule: "LarpCity" would otherwise become "RebarCity".
    ("LarpCity", "Rebar"),
    # Before the general rule: the log header's first column is 15 wide (apps/larp/src/header.rs),
    # and "rebar" is one letter longer than "larp", so it takes one space less.
    ("larp           build", "rebar          build"),
    ("larp", "rebar"),
    ("LARP", "REBAR"),
    ("Larp", "Rebar"),
]
PATH_RULES = [("larp", "rebar"), ("LARP", "REBAR"), ("Larp", "Rebar")]
# Files that are never rewritten (binary or hashed verbatim by their name elsewhere).
BINARY_SUFFIXES = {".png", ".ico", ".jpg", ".jpeg", ".gif", ".bin", ".dll", ".exe", ".pdb", ".zip", ".7z",
                   ".dxil", ".dxbc", ".spv", ".ttf", ".otf", ".woff", ".woff2", ".wav", ".ogg", ".mp3"}


# Names that belong to other people or to larp itself, so renaming them would point at things that
# do not exist or would credit the wrong project. They pass through every text rule untouched.
# Longest first (a longer name may contain a shorter one).
KEEP = [
    "@larpcity/",                    # GitHub team handles of larp's organisation (.github/CODEOWNERS)
    "codeberg.org/api/v1/repos/gamingwithhomie/larp",  # larp's Codeberg mirror (the API form, in mirror.yml)
    "codeberg.org/gamingwithhomie/larp",  # larp's Codeberg mirror: there is none for Rebar
    "gamingwithhomie/larp #",        # issue numbers in code comments are larp's issue numbers
    "larpcity/larp #",
]


# Names kept in one larp file only (by larp's path), on top of KEEP. Empty now: its one user,
# radicle-mirror.yml, is in DROP.
FILE_KEEP = {}

# larp files Rebar does not take (by larp's path), so a later larp change to them can never conflict.
# - mirror.yml pushes to larp's Codeberg repository with larp's CODEBERG_TOKEN; Rebar's own
#   .github/workflows/rebar-mirror.yml pushes only to MIRROR2_URL.
# - radicle-mirror.yml (Radicle P2P Mirror) pushes to larp's Radicle repository with larp's node identity.
# - pr-guardrails.yml (PR Guardrails) and pr-group-related.yml (Related PR Grouper) police larp's pull
#   requests; the owner removed them from Rebar (2026-12-07).
# - README.md: Rebar keeps its own (logo, themed section banners, launcher screenshots in docs/images/;
#   owner's request, 2026-12-08). larp edits its README almost daily, so a patch would not hold.
DROP = {
    ".github/workflows/mirror.yml",
    ".github/workflows/radicle-mirror.yml",
    ".github/workflows/pr-guardrails.yml",
    ".github/workflows/pr-group-related.yml",
    ".github/tests/pr-guardrails-cache.test.cjs",   # tests pr-guardrails.yml, which is dropped
    "README.md",                                    # Rebar's own README
}

# Exact blocks cut out of one larp file (by larp's path, larp's text, before renaming). Each must be
# found exactly once: if larp changes the block, the sync stops here instead of shipping a broken file.
# ci.yml runs the test of the dropped pr-guardrails.yml.
CUT = {
    ".github/workflows/ci.yml": [
        "      - name: Test PR guardrail cache classification\n"
        "        run: node --test .github/tests/pr-guardrails-cache.test.cjs\n"
        "\n",
    ],
}


# SCRUB (sync/scrub.json, owner's decision 2026-12-08): other projects are never named in Rebar.
# Each rule replaces a block of whole lines of one larp file (by larp's path, larp's text, after the
# patches and CUT, before renaming). A rule names its block by a hash of its lines, so the file never
# spells out what it removes; a rule whose lines larp changed matches nothing and is reported. Then the
# guard (a pattern stored base64-encoded in the same file) checks every text file: a name still there
# stops the sync with its file and line, so a rule can be added (make one with sync/scrub-rule.py).
SCRUB_FILE = pathlib.Path(__file__).resolve().parent / "scrub.json"
SCRUB = json.loads(SCRUB_FILE.read_text(encoding="utf-8"))
GUARD = re.compile(base64.b64decode(SCRUB["guard"]).decode("utf-8"))
SCRUB_USED = set()
GUARD_HITS = []


def block_hash(lines) -> str:
    return hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()[:20]


def scrub(rel: str, s: str) -> str:
    rules = SCRUB["rules"].get(rel)
    crlf = "\r\n" in s
    lines = s.replace("\r\n", "\n").split("\n")
    if rules:
        for k, r in enumerate(rules):
            n, out, i = r["n"], [], 0
            while i < len(lines):
                if i + n <= len(lines) and block_hash(lines[i:i + n]) == r["hash"]:
                    out.extend(r["with"])
                    i += n
                    SCRUB_USED.add((rel, k))
                else:
                    out.append(lines[i])
                    i += 1
            lines = out
    for i, line in enumerate(lines, 1):
        m = GUARD.search(line.lower())
        if m:
            GUARD_HITS.append(f"{rel}:{i}: {m.group(0)}")
    s = "\n".join(lines)
    return s.replace("\n", "\r\n") if crlf else s


def rename_text(s: str, rel: str = "") -> str:
    keep = KEEP + FILE_KEEP.get(rel, [])
    for i, k in enumerate(keep):
        s = s.replace(k, "\x01%d\x02" % i)
    for a, b in TEXT_RULES:
        s = s.replace(a, b)
    for i, k in enumerate(keep):
        s = s.replace("\x01%d\x02" % i, k)
    return s


def rename_path(p: str) -> str:
    for a, b in PATH_RULES:
        p = p.replace(a, b)
    return p


PATCHES = pathlib.Path(__file__).resolve().parent / "patches"


def patch_targets(text: str) -> list:
    """The larp paths a unified diff changes (its `+++ b/...` lines)."""
    out = []
    for line in text.splitlines():
        if line.startswith("+++ "):
            name = line[4:].split("\t")[0].strip()
            if name == "/dev/null":
                continue
            if name.startswith("b/"):
                name = name[2:]
            out.append(name)
    return out


def _git_objects_dir(clone: str) -> str:
    r = subprocess.run(["git", "-C", clone, "rev-parse", "--git-path", "objects"], capture_output=True, text=True)
    if r.returncode != 0:
        return ""
    p = pathlib.Path(r.stdout.strip())
    if not p.is_absolute():
        p = pathlib.Path(clone) / p
    return str(p)


def apply_patches(files: dict, clone: str = "") -> list:
    """Applies every sync/patches/*.patch to `files` (larp path -> bytes) in place; the names applied.

    Patches are against the combined line (larp names). On a straight apply failure, retries with
    `git apply --3way` in a mini-repo that can see the clone's object store for preimage blobs.
    """
    applied = []
    objects = _git_objects_dir(clone) if clone else ""
    for patch in sorted(PATCHES.glob("*.patch")):
        text = patch.read_bytes().decode("utf-8").replace("\r\n", "\n")
        targets = patch_targets(text)
        with tempfile.TemporaryDirectory(prefix="larp-sync-") as tmp:
            root = pathlib.Path(tmp)
            crlf = {}
            for t in targets:
                if t in files:
                    crlf[t] = b"\r\n" in files[t]
                    out = root / t
                    out.parent.mkdir(parents=True, exist_ok=True)
                    out.write_bytes(files[t].replace(b"\r\n", b"\n"))
            (root / ".patch").write_bytes(text.encode("utf-8"))
            r = subprocess.run(["git", "apply", "--whitespace=nowarn", "-p1", ".patch"], cwd=root, capture_output=True, text=True)
            if r.returncode != 0 and objects:
                # Three-way: commit the current combined files, then apply with the clone's blobs.
                subprocess.run(["git", "init", "-q"], cwd=root, check=True, capture_output=True)
                subprocess.run(["git", "add", "-A"], cwd=root, check=True, capture_output=True)
                subprocess.run(
                    ["git", "-c", "user.email=rebar@local", "-c", "user.name=rebar", "commit", "-q", "-m", "base", "--allow-empty"],
                    cwd=root, check=True, capture_output=True,
                )
                env = dict(os.environ)
                env["GIT_ALTERNATE_OBJECT_DIRECTORIES"] = objects
                r = subprocess.run(
                    ["git", "apply", "--3way", "--whitespace=nowarn", "-p1", ".patch"],
                    cwd=root, capture_output=True, text=True, env=env,
                )
            if r.returncode != 0:
                raise SystemExit(
                    f"larp-sync: {patch.name} does not apply to this combined tip; regenerate it against "
                    f"the combined tree (larp names) in sync/patches:\n{r.stderr.strip()}"
                )
            for t in targets:
                out = root / t
                if not out.exists():
                    files.pop(t, None)
                    continue
                # git apply may write CRLF itself (core.autocrlf): back to LF first.
                data = out.read_bytes().replace(b"\r\n", b"\n")
                files[t] = data.replace(b"\n", b"\r\n") if crlf.get(t) else data
        applied.append(patch.name)
    return applied


def convert(rel: str, data: bytes) -> bytes:
    if pathlib.PurePosixPath(rel).suffix.lower() in BINARY_SUFFIXES or b"\0" in data[:8192]:
        return data
    try:
        s = data.decode("utf-8")
    except UnicodeDecodeError:
        return data
    for block in CUT.get(rel, []):
        n = s.count(block) if "\r\n" not in s else s.replace("\r\n", "\n").count(block)
        if n != 1:
            raise SystemExit(f"larp-sync: CUT block for {rel} found {n} times (expected 1); update CUT in sync/larp-sync.py:\n{block}")
        if "\r\n" in s:
            s = s.replace("\r\n", "\n").replace(block, "").replace("\n", "\r\n")
        else:
            s = s.replace(block, "")
    return rename_text(scrub(rel, s), rel).encode("utf-8")


def main() -> int:
    if len(sys.argv) != 4:
        print(__doc__)
        return 2
    clone, ref, dest = sys.argv[1], sys.argv[2], pathlib.Path(sys.argv[3])
    sha = subprocess.run(["git", "-C", clone, "rev-parse", ref], capture_output=True, text=True, check=True).stdout.strip()
    tar = subprocess.run(["git", "-C", clone, "archive", "--format=tar", sha], capture_output=True, check=True).stdout
    raw = {}
    with tarfile.open(fileobj=io.BytesIO(tar)) as t:
        for m in t.getmembers():
            if m.isfile() and m.name not in DROP:
                raw[m.name] = t.extractfile(m).read()
    patched = apply_patches(raw, clone=clone)
    wanted = {rename_path(name): convert(name, data) for name, data in raw.items()}
    if GUARD_HITS:
        raise SystemExit("larp-sync: other projects are named in larp's text; add rules to sync/scrub.json "
                         "(sync/scrub-rule.py):\n  " + "\n  ".join(GUARD_HITS))
    unused = sum(len(v) for v in SCRUB["rules"].values()) - len(SCRUB_USED)
    # Remove what larp no longer has, then write.
    for dp, dn, fn in os.walk(dest):
        dn[:] = [d for d in dn if d != ".git"]
        for f in fn:
            full = pathlib.Path(dp) / f
            rel = full.relative_to(dest).as_posix()
            if rel == ".git":
                continue
            if rel not in wanted:
                full.unlink()
    for rel, data in wanted.items():
        out = dest / rel
        out.parent.mkdir(parents=True, exist_ok=True)
        if not out.exists() or out.read_bytes() != data:
            out.write_bytes(data)
    for dp, dn, fn in os.walk(dest, topdown=False):
        if ".git" in pathlib.Path(dp).relative_to(dest).parts:
            continue
        if not os.listdir(dp) and pathlib.Path(dp) != dest:
            os.rmdir(dp)
    print(f"larp {sha[:8]} -> {dest}: {len(wanted)} files" + (f", patched: {', '.join(patched)}" if patched else "")
          + (f", {unused} scrub rules matched nothing (larp changed those lines)" if unused else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
