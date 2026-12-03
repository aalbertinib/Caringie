---
paths:
  - "scripts/**/*.gd"
  - "**/*.tscn"
  - "project.godot"
---

# Caringie — GDScript and Godot conventions

_Last verified: 2026-11-28._

- **Godot 4.7, Compatibility renderer** (`gl_compatibility`), GDScript only, 1600×900 canvas-items stretch.
- **Code comments, doc comments and docs are English; player-facing text is French.** French covers every string the player can see, including the refusal strings `*_reason()` returns (`"Ce n'est pas votre tour."`). Address the player with **vous** (vouvoiement, imperatives in `-ez`), never `tu`; button tooltips may describe what the button does in the 3rd person (`"Recentre la carte…"`). The rules window text (`rules_data.gd`) is generated from the game aid: fix wording in `docs/Caringie, aide de jeu.html`, then rerun `python -I tools/extract_rules.py`.
- **The rules engine holds no display code.** `scripts/core/game.gd` decides; the UI and the AI call it. `game.gd`, `ai.gd` and `data.gd` extend `RefCounted`; only `main.gd`, `map_view.gd` and `hud_panel.gd` (a `PanelContainer`) are nodes.
- Its `*_reason()` functions return `""` when an action is allowed, else the reason it is refused. Each action function calls its own `*_reason()` first and returns its failure value if it is not `""` (`false`, or `{}` for `battle` and `duel`) (`recruit` → `recruit_reason`). A new action gets both, and the UI and AI ask the `*_reason()`, never re-check the rule themselves.
- Every script has a `class_name` matching its file in PascalCase (`data.gd` → `GameData`, `ui_theme.gd` → `UITheme`); refer to scripts by class name, never `const X = preload("res://…gd")`. Layout: `scripts/data` (const data, generated), `core` (rules engine, AI), `net`, `app` (composition root, settings, updater), `ui/{theme,fx,components,map,windows}`, `dev` (test and screenshot modes).
- `data.gd` is taken from the game aid (`docs/Caringie, aide de jeu.html`); the map is a placeholder because the aid has no board. A rule value that differs from the aid is a finding, not a fix.
- `*.gd.uid` are Godot's: keep each beside its script, never hand-edit.
- No unit tests. `godot --headless --path . -- --autotest` (`scripts/dev/dev_modes.gd` `autotest`; CI runs it: `.github/workflows/ci.yml`) plays 5 seeded AI-only games and prints stats; say whether a change was run that way or only reasoned about.
- Saved files (constants at the top of `main.gd`): `user://settings.cfg` (shortcuts under `[keys]`), `user://interface.cfg` (panel layout), `user://engine.cfg` (tooltip delay, read only at launch via `application/config/project_settings_override`). The `--shot*`, `--autotest`, `--tutotest`, `--updatetest`, `--nettest*` and `--trailer` modes neither read nor write them (`main.gd` `settings_io`).

## Design system (`scripts/ui/theme/ui_theme.gd`)

- **Tokens only.** Colours by semantic name (`UITheme.SURFACE`, `UITheme.CARD`, `UITheme.TEXT`, `UITheme.MUTED`, `UITheme.GOLD`, `UITheme.DANGER`…), never a `Color("#…")` in UI code. The palette ones are `static var`s set by `UITheme.use_palette()` ("parchemin" by default, "sombre"); so no `const X := UI.SURFACE` in other scripts — use a `var`. Faction colours come from `look.gd` and go through `UITheme.readable()`.
- **Scales.** Spacing `UITheme.SP_1`…`SP_6` (4, 8, 12, 16, 24, 32); radius `UITheme.R_CTRL` (4: buttons, fields) and `UITheme.R_CARD` (8: cards, panels); text `FS_SMALL` 14 (minimum) … `FS_HERO` 44.
- **Components are type variations** built in `UITheme.build()`: buttons `PrimaryButton`, `DangerButton`, `FlatButton`, `ChipButton`, `IconButton`, `AlertButton`, `ParchmentButton`; labels `TitleLabel`, `HeadingLabel`, `SectionLabel`, `MutedLabel`, `BodyLabel`, `StatValue`, `Badge`, `ParchmentLabel`, `ParchmentHeading`; panels `Card`, `Sunken`, `Overlay`, `ParchmentCard`. A new look gets a variation there; `add_theme_*_override` in `main.gd` is for faction colours and one-off sizes only.
- **New palette or token:** check contrast (text ≥ 4.5:1 on SURFACE, CARD, RAISED; disabled ≥ 3:1), then `godot --path . -- --shot-catalog` (one image per palette) before calling it done.
- Anything under `main.gd`'s `CanvasLayer` (`ov_root`) needs `ov_root.theme` set as well: the window theme does not cross it.
- **Fonts.** The serif is bundled: `assets/fonts/Alegreya-Variable.ttf` and its italic (SIL OFL 1.1, `assets/fonts/OFL.txt` must ship with them: exported by the presets' `include_filter` and shown in the « Licences » window). `UITheme.serif`, `UITheme.serif_bold` (the `wght` axis at 700 via `FontVariation`) and `UITheme.map_font()` load them, with a system serif as fallback. Body text uses Godot's built-in sans. A new font goes in `assets/fonts/` with its licence file, never a `SystemFont`.
