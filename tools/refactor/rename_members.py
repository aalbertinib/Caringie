"""Rename members of main.gd (and a few same-named variables elsewhere) in code only.

usage: python -I tools/refactor/rename_members.py
Strings are never touched. In comments only `old.` followed by a name is renamed
(`g.rng` -> `game.rng`). Edit RENAMES / LOCAL_RENAMES below, then check with
compare_strings.py (no string may change), --headless --quit and --autotest.
"""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from make_component_lib import code_segments  # noqa: E402

# main.gd members: bare in main.gd, `main.X` / `m.X` everywhere else
RENAMES = {
    "g": "game",                     # the Game being played (null on the setup screen)
    "me": "acting_house",            # the house this screen plays now (the player's, or the one a game master runs)
    "home": "player_house",          # the player's own house ("" for a game master without one)
    "ctrl": "house_control",         # house -> "player" / "ai" / "mj" / "idle"
    "cfg": "settings",               # player settings (settings.cfg)
    "ov_root": "overlay_root",       # root Control of the permanent CanvasLayer
    "snack": "snackbar",
    "tuto": "tutorial",
    "layer": "hud_layer",            # everything H hides at once
    "dlg": "popup_dlg",              # the modal popup (events, end of game)
    "pops": "center_windows",        # key -> HudPanel opened in the centre
    "open_pop": "open_center_window",
}
# other scripts whose own variable `g` (a Game) gets the same name
LOCAL_RENAMES = {
    "scripts/ui/map/map_view.gd": {"g": "game"},
    "scripts/core/ai.gd": {"g": "game"},
    "scripts/ui/windows/stats_view.gd": {"g": "game"},
    "scripts/app/trailer.gd": {"g": "game"},
}
EXTRA_RECEIVERS = {"g": ["map."]}   # main sets map.g: the map's own member, renamed above


def rename_text(text, names, receivers):
    """receivers == [""]: bare identifiers; else only after one of the receivers."""
    code_pats, comment_pats = [], []
    for old, new in names.items():
        for r in receivers:
            if r == "":
                code_pats.append((re.compile(r"(?<![\w.$%&^@])" + re.escape(old) + r"\b"), new))
                comment_pats.append((re.compile(r"(?<![\w.])%s(?=\.\w)" % re.escape(old)), new))
            else:
                code_pats.append((re.compile(r"(?<![\w.])%s%s\b" % (re.escape(r), re.escape(old))), r + new))
                comment_pats.append((re.compile(r"(?<![\w.])%s%s\b" % (re.escape(r), re.escape(old))), r + new))
    out = []
    for is_code, chunk in code_segments(text):
        pats = code_pats if is_code else (comment_pats if chunk.startswith("#") else [])
        for p, n in pats:
            chunk = p.sub(n, chunk)
        out.append(chunk)
    return "".join(out)


for f in sorted(Path("scripts").rglob("*.gd")) + sorted(Path("tools").glob("*.gd")):
    t = f.read_text(encoding="utf-8")
    key = f.as_posix()
    if key == "scripts/app/main.gd":
        new = rename_text(t, RENAMES, [""])
        new = rename_text(new, {k: v for k, v in RENAMES.items() if k in EXTRA_RECEIVERS},
                          sorted({r for k in EXTRA_RECEIVERS for r in EXTRA_RECEIVERS[k]}))
    else:
        new = rename_text(t, RENAMES, ["main.", "m."])
        if key in LOCAL_RENAMES:
            new = rename_text(new, LOCAL_RENAMES[key], [""])
        if key == "scripts/dev/dev_modes.gd":
            new = rename_text(new, {"game": "game"}, [""])
            new = new.replace("main.map.g.", "main.map.game.").replace("main.map.g ", "main.map.game ")
    if new != t:
        f.write_text(new, encoding="utf-8", newline="\n")
        print("renamed in", key)
