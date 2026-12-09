"""The downstream project Rebar follows besides larp (Rebar's own; see sync/README.md, "The downstream").

    python -I sync/downstream.py mirror  <repo> <source ref> <mirror ref>
    python -I sync/downstream.py resolve <work tree>
    python -I sync/downstream.py report  <work tree>

mirror   Copies every commit of <source ref> that is not mirrored yet onto <mirror ref>: the same tree,
         author, committer and dates, its parents mapped to their copies (the root's parent is `base` of
         sync/downstream.json, larp's commit the downstream started from), the message cleaned by
         `message_rules` and ended with a `Downstream-Commit: <sha>` trailer. A copy is a pure function of
         the source commit, so mirroring again gives the same ids. Stops if a cleaned message still names
         another project (the guard of sync/scrub.json).
resolve  In a work tree with a merge in progress: every path under `drop` (never taken from the
         downstream) is put back as the combined line has it, or removed if only the downstream has it.
report   Prints the paths still unmerged and those with conflict markers; exit 1 if there are any.

The guard and the rules are base64 (as in sync/scrub.json) so these files name no project.
"""
import base64
import json
import os
import pathlib
import re
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
CONFIG = json.loads((HERE / "downstream.json").read_text(encoding="utf-8"))
GUARD = re.compile(base64.b64decode(json.loads((HERE / "scrub.json").read_text(encoding="utf-8"))["guard"]).decode("utf-8"))
RULES = [(re.compile(base64.b64decode(r["find"]).decode("utf-8"), re.IGNORECASE), r["with"]) for r in CONFIG["message_rules"]]
TRAILER = "Downstream-Commit:"


def git(repo, *args, env=None, input=None) -> str:
    r = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, env=env, input=input)
    if r.returncode != 0:
        raise SystemExit(f"downstream: git {' '.join(args)} failed:\n{r.stderr.decode('utf-8', 'replace').strip()}")
    return r.stdout.decode("utf-8", "replace")


def clean_message(text: str) -> str:
    for pat, rep in RULES:
        text = pat.sub(rep, text)
    return re.sub(r"[ \t]+\n", "\n", text).strip() + "\n"


def mirrored(repo, ref: str) -> dict:
    """source sha -> mirror sha, from the trailers on <ref> (empty when it does not exist)."""
    if subprocess.run(["git", "-C", str(repo), "rev-parse", "-q", "--verify", ref + "^{commit}"], capture_output=True).returncode != 0:
        return {}
    out = {}
    for block in git(repo, "log", "--format=%H%n%B%x00", ref).split("\x00"):
        lines = block.strip().splitlines()
        if not lines:
            continue
        for line in lines[1:]:
            if line.startswith(TRAILER):
                out[line[len(TRAILER):].strip()] = lines[0].strip()
    return out


def cmd_mirror(repo, source: str, ref: str) -> int:
    done = mirrored(repo, ref)
    if not done:
        # A clone without the local ref: the copies are ancestors of HEAD once the combined line was taken.
        done = mirrored(repo, "HEAD")
    commits = git(repo, "rev-list", "--reverse", "--topo-order", source).split()
    base = CONFIG["base"]
    made = 0
    hits = []
    for c in commits:
        if c in done:
            continue
        meta = git(repo, "log", "-1", "--format=%T%n%P%n%an%n%ae%n%aI%n%cn%n%ce%n%cI", c).split("\n")
        tree, parents = meta[0], meta[1].split()
        mapped = [done[p] for p in parents] if parents else [base]
        msg = clean_message(git(repo, "log", "-1", "--format=%B", c))
        for m in GUARD.finditer(msg.lower()):
            hits.append(f"{c[:8]}: {m.group(0)}")
        msg = msg.rstrip("\n") + f"\n\n{TRAILER} {c}\n"
        env = dict(os.environ, GIT_AUTHOR_NAME=meta[2], GIT_AUTHOR_EMAIL=meta[3], GIT_AUTHOR_DATE=meta[4],
                   GIT_COMMITTER_NAME=meta[5], GIT_COMMITTER_EMAIL=meta[6], GIT_COMMITTER_DATE=meta[7])
        args = ["commit-tree", tree]
        for p in mapped:
            args += ["-p", p]
        new = git(repo, *args, env=env, input=msg.encode("utf-8")).strip()
        done[c] = new
        made += 1
    if hits:
        raise SystemExit("downstream: cleaned messages still name another project; add a rule to message_rules in "
                         "sync/downstream.json:\n  " + "\n  ".join(hits))
    tip = done[commits[-1]]
    git(repo, "update-ref", ref, tip)
    print(f"downstream: {made} new commit(s) mirrored; {ref} at {tip[:8]} ({len(commits)} in all)")
    return 0


def dropped(path: str) -> bool:
    return any(path == d or (d.endswith("/") and path.startswith(d)) for d in CONFIG["drop"])


def cmd_resolve(tree) -> int:
    unmerged = set(git(tree, "diff", "--name-only", "--diff-filter=U").split("\n")) - {""}
    changed = set(git(tree, "diff", "--name-only", "--cached", "HEAD").split("\n")) - {""}
    n = 0
    for path in sorted(p for p in unmerged | changed if dropped(p)):
        has_ours = subprocess.run(["git", "-C", str(tree), "cat-file", "-e", f"HEAD:{path}"], capture_output=True).returncode == 0
        if has_ours:
            git(tree, "checkout", "HEAD", "--", path)
        else:
            git(tree, "rm", "-q", "-f", "--cached", "--", path)
            full = pathlib.Path(tree) / path
            if full.exists():
                full.unlink()
        n += 1
    print(f"downstream: {n} path(s) never taken from the downstream put back as the combined line has them")
    return 0


MARKER = re.compile(rb"^(<{7} |={7}$|>{7} )", re.MULTILINE)


def cmd_report(tree) -> int:
    unmerged = sorted(set(git(tree, "diff", "--name-only", "--diff-filter=U").split("\n")) - {""})
    marked = []
    for path in sorted(set(git(tree, "diff", "--name-only", "--cached", "HEAD").split("\n")) - {""} - set(unmerged)):
        full = pathlib.Path(tree) / path
        if full.is_file():
            data = full.read_bytes()
            if b"\0" not in data[:8192] and MARKER.search(data):
                marked.append(path)
    if not unmerged and not marked:
        print("downstream: no conflicts")
        return 0
    print(f"downstream: {len(unmerged)} file(s) with conflicts" + (f", {len(marked)} with conflict markers left" if marked else ""))
    for p in unmerged:
        print("  U " + p)
    for p in marked:
        print("  M " + p)
    return 1


def main() -> int:
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    cmd = sys.argv[1]
    if cmd == "mirror" and len(sys.argv) == 5:
        return cmd_mirror(sys.argv[2], sys.argv[3], sys.argv[4])
    if cmd == "resolve" and len(sys.argv) == 3:
        return cmd_resolve(sys.argv[2])
    if cmd == "report" and len(sys.argv) == 3:
        return cmd_report(sys.argv[2])
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
