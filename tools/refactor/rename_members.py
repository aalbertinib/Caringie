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
    "_refresh": "refresh",
    "_act": "act",
    "_hex": "hex",
    "_my_turn": "my_turn",
    "_snack": "snack",
    "_select_prov": "select_province",
    "_clear": "clear_children",
    "_fc": "faction_color",
    "_start_game": "start_game",
    "_obtn": "order_button",
    "_icon_btn": "icon_btn",
    "_show_hero": "show_hero",
    "_my_capital": "my_capital",
    "_rect": "rect_of",
    "_map_safe": "map_safe",
    "_sel_here": "sel_here",
    "_flow": "flow",
    "_scroll": "scroll",
    "_go_capital": "go_capital",
    "_sync_view_offset": "sync_view_offset",
    "_quit_action": "quit_action",
    "_player_label": "player_label",
    "_last_cur": "last_cur",
    "_do_quit": "do_quit",
    "_wrap_btn": "wrap_btn",
    "_seat_who": "seat_who",
    "_copy": "copy_text",
    "_build_game_ui": "build_game_ui",
    "_ask_quit": "ask_quit",
    "_still_to_play": "still_to_play",
    "_stack_setup": "stack_setup",
    "_pending_load": "pending_load",
    "_owner_who": "owner_who",
    "_ord_rect": "ord_rect",
    "_new_game_id": "new_game_id",
    "_focus_sel": "focus_sel",
    "_fill_end": "fill_end",
    "_seat_name": "seat_name",
    "_refusal": "refusal",
}
# other scripts whose own variable `g` (a Game) gets the same name
LOCAL_RENAMES = {}
EXTRA_RECEIVERS = {}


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
    if new != t:
        f.write_text(new, encoding="utf-8", newline="\n")
        print("renamed in", key)
