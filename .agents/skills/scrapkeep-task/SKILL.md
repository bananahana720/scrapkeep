---
name: scrapkeep-task
description: Execute an authorized Scrapkeep task card with isolated work, independent review and serial admission. Use when asked to implement or continue an approved Scrapkeep card or bounded scope.
---

# Execute an authorized Scrapkeep task

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. `ORCHESTRATOR.md` owns packets, concurrency, leases, review, and admission; do not substitute an external planning board.

## Procedure

1. **Authorize:** Confirm coverage in [TRACKING.md#program-authorization](../../../TRACKING.md#program-authorization) and read the exact `BACKLOG.md` card and cited sources. Missing authorization or prerequisites block dispatch.
2. **Admit:** Verify [ORCHESTRATOR.md#admission-and-assignment](../../../ORCHESTRATOR.md#admission-and-assignment) and [TRACKING.md#transition-authority](../../../TRACKING.md#transition-authority). Inspect Git state; never reset, stash, or stage owner changes wholesale.
3. **Isolate:** Create the writer's worktree via `scripts/new-worktree.sh <task-id> <base-sha>` (exits nonzero on HEAD mismatch) or Antigravity `workspace: "share"`. Never let a writer guess `main`.
4. **Packet & lease:** Write the `GOAL/SCOPE/CONTEXT/ACCEPTANCE/VERIFY/TIMEBOX/FORBIDDEN/REPORT` packet naming worktree, base SHA, permitted files, lease ID, and exact docs (lab cards also pin epoch, call cap, and forbid reading the blind corpus / provenance / TRACKING when authoring question text, EV-0525). Record the assignment in `TRACKING.md` before dispatch.
5. **Dispatch:** Launch the writer per `AGENTS.md` (`ruling ej`) within [ORCHESTRATOR.md#roles-and-concurrency](../../../ORCHESTRATOR.md#roles-and-concurrency). Between long phases, write a short handoff file under `artifacts/local/tasks/<task-id>/` or fork a fresh session rather than compacting mid-task.
6. **Verify handoff:** Check against [ORCHESTRATOR.md#handoff-and-review](../../../ORCHESTRATOR.md#handoff-and-review). Run `npm run check:scope -- <base> <candidate> [--no-build]`, execute its required commands yourself, and save receipts under `artifacts/local/tasks/<task-id>/`.
7. **Independent review:** Assign a fresh read-only reviewer (`AGENTS.md` `ruling ej`) with only acceptance criteria, candidate identity, diff, and receipts — never the writer's brief. Failed criteria return to `changes_requested` (attempts 2–3 max).
8. **Integrate & close:** Integrate one passed candidate at a time ([ORCHESTRATOR.md#serial-integration-and-completion](../../../ORCHESTRATOR.md#serial-integration-and-completion)), rerun `check:scope` commands on the integrated result, and record completion in `TRACKING.md`. When a sprint finishes, follow [ORCHESTRATOR.md#sprint-closure](../../../ORCHESTRATOR.md#sprint-closure). Specification contradictions stop work per [ORCHESTRATOR.md#specification-contradictions](../../../ORCHESTRATOR.md#specification-contradictions).

## Host adapter

- **Antigravity:** `.agents/agents/scrapkeep-*.md` (fallback pins) or `scrapkeep-gemini-workflows` (`run_workflow`).
- **Claude Code:** Single-session changes written directly (`ruling by`); `.claude/agents/` fallback pins for read-only/review/parallel work.
- **Codex (`rulings ec, ee`):** Isolated worktrees at verified base; verdicts are evidence only, never admission.

Use `scrapkeep-verify` for candidate and integrated checks. Resume from `TRACKING.md` and `artifacts/local/`, never chat summaries. Report actual runtime model/tier and evidence limits.
