# Caringie — rules audit against the specification

_2026-11-28. Spec: `rules-spec.md` (IDs). Code: `scripts/game.gd`, `ai.gd`, `data.gd`, the host order
path in `main.gd`. Council: skeptic, pragmatist, guardian (read-only), synthesised here. Every
finding below was confirmed by at least two readers, or by the synthesiser re-reading the lines.
**Nothing was changed in the source.**_

## Runs

| Run | Result |
|---|---|
| `--headless --quit` | loads, no script error |
| `--autotest` (seeds 11–55) | 5/5 games reach round 20. **No military victory.** Ceste (always first player) wins 3/5. Houses end with 65–215 R unspent. 2–3 quests completed per game (of ~6 announced). One house often reduced to 0 companies. |
| `--shot` | 12 screenshots, used for `ui-audit.md` |

## Verdict per area

| Area | Verdict | Findings |
|---|---|---|
| SET setup | Mostly ✓ | R-6 (no first-player roll) |
| TURN round/turn | ✓ except DIP | R-7 (no promised R) |
| ACT-R recruit | ✓ | — (caps read as "total in play", as the aid's retained reading) |
| ACT-M move | ✗ | **R-2** (2+1 in one action, enemy stop bypassed), R-13 (dest −1) |
| ACT-B battle | Partly | R-4 (winner never chooses), R-5 (hero bonus automatic), R-15 (allied neutral heroes) |
| ACT-I influence | ✗ | **R-1** (paliers never spent), R-9 (Curie Dhuir at palier 10), R-10 (Diplomate discount on the Curie), R-11 (palier-3 gift) |
| ACT-S resupply | ✓ | R-12 (all-or-nothing) |
| HERO | Partly | **R-3** (KO'd hero pushed out of capital), R-16 (no "peut reculer" at 4–6), R-17 (PV bonus silently becomes Comb) |
| QST | ✓ | R-8 (duel quest only for the attacker) |
| MAP conquest | ✓ (one reading) | R-14 (capture by walking into an empty capital) |
| NEU | ✓ | R-18 (conquered neutral's troops vanish map-wide) |
| WIN | Partly | R-8b (retaking your own capital pays +3), R-19 (no elimination) |
| EVT | Partly | R-10b (Routiers retreat), R-20 (Éther choice) |
| DIP | ✗ | R-7 |

## Findings

Severity: **bug** = wrong against an unambiguous rule or an engine defect · **dev** = deviation on a
point the aid states · **open** = the aid is ambiguous; record a decision.

### Bugs

**R-1 · Paliers are never spent (ACT-I5/I6/I7) — bug, high.** `levy` and `curie_dhuir` take the R
price of 1 / 3 paliers (`game.gd:996`, `1024`) and never lower `inf`; nothing anywhere decreases it.
The aid says "payer 1 palier", "payer 3 paliers", tip "Dépense 3 paliers", "répétable tant que tu
restes au palier 5 ou plus", and "alliance rompue si ton Influence tombe à 2 ou moins" — all of which
only work if the track is spent. Effects: the alliance-break rule is dead; Curie Dhuirs are unlimited.
_Caveat (skeptic):_ the aid's own À trancher entry shows the authors hesitated — confirm the reading
before fixing. AI never calls `levy`/`curie_dhuir` at all (`ai.gd:13-25`).

**R-2 · One Move action gives 3 provinces and ignores the enemy stop (ACT-M1/M2/M3) — bug, high.**
`move_reason` counts only ids new to the open order (`game.gd:593-597`), so a company already moved
in that order moves again (range 2 then 1, `game.gd:559`). The second leg starts in the enemy
province it just entered, and `reach_from` only blocks `p != start` (`game.gd:548`), so the stop rule
is bypassed. Duplicate ids `[5,5]` also pass and add `moves += 2` (`game.gd:593`, `619`).
Fix: refuse ids already in `move_order.ids` and duplicates.

**R-3 · A hero KO'd in a duel is pushed out of its capital (HERO-5/7) — bug, medium.**
`duel` skips the forced retreat only if the `_hurt_hero` text contains "capitale" (`game.gd:1207`);
the text is "…rentre à %s" (`game.gd:1241`). PV were reset to max (`game.gd:1240`), so the hero is
moved to a neighbour of its capital — possibly hostile: the fallback takes the last neighbour without
checking enemies (`game.gd:1209-1212`). Fix: have `_hurt_hero` return a flag, not a string test.

**R-13 · `move_units` accepts `dest = −1` — bug, medium (network).** `move_reason` skips the reach
check when `dest < 0` (`game.gd:604`); `move_units` has no guard (unlike `hero_move`, `game.gd:1101`),
sets `u.prov = -1` and runs `check_capture(-1)` → `provinces[-1]`, the last province. The host only
type-checks (`main.gd:2450-2467`, checked), so a client's `move_units [[id], -1]` removes the units
from the board and can capture Seurin's region.

**R-9 · Curie Dhuirs still buyable at palier 10 (ACT-I7) — bug, low.** `curie_reason` checks
`< 5` only (`game.gd:1009`); the aid says paliers 5–9.

### Deviations from stated rules

**R-4 · Winner never chooses (ACT-B3).** `_retreat` always picks the province best for the loser
(`game.gd:806-827`), so result 9 plays as 7–8 and 2 as 3–4; the lost company is always the most
expensive (`game.gd:744`). Needs a choice UI for humans (UI U19).

**R-6 · No first-player roll (SET-1).** `order = D.PLAYERS.duplicate()` (`game.gd:44`): Ceste always
starts. Autotest: Ceste won 3/5. Fix: seeded shuffle/rotation at setup.

**R-7 · No promised Richesses between players (DIP-2, TURN-3).** Only the MJ "res" edit moves R
(`main.gd:2623`). Needs UI and net sync (L).

**R-8 · Quest and Prestige edges (QST-3, WIN-2).** Duel quest credited only when the acting hero wins
(`game.gd:1202`, `1216`). Capital +3 flag is per player and unset for your own home capital
(`game.gd:54-55`, `647-652`): losing and retaking it pays +3. (Alliance +3 cannot repeat — refuted by
the skeptic: an alliance only ends with `alive = false`.)

**R-10 · Diplomate discount applies to the Curie (ACT-I2).** `infl_cost` does not check the house kind
(`game.gd:873-880`); the aid says "capitale neutre". It also discounts levy and Curie Dhuir prices
(`game.gd:987`, `1015`). **R-10b · Routiers retreat** through `_retreat` (`game.gd:749`), but the tip
says they never leave their province.

**R-11 · Palier-3 gift (ACT-I3)** is always a Dhuir and silently lost with no enemy-free capital
(`game.gd:931-935`).

**R-15 · Allied neutral heroes never add their battle bonus** (`hero_bonus` keys on `h.fac == c`,
`game.gd:685`, while the target is the controller, `675`): Reynalt stops defending Carmes once Carmes
is allied.

**R-16 · Duel 4–6 "peut reculer"** is not offered. **R-17 ·** choosing +1 PV at 6 PV silently gives
+1 Combativité (`game.gd:1150-1155`).

**R-20 · Émanation choice** is not validated in the engine (`game.gd:1256-1266`; the host checks it
at `main.gd:2466`), and the Curie is accepted although the aid says "maison neutre". "Once per house"
is a prototype addition (`data.gd:71`), not in the aid.

### Open points — record a decision

| ID | Point | Current reading |
|---|---|---|
| R-5 | Hero in battle: automatic +2/+3, or a declared hero action? The aid says both ("présent" vs "déclaré au lancement"). | automatic, free, best hero (`game.gd:681-690`) |
| R-12 | Resupply with too little R | refuses entirely (`game.gd:852`) |
| R-14 | Capital taken by walking into it empty (aid: "à l'issue de la bataille") | captures (`game.gd:623`) |
| R-18 | Conquered neutral: its troops anywhere on the map | deleted (`game.gd:662-663`); integration converts them instead |
| R-19 | Player with no capital / elimination; "si l'allié sacré est éliminé" (ACT-I8) | no elimination; pending troops wait forever (`game.gd:432`); heroes return to an enemy-held capital |
| — | Military majority | 7 of 12 (`data.gd:7`), checked at end of own turn — equivalent in practice, captures only happen on your turn |
| — | Routiers "voisin de gauche" | next player in order (`game.gd:464`) |
| — | 0-PV hero PV on return | reset to max (`game.gd:1240`) |
| — | Curie starting troops | Garde + 2 Dhuirs de la Curie (`data.gd:53`) |

## Engine contract (convention: every action calls its own `*_reason()`)

Safe over the network today because the host pins `pid = g.cur_pid()` and checks the sender owns it
(`main.gd:2435-2437`, checked). Inside the engine:

- `start_move` has no `*_reason`; `main.gd:2055` re-checks its guard itself.
- `hero_ready_reason` returns "" for the active hero without checking turn/owner/`over`
  (`game.gd:1065`); `quest_reason` and `ether_reason` rely on it and check no turn.
- `move_reason` checks no turn; `start_move` returns true when an order is open before checking `cur_pid` (`game.gd:581`).
- Malformed ids/types raise errors on the host instead of a refusal: unknown hero (`game.gd:896`,
  `1250`), unknown unit type (`512`), out-of-range province (`503`, `836`). Host behaviour after
  such an error: unverified.
- `ai.gd:156` reads `ether_used` directly instead of `ether_reason`.
- The AI draws from `g.rng` (`ai.gd:51`, `149`, `165`): any AI change shifts every later roll, so
  seeded autotest stats are not comparable across AI edits.

## Balance (from autotest + code; not rule errors)

- **R hoarding is an action bottleneck, not prices.** Every R sink costs one of 3 actions;
  recruiting is 1 per capital per turn (`game.gd:509`) and the AI stops at 12 companies
  (`ai.gd:49`). Cheapest lever: AI spends on levy / Curie Dhuirs / resupply above ~20 R (needs R-1 settled first).
- **No military wins.** AI attacks at edge ≥ 0 (`ai.gd:40`) ≈ 40 % to win, every engaged company
  becomes Disorganised, Disorganised losers die — attacks wear the attacker down; the AI resupplies
  last (`ai.gd:23`). Fix the AI before touching the 7/12 threshold.
- **First-player advantage** — see R-6.

## Recommended order

1. ~~**R-2, R-3, R-13, R-9**~~ — **fixed 2026-11-28** in `game.gd` (+ Move button label in `main.gd`).
   R-2: a company already in the open order starts a new order (1 Action) instead of moving again
   for free (`move_needs_new_order`); duplicate ids refused. R-3: KO decided from PV before the hit;
   forced retreat skips provinces with enemies. R-13: `move_units` refuses a destination outside the
   map. R-9: `curie_reason` refuses at palier 10. Checked by a headless script (15/15) and `--autotest`.
2. **R-6** first-player roll (S).
3. **Decide R-1** (are paliers spent?), then implement it together with the AI using levy / Curie Dhuirs.
4. Engine contract: `start_move_reason`, turn checks in `hero_ready_reason`/`move_reason`, bounds checks on ids (S–M).
5. R-8, R-10, R-10b, R-11, R-15–R-17, R-20 in one pass (S each).
6. Record the open-point decisions in the aid's « À trancher » or in `data.gd` comments.
7. R-4 and R-7 when the UI for them is planned (M–L).
