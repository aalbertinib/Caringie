"""Move top-level functions out of main.gd into a helper that reaches main through `main.`.

usage: extract.py <main.gd> <control_members.txt> <out.gd> <header.gd> func1 func2 ...
Writes <out.gd> = header + moved functions (identifiers that are members of Main, or of
Control, get a `main.` prefix; `self` becomes `main`). Removes them from main.gd.
Prints every moved-function name still called from main.gd, for the caller to rewire.
"""
import re, sys
from pathlib import Path

main_p, ctl_p, out_p, header_p, *items = sys.argv[1:]
import os
FIELD = os.environ.get("FIELD", "")   # main's field holding the new component ("" : none)
funcs = [x for x in items if not x.startswith(("var:", "const:"))]
mvars = [x.split(":", 1)[1] for x in items if x.startswith(("var:", "const:"))]
src = Path(main_p).read_text(encoding="utf-8").split("\n")
ctl = set(Path(ctl_p).read_text(encoding="utf-8").split())
KEYWORDS = set("""if elif else for while match break continue pass return class class_name extends is in as
self signal func static const enum var breakpoint preload await yield assert void true false null not and or
PI TAU INF NAN super get set""".split())

# top-level blocks: a block starts at a non-indented `func`/`static func` line (plus the
# `##` doc comments and blank lines right above it) and ends before the next top-level line.
def top_level_blocks(lines):
    starts = []
    for i, l in enumerate(lines):
        if re.match(r"^(@\w+ )*(static )?(func|var|const|class|signal|enum|class_name|extends)(\s|$)", l):
            starts.append(i)
    starts.append(len(lines))
    return starts

members = set()
for l in src:
    m = re.match(r"^(?:static )?(?:func|var|const|signal|class|enum)\s+(\w+)", l)
    if m:
        members.add(m.group(1))
    m = re.match(r"^@onready var (\w+)", l)
    if m:
        members.add(m.group(1))

starts = top_level_blocks(src)
moved_ranges = []
for fn in funcs:
    for k, s in enumerate(starts[:-1]):
        if re.match(r"^(?:static )?func %s\(" % re.escape(fn), src[s]):
            e = starts[k + 1]
            # pull back the doc comments of the NEXT block: they belong to it
            while e - 1 > s and (src[e - 1].startswith("##") or src[e - 1].startswith("# ---") or src[e - 1] == ""):
                e -= 1
            b = s
            while b - 1 >= 0 and src[b - 1].startswith("##"):
                b -= 1
            moved_ranges.append((b, e, fn))
            break
    else:
        sys.exit("function not found: " + fn)

moved_names = set(funcs) | set(mvars)
prefixable = (members | {c for c in ctl if not c[0].isupper()}) - moved_names - KEYWORDS
IDENT = re.compile(r"[A-Za-z_]\w*")

def locals_of(block):
    loc = set()
    m = re.match(r"^(?:static )?func \w+\((.*?)\)", block[0])
    if m:
        for p in m.group(1).split(","):
            p = p.strip()
            if p:
                loc.add(re.match(r"\w+", p).group(0))
    for l in block:
        for m in re.finditer(r"\bvar (\w+)|\bfor (\w+) in|\bconst (\w+)|func\s*\(([^)]*)\)", l):
            if m.group(4) is not None:
                for p in m.group(4).split(","):
                    p = p.strip()
                    if p:
                        loc.add(re.match(r"\w+", p).group(0))
            else:
                loc.add(next(g for g in m.groups() if g))
    return loc

def rewrite_line(line, loc, names=None, pre="main."):
    names = prefixable if names is None else names
    out, i, n, q = [], 0, len(line), None
    code_start = 0
    def fix(code, prev_char):
        res, last = [], 0
        for m in IDENT.finditer(code):
            name = m.group(0)
            before = code[:m.start()].rstrip()
            prev = before[-1:] if before else prev_char
            if name == "self" and prev != "." and pre == "main.":
                res.append(code[last:m.start()] + "main"); last = m.end(); continue
            after = code[m.end():]
            dict_key = prev in ("{", ",") and re.match(r"\s*:(?!=)", after) is not None
            if name in names and name not in loc and (prev not in (".", "$", "&", "^", "@") and not code[:m.start()].endswith("%")) \
                    and not dict_key:
                res.append(code[last:m.start()] + pre + name); last = m.end(); continue
        res.append(code[last:])
        return "".join(res)
    prev_char = ""
    while i < n:
        ch = line[i]
        if q is None:
            if ch == "#":
                break
            if ch in "\"'":
                out.append(fix(line[code_start:i], prev_char)); code_start, q = i, ch
        else:
            if ch == "\\":
                i += 2; continue
            if ch == q:
                out.append(line[code_start:i + 1]); code_start, q = i + 1, None
                prev_char = '"'
        i += 1
    rest = line[code_start:]
    if q is not None:
        out.append(rest)
    else:
        h = rest.find("#")
        out.append(fix(rest if h < 0 else rest[:h], prev_char) + ("" if h < 0 else rest[h:]))
    return "".join(out)

moved_text = []
for b, e, fn in sorted(moved_ranges):
    block = src[b:e]
    fi = next(i for i, l in enumerate(block) if re.match(r"^(?:static )?func ", l))
    loc = locals_of(block[fi:])
    new = block[:fi] + [block[fi]] + [rewrite_line(l, loc) for l in block[fi + 1:]]
    # default values in the signature may reference members too
    new[fi] = rewrite_line(block[fi], loc | {fn}) if "=" in block[fi] else block[fi]
    moved_text += new
    if new[-1].strip() != "":
        moved_text.append("")
for b, e, fn in sorted(moved_ranges, reverse=True):
    del src[b:e]
var_lines = []
def balance(l):
    return sum(l.count(c) for c in "([{") - sum(l.count(c) for c in ")]}")
for v in mvars:
    i = next(i for i, l in enumerate(src) if re.match(r"^(?:var|const) %s(\s|:|=|$)" % v, l))
    b = i
    while b - 1 >= 0 and src[b - 1].startswith("##"):
        b -= 1
    e, depth = i + 1, balance(src[i])
    while depth > 0:
        depth += balance(src[e]); e += 1
    var_lines += src[b:e]
    del src[b:e]
if FIELD:
    st = top_level_blocks(src)
    for k, s in enumerate(st[:-1]):
        if not re.match(r"^(static )?func ", src[s]):
            continue
        e = st[k + 1]
        loc = locals_of(src[s:e])
        for i in range(s, e):
            src[i] = rewrite_line(src[i], loc, moved_names, FIELD + ".")

header = Path(header_p).read_text(encoding="utf-8").rstrip("\n") + "\n" + "".join(l + "\n" for l in var_lines) + "\n\n"
Path(out_p).parent.mkdir(parents=True, exist_ok=True)
Path(out_p).write_text(header + "\n".join(moved_text).rstrip("\n") + "\n", encoding="utf-8", newline="\n")
Path(main_p).write_text("\n".join(src), encoding="utf-8", newline="\n")
still = sorted({fn for fn in funcs for l in src if re.search(r"(?<![\w.])%s\b" % re.escape(fn), l)})
print("still referenced in main:", still)
