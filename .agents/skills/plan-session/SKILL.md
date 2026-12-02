---
name: plan-session
description: Plan the next Scrapkeep scope or discuss its unresolved decisions. Use for "plan session", "what should we decide", or planning the next Scrapkeep session.
---

# Plan a Scrapkeep session

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`.

## Procedure

1. Read `project-guide/handoff/STATE.md` and `project-guide/handoff/DECISIONS.md`, then only the relevant cards in `BACKLOG.md` and rules in `ORCHESTRATOR.md` (`BIBLE.md` / `adr/` for the exact topic only).
2. Inspect current Git state and existing evidence without running a build preflight.
3. Explain the next eligible work and blockers; keep accepted direction settled.
4. Present one material publisher choice at a time with a recommendation and a park option.
5. Prepare a bounded scope (inputs, permitted files, observable acceptance). Between multi-phase tracks, write a short handoff file under `artifacts/local/` or fork a fresh session instead of relying on mid-task compaction.

Planning never dispatches writers or creates a competing queue. Implementing an approved scope routes to `scrapkeep-task`.

## Host adapter

- Antigravity: `ask_question` for bounded choices, `research` for broad read-only exploration, `AGENTS.md` (`ruling ej`) for worker routing.
- Claude Code: `AskUserQuestion` when available, `AGENTS.md` (`ruling ej`) for routed workers, `~/.gemini/config/rules/pstack-models.md` or Claude's equivalent for `pstack` roles (`ruling er`).
- Codex (`rulings ec, ee, ej`): world 1 promise cards, QA passes, concept art, model drafts, and non-admitting second opinions only.
