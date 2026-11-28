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
