# Caringie — UI, theming and design system proposal

_2026-11-29. Follows `ui-audit.md` (its items U1–U19 and N1–N10 are mostly done) and the
2026-11-29 council on layout. Evidence: `--shot`, `--shot-sizes`, `--shot-panels` screenshots of
2026-11-29 and the code (`ui_theme.gd`, `main.gd`, `hud_panel.gd`). The comparisons with other
games come from general knowledge of those games, **not re-checked against their current versions**._

## 1. Where Caringie stands

| Area | Today | Verdict |
|---|---|---|
| Colour tokens | 17 named colours in `ui_theme.gd:8-26`, contrast ≥ 4.5:1 checked by `readable()` | Good base |
| Type scale | 6 sizes, 14–44 px (`ui_theme.gd:29-34`) | Good, but heading levels jump (17 → 20 → 26) |
| Fonts | **System fonts only**: Georgia/Cambria/Times for serif, Godot's fallback for sans (`ui_theme.gd:43-52`) | Risk: looks different on Linux/macOS (no Georgia), no French-accent guarantee per OS |
| Spacing | Separations of 0, 2, 4, 6, 8, 10, 14, 16, 22 px across `main.gd` (24× "6") | No scale; values chosen per spot |
| Radii | 0, 4, 6, 8, 10 | Five radii for one look |
| Components | Type variations: Primary/Danger/Flat/Chip buttons, Title/Heading/Section/Muted/Body labels, Card/Sunken/Overlay panels | Good; missing Badge, Stat, Tooltip-rich, Toggle-icon |
| Ad-hoc styling | ~116 `add_theme_*_override`/`Color(` calls in `main.gd` | Main source of drift |
| Identity | Dark slate + gold, serif titles | Reads "generic dark app", not "medieval kingdom" |

## 2. What similar games do

| Game | Pattern worth taking | Fit for Caringie |
|---|---|---|
| **Crusader Kings 3** | Nested tooltips: a term in a tooltip is itself hoverable; pin a tooltip open | High: rules terms (Influence, palier, désorganisée) already have hover tips from `rules_data.gd` |
| **Europa Universalis IV / CK3** | "Alerts" row at the top: icons for things needing attention, click to jump | High: replaces part of "Actions possibles" with a compact always-visible strip |
| **Civilization VI** | One big context button (Fin du tour ↔ "Unité à commander") that walks the player to the next pending thing | High: Entrée/N already do this; the button label could say what's next |
| **Old World** | Turn summary + event cards with clear consequences; strong parchment/ink identity | High for theming |
| **Polytopia** | Minimal HUD, one panel at a time, huge touch targets | Medium: argues for the compact mode (option A) |
| **Endless Legend / Humankind** | Panels with a strong frame and faction-coloured header band; ornate but readable | Medium: faction band on panel headers |
| **Diplomacy-likes, Root (digital)** | Board-game look: map is the hero, UI is a thin frame of cards | High: Caringie is a board game at heart |
| **Battle for Wesnoth** | Right sidebar with terrain/unit stats under the cursor; Shift shows all | Medium: hover info already exists via tooltips |

Common thread: **the map is the screen; UI is a frame around it**, and **one thing at a time**
(only one large panel opens over the map).

## 3. UI improvements, ranked

1. **Layout: options A + B together** (council of 2026-11-29). They do not conflict:
   B fixes how sizes are stored, A decides what shows on a small screen. Do B first.
   - B: save `w/h` as a share of the canvas (keep reading the old absolute keys); Journal and
     Province heights fit their content up to the saved size.
   - A: below `SMALL_H`, side panels start folded; opening a centre window hides the side panels it
     covers (as Province already is, `main.gd` `_ctx_by_pop`) and brings them back on close.
2. **Alert strip** (EU4/CK3): small icons under the top bar for "battle possible", "companies can
   march", "Influence step affordable", "quest available". Click = jump. Replaces the text box above
   Fin du tour, which then only says what is left.
3. **Context end-turn button** (Civ VI): when something is still possible, the button reads
   "Compagnies prêtes (2)" and N/Entrée steps to it; when nothing is left it reads "Fin du tour"
   and glows (already does).
4. **Nested rule tooltips** (CK3): underlined rule terms in tooltips open the rule section; pin with
   a middle click or Ctrl.
5. **Dock diet**: 13 buttons → group "Influence, Partie, Règles, Paramètres" under one "Royaume"
   button or keep only the four most used; the rest via keys and the Escape menu.
6. **Province panel**: fold "Premiers pas" into a one-line link after the first turn.
7. **Faction band**: panel headers about a house (Province owner, Partie rows, end screen) get a thin
   band in the house colour + its emblem (`look.gd` `draw_emblem`), as in Endless Legend.

## 4. Theming: "parchment frame, ink map"

Goal: look like a medieval board game (Old World, Root), not a dark admin tool, without losing
contrast.

| Token | Now | Proposed | Note |
|---|---|---|---|
| Panel surface | `#171b24` slate | `#1d1a16` warm umber | warm dark keeps the map colours dominant |
| Card | `#1f2430` | `#26211b` | |
| Border | `#3b4357` | `#5a4a32` bronze | panels read as "framed" |
| Accent | `#e3ad4e` gold | keep | the identity colour |
| Text | `#eef0f4` | `#f3ead8` ivory | warm white; re-check 4.5:1 |
| Parchment (new) | — | `#e9dcc0` with ink `#2a1d10` | for rules, event cards, end screen: light surfaces for long reading |
| Danger/Success | keep hues | warm them slightly | keep ≥ 4.5:1 |

- **Fonts bundled** in `assets/fonts/` (OFL licences): a display serif for titles (e.g. Cinzel or
  IM Fell for headings) and a humanist sans for body (e.g. Source Sans 3 / Noto Sans, full French
  accents). Removes the OS dependency above. _Font choices are suggestions; check licences before
  adding._
- **Ornament, sparingly**: a thin double rule under panel titles; corner flourishes only on the
  end screen and dialogs.
- Keep a **"Sombre neutre" theme** as a setting for players who prefer today's look; the tokens make
  this a table swap.

## 5. Design system

Make `ui_theme.gd` the single source, and `main.gd` stop styling by hand.

**Tokens**
- Colour: semantic names only in UI code — `surface`, `surface_raised`, `surface_sunken`,
  `parchment`, `text`, `text_muted`, `text_faint`, `accent`, `danger`, `success`, `ether`,
  `border`, `focus`. Faction colours stay in `look.gd` and always pass `readable()`.
- Spacing scale: **4, 8, 12, 16, 24, 32** (`SP_1`…`SP_6`). Replace the 9 separations in use.
- Radius: **4 (controls), 8 (cards, panels)**; 0 for full-bleed bars. Drop 6 and 10.
- Type: 14 small, 16 body, 18 H3, 22 H2, 28 H1, 44 hero (ratio ~1.25). Line height 1.4 for body.
- Elevation: 3 levels (panel, raised card, overlay/tooltip) with one shadow each.
- Motion: durations 120/200/350 ms, one ease-out curve; all through `fx.gd`, all off with
  "Animations".

**Components** (Godot type variations, built in `UI.build()`)
- Existing: PrimaryButton, DangerButton, FlatButton, ChipButton, TitleLabel, HeadingLabel,
  SectionLabel, MutedLabel, BodyLabel, Card, Sunken, Overlay.
- Add: `IconToggle` (dock buttons, mute), `Badge` (counts, "1 act."), `StatBlock` (top-bar label +
  value), `ParchmentCard` (rules, events, end screen), `FactionHeader` (band + emblem + name),
  `AlertIcon`.
- Rule: a new widget either uses a variation or adds one; no `add_theme_*_override` in `main.gd`
  except for faction colours. A grep check (`add_theme_.*_override` count in `main.gd`) can guard it.

**Documentation**
- A "Design system" section in `.claude/rules/godot/gdscript.md`: tokens, scale, the
  no-override rule.
- `--shot` gains one "catalogue" screenshot showing every component and token, used to review a
  theme change in one image.

## 6. Suggested order

| Step | Size | Depends on |
|---|---|---|
| 1. Layout B then A | M | — |
| 2. Spacing/radius/type tokens + remove overrides from `main.gd` | M | — |
| 3. Bundled fonts | S | licence check |
| 4. Warm "parchment frame" theme + "Sombre neutre" setting | M | 2, 3 |
| 5. Alert strip + context end-turn button | M | — |
| 6. Faction headers, nested tooltips, dock diet | M | 2 |
| 7. Component catalogue screenshot | S | 2 |

Not covered: colour-blind colour set (needs sprites, `ui-audit.md`), rules U19 (blocked on R-4/R-7).
