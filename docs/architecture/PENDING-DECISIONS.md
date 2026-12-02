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

## Closed Decision Cards (`Ruling er` / Batch `E-1`)

All seven escalated architectural and ledger items (`PD-01`–`PD-07`) are resolved on `reduce_architectural_entropy` (`0` open decision cards remaining):
- **`PD-01`–`PD-06`**: Resolved by Andrew's explicit Option-1 approval on `2026-12-01` ([ruling er](../../project-guide/handoff/DECISIONS.md#10-later-wave-40-52-rulings-archived-in-summary)).
- **`PD-07`**: Resolved in Batch `E-1` (all `21` overdue/due rows solo-verified on Mac Studio; `bot_fairness_test` graduated; `node scripts/known-failing.mjs --promotion` exits `0`).

<a id="pd-01"></a>

### PD-01: Preserved Browser-Proof Consolidation (`/` vs `/orchard.html`) and Phase 2 Disposition — **Resolved (`Ruling er`, Option 1)**

- **Context & Evidence**: `src/*.js` (`3,233` LOC original 15-wave yard at `/`) and `src/orchard/*.js` (`4,406` LOC Iron Orchard lightning playtest at `/orchard.html`), backed by `server/` (`569` LOC), remain in the repository alongside the shipped Godot game in `sketches/core-loop/`. Static analysis verified zero cross-imports between `/`, `/orchard.html`, `server/`, and `sketches/core-loop/`. [AGENTS.md](../../AGENTS.md) explicitly states: *"keep them separate until consolidation is approved."*
- **Disposition**: Ratified **Option 1** on `2026-12-01` (`ruling er`): keep `/` and `/orchard.html` strictly isolated and protected by mechanical boundary guard `N4` ([OPTIMIZATION-POOL.md](./OPTIMIZATION-POOL.md#ng-3)) until Andrew triggers Phase 2 browser-proof retirement.
- **Affected Files / ADRs**: `src/**`, `server/**`, `index.html`, `orchard.html`, `vite.config.js`, [README.md](../../README.md), [TADR-005](../../adr/TADR-005-networking-scope.md).

---

<a id="pd-02"></a>

### PD-02: Duplicate `TADR-011` ID Collision and `Proposed` Status vs Shipped Park Baseline — **Resolved (`Ruling er`, Option 1)**

- **Context & Evidence**: `adr/` previously contained two distinct records sharing ID `TADR-011` (`TADR-011-scrap-bot-crew.md` and `TADR-011-park-terrain-and-warden-kinds.md`), while `sketches/core-loop/src/game.gd` ships `LAUNCH_TABLE := "park"` on `main` (`ruling ep` / `ruling eq`).
- **Disposition**: Executed **Option 1** on `2026-12-01` (`ruling er`): renumbered `TADR-011-park-terrain-and-warden-kinds.md` -> [TADR-013-park-terrain-and-warden-kinds.md](../../adr/TADR-013-park-terrain-and-warden-kinds.md), indexed it in [adr/README.md](../../adr/README.md), removed machine-local `~/.claude/plans/...` paths, updated inbound references, and marked status **Accepted**.
- **Affected Files / ADRs**: [adr/README.md](../../adr/README.md), [TADR-013-park-terrain-and-warden-kinds.md](../../adr/TADR-013-park-terrain-and-warden-kinds.md).

---

<a id="pd-03"></a>

### PD-03: `TADR-007` `native/` Rewrite Mandate vs `sketches/core-loop` Full-Alpha Reality — **Resolved (`Ruling er`, Option 1)**

- **Context & Evidence**: [TADR-007](../../adr/TADR-007-sketch-promotion-and-playtest-traceability.md) (26 September 2026) and legacy wording treated `sketches/*` as throwaway prototypes awaiting a future `native/` rewrite, whereas `sketches/core-loop` *is* the production Godot codebase (`LAUNCH_TABLE := "park"`, 11 TLA+ formal proofs, packed Linux `Scrapkeep.AppImage` under `ruling eq`).
- **Disposition**: Executed **Option 1** on `2026-12-01` (`ruling er`): appended `## Amendment 2026-12-01 (Ruling er)` to [TADR-007](../../adr/TADR-007-sketch-promotion-and-playtest-traceability.md) and updated [adr/README.md](../../adr/README.md) recognizing `sketches/core-loop` as canonical while keeping sitting/TLA+ traceability.
- **Affected Files / ADRs**: [TADR-007](../../adr/TADR-007-sketch-promotion-and-playtest-traceability.md), [adr/README.md](../../adr/README.md).

---

<a id="pd-04"></a>

### PD-04: `TADR-003` / `TADR-008` / `TADR-009` `.tres` Content Mandate vs Typed GDScript + JSON Schema Tables — **Resolved (`Ruling er`, Option 1)**

- **Context & Evidence**: [TADR-003](../../adr/TADR-003-content-pipeline.md), [TADR-008](../../adr/TADR-008-ability-contract.md), and [TADR-009](../../adr/TADR-009-element-material-interactions.md) originally required `.tres` files for all gameplay definitions, whereas `sketches/core-loop/` authors immutable gameplay catalogues in typed GDScript `const` tables plus schema-validated `src/world/park/*.json` checked by `core/content_registry.gd` and `world/park/park_schema.gd`.
- **Disposition**: Executed **Option 1** on `2026-12-01` (`ruling er`): appended `## Amendment 2026-12-01 (Ruling er)` to `TADR-003`, `TADR-008`, and `TADR-009` ratifying immutable GDScript `const` tables + schema-validated JSON alongside `.tres` visual/theme assets.
- **Affected Files / ADRs**: [TADR-003](../../adr/TADR-003-content-pipeline.md), [TADR-008](../../adr/TADR-008-ability-contract.md), [TADR-009](../../adr/TADR-009-element-material-interactions.md), `sketches/core-loop/src/core/content_registry.gd`.

---

<a id="pd-05"></a>

### PD-05: `TADR-004` Stale Free-Retry Amendment and Multi-File Atomic `SafeStore` Layout — **Resolved (`Ruling er`, Option 1)**

- **Context & Evidence**: [TADR-004](../../adr/TADR-004-persistence.md) previously left a `2026-10-02` *"one free retry per world"* amendment unamended after Andrew replaced it with the earned `Spare Frame` item on `2026-10-22` (`EarnedSave.tla`), alongside the coordinated multi-file atomic `SafeStore` layout (`Rewards.tla`).
- **Disposition**: Executed **Option 1** on `2026-12-01` (`ruling er`): appended `## Amendment 2026-12-01 (Ruling er)` to [TADR-004](../../adr/TADR-004-persistence.md) formally superseding the `2026-10-02` free-retry clause and documenting the `SafeStore` multi-file atomic reconciliation contract.
- **Affected Files / ADRs**: [TADR-004](../../adr/TADR-004-persistence.md), [DECISIONS.md](../../project-guide/handoff/DECISIONS.md).

---

<a id="pd-06"></a>

### PD-06: Candidate Whole-File Deletions Requiring Go-Ahead — **Resolved (`Ruling er`, Option 1)**

- **Context & Evidence**: Under [AGENTS.md](../../AGENTS.md), deleting `flume_piers.gd`, `grapple_footing.gd`, and moving `dress_warning.gd` out of `src/presentation/` required owner approval.
- **Disposition**: Executed **Option 1** on `2026-12-01` (`ruling er` / commit `30c599944`): deleted `sketches/core-loop/src/world/park/{flume_piers,grapple_footing}.gd` (+ `.uid`), relocated `sketches/core-loop/src/presentation/dress_warning.gd` (+ `.uid`) to `sketches/core-loop/tests/support/dress_warning.gd`, and verified `dress_coverage_test`, `dress_material_test`, `park_flume_piers_test`, and `park_grapple_footing_test` (`4/4` PASS).
- **Affected Files**: `sketches/core-loop/src/world/park/{flume_piers,grapple_footing}.gd`, `sketches/core-loop/tests/support/dress_warning.gd`, `sketches/core-loop/tests/{dress_coverage_test,dress_material_test}.gd`.

---

<a id="pd-07"></a>

### PD-07: Overdue Review Dates (`2026-11-28`) on `15` `KNOWN-FAILING.tsv` Rows — **Resolved (Batch `E-1`)**

- **Context & Evidence**: All `21` overdue (`2026-11-28`) and due (`2026-12-01`) ledger rows were solo-verified on Mac Studio during Batch `E-1`: `bot_fairness_test` graduated (`83/83` PASS via `BotFairness.pool_records()`), wall-clock timeouts in `tree_play_test`, `park_swap_test`, and `ui_workshop_shop_test` were deflaked, `find_in_fight_test` was upgraded to `red`, and remaining carried rows were re-dated to `2026-12-15` so `node scripts/known-failing.mjs --promotion` exits `0`.
- **Affected Files**: [KNOWN-FAILING.tsv](../../project-guide/handoff/KNOWN-FAILING.tsv).
