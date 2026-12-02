---
paths:
  - "scripts/**/*.gd"
---

# Caringie — floating panels and wrapped text

_Last verified: 2026-11-29._

- **A floating card sizes itself to its content.** A `PanelContainer` placed under a plain `Control` (not a container: tutorial card, tooltips, banners, menus on `ov_root`) grows with its minimum size but never shrinks. An autowrap `Label` only knows its real height once the container has given it a width, one sort later; before that it wraps one word per line and reports a huge height. A single `reset_size()` right after setting the text therefore leaves the card full-height with an empty bottom.
- So, for every floating card holding wrapped text: give each autowrap `Label` a `custom_minimum_size.x` (its known content width), and call `UITheme.keep_fitted(card, place_func)` once at build time — it re-runs `reset_size()` and the placement whenever the content's minimum size changes.
- A new floating card gets a check in a `--shot` mode with `UITheme.fit_issue(card, get_viewport_rect())` (empty string when it fits its content and the screen). `--shot` already runs it on every tutorial step.
