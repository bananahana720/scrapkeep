# Roles and ownership

Under `rulings ds, eb, ej, el, ep`, coordination and the Gate run in one local session on the Mac Studio (`M5 Max`), working flat on `main` (`Open stage: main`, `Live board: none`). Earlier `claude.ai` project threads (`12–14 Nov`, `ruling dh`) and per-wave `stage/alpha-w<N>` boards are retired; git history holds their archive.

| Role | Host / Model (`AGENTS.md` Rule 11) | Ownership |
| --- | --- | --- |
| Coordinator & Gate | Local Mac Studio session (Claude Fable 5.2 for planning/design or Gemini 4 Neon `high` per `rulings ej, el, ep`) | Talks to Andrew, plans scopes, spawns isolated worktree workers, integrates passed units onto `main` (or integration branch), maintains canonical state/governance docs ([STATE.md](STATE.md), [DECISIONS.md](DECISIONS.md), [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md), `docs/architecture/`), and runs promotion/release gates |
| Code, Test, Formal & Gate Workers | Gemini 4 Neon (`high` effort) in isolated worktrees | Owns game code (`sketches/core-loop/src/`), unit/bot tests, TLA+ formal models, band sweeps, Node tooling (`scripts/`), and records (`one writer per unit`, `ruling by`) |
| 3D, Map & Look Workers | Claude Opus 5.5 (`high` effort) in isolated worktrees | Owns Blender/Mojulo recipes, GLBs, park geometry/placement, lighting, shaders, and drawn verification stills |
| Admitting Independent Reviewer | Fresh Gemini 4 Neon (`high` effort), read-only | Reviews finished diff against acceptance criteria without writer reasoning (`AGENTS.md` Rules 4 & 11); leads with `VERDICT: PASS` or `VERDICT: FAIL` plus model/effort receipt |
| Promise-Card & QA Assistants | GPT-6.2 Astra / Sol (`high` effort, `rulings ec, ee`) | Optional execution of `W1-131`–`W1-144` subtasks ([docs/promises/README.md](../../docs/promises/README.md)), concept refsheets, Sol visual/play QA evidence, and non-admitting second opinions |
| Linux GPU & Check Box (`ahana`) | Arch Linux (`RTX 4080` + `RTX 3060`), reachable via `ssh ahana` ([DEVICES.md](DEVICES.md)) | Free hardware for RTX 4080 frame-time captures, Linux determinism pins, gate shards, and Linux `Scrapkeep.AppImage` verification (never compare Linux timings/hashes directly against Mac readings) |

**Operating invariants:**
- **Finish every to-do (`ruling dn`):** Every session verifies all assigned tasks are completed, handed off, or explicitly reported before going idle, and never ends a turn with background shell/Godot processes still running.
- **Fallback definitions:** Subagent files in `.agents/agents/` and `.claude/agents/` provide mechanical fallback pins when a named Rule 11 model is unavailable (`ruling em`/`eq`); every receipt records the actual model and effort used, and admitting reviews require Gemini 4 Neon `high` unless Andrew explicitly authorizes a stand-in.
