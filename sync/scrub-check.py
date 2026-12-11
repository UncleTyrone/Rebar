"""Check that no tracked file of Rebar names another project (Rebar's own; see SCRUB in sync/larp-sync.py).

    python -I sync/scrub-check.py [<repo>]

Reads every file `git ls-files` lists (text only) with the guard pattern of sync/scrub.json and prints
each hit as path:line: word. Exit 1 when there is one. scripts/build/verify.ps1 runs it.
"""
import base64
import json
import pathlib
import re
import subprocess
import sys


def main() -> int:
    repo = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parent.parent)
    guard = json.loads((repo / "sync" / "scrub.json").read_text(encoding="utf-8"))["guard"]
    pattern = re.compile(base64.b64decode(guard).decode("utf-8"))
    names = subprocess.run(["git", "-C", str(repo), "ls-files", "-z"], capture_output=True, check=True).stdout
    hits = []
    for name in names.decode("utf-8").split("\0"):
        path = repo / name
        if not name or not path.is_file():
            continue
        data = path.read_bytes()
        if b"\0" in data[:8192]:
            continue
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError:
            continue
        # Patches may remove foreign names on "-" lines against the raw combined
        # tree; only added ("+") lines of sync/patches must stay clean.
        patch = name.replace("\\", "/").startswith("sync/patches/") and name.endswith(".patch")
        for i, line in enumerate(text.splitlines(), 1):
            if patch and not (line.startswith("+") and not line.startswith("+++")):
                continue
            m = pattern.search(line.lower())
            if m:
                hits.append(f"{name}:{i}: {m.group(0)}")
    for h in hits:
        print(h)
    print(f"scrub-check: {len(hits)} file line(s) name another project" if hits else "scrub-check: no other project is named")
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main())
