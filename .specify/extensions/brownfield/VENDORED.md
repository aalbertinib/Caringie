# Vendored: spec-kit-brownfield 1.0.0

_Last verified: 2026-11-25._

Third-party spec-kit extension, copied **unmodified** so the speckit profile's `brownfield/`
workspace works offline and pinned. Every file here except this one is upstream's.

| | |
|---|---|
| Upstream | https://github.com/Quratulain-bilal/spec-kit-brownfield |
| Tag / commit | `v1.0.0` = `7479c5206a573e95890cbc252dd30806121a44bb` (2026-04-10) — the repo's only commit when vendored |
| Licence | MIT, `LICENSE` (kept with the copy, as MIT requires) |
| Vendored | 2026-11-25 |
| Local changes | none — ICM's limits live in the stage contracts, the guard and `/icm-extract`, not here |

## Install into a project

```bash
specify extension add --dev <framework>/profiles/tier3/speckit/vendor/spec-kit-brownfield
```

`icm extract` prints the line with the real path. spec-kit installs it under `.specify/extensions/`
and generates `speckit-brownfield-scan|bootstrap|validate|migrate` skills (names from spec-kit's
`_skill_name_for_command`, read in spec-kit `f61648d`, 2026-11-24 — not observed in an install).

## What upstream does that ICM refuses

| Upstream | Under ICM |
|---|---|
| `bootstrap` creates `AGENTS.md` for multi-module projects | not in `02_baseline`'s writes; ICM generates `AGENTS.md`. Proposed in the stage output instead |
| `bootstrap` edits `.specify/templates/*` | never-write (specify-installed). Proposed as text; apply through a preset |
| `migrate` writes `specs/{feature-name}/`, several in one run | one feature per run in `03_migrate`, `specs/NNN-name/`, `.specify/feature.json` written first |
| `validate` checks config drift only | spec-vs-code drift is ICM's: `icm extract drift` |

## Updating

Copy the new tag over this folder, diff the commands against the table above, update the tag,
commit and date here, and re-run `core/scripts/test-speckit-guard.sh`. SHA-256 at vendoring:

```
671babc47c752bf18868d0aeeef66f0fc4f37c6cf52622cfa07e8715fb5ac4a6  extension.yml
e9192b17d7f52766be33f8c671980d543f32af4df9cecd20974b76b3bf37597f  commands/speckit.brownfield.scan.md
0777b656fcc93f1179b07c3198d6bf0fc38e7e4261d6b15408c9133f29de29d5  commands/speckit.brownfield.bootstrap.md
d45d0756ded8afe8fcd850547d3a6c64e4956e0be770666306cb2c42ba51ecac  commands/speckit.brownfield.validate.md
623e8d74f87bb8fa0970831f8fe4d54e327fd02333bfd41ca85159249b24e34f  commands/speckit.brownfield.migrate.md
017f31e7d098459b826e6d53ace746ffe7aafe6fc3640ac32cde77e0e1c86b86  LICENSE
e06a4bf6ba3fa317b6266da57840eeb02916af8199471a555bd9216286022df6  README.md
f2e904ca890f719f2fcfb7060b8c10d1d45a01836cf3c5bd153f805b84b98c56  CHANGELOG.md
```
