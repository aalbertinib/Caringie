# Caringie — full audit: UI/UX, code, rules (2026-12-10)

Branch `feature/ui-polish`, first pass at `81cac45` (2026-12-10), updated at `8834bda` (v0.5.1, 2026-12-11): every finding re-checked, line numbers current. French versions for sharing: Claude docs « Caringie — audit (11/12/2026) » and « Caringie — questions de règles à trancher ». Godot 4.7.1 linux, xvfb 1600×900. **No game code changed by this audit.**
Screenshots: project files `audit-2026-12-10/shots/` (not in the repo) (55 `--shot` images + 40 `--shot-sizes`).
Not covered here: the second turn-order die (another thread).

## Status (2026-12-11, branch `fix/audit-ui-code`)

| Status | Items |
|---|---|
| Fixed | B-3 to B-9, U-1 to U-5, U-7, U-8, U-11 to U-14, C-1, C-2, C-3, C-5 |
| Checked, no change | C-7: every client order with out-of-range ids is refused by its `*_reason()` with no script error (host `_args_ok` already checks types) |
| Not done: rule call | B-1 (needs D1), C-4 (AI spending depends on D1/D2), D1–D4, Q1–Q17 |
| Not done: would add height to the setup screen | U-9, U-10 |
| Covered elsewhere | U-6 top bar (top-bar thread); march hints, bar dividers, event turn numbers, right-click closing (own branches) |

## Runs

| Run | Result |
|---|---|
| `--headless --quit` | loads, no script error |
| `--autotest --autotest-seeds=20` | 20/20 games finish, exit 0, no error. 12-10: 4 military wins / 20, 21/100 houses wiped out, 63 R unspent on average, 29 % above 100 R. 12-11 (8834bda): 5 / 20, 12/100, 56 R, 22 %. Profile wins swing between runs (see section 5). |
| `--tutotest` | 17 steps ok, exit 0 |
| `--clicktest` | all checks ok, exit 0 |
| `--routetest` | 278 marches, 0 failures |
| `--shot` | exit 0; 1 stale check (C-5). Re-run 2026-12-11 on 8834bda. |
| `--shot-sizes` | « rien ne déborde » at every size and scale |

Severity: **P1** = wrong behaviour or misleading the player · **P2** = friction, worth doing soon · **P3** = polish.

---

## 1 · Rules conformity

Status of every open item of `docs/audit/rules-audit.md`, re-checked in `scripts/core/game.gd` today.

| ID | Status today | Where |
|---|---|---|
| R-1 paliers never spent | **Decided in code, contradicted on screen.** « Choix de cette version » says « l'Influence ne baisse jamais ici », but the Règles window and tooltips still say « payer 1 palier », « Dépense 3 paliers », « Alliance rompue si votre Influence tombe à 2 ou moins » (`shot_rules_focus.png`). The player reads a rule that never happens. → **P1, see Decision D1.** | `game.gd:1374`, `1404`; `rules_data.gd` |
| R-2, R-3, R-9, R-13 | fixed (2026-11-28) | — |
| R-4 winner chooses | Partly decided: « le perdant perd sa compagnie la plus chère » is recorded. Result 9/10 « recule là où l'attaquant veut » still sends the loser to the province best **for the loser** (`_retreat`). | `game.gd:1185` |
| R-6 first player | fixed (order dice) | — |
| R-7 promised R between players | open (needs UI + net) | — |
| R-8 duel quest | fixed (first winner, challenger or not). **R-8b open**: your own home capital never sets its `cap%d` flag, so losing and retaking it pays +3 Prestige. | `game.gd:1003` |
| R-10 Diplomate discount on the Curie, levy and Curie Dhuir | open, and **the aid is ambiguous**: hero card says « capitale neutre », Influence rule says « Un Diplomate dans leur capitale : −1 R ». → Decision D2. | `game.gd:1253` |
| R-10b Routiers retreat | open: Routiers lose → `_retreat` moves them; tip says they never leave. | `game.gd:1110` |
| R-11 palier-3 gift | open: silently lost when you have no enemy-free capital (no log line). | `game.gd:1315` |
| R-15 allied neutral heroes | open: `hero_bonus` keys on `h.fac == c`, so Reynalt stops defending Vertcastel once Carmes is allied. | `game.gd:1045` |
| R-16 duel 4–6 « peut reculer » | open (no choice offered) | — |
| R-17 +1 PV at 6 PV | open: silently becomes +1 Combativité. | `game.gd:1560` |
| R-18 conquered neutral's troops | open: deleted map-wide when its capital falls; the rules text does not say what happens to them (« Neutres vaincus : ils reculent… » is about battle retreats, which the engine follows). → Decision D4. | `game.gd:1020` |
| R-19 elimination | open, and now measured: 21 % of houses are wiped out and keep « playing » empty turns until turn 20; their recruits wait forever in `pending`. | `game.gd:706` |
| R-20 Éther choice | fixed in the engine (`ether_reason` refuses non-neutral). « Once per house » is still a prototype addition. | — |

New rule observations (unverified against the full aid; worth a decision):

- **Curie tier 3 passage when the Curie is someone else's sacred ally.** `blocks()` lets you cross Curie troops at tier 3 even when they are commanded by a rival (`game.gd:856`). Probably unintended.
- **Influence on a house allied to someone else** is still sold (`+1 palier (2 R)` on Danebois « alliée à Contus », `shot_inf.png`). Rules: « les autres gardent leurs paliers, sans effet tant que l'alliance dure ». Allowed, but the button should say it has no effect now.

## 2 · Bugs and clear defects

| # | Sev | What | Evidence |
|---|---|---|---|
| B-1 | P1 | Rules text vs engine on Influence spending and alliance break (R-1 above). | `shot_rules_focus.png` |
| B-3 | P2 | **Orders shown twice**: the alert strip under the top bar (« 2 prêtes · Bataille · Influence ») repeats the bottom bar's orders whenever nothing of yours is selected. Already flagged « alert strip still top » after bar v4. | `shot_game.png` |
| B-4 | P2 | **Resource gain float lands on the Journal header** (« +4 R », « +3 R +2 Prestige » drawn over the pin/close icons of the pinned Journal). `_stat_delta` drops it to `TOP_H + 18` under the stat, which is the left column. | `shot_game.png`, `shot_rules_focus.png`, `main.gd:958` |
| B-5 | P2 | **0 % battles offered as orders**: « Carmes 0 % » in the bar, « Bataille possible à Vertcastel · 0 % » in Actions possibles, and the « Bataille » alert chip. A battle you cannot win is noise in a list of « things left to do ». | `shot_battle_pick.png`, `shot_todo_end.png` |
| B-6 | P3 | Setup screen at 1600×900 shows a vertical scroll bar for a few pixels of overflow (thumb almost full height). | `shot_setup.png` |
| B-7 | P3 | March log line says « de X vers Y » with X = province of the **last** company; wrong when the ticked companies come from different provinces. | `game.gd:973` |
| B-8 | P3 | Hub medallion and hero ring stay visible after the game ends. | `shot_end.png` |
| B-9 | P3 | Quest texts (`data.gd` 100–149) have French typos the player reads: « il à été », « questionné » → questionnée, « pourrai » → pourraient, « remplir » (capital R), « maison à plus contribué » → a, « autres.. », « un crypte » → une, « ont doit » → on doit, « Entrevue discrètes » → Entrevues, « Chaque année Haguerue, accueille », « Un de nos informateurs, voudrait », « à été repéré » → a été repérée, « Le tournois » → tournoi, « dictat » → diktat. They come from your quest list file, so I left them for you to OK. | `data.gd` |

## 3 · UI/UX by screen

### Game screen
- **U-1 (P2) Hero ring has no names.** Two identical-looking medallions with 3 tiny HP dashes (`shot_ring.png`). Put the hero's short name (or profile glyph) under each medallion; HP as ≥ 6 px pips.
- **U-2 (P2) Fiche header wastes room.** « Stratège de Ceste » wraps on 2 lines because « Renommer » sits beside it; the stat line orphans « ♥ 3/3 » (`shot_hero.png`). Move Renommer to a small pencil icon after the name; keep the stat line nowrap.
- **U-3 (P3) Orphan « R »** in the Sélection header (« rapporte 2 / R ») at 1600 and 1280 wide. Keep icon + value nowrap.
- **U-4 (P2) At 1280×720 the Sélection column wraps every company row** (« 0/2 / dépl. ») and the Ordres block is cut (`shot_size_game_100_1280x720.png`). Shorter row (« 0/2 ») or a narrower stat format below 300 px.
- **U-5 (P3) Snackbar shows through the hero ring** (« Annulé : déplacement » under « Vos héros », `shot_ring.png`). Hide the snack while the ring is open.
- **U-6 (P3) Top-right crest row** (13 · 10 · 5 · 4 · 0) has no label on screen; reads as unexplained numbers. Its tooltip explains it (`top_bar.gd:244`), but nothing does on sight. Proposal: lead with the word « Prestige » at ≥ 1600 wide.

### Influence, Partie, Règles, Paramètres
- **U-7 (P2) Partie › Maisons shows the same ranking twice** (bars table, then « Détail » with the same Prestige/Capitales/Richesses) and writes Richesses « 6 » in one and « 6 R » in the other (`shot_info.png`). Merge into one table with the « Pour gagner » and « Compagnies » columns.
- **U-8 (P2) Influence buttons on a house allied to a rival** should read « +1 palier (2 R) · sans effet tant que l'alliance dure » (see section 1).
- Règles window reads well after `d010693`; only its content is wrong where noted (B-1).

### Title, setup, lobby, saves, dice, end
- **U-9 (P2) Setup hero figures are tiny and dark** (≈ 50 px, low contrast on the card) — the only place you pick a look. 72 px with a lighter frame.
- **U-10 (P3) Diplomate card wraps** « neutre » onto the figure row at 1600 wide; the other two don't. Shorter talent text or a fixed 2-line height on all three.
- **U-11 (P3) « Héberger » is lit with an empty name**; the lobby then refuses. Disable it with the hint « Indiquez votre nom ».
- **U-12 (P2, already in the 12-09 critique) Ceste grey ≈ muted grey**: « Ceste (vous) » on the dice table and in tables reads as disabled text (`shot_dice_result.png`, `shot_info.png`).
- **U-13 (P3) Dice not tied to seats**: the die sits in the middle, the name at the rim. A coloured rim on each die. (Possibly handled by the dice thread.)
- **U-14 (P2) End screen « Moments clés »** whole lines in house colour (loud; already flagged 12-09).
- Title screen: clean. Saves: clean.

## 4 · Code health

- **C-1** `CLAUDE.md` says `main.gd` is 8 000+ lines; it is 3 796. Structure table lacks `command_bar.gd`, `panel_layout.gd`, `title_menu.gd`, `net_sync.gd`. Run `/icm-verify`.
- **C-2** Unused functions: `Main._dock_rect`, `Net.pid_of`, `protocol_utility.validate_state_size`, `validate_list_length` (only defined, never called — the last two look like protections that were meant to be wired into the host's order check: worth checking before deleting).
- **C-3** Hard-coded colours outside the theme: `main.gd:1968` `Color("#ffd9d1")`, `settings_window.gd:300` `Color(0.05, 0.04, 0.03, 0.96)` (rule: tokens only).
- **C-4** AI never calls `levy`, `curie_dhuir`, and always takes Éther as 3 R (`ai.gd`). This is the main reason R pile up (63 R average left).
- **C-5** `--shot` « journal déplacé » check drags a **pinned** Journal, which by design no longer drags (`hud_panel.gd:416`): the test is stale (prints a miss every run). Unpin before the drag.
- **C-6** ~~`--shot` « relance attend votre clic false »~~ — **fixed** with the second turn-order die (737302e): the check prints true on 8834bda.
- **C-7** Engine contract leftovers from the rules audit still hold: malformed ids from a client raise errors instead of a refusal (unknown hero, unknown unit type). Host behaviour after such an error: unverified.

## 5 · Balance (autotest ×20)

- **Profile results are noise at 20 games.** 12-10: Conquérant 0/26, Diplomate 3/20. 12-11 (after the 2nd die shifted the RNG): Conquérant 3/22, Diplomate 10/30, Équilibré 2/23, Prudent 5/25. Run 100+ seeds before tuning profiles.
- **Wipe-outs: 21 % (12-10), 12 % (12-11)** of houses end with nothing. With no elimination rule (R-19) a human in that state clicks « Fin du tour » for many turns. Needs D3.
- **R hoarding**: see C-4.

## 6 · Decisions needed from you

- **D1 (R-1)** Are paliers spent by levy / Curie Dhuir and can an alliance break? Either (a) keep « never decreases » and rewrite the 3 rule lines, or (b) spend paliers as the aid says (engine + AI). Recommend (a) now (text only), (b) later if you want the alliance-break tension.
- **D2 (R-10)** Diplomate −1 R: neutral capitals only, or the Curie too?
- **D3 (R-19)** A house with no capital and no company: eliminated (out of the order, shown as spectator) or keeps its turns?
- **D4 (R-18)** Conquered neutral's troops elsewhere on the map: deleted (today), or kept as leaderless neutrals?

## 7 · Proposed order

1. B-1 text fix after D1 (S).
2. B-3 drop the alert strip (bottom bar has it all) (S). B-5 hide 0 % battles from orders/todo (S). B-4 float near the stat, over the top bar (S).
3. U-1 names in the ring, U-2 Fiche header, U-4 1280 width (S–M).
4. R-15, R-17, R-8b, R-11 log line, R-10b in one engine pass (S each), then autotest.
5. AI: levy / Curie Dhuir / resupply spending; profile tuning over 100+ seeds (M).
6. U-7 Partie table merge, U-9 setup figures, U-11, U-12 (S each).
7. C-1 docs, C-2 dead code, C-3 tokens, C-5 test (S).
8. R-4 winner's choice UI, R-7 promised R, elimination (M–L).
