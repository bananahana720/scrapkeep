# Scrapkeep in Google Antigravity

[AGENTS.md](AGENTS.md) is canonical; follow its read order ([START-HERE.md](project-guide/handoff/START-HERE.md) -> [STATE.md](project-guide/handoff/STATE.md) -> brief & cited [DECISIONS.md](project-guide/handoff/DECISIONS.md) rows). Cross-host details: [AI-WORKFLOW.md](docs/project/AI-WORKFLOW.md).

## Antigravity-specific gotchas

- **Godot MCP (`godot_godot`):** Use `projectPath: "sketches/core-loop"`, save scratch outputs in `artifacts/local/`, and always call `stop_project` before committing.
- **Model & tier receipts:** Follow `ruling ej` in `AGENTS.md`; `.agents/agents/scrapkeep-*.md` holds fallback tier pins only. Report active Gemini model and tier from runtime metadata if exposed, otherwise state unavailable.
- **Local guards:** Scoped rules live in `.agents/rules/`, skills in `.agents/skills/`, and `PreToolUse` approval/`McpBridge` guards in `.agents/hooks.json` (`.agents/hooks/safety-gate.mjs`).
