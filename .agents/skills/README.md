# Project skills

Each directory in `.agents/skills/` is loaded natively by Antigravity and reached by Claude Code via `.claude/skills/<name>` symlinks.

| Skill | Kind | Use it to |
| --- | --- | --- |
| `plan-session` | project | plan the next scope or discuss unresolved decisions |
| `scrapkeep-task` | project | execute an authorized card with isolated work, review, and admission |
| `scrapkeep-verify` | project | choose and run the checks that qualify an artifact |
| `scrapkeep-blockout` | project | build mojulo blockout pieces/heroes, export glb, and ball-proof them |
| `scrapkeep-verify-game` | project | drive the launched game from source with real keys/clicks and keep proofs |
| `scrapkeep-verify-build` | project | check and drive the packed Linux build Andrew installs |
| `scrapkeep-verify-web` | project | drive the Sitting Kit and preserved browser proofs in headless Chromium |
| `scrapkeep-verify-formal` | project | model-check the 11 TLA+ specs with TLC |
| `scrapkeep-gemini-workflows` | project | orchestrate Antigravity `run_workflow` pipelines, tier routing, and card batches |
| `scrapkeep-visual-review` | project | run multimodal UI audits, blind `eye.mjs` film reads, and reference sheets |
| `scrapkeep-dev-console` | project | drive the dev console CLI lever, warm mailbox sessions, recipes, and offscreen sheets |
| `theory-of-mind` | project | verify cold-consumer self-containment across UI glyphs/transitions, Sitting Kit docs, and test/ledger hygiene |
| `reactive-model-loop` | portable | design and evaluate a fast model that decides inside a running system |

`reactive-model-loop` is canonical and strictly portable (`ruling er`; enforced by `scripts/check-skills.mjs`). Feature-map skills (`scrapkeep-verify-game`, `scrapkeep-verify-build`, `scrapkeep-verify-web`) maintain `features/` via `/pstack:maintain-verification-skill`; `scrapkeep-verify-formal` via `/pstack:maintain-formal-verification-skill`.

## Authoring rules

- **When to add:** Only when no existing trigger covers it, it needs 2+ references, and it has a distinct owner/tier. Otherwise extend the closest skill.
- **Naming & trigger:** Project skills are `scrapkeep-<noun>` (matching directory name). `description` is 1–2 sentences naming artifacts, verbs, `"Use for/when"`, and what stays in neighbour skills.
- **Keep lean:** `SKILL.md` <= 120 lines after frontmatter; put detail in `references/`. Link for Claude (`ln -s ../../.agents/skills/<name> .claude/skills/<name>`), create `references/lessons.md`, and pass `npm run check:skills`.
- **Lessons:** One bullet per ID (`established`, `provisional`, `retracted`) in `references/lessons.md` with `## Changelog`. Rule lines in `SKILL.md` cite `(XXX-01)` or `(design choice)`.

## Minimal template

```markdown
---
name: <name>
description: "<Verb> <artifacts>. Use for <requests>; <neighbour work> stays in <other-skill>."
---

# <Title as a task>

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`.

## Procedure

1. <Step. Cite (XXX-01) or (design choice).>

## Lessons & host adapter

- [references/lessons.md](references/lessons.md) (`XXX-01` onward).
- Antigravity / Claude Code: `/<name>`.
```

Lesson entry in `references/lessons.md`:

```markdown
- **XXX-01** · status: provisional · since: YYYY-MM-DD · origin: <source>
  <Rule in one or two sentences.>
  Evidence: <EV-nnnn; path:line>.
  Overturned by: —
```
