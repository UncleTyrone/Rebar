"""Add a rule to sync/scrub.json (Rebar's own; see SCRUB in sync/larp-sync.py).

    python -I sync/scrub-rule.py <larp ref> <larp path> <first line> <last line> [<replacement file>]

Lines first..last of <larp path> at <larp ref> (larp's names, numbered from 1, after the patches) are
replaced by the lines of <replacement file> (UTF-8), or deleted when it is left out. The rule stores
only a hash of the lines it replaces. Run it from the repository, with `upstream` fetched.
"""
import hashlib
import json
import pathlib
import subprocess
import sys


def block_hash(lines) -> str:
    return hashlib.sha256("\n".join(lines).encode("utf-8")).hexdigest()[:20]


def main() -> int:
    if len(sys.argv) not in (5, 6):
        print(__doc__)
        return 2
    ref, path, first, last = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
    text = subprocess.run(["git", "show", f"{ref}:{path}"], capture_output=True, check=True).stdout.decode("utf-8")
    lines = text.replace("\r\n", "\n").split("\n")
    block = lines[first - 1:last]
    if not block or last < first:
        raise SystemExit("scrub-rule: no such lines")
    new = []
    if len(sys.argv) == 6:
        new = pathlib.Path(sys.argv[5]).read_text(encoding="utf-8").replace("\r\n", "\n").rstrip("\n").split("\n")
    target = pathlib.Path(__file__).resolve().parent / "scrub.json"
    data = json.loads(target.read_text(encoding="utf-8"))
    data["rules"].setdefault(path, []).append({"n": len(block), "hash": block_hash(block), "with": new})
    target.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    print(f"scrub-rule: {path} lines {first}-{last} ({len(block)}) -> {len(new)} line(s)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
