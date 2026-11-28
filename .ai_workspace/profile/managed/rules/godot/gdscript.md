---
paths:
  - "scripts/**/*.gd"
  - "**/*.tscn"
  - "project.godot"
---

# Caringie — GDScript and Godot conventions

_Last verified: 2026-11-28._

- **Godot 4.7, Compatibility renderer** (`gl_compatibility`), GDScript only, 1600×900 canvas-items stretch.
- Player-facing text and code comments are French — keep them French. This includes the refusal strings `*_reason()` returns (`"Ce n'est pas ton tour."`).
- **The rules engine holds no display code.** `scripts/game.gd` decides; the UI and the AI call it. `game.gd`, `ai.gd` and `data.gd` extend `RefCounted`; only `main.gd` and `map_view.gd` extend `Control`.
- Its `*_reason()` functions return `""` when an action is allowed, else the reason it is refused. Each action function calls its own `*_reason()` first and returns its failure value if it is not `""` (`false`, or `{}` for `battle` and `duel`) (`recruit` → `recruit_reason`). A new action gets both, and the UI and AI ask the `*_reason()`, never re-check the rule themselves.
- Scripts share data through `const D = preload("res://scripts/data.gd")`; keep that form.
- `data.gd` is taken from the game aid (`docs/Caringie, aide de jeu.html`); the map is a placeholder because the aid has no board. A rule value that differs from the aid is a finding, not a fix.
- `*.gd.uid` are Godot's: keep each beside its script, never hand-edit.
- No unit tests. `godot --headless --path . -- --autotest` (`main.gd:73`) plays 5 seeded AI-only games and prints stats; say whether a change was run that way or only reasoned about.
