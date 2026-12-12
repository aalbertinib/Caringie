# Caringie — UI components

_Last verified: 2026-12-12._ The layout and script list are in `CLAUDE.md` (Structure) and `docs/architecture.md`; this file only holds the conventions for adding a component.

- **Composition, not inheritance.** `scripts/app/main.gd` (`Main`) owns the game state and holds one instance of each component; there is no base window class.
- **A window is a `RefCounted`** in `scripts/ui/windows/`, built with `X.new(main)` (`_init(m: Main)`; a few older ones get it in `build(main)` instead), keeping `main` and its own state. It builds its nodes itself (usually `build()`), fills them from `main.game`, and reads or acts through `main` (`main.act(method, args)` for any game order, never the engine directly; `main.refresh()` after a change). Method names follow the neighbouring windows (`build`, `fill`, `open`, `close`, `toggle`); add only those it needs.
- **Reusable pieces** go in `scripts/ui/components/` (`widgets.gd` static builders: `Widgets.label`, `Widgets.btn`, `Widgets.card`…; `HudPanel` for dockable panels). Map drawing is `scripts/ui/map/map_view.gd`; theme, icons and faction looks are `scripts/ui/theme/`.
- **Data** (`scripts/data/`) is `const` only: `GameData` from the game aid, generated `map_data.gd` / `rules_data.gd`, `Flavour` (mood lines under popups, no rule).
- **Not only windows:** game flow, input and services are components too (`main.turns`, `main.orders`, `main.shortcuts`, `main.windows`, `main.notifs`, `main.prefs`…: `docs/architecture.md` §4). A new concern gets its own component in the matching folder, a typed member in `main.gd` (`var x := X.new(self)`), and is called as `main.x.method()`. Members of `main` or of a component that other scripts call are public (no leading `_`).
- **No reference cycles.** A component keeps `main` (a node), never another RefCounted that keeps it back (a cycle leaks at exit): reach siblings through `main.<field>`.
- **Freed nodes.** Godot 4.7.1 crashes on a method call on a freed node. A node kept across an `await`, a timer or `call_deferred` is checked first (`x == null` is true for a freed object; `is_instance_valid`); a coroutine compares `main.game` with the game it started on before going on.
- **Rules stay in `scripts/core/game.gd`** (`*_reason()` + action); `AI` (`scripts/core/ai.gd`) plays through the same functions, with weights from `AI.PROFILES`.
- **Naming:** files snake_case, `class_name` PascalCase matching the file, variables and functions snake_case, signals snake_case.
- Player text French (vous), comments English — see `.claude/rules/godot/gdscript.md`; floating cards — `.claude/rules/godot/ui-layout.md`.
