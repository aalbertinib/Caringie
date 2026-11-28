# Caringie — UI audit and proposals

_2026-11-28. Council: UX designer, strategy-game UI designer, accessibility guardian (read-only),
synthesised here. Evidence: `--shot` screenshots of 2026-11-28 (`user://shot_*.png`) and the code.
Lines checked by the synthesiser: `main.gd:108-110` (modal kinds), `main.gd:378-382` (`_btn`),
`main.gd:1639` (Tab), `main.gd:2002` (toast cap). The rest is quoted from the council with its own
file:line and has not been re-checked; items marked "unverified" were inferred._

## What already works — keep it

- **Odds before committing**: attack buttons read "Attaquer X · N % de victoire" with a breakdown (`main.gd:1507-1537`); duel odds too (`main.gd:1540-1543`).
- **Move preview**: reachable provinces tinted by distance, with a path arrow (`map_view.gd:376-415`, shot_game).
- **AI turns are paced** (0.7 s per house, touched provinces flash; `main.gd:108`, `1924-1945`).
- **Costs on buttons**, income "+9/tour" in the top bar, "2 / 7 pour gagner" toward military victory.
- **Contrast**: tokens ≥ 4.5:1, faction colours passed through `readable()`, map labels with an auto outline (`ui_theme.gd:17-18, 67-79`; `map_view.gd:138-148`).
- **Panels** remember size and position, clamped to the viewport (`hud_panel.gd:194-203`).
- End-turn confirmation when actions remain (`main.gd:1902-1904`).

## Proposals, ranked

Impact H/M/L · effort S/M/L.

| # | Problem (evidence) | Proposal | Impact | Effort |
|---|---|---|---|---|
| U1 | **Refused actions say why only on hover.** `_btn` greys the button and puts the `*_reason()` in `tooltip_text` (`main.gd:378-382`, checked). Keyboard, touch and new players never see it. | Show the reason as a muted line under the disabled button (or once per section). Keep the tooltip for detail. | H | S |
| U2 | **Panels clip and pile up.** "Annuler le déplacement" under ORDRES is cut at the bottom of the Province panel (shot_game). Partie and Influence open on top of the Héros panel, whose text is clipped at the right (shot_info, shot_inf). Four layers at once in shot_toast. | Pin ORDRES to the panel footer (outside the scroll). Allow one *side* panel at a time; Partie / Influence replace it instead of floating over the map. Size panels to content. | H | M |
| U3 | **Your own battle result is a 9 s toast.** Only `event` and `end` open a dialog (`MODAL_KINDS`, `main.gd:110`, checked); toasts die after 9 s and the 4th evicts the oldest (`main.gd:109`, `2002`, checked). | Your own battles and duels: a result card (dice, totals, outcome, losses) kept in the Province panel until the next action. Pause the toast timer on hover. "N nouveaux" badge on Journal. | H | S–M |
| U4 | **"What happened since my turn?"** Other houses' actions are a 0.7 s flash plus a long journal. `_snapshot()`/`_touched()` already compute changes (`main.gd:1935-1937`). | At the start of your turn, a recap panel: one line per house (conquests, battles, Influence, quests); click → centre map. Keep the province marks until End Turn. | H | S |
| U5 | **Victory race not in view.** The top bar shows "9 · 2e sur 5" and "2 / 7" but not the leader; the leader is only in Partie (shot_info). | "Prestige 9 · Framée 12 (−3)" and "Capitales 2/7 · max Framée 3"; turn red when someone is ≤ 2 capitals from 7. | H | S |
| U6 | **Ownership is colour-only on the map.** 12 hues; #39f749 / #c1f730 / #f7da30 / #988830 / #399864 and #39f7ee / #39a7ee collapse under deuteranopia/protanopia (`data.gd:13-25`, `look.gd:8-12`). Ceste grey ≈ neutral olive-grey (shot_game). No colour-blind option exists. | Per-house emblem beside the unit-count box and on the capital label; a hatch for *Disputée*; a colour-blind-safe set in `look.gd` selectable at setup. Legend for "5*" (meaning of `*` unverified — probably Disorganised). | H | M |
| U7 | **No "what can I do now?"** Hero actions appear only when legal (`main.gd:1696-1711`), recruit only with your capital selected (`main.gd:1513`); shot_hero offers only "Se déplacer". | List every hero action, disabled with its reason (pairs with U1). Add an "Actions possibles" summary near Fin du tour ("Recruter à Attres-bois · 2 attaques · 1 quête"), each entry centres the map. | M–H | M |
| U8 | **Resources line is jargon and tiny.** "ACTIONS ●●○" dots ~8 px; "Activation de héros 1 (+1 contre 1 Action)"; the "Reste : …" chip duplicates the top bar. | "Actions 2/3 · Héros : 1 activation gratuite" in body size; merge the chip into the button: "Fin du tour (2 Actions restantes)". | M | S |
| U9 | **Accidental end of turn.** With "Ne plus demander" on, Entrée ends the turn at once; no undo. | When the warning is off and actions remain, Entrée needs a second press within 2 s. | M | S |
| U10 | **Keyboard-only play impossible.** Dock/panel buttons are `FOCUS_NONE` (`main.gd:1102,1114,1123` and others; `hud_panel.gd:83`); Tab hides panels (`main.gd:1639`, checked), so focus never moves; the gold focus ring (`ui_theme.gd:110-112`) is never seen. Shortcuts exist (Entrée, Échap, 1–7, J/I/P/R/F1, map keys). | Let panel content take focus; move "hide panels" to H; add a key cycling your armies / provinces. | M | M |
| U11 | **Rivals hidden on Influence tracks.** Each neutral card shows only your palier (shot_inf), yet alliances are a race (journal shows Framée climbing Danebois). | Rival markers on each bar; flag "allié : X" clearly. | M | S |
| U12 | **End of game is a generic popup.** `_win` → popup with the reason (`game.gd:382-387`); `_final_scoring` already lists Prestige per house (`game.gd:401-404`). | A results screen reusing the Partie table, key moments from the journal, "Nouvelle partie". A Prestige-per-turn chart needs per-turn history (not stored today). | M | S–M |
| U13 | **Odds only inside the panel.** | With companies selected, hovering an enemy-held neighbour shows "N %" coloured red/amber/green from `battle_odds`. | M | S |
| U14 | **Small text at other sizes.** `SectionLabel` 12 px (`ui_theme.gd:231`) below the 14 px minimum; `canvas_items` stretch shrinks everything at 1280×720 (~9.6 px — calculated, not run). | SectionLabel 14 px; a UI scale option (`content_scale_factor`). | L–M | S |
| U15 | Panels at 0.96 alpha let map labels ghost through text (shot_inf; `hud_panel.gd:37`). | Alpha 1.0. | L | S |
| U16 | Setup: the gold-bordered portraits look selected while no hero is ticked; saved games sit in the online column (shot_setup). | Distinct selected state / click the row to pick; move saves under "Seul". | L | S |
| U17 | Journal: every line blue with "›", so all look like links (shot_game). | Colour by kind only; own entries normal weight, others muted. | L | S |
| U18 | Onboarding: shortcut help is one paragraph (`main.gd:1819`). | Dismissable first-turn checklist (capital → recruit; companies → move; end turn). | L–M | S |
| U19 | Rule UI gaps that follow from the rules audit: the winner never chooses retreat / lost company (R-4); no R transfers between players (R-7). | Only if those rules are implemented — see `rules-audit.md`. | — | M–L |

## Council disagreement, and the call

- **More panels vs. less clutter.** U4, U7 and U12 add content while U2 says the screen is too crowded. Synthesis: do U2 first (one side panel at a time, footers), then put U4 and U12 in *that* side slot — they replace, not add.
- **Accessibility scope.** The guardian rates colour-only ownership HIGH and keyboard play MEDIUM; the other two treat the game as mouse-first. Synthesis: U6 stays high (colour-blindness affects ~8% of men and the map is unreadable without it); U10 is medium and can wait.

## Suggested order

1. U1, U3, U8, U9, U15 — small, fix friction in the core loop.
2. U2 — layout pass, prerequisite for 3.
3. U4, U5, U11, U13 — information for decisions.
4. U6 — colour-blind safety.
5. U7, U10, U12, U14, U16–U18.

## Status (2026-11-28, after the implementation passes)

Commits on `develop`: `752c9d0` (batch 1), `1292f57` (batch 2), `1e782a4` (batch 3 and follow-ups),
then the pass that adds hatching, "Actions possibles", setup fixes and lobby name rules.

| # | Status |
|---|---|
| U1 | Done: refusal reasons as "✕ …" lines under order, recruit, attack, hero and Influence rows. |
| U2 | Done: Province orders pinned to a footer; centre windows replace the side panel instead of stacking. |
| U3 | Done: toasts pause on hover; own battle and duel results stay until clicked. |
| U4 | Done: "Depuis ton dernier tour" recap in the side panel; mentioned provinces tinted while open. |
| U5 | Done (as N5): rank, ties, gap to leader; nearest capital threat in red. |
| U6 | Partly: per-house shape emblems on the map (setting, legend in Partie); contested provinces hatched. Not done: a colour-blind colour set (house colours are baked into the unit sprites). |
| U7 | Done: unavailable hero actions listed, greyed with the engine's reason; "Actions possibles" list above Fin du tour. |
| U8 | Done: Actions line in words; "Reste" merged with the possible-actions box. |
| U9 | Done: second Entrée within 2 s when the warning is off. |
| U10 | Partly: H hides panels, so Tab moves focus between buttons. Map navigation by keyboard is unchanged. |
| U11 | Done: rival markers and list on Influence bars. |
| U12 | Done: end-of-game screen (winner, table, key moments, new game). No Prestige-per-turn chart (history not stored). |
| U13 | Adapted: battles are in-province, so the map tooltip shows odds for provinces you share with an enemy. |
| U14 | Done: SectionLabel 14 px (UI scale setting already existed). |
| U15 | Already a setting (panel opacity). |
| U16 | Done: unpicked heroes' look chips dimmed, picking a look picks the hero; saves heading says "seul ou en ligne" (not moved). |
| U17 | Done: own journal lines in plain text; "›" only when there is a detail. |
| U18 | Done: "Premiers pas" card for 3 turns, with a setting. |
| U19 | Not done: needs the rules from `rules-audit.md` (R-4, R-7) first. |
| N1–N10 | Done (N10 already existed: "Échap : accélérer" in the AI banner). |
