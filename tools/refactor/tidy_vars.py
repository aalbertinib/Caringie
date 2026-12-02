"""Tidy the member blocks of component scripts after a move.

usage: python -I tools/refactor/tidy_vars.py file.gd [...]
- `var x        # HudPanel` (type only in a comment) becomes `var x: HudPanel`;
- trailing comments of consecutive top-level `var` lines are aligned one column after the
  longest declaration of the block.
"""
import re
import sys
from pathlib import Path

TYPED_IN_COMMENT = re.compile(r"^var (\w+)\s+#\s*(HudPanel|PanelContainer|Control|Label|Button)\b\s*:?\s*(.*)$")

for name in sys.argv[1:]:
    p = Path(name)
    lines = p.read_text(encoding="utf-8").split("\n")
    for i, l in enumerate(lines):
        m = TYPED_IN_COMMENT.match(l)
        if m:
            rest = m.group(3).strip()
            lines[i] = "var %s: %s" % (m.group(1), m.group(2)) + ("   # " + rest if rest else "")
    i = 0
    while i < len(lines):
        if not lines[i].startswith("var "):
            i += 1
            continue
        j = i
        while j < len(lines) and lines[j].startswith("var "):
            j += 1
        parts = []
        for l in lines[i:j]:
            code, sep, com = l.partition("  #")
            if "#" in code or '"' in com:   # a '#' inside a string literal: leave the line alone
                code, sep, com = l, "", ""
            parts.append((code.rstrip(), com.strip().lstrip("#").strip() if sep else ""))
        width = max(len(c) for c, com in parts if com) if any(com for _, com in parts) else 0
        for k, (c, com) in enumerate(parts):
            lines[i + k] = (c.ljust(width) + "   # " + com) if com else c
        i = j
    p.write_text("\n".join(lines), encoding="utf-8", newline="\n")
