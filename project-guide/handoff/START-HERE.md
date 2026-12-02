# Start here

One local session on the Mac Studio coordinates Scrapkeep and acts as the Gate (`rulings ds, eb, el, ep`). Under `rulings ep` and `eq`, Worlds 1–3 run on flat `main` (`Open stage: main`, `Live board: none`), retiring legacy `stage/alpha-w<N>` wave stacking and stopped `claude.ai` project threads. Sequential changes run directly in the coordinator checkout; parallel units run via isolated worktree workers (`AGENTS.md` Rule 11) and integrate serially through the Gate.

Core rules live in [AGENTS.md](../../AGENTS.md): finish every to-do, one writer per unit, only the Gate integrates, focused tests + `sketch:fast` + one fresh Gemini 4 Neon `high` review per unit, no UI slop (`ruling cx`), and explicit go-ahead before deleting tracked files, changing dependencies, or touching live saves.

## Read first, in order

1. This page ([START-HERE.md](START-HERE.md))
2. [STATE.md](STATE.md) — current baseline, open calibration tails, and carried reds
3. Your brief and the cited rows of [DECISIONS.md](DECISIONS.md) (newest ruling wins; open calls and assumptions live in [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md))

## Where to go when

One home for every fact (`ruling bz`): update the authoritative page below rather than duplicating prose across notes.

| When you are | Read | Write / Produce |
| --- | --- | --- |
| Mapping module boundaries, layer imports or TLA+ coverage | [ARCHITECTURE-MAP.md](../../docs/architecture/ARCHITECTURE-MAP.md), [CONTRACTS.md](../../sketches/core-loop/CONTRACTS.md), [DEEP-SWEEP.md](DEEP-SWEEP.md) | Code inside the owning module (`AGENTS.md` Rule 7); log refactoring batches in [OPTIMIZATION-POOL.md](../../docs/architecture/OPTIMIZATION-POOL.md) and [PROGRESS.md](../../docs/architecture/PROGRESS.md) |
| Building gameplay, UI, art or audio | Unit sources; [STORY-MAP.md](../../sketches/core-loop/design-v3/STORY-MAP.md) and [TONE-BIBLE.md](shared/tone/TONE-BIBLE.md) before creative work; [LEGIBILITY.md](../../sketches/core-loop/design-v3/LEGIBILITY.md) §13 before player-facing UI/text; [ART-MISTAKES.md](ART-MISTAKES.md) before 3D/art | Isolated worktree commit; disposable scratch output in `artifacts/local/` |
| Changing a World 1 map, difficulty band or stage handover | [shared/world1/](shared/world1/) audits: [map-audit.md](shared/world1/map-audit.md) (`ct`), [difficulty-plan.md](shared/world1/difficulty-plan.md) (`cu`), [transitions-audit.md](shared/world1/transitions-audit.md) (`cv`), [gameplay-critique.md](shared/world1/gameplay-critique.md), [effects-critique.md](shared/world1/effects-critique.md), [visual-assets-audit.md](shared/world1/visual-assets-audit.md), [SIGHT-PERSONA.md](../../sketches/core-loop/design-v3/SIGHT-PERSONA.md) | Audit check + planted failing case; primitive census (`npm run sketch:placeholders`) and play-distance still for visual changes |
| Taking a World 1 promise card (`W1-131`–`W1-145`) | [docs/promises/README.md](../../docs/promises/README.md), your card, and [picture-proof.md](../../.agents/skills/scrapkeep-verify/references/picture-proof.md) | Isolated branch/PR with Round 0 + before/after pair receipt and Sol QA (`ruling ee`) |
| Running unattended backlog cards | [scripts/card-runner.mjs](../../scripts/card-runner.mjs) (`S`/`M` cards in [BACKLOG.md](../../BACKLOG.md) naming a runnable test) or `scrapkeep-gemini-workflows` | Verified candidate commit + independent review receipt |
| Verifying changes or running the game / web / build | [ORCHESTRATOR.md](../../ORCHESTRATOR.md) tiered gate, [CONTRIBUTING.md](../../CONTRIBUTING.md), [GEMINI.md](../../GEMINI.md), [AI-WORKFLOW.md](../../docs/project/AI-WORKFLOW.md), and skills `scrapkeep-verify*` (always `stop_project` on Godot MCP before committing; isolate `HOME` / `XDG_DATA_HOME` per [DEVICES.md](DEVICES.md)) | Foreground check receipt + fresh Gemini 4 Neon `high` review (`VERDICT: PASS` or `FAIL`) |
| Running a promotion, release gate or sitting done-read | [GATE.md](GATE.md), [KNOWN-FAILING.tsv](KNOWN-FAILING.tsv), [WEEKLY.tsv](WEEKLY.tsv) | Gate receipt and updated [STATE.md](STATE.md) |
| Auditing UI or recording a player-feel finding | [ui-audit/README.md](../../sketches/core-loop/design-v3/ui-audit/README.md) (`npm run sketch:ui-audit`) or [PLAY-FINDINGS.tsv](PLAY-FINDINGS.tsv) | Row in [UI-FINDINGS.tsv](UI-FINDINGS.tsv) (2nd hit in a class requires a mechanical guard, `L70`) or [PLAY-FINDINGS.tsv](PLAY-FINDINGS.tsv) (`ruling cn`) |
| Checking or logging an open question, assumption or escalation | [DECISIONS.md](DECISIONS.md) first, then [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md) and [PENDING-DECISIONS.md](../../docs/architecture/PENDING-DECISIONS.md) | One concise entry in [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md) (product/feel/assumption) or [PENDING-DECISIONS.md](../../docs/architecture/PENDING-DECISIONS.md) (ADR/architecture/file-delete go-ahead); settled rulings go in [DECISIONS.md](DECISIONS.md) |
| Recording a durable engineering or art lesson | Relevant section of [LESSONS.md](LESSONS.md) or [ART-MISTAKES.md](ART-MISTAKES.md) | Deduplicated rule under its category heading |
| Writing briefs, reviews, receipts or messages to Andrew | [COMMS.md](COMMS.md) (`ruling cz`) | Self-contained message citing repo paths, commits or PRs — never machine-local scratch paths alone |

**Current focus:** Full-Alpha baseline (`rulings eq, es`) is live on `main` across Worlds 1–3; separate World 1 playtesting is skipped in favor of full qualification toward Andrew's single **Full-Alpha sitting** ([ROADMAP.md](ROADMAP.md), [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md)).
