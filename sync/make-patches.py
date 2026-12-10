"""Regenerate sync/patches: python sync/make-patches.py <combined larp sha> <its renamed sha> [<resolved dir>].\nDiffs scrub(combined tree) against main, in larp's names, one patch per crate group."""
import subprocess, os, sys, difflib, importlib.util

repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location("larpsync", os.path.join(repo, "sync", "larp-sync.py"))
ls = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ls)

COMB = sys.argv[1]          # combined commit (larp names, raw)
RENAMED = sys.argv[2]       # its renamed commit (Rebar names)
OUTDIR = os.path.join(repo, "sync", "patches")
RESOLVED = sys.argv[3] if len(sys.argv) > 3 else None  # dir of resolved files (path with / as __, larp names): base is then the raw combined tree

def git(*a, check=True):
    r = subprocess.run(["git", "-C", repo] + list(a), capture_output=True)
    if check and r.returncode:
        raise SystemExit("git %s: %s" % (a, r.stderr.decode()))
    return r

def back(s):
    s = s.replace("UncleTyrone/Rebar", "larpcity/larp")
    return s.replace("REBAR", "LARP").replace("Rebar", "Larp").replace("rebar", "larp")

if RESOLVED:
    names = [back(n.replace("__", "/")) for n in os.listdir(RESOLVED)]
else:
    names = git("diff", "--name-only", RENAMED, "HEAD", "--", "crates", "apps/rebar/src/mods.rs", "apps/rebar/src/run.rs", "docs/environment-variables.md").stdout.decode().split()
groups = {}
for f in names:
    if f.startswith(("crates/rebar-gpu", "crates/larp-gpu")):
        g = "gpu"
    elif f.startswith(("crates/rebar-hle", "crates/larp-hle")):
        g = "hle"
    elif f.startswith(("crates/rebar-shader", "crates/larp-shader")):
        g = "shader"
    else:
        g = "other"
    groups.setdefault(g, []).append(f)

labels = {"gpu": "0001-gpu-post-merge.patch", "hle": "0002-hle-post-merge.patch", "shader": "0003-shader-post-merge.patch", "other": "0004-formats-game-apps-docs-post-merge.patch"}
for g, files in sorted(groups.items()):
    out = []
    for f in sorted(files):
        larp_path = back(f)
        r = git("show", COMB + ":" + larp_path, check=False)
        base_raw = r.stdout.decode("utf-8") if r.returncode == 0 else ""
        crlf = "\r\n" in base_raw
        if RESOLVED:
            base = base_raw.replace("\r\n", "\n")
            tgt = open(os.path.join(RESOLVED, larp_path.replace("/", "__")), encoding="utf-8", newline="").read().replace("\r\n", "\n")
        else:
            base = ls.scrub(larp_path, base_raw).replace("\r\n", "\n")
            head = git("show", "HEAD:" + f).stdout.decode("utf-8").replace("\r\n", "\n")
            tgt = back(head)
        a = base.splitlines(keepends=True)
        b = tgt.splitlines(keepends=True)
        d = list(difflib.unified_diff(a, b, "a/" + larp_path, "b/" + larp_path, n=3))
        if not d:
            continue
        # difflib omits the newline-at-eof marker; add it when needed
        txt = []
        for line in d:
            txt.append(line if line.endswith("\n") else line + "\n\\ No newline at end of file\n")
        out.append("".join(txt))
        print(g, f, len(d))
    open(os.path.join(OUTDIR, labels[g]), "wb").write("".join(out).encode("utf-8"))
ls.GUARD_HITS.clear()
