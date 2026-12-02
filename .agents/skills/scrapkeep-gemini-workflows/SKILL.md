---
name: scrapkeep-gemini-workflows
description: "Run Antigravity dynamic workflows and Gemini multi-agent fan-outs for Scrapkeep PR reviews, wave checks, and backlog card batches. Use when orchestrating parallel subagent reviews, running Python run_workflow pipelines, routing Gemini model tiers, or batch-executing eligible BACKLOG cards in Antigravity; single-card heavy-lane admission stays in scrapkeep-task, and check selection stays in scrapkeep-verify."
---

# Orchestrate Antigravity & Gemini Workflows

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. Owns `run_workflow` pipelines, subagent fan-outs, and card batches; single-card admission stays in `scrapkeep-task` and check selection in `scrapkeep-verify`.

## Procedure

1. Pick the smallest surface: act directly for 1–2 steps, `invoke_subagent` for one lookup/review, or `run_workflow` for fan-outs/pipelines. (AGW-01)
2. Route workers per `AGENTS.md` (`ruling ej`); use `.agents/agents/scrapkeep-*.md` as fallback pins (`workspace="share"` for writers, read-only `read_file` for reviewers) per [references/workflow-patterns.md](references/workflow-patterns.md). (AGW-02)
3. Run scoped PR checks + independent review via `scripts/pr_gate_review.py` (`base` defaults to `project-guide/handoff/STATE.md`'s open stage; reviewer model defaults to `inherit` so a Gemini 4 Neon `high` session satisfies admission; pass only acceptance, diff, and receipts). (AGW-03)
4. Batch eligible S/M backlog cards via `node scripts/card-runner.mjs --json` and `scripts/card_batch.py` (`dry_run: true` first; writer commits in `workspace="share"`, coordinator runs `git diff` + `sketch:fast`, fresh read-only reviewer inspects diff + receipts; never push or stack). (AGW-04)
5. Build custom workflows with `phase`, `parallel`, `pipeline`, `agent`, `subprocess.run`, and typed JSON `finish` schemas ([references/workflow-patterns.md](references/workflow-patterns.md)). (design choice)
6. Report verdicts, commands, changed paths, runtime model/tier (or unavailable), and evidence limits per `project-guide/handoff/COMMS.md`. (design choice)

## Lessons and updates

[references/lessons.md](references/lessons.md) holds AGW-01 onward (`established`, `provisional`, `retracted`).

## Host adapter

- Antigravity: `/scrapkeep-gemini-workflows` (`run_workflow`, `invoke_subagent`, `.agents/agents/`).
- Claude Code: `/scrapkeep-gemini-workflows` (`scripts/card-runner.mjs`, `.claude/agents/`).
