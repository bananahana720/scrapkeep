# Scrapkeep execution board (archived heavy-lane record)

Schema 1. Coordinator-owned in-repo board. Prepared 6 September 2026; archived for historical heavy-lane sprints (`HF-*`, `S0-*`, `PD-*`, `TH-*`, `SC-*`, `LG-*`, `AR-*`, `FR-*`, `TL-*`, `ART-*`, `SND-*`, `JL-*`, `DF-*`, `AT-*`).

**Live execution lives outside this file.** Active Full-Alpha development runs flat on `main` under the light play lane (`rulings ep, eq`): see [START-HERE.md](project-guide/handoff/START-HERE.md), [STATE.md](project-guide/handoff/STATE.md), [DECISIONS.md](project-guide/handoff/DECISIONS.md), [OPEN-INQUIRIES.md](project-guide/handoff/OPEN-INQUIRIES.md), and [ARCHITECTURE-MAP.md](docs/architecture/ARCHITECTURE-MAP.md). [BACKLOG.md](BACKLOG.md) defines tasks and questions; [ORCHESTRATOR.md](ORCHESTRATOR.md) defines operating rules; [BIBLE.md](BIBLE.md) and [adr/README.md](adr/README.md) remain product and architecture authority.

## Program authorization

| Field | Value |
| --- | --- |
| Preparation & Foundation | Complete. All heavy-lane foundation and handoff sprints (`S0`, `HF`, `TH`, `SC`, `FR`, `JL`, `DF`, `AT`) are closed; closure receipts live in `docs/project/*/closure.json` and `docs/project/tracking/EVENTS-0058-0627.md`. |
| Light play lane (active) | **Authorized** by Andrew for Godot work under `sketches/core-loop` (EV-0479, EV-0480; [ORCHESTRATOR.md](ORCHESTRATOR.md#light-play-lane)). **Alpha program authorized** 2026-10-01 (EV-0599). Under ruling `ep`, Worlds 1–3 are unparked flat on `main` (`Open stage: main`, `Live board: none`). |
| Active coordinator | One local Mac Studio session coordinates and acts as the Gate (`rulings ds, eb`). No heavy-lane sprint or write lease is active on this board. |
| Remote / publication | Private `bananahana720/scrapkeep`, default `main` (`artifacts/publication-2026-09-06/publication.json`). |

Ready status on a heavy-lane card never bypasses program authorization.

## Task record schema

Each heavy-lane row identifies one [BACKLOG.md](BACKLOG.md) card. Record revisions and event sequence numbers increase monotonically.

| Field | Meaning and constraint |
| --- | --- |
| `task_id` | Existing unique backlog ID. |
| `card_revision` | Immutable card revision assigned or queued; a changed card requires a definition-change event and readiness review. |
| `record_revision` | Monotonic integer incremented on every checkpoint or state change. |
| `state` | `queued`, `blocked`, `ready`, `in_progress`, `review`, `changes_requested`, `done`, `parked`, or `cancelled`. |
| `assignee` / `attempt_id` / `lease_id` | Actual worker/session ID and unique attempt/lease IDs; never reused for a replacement worker. |
| `owned_files` | Explicit active lease paths (subset of the pinned card's permitted files); empty when unassigned. |
| `base_identity` / `candidate_identity` / `integrated_identity` | Base commit + accepted dependency identities, candidate commit/manifest, and accepted integrated commit. |
| `latest_checkpoint` / `blockers` / `evidence` / `review` / `last_event` | UTC checkpoint, concrete blockers, exact paths/commands/outcomes, independent reviewer verdict, and latest append-only event ID. |

## Transition authority

Only the coordinator writes heavy-lane board records. Workers and reviewers submit requests; the coordinator validates and serializes them.

| From → to | Requester | Coordinator must establish |
| --- | --- | --- |
| `absent → queued / blocked` | Coordinator | Complete atomic card and sources exist (or concrete blocking question/input named). |
| `queued / blocked → ready` | Coordinator | Selected scope, current card, dependencies done, outputs present, blocking answers resolved, no stale lease. |
| `ready → in_progress` | Coordinator | Program authorization, verified base, available slot, conflict-free write set, recorded assignment/lease. |
| `in_progress → in_progress / review` | Worker | Observed progress or complete handoff packet, candidate identity, actual changed files, and evidence. |
| `review → review / changes_requested` | Independent reviewer / coordinator | Verdict, integration attempt, or concrete failed criteria with preserved attempt evidence. |
| `changes_requested → in_progress` | Coordinator | Revised assignment (attempt 2 or 3), rechecked readiness, no competing lease. |
| `review → done` | Coordinator | Independent `PASS`/`PASS+NOTES`, no failed DoD, serial integration and checks on exact integrated result. |
| `nonterminal → blocked / parked / cancelled` | Worker / reviewer / coordinator | Named blocker or sourced scope ruling; active writer stopped and lease handled first. |
| `terminal → queued / blocked` | Coordinator | Explicit reopen reason, preserved former result, revised card if needed, fresh readiness review. |

## Event schema and write discipline

Each event carries a unique increasing sequence (`EV-####`), UTC timestamp, authorized actor/requester, kind, affected IDs, prior/next state or revision, reason, and evidence reference. Never delete previous events; issue compensating events for corrections. Maintain one board writer; elapsed time never transfers a lease.

Historical events `EV-0001`–`EV-0057` live in `docs/project/tracking/EVENTS-0001-0057.md` and `EV-0058`–`EV-0627` (plus all sprint closure and attempt records, including `PUB-01-A1` at `6d7967856` and Operational Sprint 0 closure at `e54e429c7`) live in `docs/project/tracking/EVENTS-0058-0627.md`. New heavy-lane events, if any are ever authorized, start at `EV-0628`.

## Historical task family summary

All 190 foundation, handoff, Jev Lab, direction-foundation, and asset-tooling cards are closed or parked (full per-card attempt table preserved in git history prior to DC-2):

| Family | Cards | Final Status | Notes |
| --- | --- | --- | --- |
| Publication & Sprint 0 | `PUB-01`, `S0-01`..`S0-14` | **Done** (`EV-0007`..`EV-0064`) | Private repo published; Sprint 0 closed PASS (`docs/project/sprint-0/closure.json`). |
| Foundation & Handoff | `HF-01`..`HF-10`, `PD-01`..`PD-03`, `TH-01`..`TH-31`, `SC-01`..`SC-08`, `FR-01`..`FR-11`, `TL-01`..`TL-04`, `NP-01` | **Done** (`EV-0077`..`EV-0475`) | Closed through `Handoff-8-2026-09-16` (`docs/project/*/closure.json`). |
| Browser & Art/Sound Batch | `LG-01`..`LG-05`, `LG-07`, `AR-01`..`AR-08`, `ART-01`..`ART-29`, `SND-01`..`SND-05`, `NQ-01` | **Parked / Done** (`EV-0479`..`EV-0480`) | Browser proofs preserved; asset/sound batch superseded by light play lane Godot alpha. |
| Jev Lab, Direction & Tooling | `JL-00`..`JL-31`, `DF-01`..`DF-05`, `AT-01`..`AT-02` | **Done / Closed** (`EV-0484`..`EV-0586`) | `TADR-006`–`TADR-010`, Bible harmonization, Blender asset tooling delivered. |

## Question state index (reconciled with DECISIONS.md & OPEN-INQUIRIES.md)

All 54 heavy-lane questions (`Q-E*` and `Q-P*`) are reconciled below against current alpha rulings in [DECISIONS.md](project-guide/handoff/DECISIONS.md) and active open calls in [OPEN-INQUIRIES.md](project-guide/handoff/OPEN-INQUIRIES.md).

| Question | Heavy-lane state | Current Alpha disposition / pointer |
| --- | --- | --- |
| [Q-E01](BACKLOG.md#q-e01) | parked | Superseded by Godot 4.7.2 + Jolt alpha (`sketches/core-loop`). |
| [Q-E03](BACKLOG.md#q-e03) | parked | Resolved in alpha by `BUG-BAR.md` & RTX 4080 / 60 fps frame budgets. |
| [Q-E04](BACKLOG.md#q-e04) | parked | Resolved in alpha: Godot Forward+ renderer (`sketches/core-loop`). |
| [Q-E05](BACKLOG.md#q-e05) | parked | Engineering half done (`HF-09`); save migration governed by `safe_store.gd` / `EarnedSave.tla`. |
| [Q-E06](BACKLOG.md#q-e06) | open | **Still open (post-alpha):** third-party licensing/storefront check before public release. |
| [Q-E07](BACKLOG.md#q-e07) | resolved | Private `bananahana720/scrapkeep`, default `main` (`EV-0007`). |
| [Q-E08](BACKLOG.md#q-e08) | parked | Offline-only alpha; telemetry/analytics not active. |
| [Q-E09](BACKLOG.md#q-e09) | resolved | Discovery facts commit only at durable transitions (`EV-0250`, `FR-05`). |
| [Q-E10](BACKLOG.md#q-e10) | open | Every attack commitment (enemy or player) uses shared geometry (`EV-0303`); exact cancel/limit policy tracked in `COMBAT-CONTRACTS`. |
| [Q-E11](BACKLOG.md#q-e11) – [Q-E14](BACKLOG.md#q-e14) | parked | Engineering-era heavy-lane questions; superseded by `sketches/core-loop` alpha contracts (`Q-E11`, `Q-E12`, `Q-E13`, `Q-E14`). |
| [Q-P01](BACKLOG.md#q-p01) – [Q-P03](BACKLOG.md#q-p03) | parked | Superseded by `DECISIONS.md` & `STORY-MAP.md` (Spillway / Dig / Highdraft 3-world alpha). |
| [Q-P04](BACKLOG.md#q-p04) | resolved | Construction C: cable hoop with separate discharge heads (`EV-0372`). |
| [Q-P05](BACKLOG.md#q-p05) | parked | Superseded by `DECISIONS.md` pilot/ball rulings. |
| [Q-P06](BACKLOG.md#q-p06) | open | Resolved for alpha: 6 pilots (Tarn, Tally, Cannon, Rivet, Loom, Sable) in `DECISIONS.md` (`ruling bo`); post-alpha roster expansion open. |
| [Q-P07](BACKLOG.md#q-p07) | open | Tracked in [OPEN-INQUIRIES.md](project-guide/handoff/OPEN-INQUIRIES.md) (post-sitting/full-alpha tuning). |
| [Q-P08](BACKLOG.md#q-p08), [Q-P09](BACKLOG.md#q-p09) | parked | Superseded by `DECISIONS.md` & `ECONOMY.md`. |
| [Q-P10](BACKLOG.md#q-p10) | open | Growth/heft tiers (`HEFT_CLASS_AT` 1–5) active in alpha (`DECISIONS.md` `ruling eh`); post-sitting tuning open. |
| [Q-P11](BACKLOG.md#q-p11) | parked | Superseded by `DECISIONS.md` & `WORLD1-DEMO-CATALYST.md`. |
| [Q-P12](BACKLOG.md#q-p12) | open | 3-world run structure active in alpha (`ruling ep`); 4th-world finale / loop ordering post-alpha. |
| [Q-P13](BACKLOG.md#q-p13) | parked | Miscast never changes previewed danger shape (`EV-0322`); chaos/miscast pool post-alpha. |
| [Q-P14](BACKLOG.md#q-p14), [Q-P15](BACKLOG.md#q-p15) | parked | Engineering halves in `HF-06a`/`HF-06b`; product halves covered by `safe_store.gd` & `run_store.gd`. |
| [Q-P16](BACKLOG.md#q-p16) | resolved | Interruption P1 (resume last completed level); revival R2 in place (`EV-0300`). |
| [Q-P17](BACKLOG.md#q-p17) | parked | Superseded by `DECISIONS.md` item/part rulings. |
| [Q-P18](BACKLOG.md#q-p18) | parked | Slot tree fixed per pilot; respec opportunity deferred to post-sitting (`FD-10` in [BACKLOG.md](BACKLOG.md)). |
| [Q-P19](BACKLOG.md#q-p19), [Q-P20](BACKLOG.md#q-p20) | parked | Superseded by `DECISIONS.md` & `design-v3/` contracts. |
| [Q-P21](BACKLOG.md#q-p21) | proposed | Rigid-body rolling + grapple + air maneuverability adopted (`EV-0481`); human feel awaits Andrew's sitting. |
| [Q-P22](BACKLOG.md#q-p22) | open | **Active rule (`ruling eh`):** destructibles are props/non-load-bearing structures only; never heightfield terrain, bridge decks, or grapple-anchor footings. |
| [Q-P23](BACKLOG.md#q-p23) – [Q-P25](BACKLOG.md#q-p25) | open / parked | Five catalogue worlds named for full release (`EV-0275`); 3 worlds active in alpha (`ruling ep`). |
| [Q-P26](BACKLOG.md#q-p26) | parked | Asset delivery budgets enforced by `model_audit.py` & `prim_census_test`. |
| [Q-P27](BACKLOG.md#q-p27) | open | Hybrid procedural Godot motion + hand-keyed Blender clips adopted (`EV-0372`); world 2/3 clip specifics open. |
| [Q-P28](BACKLOG.md#q-p28) – [Q-P31](BACKLOG.md#q-p31) | parked | Superseded by `DECISIONS.md`, `SOUND-BIBLE.md`, and `LEGIBILITY.md`. |
| [Q-P32](BACKLOG.md#q-p32) | open | Reduced motion saved preference implemented (`EV-0248`); presentation-owned aim point still bounded by `TADR-002`. |
| [Q-P33](BACKLOG.md#q-p33) – [Q-P37](BACKLOG.md#q-p37) | open / parked | Superseded by `DECISIONS.md` & `design-v3/` (any remaining sitting calls live in [OPEN-INQUIRIES.md](project-guide/handoff/OPEN-INQUIRIES.md)). |
| [Q-P38](BACKLOG.md#q-p38) | open | Same-tick completion + lethal outcome: defeat wins unless hero survives R2 revive (`EV-0296`). |
| [Q-P39](BACKLOG.md#q-p39), [Q-P40](BACKLOG.md#q-p40), [Q-P41](BACKLOG.md#q-p41) | resolved | Abandon = defeat (`EV-0247`); terminal = over with separate won/lost (`EV-0202`); fault holds encounter with diagnostic (`EV-0247`). |
| [Q-P42](BACKLOG.md#q-p42) | parked | Hybrid procedural locomotion + Blender windup/attack clips (`EV-0447`), active in `world_one/field_motion.py`. |
| [Q-P43](BACKLOG.md#q-p43) – [Q-P48](BACKLOG.md#q-p48) | parked | Superseded by `DECISIONS.md` & `design-v3/` alpha contracts. |
