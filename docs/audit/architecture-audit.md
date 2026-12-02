# Caringie — architecture audit

_2026-11-29. Code at `778c36e` + working tree (another session is editing `main.gd` UI code and `ui_theme.gd`
at the same time, so line numbers may drift; the section markers are the anchors). Read-only: no source changed._

Baseline, run on 2026-11-29 with Godot 4.7.1: `--headless --quit` loads clean (exit 0). `--autotest`
plays 5/5 games to turn 20 with exit 0 (winners: Contus, Ceste ×3, Framée).

Yardstick: Godot 4 practice (scene/node ownership, signals up and calls down, typed GDScript), general
design (single responsibility, one source of truth, testability) and this project's own rules
(`.claude/rules/godot/gdscript.md`). Severity uses `.ai_workspace/code-health/references/engineering-standards.md` §6:
**1** correctness · **2** contract · **3** state · **4** missing verification · **5** simplification.
Each finding gives a failure scenario. Where I could not write a concrete one, the finding says **suspicion**.

## Verdict in five lines

1. **The core is sound.** `game.gd` is a pure, seeded `RefCounted` with a consistently applied `*_reason()` contract (13 of 14 actions). Online play is host-authoritative, with real hardening. This is the hard part and it is right.
2. **The problem is one file.** `main.gd` is 5,445 lines, 220 functions and 130 member variables, with 18 responsibilities. These include the game *controller* (turn loop, AI pacing, undo, autosave) and the network *protocol* (state deltas). Those belong neither in a view nor in `net.gd`.
3. Because the controller lives in the UI, every headless runner (`--autotest`, `tools/bench.gd`) re-implements the turn loop, and the real one is never tested without a screen.
4. `_refresh()` mixes rendering with persistence and broadcasting.
5. Nothing asserts a rule. The engine is the most testable thing in the project and has no tests.

## What works — keep it

| Strength | Evidence |
|---|---|
| Engine holds no display code; engine → data only | `game.gd`, `ai.gd` extend `RefCounted`, preload only `data.gd`/`map_data.gd` |
| `*_reason()` contract applied | 13/14 actions call their reason first (checked by script over `game.gd`); `ai.gd` asks reasons only (`ai.gd:41,54,124,134,146,164,167`) |
| Deterministic engine | `setup(…, seed)`; `--autotest` seeds 11…55 |
| State is plain data, one list of keys | `STATE_KEYS`, `to_state()` deep-copies, `game.gd:276-296` |
| Host-authoritative network, hardened | version handshake in SceneMultiplayer auth before any RPC, token, rate limit, `MAX_STATE`/`MAX_LIST`, arg signatures `NET_ACTS` (`main.gd:183-190`), `get_var()` without objects, `--join=` link cannot inject other flags (`main.gd:296-303`) |
| Signals up, fields down | `map_view` emits `province_clicked`/`hovered`/…; `net` emits 12 signals; `main` injects `fx.sfx`, `tuto.fx` |
| Display helpers are small and single-purpose | `snackbar` 91, `pause_menu` 98, `icons` 80, `fx` 154, `sfx` 222 lines |
| Design tokens, contrast-checked | `ui_theme.gd`, `--shot-catalog` |
| Generated data from the game aid | `map_data.gd`, `rules_data.gd` from `tools/*.py` |
| Re-entrancy guarded | `_on_net_act` refuses while `ai_running`; MJ paths check `ai_running` and `_halted()` |

## Findings, ranked

| # | Rank | Finding | Effort |
|---|---|---|---|
| A1 | 3 | `main.gd` holds the game controller and network protocol: a god object | L |
| A2 | 4 | No assertions on rules; the real turn loop is untested headless | S–M |
| A3 | 3 | `_refresh()` saves and broadcasts as a side effect of drawing | M |
| A4 | 2 | `start_move` has no `start_move_reason()`; the client re-implements the rule | S |
| A5 | 3 | Per-game look state lives in statics and is serialised in 3+3 places | S |
| A6 | 5 | ~600 lines of dev tooling ship inside `main.gd` | M |
| A7 | 5 | The engine is untyped at the boundary (`var g`) | S |
| A8 | — | The game state contract is split (`STATE_KEYS` vs save extras) — **suspicion** | S |
| Q1 | — | The whole UI is built in code (a question, not a finding) | — |

### A1 — `main.gd` is the controller, the view and half the protocol (rank 3)

**What.** The 18 section markers show what lives in one `Control`: setup screen, game UI (~1,725
lines), rules and settings windows, tutorial, feedback effects, turn sequencing (`_end_turn`,
`_run_ai`), undo (`_undo_snap`), saves (`_save_game`, `_read_save`), host validation
(`_on_net_act`, `_net_args_ok`), the **state delta protocol** (`_net_push`: per-client owners +
new log entries + ack + resync, `main.gd:4947-4995`; client side `_on_net_state`, `main.gd:5084-5110`),
the game master, and five test harnesses. Its state is 130 member variables, among them `g`,
`ctrl`, `me`/`home`, `undo_stack`, `ai_running`, `paused`, `waiting`, `lead_peer`, `_net_logs`,
`_net_log_seq`. The protocol is split down the middle: `net.gd` owns the transport and the lobby, and
`main.gd` owns what a state message *means*.

**Failure scenario.** Adding a feature to the protocol means editing `_net_push` and
`_on_net_state` in a 5,400-line UI file. Take a new delta, e.g. units only. A mismatch between the two
halves shows only in a live 3-process `--nettest` run, because neither half can run without the
other or without a `Control`. Related: A2 (the turn loop cannot be tested without the UI) and A3.

**Proposal** (incremental, behaviour-preserving, one commit each):
1. `scripts/session.gd` (`RefCounted` or a `Node` child of main): owns `g`, `ctrl`, `me`/`home`, `undo_stack`, `ai_running`, `run_ai()` (as a coroutine that emits `house_played(pid, touched)` so main can flash and pause), `act()`, autosave. `main.gd` keeps only presentation.
2. Move `_net_push`/`_on_net_state`/`_on_net_act`/`_net_args_ok`/`NET_ACTS` into `net.gd` or a `net_sync.gd` that talks to the session, not the UI.
3. Split the view by window: `setup_screen.gd`, `lobby_card.gd`, `orders_panel.gd`, `influence_window.gd`, `rules_window.gd`, `settings_window.gd`, `game_charts.gd` (`PrChart`, `InfBar` are already inner classes). `hud_panel.gd` shows the pattern works here.

Order matters: (1) first, because it unblocks A2 and A3.

### A2 — Nothing asserts a rule; the real turn loop is untested headless (rank 4)

**What.** `--autotest` prints stats and always exits 0 (`main.gd:709-727`). `tools/bench.gd`
copies the same loop. Both call `AI.play_turn(t, pid); t.end_turn()` directly. The loop players
actually run, `main._run_ai()` (`main.gd:4052-4086`), also handles `ctrl == "idle"` seats, the pause
while a dialog waits, and `guard < 50`. No headless run covers it.

**Failure scenario.** A change makes `income()` pay 0. The autotest still prints five games and exits 0,
so nobody sees it. Or a change to `_run_ai` breaks idle seats: no automated run executes that branch.

**Proposal.** A `tools/test_rules.gd` (`extends SceneTree`, like `bench.gd`) with ~20 seeded
assertions on `Game`: income, the 3-Action budget, `close_orders` refund, capture, the victory
threshold, `to_state → load_state` round-trip equality, and one per `*_reason` refusal. It should exit
non-zero on failure. Once A1 step 1 exists, run the session's `run_ai()` headless. Optional: GUT,
if you want a framework. A script with `assert` and `quit(1)` is enough to start.

### A3 — `_refresh()` saves and broadcasts as a side effect of drawing (rank 3)

**What.** `_refresh()` (`main.gd:2789`) calls `_autosave()` and `_net_push()` before refilling the UI.
It has 58 call sites, including a plain province click (`_on_province`, `main.gd:3393+`). On a host,
every refresh runs `g.to_state()` (deep copy, including up to 400 log entries) and `var_to_bytes()`
just to see whether anything changed (`main.gd:4952-4970`).

**Failure scenario.** (a) A code path that changes `g` but forgets `_refresh()` neither saves nor
reaches clients. Correctness then depends on a UI call. (b) Every click on the map serialises the
whole game on a host. The cost has **not been measured** (`tools/bench_ui.gd` measures `_refresh` and
could). Labelled as a likely cost, not a bug.

**Proposal.** Commit points belong to the controller: `session.act()`/`end_turn()` mark the state
dirty, and one `_process`/`call_deferred` flush saves and pushes once per frame. `_refresh()` only draws.

### A4 — `start_move` breaks the `*_reason()` contract (rank 2)

**What.** `start_move` (`game.gd:604-611`) checks `acts < 1 or cur_pid() != pid` inline and has no
`start_move_reason()`. It also ignores `over`. So the client's `_act` re-implements the rule in
the UI (`main.gd:4217`: `g.players[me].acts < 1 or not _my_turn()`), which the project rule forbids.

**Failure scenario.** A rule change, say "no march order while a hero is active", is made in
`start_move` only. The client UI keeps offering the order and optimistically enters move mode. The
host refuses, and the player sees the mode drop with no reason given.

**Proposal.** Add `start_move_reason(pid)` (French string, same style). `start_move` calls it, and
`main.gd` uses it for the button and in `_act`. Small, isolated, and it touches `main.gd` lines the UI session
is not editing (`Partie en ligne` section).

### A5 — Per-game look state in statics, serialised in many places (rank 3)

**What.** House colour sets and hero genders are `static var` in `look.gd` (`sets`, `genders`,
`look.gd:88-89`), outside `Game`. They are written at 3 sites (`main.gd:2115-2134` new/resume,
`5062-5064` client start) and sent or saved at 3 (`2158` net start, `4894` save, `5171` rejoin), each by hand.

**Failure scenario.** A new per-game look field, e.g. a custom banner, is added to save and start
but not to rejoin (`main.gd:5171`). A reconnecting client then shows default looks, which only a
manual rejoin test reveals.

**Proposal.** One `Look.to_state()`/`Look.load_state()` pair (or move the look into the session
state) and call it at all six sites.

### A6 — Dev tooling ships in `main.gd` (rank 5)

**What.** `_shot` (186 lines), `_shot_sizes`, `_shot_panels`, `_shot_catalog` (91), `_autotest`,
`_nettest` (105) and the `settings_io`/`layout_io` switches add up to ~600 lines plus flags in
`_ready()` (`main.gd:262-325`). All of it ships in exported builds.

**Failure scenario.** Low. Every new mode adds another `"--x" in targs` test to `_ready()` and
`settings_io`. One that is forgotten writes the player's settings during a test (the reason `settings_io` exists).

**Proposal.** Move each to `tools/*.gd` (`extends SceneTree`, instantiate `main.tscn`, drive it), as
`tools/bench_ui.gd` already does. Keep a single `test_mode` flag on main. `--join=` stays.

### A7 — Untyped engine boundary (rank 5)

**What.** `var g` is untyped in `main.gd:29` and `map_view.gd:17`, as is `static func play_turn(g, …)`
in `ai.gd:8`. All ~250 `g.` calls are dynamic: no editor completion and no parse-time check of method
names. Units, heroes and players are dictionaries. That is deliberate (it makes `to_state()` trivial),
so it is not the finding.

**Failure scenario.** A rename such as `g.influence_reason` → `g.infl_reason` that misses one call
site loads clean (`--headless --quit` will not catch it) and fails only when that button is built.

**Proposal.** `var g: Game` (the `const Game = preload(...)` already in `main.gd` works as a type), the
same in `map_view.gd`, and `g: Game` in `ai.gd` (add the preload). A one-line change per file. Enable
the `UNTYPED_DECLARATION` warning later if you want it enforced.

### A8 — State contract split (suspicion)

`STATE_KEYS` excludes `rng` and `log_seq`. Saves add `seed`/`rng` by hand (`main.gd:4894`), and
`log_seq` is never saved. I checked that this is *currently* harmless: the host resets `_net_logs` on
start and resume, and undo is solo-only. But "the whole game state" now lives in two lists. **No failure
scenario found**, so this ranks below the rest. If A1 happens, give the session one
`save_state()` that includes the RNG.

### Q1 — Whole UI in code (question for you, not a finding)

`main.tscn` is a single `Control`, and every panel is built in GDScript. That is a legitimate choice:
it diffs well, there are no `.tscn` merge conflicts, and the theme comes from code. But it gives up the
editor preview and inspector and makes each window a long builder function (`_build_setup` 157 lines,
`_build_net_card` 157, `_fill_influence` 127). If it is deliberate, add it to `engineering-standards.md` §2
(deliberate deviations) so future reviews stop asking. If it is not, the windows split out in A1
step 3 are where scenes would start.

## Suggested order

1. **A4** (small, contract) and **A7** (one-liners): safe now and outside the UI session's area.
2. **A2** rules test script: catches regressions from everything after it.
3. **A1 step 1** (session object) → **A3** (commit points) → **A5**.
4. **A1 steps 2–3** and **A6**, when `main.gd` is not being edited by another session.

## Status

- **A4 applied 2026-11-29.** Added `game.gd` `start_move_reason(pid)` (turn/over, then Actions when no order is open); `start_move` calls it first. The client `_act` in `main.gd` now asks it instead of re-checking `acts`. Stricter than before in one case: an open order no longer answers "yes" to a house whose turn it isn't.
- **A7 applied 2026-11-29.** `var g: Game` in `main.gd` and `map_view.gd`, `play_turn(g: Game, …)` in `ai.gd` (each with `const Game = preload(...)`).
- Verified: `--headless --quit` clean; `--autotest` 5/5 to turn 20 with stats identical to the baseline; network trio (`--nettest-host=3` / `-join` / `-mj`, port 24690) all exit 0 with matching journal and map fingerprints. Unverified: whether the nettest client exercises `start_move`.
- Open: A1, A2, A3, A5, A6, A8, Q1.
- **A6 applied 2026-12-02** (branch `refactor/architecture`): the test and capture modes live in `scripts/dev/dev_modes.gd` (`DevModes`), driving `main` from outside. They still ship in exports.
- **A1 step 3 partly applied 2026-12-02**: setup screen, lobby card, rules, settings, shortcuts, journal, game-master panel, « Actions possibles » menu, players table, saves (`SaveStore`) and auto-reconnect are components out of `main.gd` (8,048 → ~4,780 lines). Then the in-game cards: selection (province, hero, recap), Influence, end screen, « Partie », top bar, hero portraits, and the inner drawing classes as files (`TurnBar`, `PrestigeChart`, `InfluenceBar`): `main.gd` ~3,760 lines. Not done: A1 steps 1–2 (session object, protocol out of main).
- Also 2026-12-02: scripts in layer folders with a `class_name` each (no more `preload` consts); A7's typing extends to `stats_view.fill(m: Main, …, g: Game, …)` and `trailer.gd` (`m: Main`).
- Open: A1 steps 1–2, A2, A3, A5, A8, Q1.
