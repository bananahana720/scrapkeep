# Scrapkeep roadmap

Ordered by milestone exit criteria rather than calendar dates. Live baseline and carried reds: [STATE.md](STATE.md). Settled rulings: [DECISIONS.md](DECISIONS.md). Open calls, overturnable assumptions, and human sitting checks: [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md).

## Where we stand (`rulings ep, eq`)

- **Goal:** A finished-feeling Linux alpha (`Scrapkeep.AppImage`), accepted by Andrew across 11 areas on the Sitting Kit (`project-guide/handoff/sitting-kit/`) with zero `"Not yet"` marks, zero open blockers, RTX 4080 frame times in budget (`<= 16.7 ms`), and zero placeholders.
- **Unified Full-Alpha baseline on `main`:** Waves 45–51 landed flat on `main` (`ruling ep`, `ruling eq`), lifting `ruling at`: all three worlds (Spillway, Dig, Highdraft), six authored parks, three 3-phase bosses (Brindle, Waking, Mind), six skill-cadence pilots (`ruling ek`) plus hidden 7th pilot Patch (`ruling dl`), ability mutations (`ruling eg`), heft destructibles (`ruling eh`), graphic-novel HUD/ink outlines, 3-stem `AceSequencer` score, and 11/11 TLA+ proofs are live in `sketches/core-loop`.
- **Consolidated Full-Alpha acceptance order (`ruling es`):** Separate World 1 human playtesting (`ruling cs`/`er`) is skipped; Worlds 1–3 are qualified together in one push and delivered to Andrew in the single **Full-Alpha sitting** as `Scrapkeep.AppImage` on `ahana`.

## Phase 1: Full-Alpha pre-sitting qualification (Worlds 1–3)

1. **Close calibration tails & carried reds:** Fix `park_reactor_fight_test`, settle the four 48-seed `OI-06` tails on `ahana` under `ruling cu`, and verify HARD rungs 1–5 + 16 Stages 1–6 bot runs + 9-scene RTX 4080 frame times (`<= 16.7 ms` p99).
2. **Release film, `PLAY-FINDINGS` closure & Sitting Gate (`rulings dt, dz, ef, es`):** Run whole-game PC GPU film with planted control, close remaining [PLAY-FINDINGS.tsv](PLAY-FINDINGS.tsv) rows (`0` open), wire all 11 fault-seeded `alpha-bands` receipts, pass full release gate, install rollback-safe `Scrapkeep.AppImage` on `ahana`, and certify `node scripts/alpha-bands.mjs --sitting --head <sha>` prints `READY`.

## Phase 2: Full-Alpha sitting (Worlds 1–3)

1. **Andrew plays Full-Alpha (`Scrapkeep.AppImage`):** Title through the Mind's defeat and 60 s Meteor Crater victory roll, Camp, 18 cosmetics, all six core systems, and packed `Scrapkeep.AppImage` across all 11 areas: *core feel, Wardens and bosses, in-run growth, progression across runs, pilots, stages and world, look, sound and music, clarity, difficulty and pacing, stability* on the Sitting Kit (`npm run sitting-kit`).
2. **Human-to-bot follow-up checks:** Compare sitting wall times against bot medians (`ruling ag`, `ruling ax`) and evaluate held-flag options (`--set-director=on`, `--models=tripo`) if needed.

## Phase 3: Post-alpha expansion (parked until Full-Alpha sitting)

- Item rungs above cobalt (pearl prototypes, gold relics; `ruling bn`), brass boss trophies, rogue hotwire kits, escalating purple Mind offerings, and Camp Work Orders menu.
- Multi-bot scrap crew expansion (`OI-07` / `TADR-011`), `Stamp It HIRED` loop, New Game+ world mutations, richer world-to-world transitions, and post-Mind story continuation (`OI-08`).
- Browser-proof consolidation / Phase 2 retirement (`PD-01` in [PENDING-DECISIONS.md](../../docs/architecture/PENDING-DECISIONS.md), isolated behind Rule `N4` under `ruling er`; `PD-02`–`PD-07` resolved), audio worker-thread strict typing stress check (`synth.gd`, `harmony.gd`, `sfx_bank.gd`, `music_engine.gd`), and beta/release packaging.
