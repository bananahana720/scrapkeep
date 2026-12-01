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
