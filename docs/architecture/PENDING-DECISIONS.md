# Pending Architectural and Product Decisions

Escalation register for product scope choices, historical ADR amendments, and tracked-file deletions that require Andrew's explicit decision rather than autonomous agent assumptions.

## Escalation Boundary

Per [AGENTS.md](../../AGENTS.md) ("Get Andrew's go-ahead first for...") and [ORCHESTRATOR.md](../../ORCHESTRATOR.md#specification-contradictions), refactoring agents do **not** autonomously decide:
- Consolidating or retiring preserved browser proofs (`/` and `/orchard.html`);
- Deleting tracked repository files or rewriting git history;
- Modifying `package.json` dependencies or `package-lock.json`;
- Changing gameplay/difficulty feel (`rulings ct, cu, cv`) or silently rewriting settled `TADR-*` product/engineering records where scope authority belongs to Andrew.

While an item below awaits Andrew's call, refactoring work proceeds safely within existing runtime contracts as documented in [ARCHITECTURE-MAP.md](./ARCHITECTURE-MAP.md).

---

## Open Decision Cards

<a id="pd-01"></a>

### PD-01: Preserved Browser-Proof Consolidation (`/` vs `/orchard.html`) and Phase 2 Disposition

- **Context & Evidence**: `src/*.js` (`3,233` LOC original 15-wave yard at `/`) and `src/orchard/*.js` (`4,406` LOC Iron Orchard lightning playtest at `/orchard.html`), backed by `server/` (`569` LOC), remain in the repository alongside the shipped Godot game in `sketches/core-loop/`. Static analysis verified zero cross-imports between `/`, `/orchard.html`, `server/`, and `sketches/core-loop/`. [AGENTS.md](../../AGENTS.md) explicitly states: *"keep them separate until consolidation is approved."*
- **Why Escalated**: Consolidating, archiving, or retiring either browser proof changes shipped web entrypoints, `npm run verify`, and preserved historical proof contracts ([FIRST-BUILD-CONTRACT.md](../../docs/FIRST-BUILD-CONTRACT.md)).
- **Options**:
  1. **(Recommended Default for Now)**: Keep `/` and `/orchard.html` strictly isolated and protected by mechanical boundary guard `N4` ([OPTIMIZATION-POOL.md](./OPTIMIZATION-POOL.md#ng-3)), applying only internal formatting/comment/server-hardening hygiene until Andrew triggers Phase 2 browser-proof retirement.
  2. Archive both browser proofs + `vite` web build into a historical tag/branch and trim root `package.json` to the Node gate/tooling scripts used by `sketches/core-loop`.
- **Affected Files / ADRs**: `src/**`, `server/**`, `index.html`, `orchard.html`, `vite.config.js`, [README.md](../../README.md), [TADR-005](../../adr/TADR-005-networking-scope.md).

---

<a id="pd-02"></a>

### PD-02: Duplicate `TADR-011` ID Collision and `Proposed` Status vs Shipped Park Baseline

- **Context & Evidence**: `adr/` contains two distinct records sharing ID `TADR-011`:
  - [TADR-011-scrap-bot-crew.md](../../adr/TADR-011-scrap-bot-crew.md) (*Accepted engineering direction*, 10 October 2026, indexed in [adr/README.md](../../adr/README.md)).
  - [TADR-011-park-terrain-and-warden-kinds.md](../../adr/TADR-011-park-terrain-and-warden-kinds.md) (*Proposed*, 10 October 2026, **unlisted** in [adr/README.md](../../adr/README.md), citing local path `~/.claude/plans/...` and stating *"Until then no stage terrain or Warden body is built from it"*).
  Meanwhile, `sketches/core-loop/src/game.gd:85` ships `LAUNCH_TABLE := "park"` on `main` (`ruling ep` / `ruling eq`) with vendored `addons/terrain_3d`, baked zstd park grids (`src/world/park/*.json`), and all three Warden kinds (`reactor`, `swarm`, `mind`).
- **Why Escalated**: Renumbering an ADR file (`git mv` / deleting old path) and promoting a `Proposed` ADR gated on Andrew's storyboard/Warden-sheet approval click require owner confirmation.
- **Options**:
  1. **(Recommended)**: Renumber `TADR-011-park-terrain-and-warden-kinds.md` -> `TADR-012-park-terrain-and-warden-kinds.md`, index it in [adr/README.md](../../adr/README.md), remove the machine-local `~/.claude/plans/...` path reference, and mark its status **Accepted (implemented in `sketches/core-loop` under rulings `ct`, `ep`, `eq`)**.
  2. Keep the existing filename to avoid path churn, index both in `adr/README.md` (`TADR-011a` / `TADR-011b`), and record a status note reflecting the Full-Alpha park baseline.
- **Affected Files / ADRs**: [adr/README.md](../../adr/README.md), [TADR-011-park-terrain-and-warden-kinds.md](../../adr/TADR-011-park-terrain-and-warden-kinds.md).

---

<a id="pd-03"></a>

### PD-03: `TADR-007` `native/` Rewrite Mandate vs `sketches/core-loop` Full-Alpha Reality

- **Context & Evidence**: [TADR-007](../../adr/TADR-007-sketch-promotion-and-playtest-traceability.md) (26 September 2026) and [ORCHESTRATOR.md](../../ORCHESTRATOR.md) line 135 treat `sketches/*` as throwaway prototypes whose mechanics must be rewritten from scratch into a future `native/` Godot project via heavy-lane cards, and propose an unbuilt `docs/playtests/tuning/entry-<N>.json` journal. In reality, `native/` does not exist (`sketches/` holds only `core-loop`), `sketches/core-loop` (`575` `.gd` files, `11` TLA+ formal proofs, packed Linux `Scrapkeep.AppImage` under `ruling eq`) **is** the production game, and sitting traceability runs through `project-guide/handoff/sitting-kit/` + `core/sitting_notes.gd`.
- **Why Escalated**: Superseding `TADR-007`'s no-sketch-code rule and retiring the unused `native/` target in `.gitignore` / `check-scope.mjs` (`npm run check:godot` placeholder) changes a settled production ADR.
- **Options**:
  1. **(Recommended)**: Amend/supersede `TADR-007` to recognize `sketches/core-loop` as the canonical native Godot codebase (preserving `TADR-007`'s evidence-and-traceability spirit via `sitting-kit/`, `STATE.md` receipts, and TLA+ proofs) and retire dead `native/` placeholders.
  2. Keep `TADR-007` on file for a post-alpha clean-room `native/` port after Andrew's full-alpha sitting.
- **Affected Files / ADRs**: [TADR-007](../../adr/TADR-007-sketch-promotion-and-playtest-traceability.md), [ORCHESTRATOR.md](../../ORCHESTRATOR.md), [CONTRIBUTING.md](../../CONTRIBUTING.md), `scripts/check-scope.mjs`.

---

<a id="pd-04"></a>

### PD-04: `TADR-003` / `TADR-008` / `TADR-009` `.tres` Content Mandate vs Typed GDScript + JSON Schema Tables

- **Context & Evidence**: [TADR-003](../../adr/TADR-003-content-pipeline.md), [TADR-008](../../adr/TADR-008-ability-contract.md), and [TADR-009](../../adr/TADR-009-element-material-interactions.md) specify typed `.tres` Godot Resource files for gameplay definitions (pilots, abilities, parts, relics, enemy rosters, and the element × material table) and explicitly reject GDScript-embedded or JSON definitions. Across `sketches/core-loop/`, **zero** gameplay `.tres` definitions exist (`25` `.tres` files are UI theme, materials, and cosmetic paints/decals); all gameplay catalogues live in typed GDScript `const` tables (`ClassDef`, `Parts`, `Items`, `Relics`, `Elements`, `Roster*`) plus `73` JSON park/bake files (`src/world/park/*.json`) validated statically and at boot by `core/content_registry.gd` and `world/park/park_schema.gd`.
- **Why Escalated**: Migrating `500+` item/ability/enemy/element definitions into `.tres` files would be a massive format churn with UID/merge overhead, whereas ratifying code+JSON schema tables amends three accepted ADRs.
- **Options**:
  1. **(Recommended)**: Amend `TADR-003`, `TADR-008`, and `TADR-009` to accept immutable GDScript `const` tables + schema-validated JSON (`content_registry.gd`, `park_schema.gd`) alongside `.tres` visual/theme assets, enforcing immutability and separation from mutable `RunState` in lint/tests.
  2. Schedule a dedicated post-sitting `.tres` migration sprint.
- **Affected Files / ADRs**: [TADR-003](../../adr/TADR-003-content-pipeline.md), [TADR-008](../../adr/TADR-008-ability-contract.md), [TADR-009](../../adr/TADR-009-element-material-interactions.md), `sketches/core-loop/src/core/content_registry.gd`.

---

<a id="pd-05"></a>

### PD-05: `TADR-004` Stale Free-Retry Amendment and Multi-File Atomic `SafeStore` Layout

- **Context & Evidence**: [TADR-004](../../adr/TADR-004-persistence.md) carries a `2026-10-02` amendment stating *"one free retry per world"*, which Andrew overturned on `2026-10-22` ([DECISIONS.md](../../project-guide/handoff/DECISIONS.md): no free retry; death save is an earned Spare Frame item, formally verified in `EarnedSave.tla`). In addition, persistence is implemented as atomic per-concern files (`profile.json`, `active_run.json`, `settings.json`, `codex.json`, `runs.ndjson`, `scrapbook/`) coordinated by `SafeStore` + `Rewards.tla` / `EarnedSave.tla` reconciliation rather than a single monolithic JSON file.
- **Why Escalated**: Amending `TADR-004` updates an accepted persistence ADR.
- **Options**:
  1. **(Recommended)**: Append a `2026-12-01` alignment note to `TADR-004` superseding the `2026-10-02` free-retry clause with the `2026-10-22` earned Spare Frame ruling (`EarnedSave.tla`) and documenting the `SafeStore` multi-file atomic reconciliation contract (`Rewards.tla`).
  2. Leave `TADR-004` unchanged as a historical September/October record and rely on `DECISIONS.md` + `ARCHITECTURE-MAP.md`.
- **Affected Files / ADRs**: [TADR-004](../../adr/TADR-004-persistence.md), [DECISIONS.md](../../project-guide/handoff/DECISIONS.md).

---

<a id="pd-06"></a>

### PD-06: Candidate Whole-File Deletions Requiring Go-Ahead

- **Context & Evidence**: [AGENTS.md](../../AGENTS.md) requires Andrew's go-ahead before deleting any tracked file. Round 1 static analysis identified tracked files with zero runtime/tool callers or superseded test-only roles:
  1. `sketches/core-loop/src/world/park/flume_piers.gd` (`2` lines, **0 references** repo-wide; `tests/park_flume_piers_test.gd` preloads `footings.gd` + `.gd.uid` sidecar).
  2. `sketches/core-loop/src/world/park/grapple_footing.gd` (`2` lines, **0 references** repo-wide; `tests/park_grapple_footing_test.gd` preloads `footings.gd` + `.gd.uid` sidecar).
  3. `sketches/core-loop/src/presentation/dress_warning.gd` (`20` lines, **0 `src/` or `tools/` references**; imported only by `tests/dress_coverage_test.gd` and `tests/dress_material_test.gd` — candidate to relocate into `sketches/core-loop/tests/support/` and delete from `src/presentation/`).
- **Why Escalated**: Whole-file deletion (`git rm`) requires explicit owner approval under `AGENTS.md`.
- **Options**:
  1. **(Recommended)**: Approve `git rm` of `flume_piers.gd` (+ `.uid`), `grapple_footing.gd` (+ `.uid`), and relocation/removal of `src/presentation/dress_warning.gd` (+ `.uid`) into `tests/support/dress_warning.gd`.
  2. Keep the 3 files untouched on disk until the next housekeeping prune batch.
- **Affected Files**: `sketches/core-loop/src/world/park/{flume_piers,grapple_footing}.gd`, `sketches/core-loop/src/presentation/dress_warning.gd`.

---

<a id="pd-07"></a>

### PD-07: Overdue Review Dates (`2026-11-28`) on `15` `KNOWN-FAILING.tsv` Rows

- **Context & Evidence**: On `2026-12-01`, `15` of the `22` rows in [KNOWN-FAILING.tsv](../../project-guide/handoff/KNOWN-FAILING.tsv) carry `review = 2026-11-28` (`tree_play_test`, `audio_bake_cancel_test`, `park_swap_test`, `telegraph_timing_swarm_test`, `ui_workshop_shop_test`, `stage_entry_budget_test`, `music_params_trace_game_test`, `run_opening_test`, `ui_skill_bar_test`, `bot_park_trace_repeat_test`, `bot_fairness_test`, `presentation_chain_test`, `aerial_reach_test`, `telegraph_held_looks_test`, `vx_wire_test`), and `6` more carry `2026-12-01`. `npm run check:docs` logs them at `INFO` (`0` failures), whereas `node scripts/known-failing.mjs --promotion` blocks formal promotion/sitting tallies while any non-weekly row is past its review date.
- **Why Escalated**: Re-dating carried ledger rows or retiring rows under the two-gate rule is a Gate/coordinator ledger decision (`ruling bq`).
- **Options**:
  1. **(Recommended)**: Fix deterministic clock/seed causes where in scope (e.g., `tree_play_test` sim-clock child timeout, `park_reactor_fight_test` graduation after next full gate) and re-date remaining carried load-flake rows after fresh solo verification on Mac Studio.
  2. Leave dates as-is during flat-`main` entropy refactoring (non-blocking for PRs and `check:docs`) and triage at the next release/sitting gate.
- **Affected Files**: [KNOWN-FAILING.tsv](../../project-guide/handoff/KNOWN-FAILING.tsv).
