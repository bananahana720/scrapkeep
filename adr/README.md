# Architecture Decision Records (ADRs)

Engineering architecture records for Scrapkeep. Accepted ADRs govern technical architecture unless explicitly amended.

## Live architecture governance

For current subsystem ownership, live refactoring backlog, and open architecture decisions, see:

- [ARCHITECTURE-MAP.md](../docs/architecture/ARCHITECTURE-MAP.md) — canonical subsystem ownership, dependency boundaries, and lint/architecture guardrails
- [PENDING-DECISIONS.md](../docs/architecture/PENDING-DECISIONS.md) — open architecture and repo-governance decisions awaiting Andrew
- [OPTIMIZATION-POOL.md](../docs/architecture/OPTIMIZATION-POOL.md) — prioritized structural and performance work pool
- [DECISIONS.md](../project-guide/handoff/DECISIONS.md) — product and alpha design rulings

## ADR index

| ADR | Title | Status | Summary |
| --- | --- | --- | --- |
| [TADR-001](TADR-001-engine-language-platforms.md) | Engine, language, and platforms | **Accepted** | Native game uses Godot 4.7.2 + typed GDScript for Linux/Windows; browser proofs stay separate. |
| [TADR-002](TADR-002-runtime-model.md) | Runtime model | **Accepted** | Single session simulation authority; presentation reads state without mutating gameplay truth. |
| [TADR-003](TADR-003-content-pipeline.md) | Content pipeline | **Accepted** | Authored gameplay content uses validated, immutable typed records and stable IDs. |
| [TADR-004](TADR-004-persistence.md) | Persistence | **Accepted** | Single save owner, atomic write/backup envelope, conservative recovery on corruption. |
| [TADR-005](TADR-005-networking-scope.md) | Networking scope | **Accepted** | Solo-first offline architecture; no multiplayer/server scope in alpha. |
| [TADR-006](TADR-006-physics-authority-and-verification.md) | Physics authority and verification | **Accepted** | Rigid-body ball rolling under Jolt physics is authoritative; verification stays deterministic and scratch-isolated. |
| [TADR-007](TADR-007-sketch-promotion-and-playtest-traceability.md) | Sketch promotion and playtest traceability | **Accepted** | Light play lane sketches under `sketches/` promote via explicit playtest verdicts and trace links. |
| [TADR-008](TADR-008-ability-contract.md) | Ability contract | **Accepted** | Shared ability commitment geometry and deterministic ability lifecycle contracts. |
| [TADR-009](TADR-009-element-material-interactions.md) | Element and material interactions | **Accepted** | Deterministic element/material interaction rules across combat and hazards. |
| [TADR-010](TADR-010-open-stages-and-event-director.md) | Open stages and event director | **Accepted** | Open 3D momentum stages with seeded encounters and event-director hazard scheduling. |
| [TADR-011 (crew)](TADR-011-scrap-bot-crew.md) | Scrap-bot crew | **Accepted** | Accepted direction (`EV-0626`, 10 Oct 2026): single `SPIL-9` in alpha; multi-bot crew expansion parked post-alpha under `Q-P15` / [OPEN-INQUIRIES.md](../project-guide/handoff/OPEN-INQUIRIES.md) `OI-07`. *Shares number `TADR-011` with park-terrain record below; renumbering tracked in [PENDING-DECISIONS.md#pd-02](../docs/architecture/PENDING-DECISIONS.md#pd-02).* |
| [TADR-011 (park)](TADR-011-park-terrain-and-warden-kinds.md) | Park terrain and Warden kinds | **Proposed** (implemented in Full-Alpha baseline) | Documents heightfield park terrain and Warden encounter kinds now running in `sketches/core-loop`. *Numbering collision with `TADR-011-scrap-bot-crew.md` tracked in [PENDING-DECISIONS.md#pd-02](../docs/architecture/PENDING-DECISIONS.md#pd-02).* |
| [TADR-012](TADR-012-enforced-architecture-and-toolchain.md) | Enforced architecture boundaries and canonical toolchain | **Accepted** | Mechanically enforces the 7-tier GDScript acyclic DAG (`L11a`/`L11b`/`L12`), canonical `scripts/lib/` + Node/web/env rules (`N1`–`N5`), and centralized doc/link/command checks. |

## Amending or adding an ADR

When a durable engineering invariant changes, add a new numbered ADR (next available number: `TADR-013`, once the `TADR-011` collision is resolved per `PD-02`) or record an explicit amendment header on the affected ADR, and update this index in the same commit (`AGENTS.md` Rule 6).
