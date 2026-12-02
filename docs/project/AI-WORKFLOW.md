# Scrapkeep in Antigravity and Claude Code

Scrapkeep supports **Google Antigravity (Gemini)** and **Claude Code** as first-class hosts (plus GPT 6.2 Astra/Sol on Codex for promise cards, QA, concept art, model drafts, and non-admitting second opinions; `rulings ec, ee, ej`). [AGENTS.md](../../AGENTS.md) is the canonical root rulebook; [GEMINI.md](../../GEMINI.md) and [CLAUDE.md](../../CLAUDE.md) hold host-only deltas.

## Context layers

- **Always-on:** `AGENTS.md` + host delta (`GEMINI.md` or `CLAUDE.md`).
- **Scoped rules:** `.agents/rules/` (`godot-core-loop.md`, `browser-proofs.md`, `creative-and-visual.md`).
- **On-demand skills (12):** `.agents/skills/` (symlinked to `.claude/skills/`); catalog and authoring rules live in [.agents/skills/README.md](../../.agents/skills/README.md).
- **Fallback subagents:** `.agents/agents/` (Antigravity) and `.claude/agents/` (Claude Code). Explorers/reviewers are read-only and never read the writer's brief.
- **Mechanical gates:** `.agents/hooks.json` (`.agents/hooks/safety-gate.mjs`) in Antigravity; `.claude/settings.json` in Claude Code; `scripts/hooks/pre-push` in Git.

## Check the installation

```sh
npm run check:agents
npm run check:skills
npm run check:project
npm run check:docs
npm run check:scope -- <base> <candidate> [--no-build]
node --test tests/antigravity-hooks.test.js
```

Tracked audit trails live under `artifacts/ai-first-audit-2026-11-25/`. For heavy-lane sprint closure, follow [ORCHESTRATOR.md](../../ORCHESTRATOR.md#sprint-closure).
