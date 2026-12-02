# Caringie — feature inventory (01_scan)

_Scanned 2026-12-02 from `develop` at `4416631` plus working tree. Read-only inventory; it is the list
`03_migrate` works through, one feature per run. Edit, merge, rename or reorder features here before
migrating. A section's line range runs from its `# ---` marker to the line before the next one; line
numbers drift, the markers do not._

## Project profile

| Item | Value |
|---|---|
| Stack | Godot 4.7, GDScript only, Compatibility renderer, 1600×900 canvas. Python 3 generators in `tools/` (no manifest; `uv` inline deps) |
| Size | 29 `.gd` files; `main.gd` 8,102 lines, `game.gd` 1,677, `net.gd` 1,487 |
| Architecture | One Godot project, a monolith. Pure rules object `scripts/game.gd` (`RefCounted`, `*_reason()` pattern); `ai.gd`, `data.gd` also `RefCounted`. `main.gd`: setup, game UI, turn sequencing, menus, tutorial, settings, saves, every test mode. `net.gd`, `relay.gd`, `relay_server.gd`, `version.gd`: online play. `updater.gd`: self-update. The rest are display scripts |
| Generated | `scripts/map_data.gd` (`tools/extract_map.py`), `scripts/rules_data.gd` (`tools/extract_rules.py`, from the game aid) |
| CI | `.github/workflows/ci.yml`: import, load (fails on `SCRIPT ERROR`), `--autotest` with exactly 5 `seed` lines. `release.yml`: exports + GitHub release. `pages.yml`: invite page from `docs/join` |
| Verification | No test framework. Headless modes dispatched in `main.gd` `_ready`: `--autotest` (`_autotest`, seeds 11/22/33/44/55, AI only), `--tutotest`, `--shot*`, `--updatetest`, `--trailer`, `--nettest-host/join/mj/rejoin/resume`. Also `tools/bench.gd` (perf) |
| Game state | `Game.STATE_KEYS` (`game.gd` `# --- État complet`): turn, order, cur, humans, provinces, regions, units, heroes, players, allies, alive, quests, ether_prov, logs, popups, next_id, over, winner, win_reason, move_order, active_hero, hap, fired, pr_hist, hist, tally, start_rolls, dice_wait, dice_slots |
| user:// files | `settings.cfg`, `interface.cfg`, `engine.cfg`, `saves/`, `reconnect.cfg` (per kind under nettest), `link_cmd.txt`, `caringie_link.reg` (all `main.gd`); `relay.cfg` (`net.gd`); `update/` (`updater.gd`) |
| Docs | `docs/architecture.md`, `docs/audit/*.md`, game aid `docs/Caringie, aide de jeu.html`, `CLAUDE.md`, `.claude/rules/{godot,net,tools}/*.md` |
| Conventions | French player text and comments (vouvoiement); snake_case files; commits are plain imperative sentences; branches `develop`, `main` |
| Already specced | none (`specs/` does not exist) |

## Inventory

Dependencies first: rules engine, AI and game master, UI, online play, platform.

### Rules engine (`scripts/game.gd`, `scripts/data.gd`)

| Spec | Purpose | Source (anchors) | Verified by | Data / state | Conf. |
|---|---|---|---|---|---|
| `specs/001-map-houses-and-units` | Houses (5 playable, 6 neutral, la Curie, Routiers), unit and hero types, regions and provinces, rich provinces, map graph and its queries | `data.gd:1-92`; `game.gd:220-257` (`_build_map`, `_link`, `_spawn*`); `game.gd` `# --- Requêtes` 258-406; `dist_map` 433; generated `map_data.gd` (geometry, adjacency) | autotest (indirect) | provinces, regions, units, heroes, next_id | high |
| `specs/002-game-setup-and-turn-order` | Starting forces and heroes, neutral garrisons, turn order rolled with dice (all at once, or one die per house with tie-break regroups) | `game.gd` `# --- Mise en place` 50-96, `# --- Ordre du tour, dé par dé` 97-219 | autotest; nettest (dice action, protocol 4) | order, humans, players, allies, alive, start_rolls, dice_wait, dice_slots | medium: Q1 |
| `specs/003-rounds-turns-and-actions` | Round start (quest rotation, scheduled event, a neutral with no troops raises a Dhuir), turn start (3 Actions, 1 activation, income, deploying pending recruits, re-enabling troops), turn end, order closing (an unused march order gives its Action back) | `game.gd` `# --- Déroulé des tours` 445-646 (`begin_round` 447, `begin_turn` 475, `end_turn` 504, `close_orders` 614, `_spend_act` 622, `_deploy` 627); `income` 338 | autotest | turn, cur, players[*].acts/activ/r/pending, move_order, active_hero, hap | high |
| `specs/004-recruitment-and-resupply` | Recruiting by type with per-type limits; resupply | `game.gd` `# --- Recrutement` 688-742, `# --- Ravitaillement` 1089-1129 | autotest | units, players[*].r/rec/pending | high |
| `specs/005-movement-and-conquest` | March order with a move budget, reach and blocking, unit range, province and region capture | `game.gd` `# --- Déplacement` 743-868, `# --- Conquête` 869-908 | autotest | move_order, units[*].moves, provinces[*].owner | high |
| `specs/006-battles` | Targets, hero bonus, D10 + (Att − Def) on the outcome table, odds preview, retreat | `game.gd` `# --- Batailles` 909-1088 (`battle` 945, `battle_odds` 1016, `duel_odds` 1045, `_retreat` 1065); `data.gd:56-67` (OUTCOMES) | autotest | units, logs, tally | high |
| `specs/007-influence-and-alliances` | Buying Influence steps (paliers) with neutral houses, integrating allies, levy, the Curie's Dhuir | `game.gd` `# --- Influence` 1130-1292 (`infl_cost` 1132, `influence` 1166, `_gain_palier` 1182, `_integrate` 1223, `levy` 1252, `curie_dhuir` 1282) | autotest | players[*].inf/pr/traded, allies, alive | high |
| `specs/008-heroes-and-duels` | Hero activation and action points, once-per-turn actions, hero movement, duels, wounds; the Champion's free duel | `game.gd` `# --- Héros` 1293-1584 (`activate` 1307, `hero_move` 1385, `duel` 1472, `_hurt_hero` 1534); `data.gd:39-43` | autotest | heroes, active_hero, hap, players[*].cha_used | medium: Q2 |
| `specs/009-events-and-quests` | Scheduled events at turns 5, 10, 15 (Routiers, Ether province, Varhliges), quest pool and completion | `game.gd` `fire_event` 463-473, `# --- Événements et quêtes` 647-687, `quest_here`/`do_quest` 1397-1449, `ether_reason`/`ether` 1549-1584; `data.gd:69-73` | autotest | quests, ether_prov, fired, players[*].ether_used | medium: Q2 |
| `specs/010-victory-and-final-scoring` | Military win at 7 capitals; after turn 20, ranking by Prestige, then allies, then a tie-break chain | `game.gd` `end_turn` 509-519, `_win` 577-584, `_final_scoring` 586-612, `capitals_for_victory` 346; `data.gd:6-7` | autotest (prints `win_reason`) | over, winner, win_reason | medium: Q3 |
| `specs/011-game-statistics` | Per-turn records of 9 stats and Prestige, combat counters, Statistics window (G / 9), end-of-game table | `game.gd:37-48`, `_note_prestige`/`stat_now`/`_count` 523-575; `stats_view.gd`; `main.gd` `_fill_end_screen`/`_house_table` 5886-5960 | autotest | pr_hist, hist, tally | high |

### Opponents and the game master

| Spec | Purpose | Source | Verified by | Data | Conf. |
|---|---|---|---|---|---|
| `specs/012-ai-opponents` | Turn of a house nobody plays: battle when favourable, recruit, march on a target capital, Influence, resupply, hero turn | `ai.gd:9-187`; `main.gd` `_run_ai` 6172 | autotest | the whole Game | high |
| `specs/013-game-master` | Optional game master: off-rules edits (resources, units and heroes, hero HP, ownership, trigger an event), each logged | `game.gd` `# --- Maître du jeu` 1585-end (`MJ_ARGS` 1596, `mj_reason` 1605, `mj_edit` 1645); `main.gd` `# --- Maître du jeu` 7844-7986; `net.gd` `mj_peer` 1264, `SEATS` 42 | nettest-mj | any STATE_KEYS field | medium: Q4 |

### Solo UI (`scripts/main.gd` and display scripts)

| Spec | Purpose | Source | Verified by | Data | Conf. |
|---|---|---|---|---|---|
| `specs/014-setup-screen` | Choosing houses, heroes and colour set; checks before start; start of the game | `main.gd` `# --- Mise en place` 3160-3536 (`_build_setup` 3162, `_setup_check` 3338, `_start_game` 3431); `look.gd` | shot | none | medium: Q5 |
| `specs/015-dice-table` | Start-of-game table where houses roll for turn order (click your own die, or automatic) | `dice_table.gd`; `main.gd` 1529-1605 (`_show_dice` … `_wait_dice_all`) | shot, nettest | start_rolls, dice_wait | high |
| `specs/016-map-view` | Board image and recolour shader, province labels, unit sprites, zoom and pan, reach and path display, effects | `map_view.gd` 1-195, `# --- Vue` 196, `# --- Effets` 290, `# --- Portée et chemin` 512, `# --- Dessin` 541 | shot, shot-panels | none | high |
| `specs/017-game-screen-and-orders` | Icon dock and floating panels (fold, close, resize, saved layout), top bar, hero bar, players table, « Actions possibles » menu, province, hero and Influence panels, battle and duel odds, clicks, keyboard actions | `main.gd` `# --- Interface de jeu` 3537-4671, `# --- Table des joueurs` 4672-4854, `# --- Menu « Actions possibles »` 4855-6008; `hud_panel.gd` | shot, shot-panels, shot-sizes, tutotest | `user://interface.cfg` | low: ~2,500 lines in one spec (Q6) |
| `specs/018-turn-flow-journal-and-undo` | End-turn button and confirmation, AI turns in sequence, popups and toasts, notifications, journal with province links, Ctrl+Z undo of dice-free actions (solo only) | `main.gd` `# --- Journal` 6009-6075, `# --- Tours` 6076-6488; `_act`/`_refusal`/`_undo*` 6500-6604 | tutotest | logs, popups; undo stack in memory | high |
| `specs/019-rules-window-and-hover-tips` | In-game rules window with search and term links, hover tips from the game aid | `main.gd` `# --- Règles` 2175-2455, `_tip*`/`_hintify` 2078-2166; generated `rules_data.gd` | shot | none | high |
| `specs/020-tutorial` | Tutorial offer, learning game, step-by-step overlay | `tutorial.gd`; `main.gd` `# --- Tutoriel` 1483-1528, 1606-1695 | tutotest | `settings.cfg` | medium: `tutorial.gd` not read yet |
| `specs/021-saves-and-resume` | Autosave, saves window (load, multi-select delete), resume solo or as host | `main.gd` 6944-7021, 7384-7405, `# --- Sauvegardes` 7430-7527; `saves_menu.gd` | nettest-resume | `user://saves/` (Game.to_state + summary) | medium: Q7 |

### Online play

| Spec | Purpose | Source | Verified by | Data | Conf. |
|---|---|---|---|---|---|
| `specs/022-online-lobby-and-play` | ENet host and join, UPnP, lobby with chat, ready state, seats (AI, game master, idle) and locks; host-authoritative game; flood limits | `net.gd` `# --- Ouvrir, rejoindre, quitter` 115-370, `# --- Salon` 1045-1281, `# --- Partie` 1282-end; `main.gd` `# --- Partie en ligne` 6489-6662, `# --- Salon` 6663-6943, 7144-7376, `# --- Hôte` 7528-7843 | nettest-host/join/mj | full STATE_KEYS on the wire | medium: large; rate and size caps (`net.gd:56-59`) need a careful read |
| `specs/023-online-reconnect` | Leave and rejoin mid-game with a key; host waits frozen or hands the house to the bot; auto-reconnect at launch | `main.gd` 7022-7116, 7726-7830; `net.gd` `rejoin` 666, `_c_rejoin` 1353, `REJOIN_WAIT` 54 | nettest-rejoin, nettest-host=2,decide | `user://reconnect.cfg` | high |
| `specs/024-invite-codes-and-links` | Invite codes listing several addresses (obfuscated, plain accepted), `caringie://join/` links, OS link registration, ordered attempts, web invite page | `net.gd` 242-370, `# --- Forme 2 du code` 371-624, `probe` 626, `_order` 699, `_try_next` 730; `main.gd` `_join_link` 7377, `_register_link` 7406; `docs/join/index.html`; `.github/workflows/pages.yml` | nettest (relay fallback prefix) | `user://link_cmd.txt`, `user://caringie_link.reg` | medium: `docs/join/index.html` not read yet |
| `specs/025-relay` | Optional relay when no direct path exists: wire format, host peer, client peer, headless server | `relay.gd` (`RELAY_PROTOCOL` 17, `Wire` 27, `ClientPeer` 177, `HostPeer` 294, `# --- Le serveur relais` 485); `relay_server.gd`; `net.gd` `set_relay` 173-241; `tools/relay/README.md` | nettest via relay | `user://relay.cfg` | high |
| `specs/026-version-compatibility` | Version parsing and comparison, protocol fingerprint (`NET_PROTOCOL` + Godot version + RPC table) checked at auth; the older side must upgrade | `version.gd` (`NET_PROTOCOL` 12, `compare` 46, `protocol` 83, `meet` 101); `net.gd` auth 845-918; `main.gd` `_on_version_refused` 7134 | nettest (indirect) | none | high |

### Platform and presentation

| Spec | Purpose | Source | Verified by | Data | Conf. |
|---|---|---|---|---|---|
| `specs/027-self-update` | Exported builds: check GitHub releases, download this OS's zip, check sha256, swap files, relaunch, never downgrade | `updater.gd` (`check_latest` 65, `pick` 102, `install` 212, `_unpack` 304, `_cleanup` 375); `main.gd` `_fill_update_row` 7117; `.github/workflows/release.yml` | updatetest (exported build only) | `user://update/` | high |
| `specs/028-settings-and-keybinds` | Settings window (palette, scale, animations, toasts, confirmations, sound and music, tooltip delay via `engine.cfg`), rebindable shortcuts, layout and tutorial reset | `main.gd` `# --- Paramètres` 2456-2872, `# --- Raccourcis` 2873-3159; `keybinds.gd` | shot-panels | `settings.cfg` (`[keys]`), `engine.cfg` | high |
| `specs/029-escape-menu-and-overlays` | Permanent overlay layer: Escape menu, quit confirmation, snackbar, pinned tips, copy to clipboard, Licences window | `main.gd` `# --- Calque permanent` 1201-1482, `_build_licences` 2846; `pause_menu.gd`, `snackbar.gd`, `licenses.gd` | tutotest, shot-panels | none | high |
| `specs/030-audio-and-feedback` | Synthesised UI sounds, recorded voices and when they play, music, stat-change cues, turn banner, button effects, animation helpers | `sfx.gd`; `fx.gd`; `main.gd` `# --- Retours visuels` 1696-1946, music and mute 2620-2695 | none automated (silent under `--headless`) | `settings.cfg` | medium: no automated check |
| `specs/031-design-system` | Colour tokens and palettes (« parchemin », « sombre »), spacing, radii, type scales, contrast helpers, Theme type variations, bundled fonts, SVG icons | `ui_theme.gd` (`# --- Jetons` 7, `# --- Espacements` 73, `# --- Tailles de texte` 83, `# --- Contraste` 175, `# --- Boîtes` 212); `icons.gd`; `main.gd` `_apply_palette` 2472 | shot-catalog | none | high |
| `specs/032-trailer-mode` | Recorded trailer (`--trailer=bande`) and captioned walkthrough (`--trailer=demo`) driving `main.gd` with seeded AI; touches nothing in user:// | `trailer.gd` (`run` 43, `# --- Bande-annonce` 64, `# --- Présentation` 149, `# --- Plans` 293, `# --- Caméra` 461, `# --- Textes` 518); `main.gd:350-356`; `tools/trailer/make_videos.sh` | the run itself (Movie Maker) | none | high |

## Not features

| Item | Why |
|---|---|
| `scripts/map_data.gd`, `scripts/rules_data.gd` | Generated; spec their sources (001, 019) |
| `tools/extract_map.py`, `tools/extract_rules.py`, `tools/import_units.py`, `tools/map_source.png` | Asset and data generators (`tools/.gdignore`) |
| `tools/bench.gd`, `tools/bench_ui.gd` | Performance measurement |
| Headless test modes in `main.gd` | Verification harness; each feature cites the mode that exercises it (Q8) |
| `main.gd` `# --- Briques d'interface` 1947-2174 | Shared widget helpers used by 017, 028, 029 |
| `.github/workflows/ci.yml` | CI; `release.yml` belongs to 027, `pages.yml` to 024 |
| `docs/audit/*`, `docs/architecture*`, `IDEA.md` | Documentation; input to migrate |
| `assets/` | Content |

## Open questions

1. `data.gd:9` says « Ordre de jeu fixe (sens horaire autour de la carte) », but `game.gd` `setup` rolls the order (`_roll_order`). [NEEDS CLARIFICATION: stale comment, or should the order be fixed?]
2. Quest and Ether hero actions sit in `# --- Héros` (`game.gd:1397-1449`, `1549-1584`). [NEEDS CLARIFICATION: 008-heroes or 009-events-and-quests?]
3. `data.gd:7`: the 7-of-12 capital majority is « non chiffré dans les règles »; `game.gd:596-607`: the tie-break chain (capitals → provinces → Richesses → turn order) is not fixed by the rules; `data.gd:53`: the Curie's starting forces are not in the game aid. [NEEDS CLARIFICATION: intended rules or placeholders?]
4. [NEEDS CLARIFICATION: is the game master online-only (`net.gd` seat "mj"), or also available solo?]
5. `humans` is a per-house dictionary (`game.gd:13`, `68`). [NEEDS CLARIFICATION: is local hot-seat play supported, and which spec owns it?]
6. Split 017 (about 2,500 lines of `main.gd`) into orders menu, province panel, hero panel, Influence window, panel layout?
7. Save format and backward compatibility (`main.gd` `_read_save`) not read. [NEEDS CLARIFICATION: must older saves load?] `game.gd:525-526` suggests saves from before `hist` are still handled.
8. Should the headless verification harness get its own spec?

### Checked during the scan (no action)

- `net.gd:65` `TEST_TOKEN`: fixed join token, passed only by the `--nettest-*` path (`main.gd:8020`); not a credential.
- `net.gd:243` `_MIX`: the invite-code obfuscation key; the comment above it states it is not encryption and the join token is the only protection.

## Evidence files

Read set for this inventory (per-feature `record --evidence` lists come in migrate):
`scripts/game.gd`, `scripts/data.gd`, `scripts/main.gd`, `scripts/ai.gd`, `scripts/net.gd`, `scripts/relay.gd`,
`scripts/version.gd`, `scripts/updater.gd`, `scripts/trailer.gd`, `scripts/stats_view.gd`, `tools/bench.gd`,
`.github/workflows/ci.yml`, `.ai_workspace/brownfield/stages/01_scan/CONTEXT.md`
