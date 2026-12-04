# Plan — « Suggestions software » (Note.md, 30/11/2026)

_Written 2026-12-05 on branch `notes-feedback`. Proposal only: nothing below is implemented._

Ordered by value ÷ effort. Each item: where it lands, the steps, what "done" means, and the risk.

| # | Suggestion | Effort | Depends on |
|---|---|---|---|
| 1 | One end-of-turn button that lists the remaining actions | S | — |
| 2 | Notifications button bottom-right, toasts beside it | S | 1 |
| 3 | « Actions possibles »: recruitment merged per region, one Influence entry | S | — |
| 4 | Rename your heroes (optional) | S | — |
| 5 | Flavour phrases for actions (FR, EN later) + named quests (Liste évènements de quêtes.md) | M | — |
| 6 | AI profiles for solo games | M | — |
| 7 | Neutral factions behaviour | M–L | rules decision |
| 8 | Token angle follows the move / faces the enemy (optional) | S–M | — |
| 9 | Extra graphic assets (icons, animations, reviewed cards, tokens) | L | art |

## 1 · Merge « Actions restantes » (flag icon) into « Fin du tour »

Today: `main.gd` builds `end_v` (bottom right) with `todo_btn` (icon « orders », count) beside the end-turn button; `todo_menu.gd` holds the list; `confirm_end` already asks before ending with actions left.

Steps:
1. Remove `todo_btn` from the end row (`main.gd`, around `todo_btn = _icon_btn("orders"…)`); keep `todo_menu` as is.
2. End-turn click: if `todo_menu.items()` is empty → end the turn; otherwise open `todo_menu` anchored above the button, with a last row « Passer le tour quand même » (`DangerButton`) that ends the turn.
3. `confirm_end` becomes redundant: either drop the setting or keep it to skip the list (decide).
4. Keep the `todo` shortcut opening the same list.

Done: one button; with actions left the list opens and its last row ends the turn; `--tutotest` step « Finir le tour » still targets `end_v`; tutorial text updated.

## 2 · Notifications button bottom-right

Today: the bell (count) is in the bottom dock; toasts and the snackbar show centre-screen (`snackbar.gd`).

Steps: move the bell into the freed slot of `end_v` (item 1); anchor the notification list and toasts bottom-right above it (`snackbar.gd` placement); keep the snackbar for refusals (centre, short). Check `--shot-sizes` at ×1 and ×1.5 (no overlap with the Selection panel).

Done: nothing covers the map centre except refusals; `UITheme.fit_issue` clean on every size.

## 3 · « Actions possibles » panel

Today (`todo_menu.gd` `items()`): one « Recruter » row per unit type and capital; one « Influence » row per house.

Steps: group recruit rows by capital → one row « Recruter à X (n possibles) » that calls `_select_prov(cap, true)` (same pattern as « Marcher »); replace the per-house Influence rows by one « Influence » row that opens the window (`_open_pop("inf")`), only when `influence_reason` allows at least one.

Done: the list is at most one row per region per kind.

## 4 · Rename heroes (optional)

Steps: hero names live in the game state (`heroes[].name`). Add an action `rename_hero(pid, hid, name)` + `rename_hero_reason` (owner, length 1–24, not over) in `game.gd`; add to `net_sync.NET_ACTS`; bump `NET_PROTOCOL`; a pencil button on the hero card (`selection_card.gd`) opens a `LineEdit` dialog. Also at setup (`setup_screen.gd`, hero picks) if wanted.

Done: renamed online and solo; saved; journal uses the new name from then on.

## 5 · Flavour phrases + named quests

Steps:
1. `scripts/data/flavour.gd` (`Flavour`): `const PHRASES := {"move": [...], "battle_win": [...], "recruit": [...], …}` French only; `Flavour.pick(kind, rng)`.
2. Use it in `game.log_msg` detail or in toasts only (not in the rules engine's decisions). Seeded by `game.rng` so online clients see the same line.
3. Named quests from `Liste évènements de quêtes.md`: today a quest is « province + hero type » (`game.gd` quest pool). Add `GameData.QUEST_TEXTS := {province: [[title, text, req_type or "any"], …]}` and pick one when a quest is announced; « Prouver sa valeur » maps to the duel quest with a minimum Combativité of 2. **Rule check first**: the doc gives 3 / 2 Prestige like today, but adds "any hero" quests and a Combativité minimum — confirm against the game aid before coding.
4. English: only if a translation system is wanted (Godot `TranslationServer` + `.po`); out of scope until decided.

Done: each announced quest shows its title and text in the popup, journal and Partie window; autotest unchanged.

## 6 · AI profiles (solo)

Today `ai.gd` (183 lines) is one behaviour.

Steps: extract the weights it uses (attack edge threshold, recruit vs. influence priority, quest/Ether pursuit, resupply) into a profile dictionary; ship 3 profiles (« Conquérant », « Diplomate », « Prudent ») + the current one as « Équilibré »; choose per house at setup (random by default); `--autotest` prints win rate per profile over the 5 seeds to tune.

Done: profiles change the stats in `--autotest` visibly; no profile wins > 60 % over 20 seeds.

## 7 · Neutral factions behaviour

Today the rules say neutrals never move nor attack (`rules_data.gd`, Influence section). Any behaviour (defend, retake their capital, levy when threatened) is a **rule change**: write it in the game aid first (`.ai_workspace/feature/` spec stage), then implement in `ai.gd` as a "neutral" profile. Not a pure software task.

## 8 · Token angle (optional)

`map_view.gd` `_draw_units` draws upright textures. Steps: keep a per-group facing (last move direction from `_feedback()` travels, or toward the nearest enemy group in the province) and draw with `draw_set_transform` rotation limited to ±20° or a horizontal flip. Cheaper variant: flip only (face left / right). Check readability in `--shot`.

## 9 · Graphic assets

Needs art (icons, animations, card reviews, token update) — cannot be produced in code. Code side is ready: icons are SVG paths in `icons.gd` `SHAPES`, units in `assets/units/<colour>/`. Plan: list missing icons from `--shot-catalog`, commission or draw, import with `tools/import_units.py`.

## Left out on purpose

- « Idées gameplay » (supply cost, hero heal, more events, company abilities, neutral attack penalty, capital loss): rules decisions, ignored as asked.
- « Changer la musique » (retour 02/12): needs a new track; drop the file in `assets/musics/` and point `main.gd` `MUSIC` at it.
