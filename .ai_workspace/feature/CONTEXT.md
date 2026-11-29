# Feature workspace — spec-driven, with spec-kit

_Last verified: 2026-11-29._

Layer 1. Identity + routing — read on entry from `.ai_workspace/CONTEXT.md`, never auto-loaded.

spec-kit supplies the commands (`/speckit-*`) and the artifacts (`specs/<NNN-feature>/`). This
workspace supplies the stage boundaries, and the write guard makes them real: each stage can
write its own artifacts of the **active** feature and nothing else.

## When to use this — and when not to

Use it for a change with a decision someone could disagree with: a new capability, a new public
surface, a behaviour change other code depends on, a data-model change.

| Situation | Go instead |
|---|---|
| A bug fix with an obvious correct answer | just fix it, with a test |
| A change fully specified in the request | just do it |
| A refactor with no behaviour change | an ordinary edit, or `code-health/` |
| A spike | don't stage it |

**One feature per run.** The active feature is `.specify/feature.json` → `feature_directory`
(or `SPECIFY_FEATURE_DIRECTORY`). Every `{feature}` path below means that folder.

## Setup — once per project

```bash
specify init --here --integration claude    # needs the specify CLI: uv tool install specify-cli
```

Never add spec-kit's `agent-context` extension: it rewrites `CLAUDE.md`, which ICM owns.

## Layout

```
CONTEXT.md                 ← you are here
stages/00_constitution/    ← project principles           → .specify/memory/constitution.md
stages/01_spec/            ← what and why                 → {feature}/spec.md        [GATE after]
stages/02_plan/            ← how                          → {feature}/plan.md + design [GATE after]
stages/03_tasks/           ← ordered task list            → {feature}/tasks.md
stages/04_implement/       ← build, in committed batches  → source diff + ticked tasks
stages/05_verify/          ← check against the spec       → output/ report            [GATE after]
```

## Rules at every stage

1. One stage per session. Load only what the stage's Inputs table lists.
2. **Stop at a gate.** Present the artifact and wait — the human reads it, edits it if needed,
   and starts the next stage in a new session.
3. A later stage never changes an earlier stage's decision. If the spec or plan is wrong,
   stop and say so; re-running that stage is cheap.
4. Commit after 04, before 05, so 05 reviews one diff.

## Routing

Work out the stage from the active feature's files before doing anything else:

```bash
cat .specify/feature.json 2>/dev/null; ls "$(sed -n 's/.*"feature_directory" *: *"\([^"]*\)".*/\1/p' .specify/feature.json 2>/dev/null)" 2>/dev/null
```

| State | Stage |
|---|---|
| no `.specify/memory/constitution.md` | `00_constitution` |
| new feature requested, or no `spec.md` | `01_spec` |
| `spec.md`, no `plan.md`, **request approves the spec** | `02_plan` |
| `spec.md`, no `plan.md`, no approval | **stop** — at the gate |
| `plan.md`, no `tasks.md`, **request approves the plan** | `03_tasks` |
| `tasks.md` with unticked items | `04_implement` |
| all tasks ticked and committed, no report in `05_verify/output/` | `05_verify` |

File state wins over phrasing when they disagree.

## Claude Code wiring

| Stage | Command | Arm the guard with |
|---|---|---|
| 00 | `/stage-00-constitution` | `icm stage 00_constitution` |
| 01 | `/stage-01-spec <feature description>` | `icm stage 01_spec` |
| 02 | `/stage-02-plan` | `icm stage 02_plan` |
| 03 | `/stage-03-tasks` | `icm stage 03_tasks` |
| 04 | `/stage-04-implement [task filter]` | `icm stage 04_implement` |
| 05 | `/stage-05-verify` | `icm stage 05_verify` |

`ICM_ACTIVE_STAGE=<stage> claude` works too. The `speckit-*` skills can be run bare, but then
only the never-write list applies — the stage boundary is a sentence, not a constraint.
