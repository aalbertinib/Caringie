# Audit 2026-11-28 — checklist (resume from here if interrupted)

Task: (1) rules written as a specification from the game aid, (2) audit `game.gd`/`ai.gd`/`data.gd`
against it with a council, (3) UI audit with a council, (4) proposals. Read-only on source.

- [x] Extract game aid text (source: `scripts/rules_data.gd` SECTIONS = aid text)
- [x] `docs/audit/rules-spec.md` — rules as numbered requirements
- [x] Read `game.gd`, `ai.gd`, `data.gd`; map each requirement to code
- [x] Rules council (skeptic / pragmatist / guardian) on the draft findings
- [x] `docs/audit/rules-audit.md` — verdict per requirement, findings with file:line
- [x] Screenshots (`--shot`) + read `main.gd` UI structure
- [x] UI council (UX / game design / accessibility)
- [x] `docs/audit/ui-audit.md` — proposals, prioritised
- [x] Headless load + `--autotest` run, results recorded
- Councils launched (rules x3, UI x3). Load: clean. Autotest: 5/5 to round 20, no military win, Ceste won 3/5, 65-215 R unspent.
- DONE 2026-11-28: rules-spec.md, rules-audit.md, ui-audit.md written. No source changed.

# UI proposal 2026-11-29 — implementation checklist (`ui-design-proposal.md`, "implement all")

- [x] 1 Layout B: sizes saved as a share of the canvas (old `w/h` still read), Journal/Province heights fit content
- [x] 2 Layout A: small screen starts compact; a centre window hides the side panels it covers, restores them on close
- [x] 3 Tokens: spacing/radius/type scale; palettes as data; warm "Parchemin" default + "Sombre neutre" setting
- [x] 4 Components (overrides in main.gd 118 -> 82: house colours and one-off spacing remain): IconToggle, Badge, ParchmentCard, FactionHeader, AlertIcon; fewer overrides in main.gd
- [x] 5 Alert strip; « reste N Actions » badge on Fin du tour under the top bar; end-turn button names what is left
- [x] 6 Faction header (emblem in province title), rule terms open their rule on click, middle click pins a tooltip, Règles/Paramètres off the dock, band, nested rule tooltips, dock diet, "Premiers pas" folds after turn 1
- [x] 7 Component catalogue screenshot; design-system section in gdscript.md; load + autotest + size/panel checks
- [x] Bundled fonts: Alegreya (OFL) for serif titles and map labels, from github.com/google/fonts; body keeps Godot's built-in sans
