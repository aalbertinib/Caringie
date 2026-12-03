"""Check that only comments changed in GDScript files since a git revision.

usage: python -I tools/refactor/check_code_unchanged.py <rev> [file.gd ...]
Removes every comment (# … and ## …) with the shared lexer, drops trailing spaces and blank
lines, and compares what is left (code and string literals) with the same file at <rev>.
Prints each file whose code differs, with the first differing line. Exit 1 if any.
"""
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from make_component_lib import code_segments  # noqa: E402


def code_only(text):
    kept = "".join(chunk for is_code, chunk in code_segments(text.replace("\r\n", "\n"))
                   if is_code or not chunk.startswith("#"))
    return [l.rstrip() for l in kept.split("\n") if l.strip() != ""]


rev = sys.argv[1]
files = sys.argv[2:] or [p.as_posix() for p in sorted(Path("scripts").rglob("*.gd")) + sorted(Path("tools").rglob("*.gd"))]
bad = 0
for f in files:
    old = subprocess.run(["git", "show", "%s:%s" % (rev, f)], capture_output=True).stdout.decode("utf-8")
    a, b = code_only(old), code_only(Path(f).read_text(encoding="utf-8"))
    if a != b:
        bad += 1
        i = next((k for k in range(min(len(a), len(b))) if a[k] != b[k]), min(len(a), len(b)))
        print("%s: code changed near code line %d\n  was: %s\n  now: %s" % (f, i + 1, a[i] if i < len(a) else "<end>", b[i] if i < len(b) else "<end>"))
print("%d file(s) with code changes" % bad)
sys.exit(1 if bad else 0)
