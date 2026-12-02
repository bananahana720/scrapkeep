---
name: scrapkeep-verify
description: Verify a Scrapkeep artifact or change using its documented checks and evidence limits. Use for game verification, regression checks, playtest qualification or documentation/configuration validation.
---

# Verify a Scrapkeep artifact

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. Verification is scoped to the artifact; an unrelated passing suite never qualifies it.

## Procedure

1. Read acceptance criteria, [STATE.md](../../../project-guide/handoff/STATE.md), and [CONTRIBUTING.md](../../../CONTRIBUTING.md). Record worktree, branch, head SHA, and base SHA first.
2. Run `npm run check:scope -- <base> <candidate> [--no-build]` and select every matching row below (do not add a build under `--no-build`).
3. Run the named commands in the foreground from the candidate worktree; save command, exit code, and output under `artifacts/local/tasks/<task-id>/`.
4. Report each check as pass, fail, or skipped with method, version, and evidence limits; only the Gate integrates onto `main`.

| Artifact | Required method |
| --- | --- |
| Docs or agent config | `npm run check:docs`, `npm run check:agents`, `npm run check:project`, `npm run check:skills`, and scenario review of the changed contract. |
| Browser-proof code | `npm run verify` + CONTRIBUTING's browser checks for UI/input/camera/render changes (both `/` and `/orchard.html`). |
| Godot game (`sketches/core-loop`) | Focused Godot tests, `npm run sketch:lint`, `npm run sketch:fast -- --base <base>`, and one fresh Gemini 4 Neon `high` review (`AGENTS.md`). |

## Driven & visual proofs

- Visual/picture proofs follow [references/picture-proof.md](references/picture-proof.md) (design choice). Pass reference screenshots or recordings and inspect every rendered output directly (`read_file` / `scrapkeep-visual-review`) before claiming a pass.
- When acceptance names player-visible behaviour or input, add the matching driven proof: `scrapkeep-verify-game` (source game), `scrapkeep-verify-build` (packed Linux build), or `scrapkeep-verify-web` (Sitting Kit / browser proofs).
- Distinguish static checks, staged fixtures, replay, automated native play, human feedback, and hardware measurements. Automated play is never a feel verdict; HTTP 200 is not browser verification.
