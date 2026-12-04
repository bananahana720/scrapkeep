# Scrapkeep Alpha Plan (historical — superseded by flat `main` Full-Alpha)

> **Status:** Historical Oct 2026 wave-stacking plan. Under ruling `ep`, active Full-Alpha work runs flat on `main` (`Open stage: main`, `Live board: none`). Full verbatim plan preserved in git history prior to Batch DC-3.
>
> **Live authorities:** [STATE.md](../../../project-guide/handoff/STATE.md) · [ROADMAP.md](../../../project-guide/handoff/ROADMAP.md) · [DECISIONS.md](../../../project-guide/handoff/DECISIONS.md) · [OPEN-INQUIRIES.md](../../../project-guide/handoff/OPEN-INQUIRIES.md) · [ARCHITECTURE-MAP.md](../../../docs/architecture/ARCHITECTURE-MAP.md)

## Program shape

A run crosses three worlds in fixed sequence — **the Spillway** (Dam, Flume, Brindle), **the Dig** (Pit, Sinkhole, Waking), and **the Highdraft** (Islands, Crown, Mind) — targeting a 30–45 minute winning run (`ruling ep` unparks all three worlds on `main`). New worlds, stages, enemy kinds, pockets, and items enter through registered data tables (`worlds.gd`, `alpha_defs.gd`, `park_defs.gd`, `content_registry.gd`, guarded by `new_world_cost_test.gd` and `kind_wiring_test.gd`).

## Rulings (Andrew, 2026-10-01)

Authorized the three-world Godot alpha program (`TRACKING.md` EV-0599), fixed world order, no-XP heft-class progression, and light play lane iteration under `sketches/core-loop`. All standing and superseding rulings are now consolidated in [DECISIONS.md](../../../project-guide/handoff/DECISIONS.md).

## Current alpha refinements (3 October 2026)

Early Oct 2026 refinements (no free per-world retry, earned `Spare Frame` death save, six pilots, open park stages, and tiered verification gates) have all been implemented and superseded by newer rulings in [DECISIONS.md](../../../project-guide/handoff/DECISIONS.md) (`rulings aa`–`eq`) and [WORLD1-DEMO-CATALYST.md](WORLD1-DEMO-CATALYST.md).

## Registered-tables checklist

Every world, stage, enemy, part, pocket, and per-map sidecar contract is owned by a registered table and enforced by [ARCHITECTURE-MAP.md](../../../docs/architecture/ARCHITECTURE-MAP.md), `new_world_cost_test.gd` (`SG-01`), `kind_wiring_test.gd` (`SG-05`), and `ContentRegistry` (`SG-09`):

- **Worlds (`worlds.gd`)**: [worlds.gd](../src/core/worlds.gd) (`ROWS` owns `id`, `name`, `boss`, `final`, `scenery`, `world_one_rules`, `ending_log`, `hotwire_cap`, `panel_drop`; `BOSSES` owns boss metadata).
- **Stages (`stage_table.gd`, `alpha_defs.gd`, `park_defs.gd`, `slice_defs.gd`, `stage_defs.gd`)**: [stage_table.gd](../src/core/stage_table.gd) shares `PICK_ON_CLASS_UP`, `ELITE`, `ELITE_ARRIVAL`, `POSTURE_CURVE`, `HIVE_HEAVY_RATIO`, `COMMON_PACKS`, and `elite()`; [alpha_defs.gd](../src/core/alpha_defs.gd) owns `PARTS` (71-item whitelist + exclusion contract) and base pack arrays; [park_defs.gd](../src/core/park_defs.gd), [slice_defs.gd](../src/core/slice_defs.gd), and [stage_defs.gd](../src/core/stage_defs.gd) define stage rows.
- **Enemies (`roster.gd`, `director_cards.gd`, `windup_rows.gd`, `telegraph_record.gd`)**: [roster.gd](../src/combat/roster.gd) (`ROWS`, `FACTIONS`, `WARDEN_FAMILIES`), [director_cards.gd](../src/world/director_cards.gd), [windup_rows.gd](../src/presentation/windup_rows.gd), and [telegraph_record.gd](../src/combat/telegraph_record.gd) stay synchronized under [kind_wiring_test.gd](../tests/kind_wiring_test.gd).
- **Build (`parts.gd`, `panels.gd`)**: [parts.gd](../src/build/parts.gd) and [panels.gd](../src/build/panels.gd) delegate world-keyed `hotwire_cap` and `drop_row` to `Worlds`.
- **Parks, pockets & sidecars (`park_schema.gd`, `pocket_library.gd`, `pocket_draw.gd`, `ambient_kinds.gd`, `world_fx_specs.gd`)**: [park_schema.gd](../src/world/park/park_schema.gd) derives `map_stage` from `ParkDefs`; [pocket_library.gd](../src/world/pockets/pocket_library.gd) and [pocket_draw.gd](../src/world/pockets/pocket_draw.gd) read world-partitioned pockets (`w1/`–`w3/`) and `ctx.stages`; [ambient_kinds.gd](../src/core/ambient_kinds.gd) and [world_fx_specs.gd](../src/presentation/world_fx/world_fx_specs.gd) load per-map `assets/park/<map_id>/{ambient,world_fx}.json` sidecars.
- **Registry & ratchets (`content_registry.gd`, `new_world_cost_test.gd`)**: [content_registry.gd](../src/core/content_registry.gd) registers and golden-hashes all `34` tables (`worlds.ROWS`, `worlds.BOSSES`, `alpha_defs.DEFS`, `park_defs.DEFS`, `slice_defs.DEFS`, `roster.ROWS`, `pockets.ROWS`, plus core/UI/combat/build tables and `PARTS` cross-validation); [new_world_cost_test.gd](../tests/new_world_cost_test.gd) ratchets hardcoded world/map/boss sites outside table homes.
