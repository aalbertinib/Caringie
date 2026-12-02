---
paths:
  - "scripts/data/map_data.gd"
  - "scripts/data/rules_data.gd"
  - "tools/**/*.py"
  - "tools/**/*.gd"
---

# Caringie — generated scripts and tools/

- `scripts/data/map_data.gd` and `scripts/data/rules_data.gd` are GENERATED: never edit them by hand. Fix the source or the extractor, then rerun it.

| Output | Source | Command (from the project root) |
|---|---|---|
| `scripts/data/map_data.gd`, `assets/map/carte.png`, `assets/map/provinces.png` | `tools/map_source.png` | `uv run --no-project --with scipy --with pillow --with numpy python tools/extract_map.py` |
| `scripts/data/rules_data.gd` | `docs/Caringie, aide de jeu.html` | `python -I tools/extract_rules.py` |
| `assets/units/` | the unzipped « GdG units » archive | `uv run --no-project --with pillow --with numpy python tools/import_units.py "<folder>"` |

- `tools/` is ignored by Godot (`tools/.gdignore`) and excluded from exports (`export_presets.cfg` `exclude_filter`).
- No Python manifest: each script's docstring names its packages.
- Headless performance numbers: `godot --headless --path . --script res://tools/bench.gd`.
