# Tier 4 — this project's own profile

_Copy this directory to `.ai_workspace/profile/` in your project. Composed automatically once it exists._

Tiers 1–3 ship with the framework and are shared by every adopter, so **nothing project-specific
may go in them**. That left a team's own conventions with nowhere to live except a hand-written
rule the composer did not manage, or a fork of a shipped profile. This is the tier for them.

```
core → domain → stack → project        later wins, so this overrides anything shipped
```

## Set it up

```bash
cp -r <framework>/core/templates/project-profile .ai_workspace/profile
$EDITOR .ai_workspace/profile/PROFILE.json          # name, evidence level
icm compose --root .
icm audit   --root .                       # confirm the always-on floor is still 0
```

No declaration is needed in `.ai_workspace/profile.json` — the directory being there is the declaration.
That is deliberate: a second place to keep in sync permits the bad failure, a profile sitting on
disk being silently ignored. Add `{"use": "project", "enabled": false}` to `layers` to keep it
dormant, or list `{"use": "project", "skip": [...]}` to leave parts of it out.

## What goes where

| Put it in | For |
|---|---|
| `managed/rules/<area>/*.md` | constraints that auto-load on a `paths:` match |
| `managed/references/*.md` | material the router names on demand — no globs, no per-session cost |
| `managed/skills/<name>/SKILL.md` | a procedure specific to this project |
| `managed/agents/*.md` | a subagent specific to this project |
| `managed/guard.json` | paths nothing may ever write here (generated dirs, vendored code) |
| `managed/stages.json` | stage write boundaries, if you run your own pipeline |
| `seed/ai_workspace/…` | workspace routing and stage contracts you will then edit |

`managed/` is regenerated into `.claude/` on every compose — **edit it here, never there.**
`seed/` is copied once and then yours.

## Two rules the composer enforces

`icm compose` **refuses** a rule here that is scoped `**/*` (or `**`, `*`, `**/*.*`), and refuses
one with no `paths:` frontmatter at all. Both are INV-1 and INV-3 from the framework's own
invariants, checked at compose time because your profile never reaches the framework's test suite.

The first is the expensive mistake: a rule matching everything is Layer 0 wearing Layer 3's
clothes — paid on every session, invisible to the router budget. If it genuinely applies
everywhere, it belongs in the router (where the cost shows up in `icm audit`) or in
`managed/references/` (pulled when named). See `docs/reference/benchmark.md` for what that costs measured.

## Before you add a rule

Ask, in this order:

1. **Have I watched someone get this wrong?** If not, it is a preference. Four rules people
   actually break beat thirty plausible ones — an unread rule makes the whole set look optional.
2. **Does the router already say it?** Then delete one of them. Duplication is how the framework's
   own always-on cost grew to ~3,900 tokens a session before it was measured.
3. **Is this really project-specific?** If it would help any project on this stack, it belongs in a
   tier-3 profile, not here.

## It stays private

| | |
|---|---|
| `release.sh` | packages the framework tree only — cannot see this |
| `test-framework.sh` INV-11 | fails if a `profiles/tier4/` ever appears inside the framework |
| git | it lives in your repo and travels with your code, which is the point |
