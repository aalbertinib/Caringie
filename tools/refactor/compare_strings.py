"""Compare every string literal in scripts/ between two git revisions.

usage: python -I tools/refactor/compare_strings.py <old-rev> [<new-rev>|WORKTREE]
A refactor should change no string: player text, panel ids saved to interface.cfg, RPC and
signal names all live in strings. Prints the literals that appear fewer or more times.
"""
import collections
import re
import subprocess
import sys
from pathlib import Path

STR = re.compile(r'"(?:[^"\\]|\\.)*"')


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
        for line in src.split("\n"):
            if line.lstrip().startswith("#"):
                continue
            c.update(STR.findall(line))
    return c


old = literals(sys.argv[1])
new = literals(sys.argv[2] if len(sys.argv) > 2 else "WORKTREE")
for k in sorted(set(old) | set(new)):
    if old[k] != new[k]:
        print("%+d  %s" % (new[k] - old[k], k[:140]))
