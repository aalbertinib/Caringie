"""Turn a group of main.gd functions and state into a component script, in one go.

usage: python -I tools/refactor/make_component.py spec.json control_members.txt

spec.json:
  {"out": "scripts/ui/windows/lobby_card.gd", "class": "LobbyCard", "field": "lobby",
   "doc": ["Ligne 1 du commentaire de classe", "…"],
   "funcs": ["_build_net_card", …], "vars": ["net_ui", …],
   "rename": {"_build_net_card": "build", "net_ui": "ui"}}

1. extract_component.py moves the functions and vars (main's own code then says field.x);
2. names are renamed in the component, in main (field.old) and in every other script
   (main.old / m.old -> main.field.new);
3. the component gets `var main: Main` and `_init(m)`, main gets `var field := Class.new(self)`.
Check afterwards: --headless --quit, --autotest (identical), --tutotest, --shot*, --nettest.
"""
import json, re, subprocess, sys
from pathlib import Path

spec = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
ctl = sys.argv[2]
MAIN = Path("scripts/app/main.gd")
out, cls, field = Path(spec["out"]), spec["class"], spec["field"]
ren = spec.get("rename", {})
moved = spec["funcs"] + spec.get("vars", []) + spec.get("consts", [])

header = Path(sys.argv[1]).with_suffix(".header.gd")
header.write_text("class_name %s\nextends RefCounted\n%s\n\n## The main screen.\nvar main: Main\n"
                  % (cls, "\n".join("## " + l for l in spec["doc"])), encoding="utf-8")
subprocess.run([sys.executable, "-I", str(Path(__file__).with_name("extract_component.py")), str(MAIN), ctl, str(out),
                str(header)] + spec["funcs"] + ["var:" + v for v in spec.get("vars", [])] + ["const:" + c for c in spec.get("consts", [])],
               check=True, env={"FIELD": field, "SYSTEMROOT": "C:\\Windows", "PATH": __import__("os").environ.get("PATH", "")})
header.unlink()


def code_segments(text):
    """Split GDScript source into (is_code, chunk): strings and comments are not code."""
    out, i, n, start = [], 0, len(text), 0
    while i < n:
        ch = text[i]
        if ch == "#":
            out.append((True, text[start:i]))
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append((False, text[i:j]))
            i = start = j
            continue
        if ch in "\"'":
            q = ch * 3 if text.startswith(ch * 3, i) else ch
            out.append((True, text[start:i]))
            j = i + len(q)
            while j < n and not text.startswith(q, j):
                j += 2 if text[j] == "\\" else 1
            j = min(n, j + len(q))
            out.append((False, text[i:j]))
            i = start = j
            continue
        i += 1
    out.append((True, text[start:]))
    return out


def rename(text, pre_old, pre_new):
    pats = []
    for a in sorted(moved, key=len, reverse=True):
        b = ren.get(a, a)
        if pre_old == "":
            pats.append((re.compile(r"(?<![\w.])%s\b" % re.escape(a)), b))
        else:
            pats.append((re.compile(r"(?<![\w])%s%s\b" % (re.escape(pre_old), re.escape(a))), pre_new + b))
    parts = []
    for is_code, chunk in code_segments(text):
        if is_code:
            for p, r in pats:
                chunk = p.sub(r, chunk)
        elif chunk.startswith("#"):
            # comments: only identifier-looking names (with an underscore), never plain words
            for (p, r), a in zip(pats, sorted(moved, key=len, reverse=True)):
                if "_" in a:
                    chunk = p.sub(r, chunk)
        parts.append(chunk)
    return "".join(parts)


t = rename(out.read_text(encoding="utf-8"), "", "")
# _init right after the state block (the first blank-line gap after `var main`)
i = t.index("var main: Main\n")
j = t.index("\n\n", i)
t = t[:j] + "\n\n\nfunc _init(m: Main) -> void:\n\tmain = m\n" + t[j:]
out.write_text(re.sub(r"\n{4,}", "\n\n\n", t), encoding="utf-8", newline="\n")
# a renamed member that a function also declares as a local or a parameter is shadowed there
for new_name in set(ren.values()):
    for k, line in enumerate(t.split("\n"), 1):
        if re.match(r"^\s+(var|for|const) %s\b" % re.escape(new_name), line) or \
                re.match(r"^(static )?func \w+\([^)]*\b%s\b\s*[:=,)]" % re.escape(new_name), line):
            print("WARNING: %s:%d declares '%s', the new name of a member: pick another name" % (out, k, new_name))

m = rename(MAIN.read_text(encoding="utf-8"), field + ".", field + ".")
anchor = "## Test and capture modes"
m = m.replace(anchor, "## %s (%s).\nvar %s := %s.new(self)\n%s" % (cls, out.as_posix(), field, cls, anchor), 1)
MAIN.write_text(m, encoding="utf-8", newline="\n")

for f in list(Path("scripts").rglob("*.gd")) + list(Path("tools").glob("*.gd")):
    if f in (MAIN, out):
        continue
    s = f.read_text(encoding="utf-8")
    s2 = s
    for recv in ("main.", "m."):
        s2 = rename(s2, recv, recv + field + ".")
    if s2 != s:
        f.write_text(s2, encoding="utf-8", newline="\n")
        print("rewired", f)
