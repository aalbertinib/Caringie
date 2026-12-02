"""Compare every string literal in scripts/ between two git revisions.

usage: python -I tools/refactor/compare_strings.py <old-rev> [<new-rev>|WORKTREE]
A refactor should change no string: player text, panel ids saved to interface.cfg, RPC and
signal names all live in strings. Prints the literals that appear fewer or more times.
Strings are found with the same lexer as the other refactor tools, over the whole file, so
a literal that spans several lines is one literal.
"""
import collections
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from make_component_lib import code_segments  # noqa: E402


def gd_files(rev):
    if rev == "WORKTREE":
        return {p.as_posix(): p.read_text(encoding="utf-8") for p in Path("scripts").rglob("*.gd")}
    names = subprocess.run(["git", "ls-tree", "-r", "--name-only", rev, "scripts"],
                           capture_output=True, text=True, check=True).stdout.split()
    return {n: subprocess.run(["git", "show", "%s:%s" % (rev, n)], capture_output=True, check=True).stdout.decode("utf-8")
            for n in names if n.endswith(".gd")}


def literals(rev):
    c = collections.Counter()
    for src in gd_files(rev).values():
        for is_code, chunk in code_segments(src.replace("\r\n", "\n")):
            if not is_code and not chunk.startswith("#"):
                c[chunk] += 1
    return c


old = literals(sys.argv[1])
new = literals(sys.argv[2] if len(sys.argv) > 2 else "WORKTREE")
for k in sorted(set(old) | set(new)):
    if old[k] != new[k]:
        print("%+d  %s" % (new[k] - old[k], k.replace("\n", "\\n")[:160]))
