# Scrapkeep roadmap

Ordered by milestone exit criteria rather than calendar dates. Live baseline and carried reds: [STATE.md](STATE.md). Settled rulings: [DECISIONS.md](DECISIONS.md). Open calls, overturnable assumptions, and human sitting checks: [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md).

## Where we stand (`rulings ep, eq`)

- **Goal:** A finished-feeling Linux alpha (`Scrapkeep.AppImage`), accepted by Andrew across 11 areas on the Sitting Kit (`project-guide/handoff/sitting-kit/`) with zero `"Not yet"` marks, zero open blockers, RTX 4080 frame times in budget (`<= 16.7 ms`), and zero placeholders.
- **Unified Full-Alpha baseline on `main`:** Waves 45–51 landed flat on `main` (`ruling ep`, `ruling eq`), lifting `ruling at`: all three worlds (Spillway, Dig, Highdraft), six authored parks, three 3-phase bosses (Brindle, Waking, Mind), six skill-cadence pilots (`ruling ek`) plus hidden 7th pilot Patch (`ruling dl`), ability mutations (`ruling eg`), heft destructibles (`ruling eh`), graphic-novel HUD/ink outlines, 3-stem `AceSequencer` score, and 11/11 TLA+ proofs are live in `sketches/core-loop`.
- **Two-sitting acceptance order (`ruling cs`):** Andrew plays the **World 1 sitting** first, we land his Sitting Kit fixes, and he then plays the **Full-Alpha sitting** across Worlds 1–3.

## Phase 1: World 1 sitting (Spillway: Title, Camp, Dam, Flume, Brindle)

### Remaining before cut-and-play
1. **Close narrow calibration & ledger tails:** Settle the four 48-seed band tails (`OI-06` in [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md)) under `ruling cu` (harder by movement, never easier) and clear or triage overdue [KNOWN-FAILING.tsv](KNOWN-FAILING.tsv) rows (`PD-07`).
2. **Release film & Sitting Gate (`rulings dt, dz, ef, eo`):** Run the whole-World-1 first-timer PC film (`E4-05`) with planted control, close remaining World 1 [PLAY-FINDINGS.tsv](PLAY-FINDINGS.tsv) rows, pass the full release gate, verify `npm run sketch:world1-bands -- --sitting --head <sha>` prints `READY` across all 35 active `gate` rows, and install the rollback-safe Linux build on `ahana`.
3. **Andrew plays World 1 (`--profile=sitting-earned --sitting-notes`, `rulings cg, cs`):** Marks verdicts on the Sitting Kit (`npm run sitting-kit`) against the feel/ear/hardware prompts in [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md) §3.

### Re-read immediately after World 1 sitting
- Human-to-bot completionist & skipper wall-time ratios (`ruling ag`: `20.8` vs `15–20` bot-min; `ruling ax`: Flume `154 s` vs `180 s`).
- HARD rung 5 48-seed Expert target (`rulings aq, bc, be`: `56%` measured) and held-flag features (`--heat`, `--overtime`, `--called-shot`, `--set-director`, `--models=tripo`).

## Phase 2: Post-sitting fixes and Full-Alpha sitting (Worlds 1–3)

1. **Route World 1 sitting notes:** Every `"Not yet"` or fix note from Andrew's World 1 sitting becomes a bounded unit on `main`.
2. **Worlds 2 & 3 final sitting qualification:** Verify Dig (`park_pit`, `park_sinkhole`, Waking) and Highdraft (`park_islands`, `park_crown`, Mind) against [AREA-BLUEPRINT.md](../../sketches/core-loop/design-v3/park/AREA-BLUEPRINT.md), 4080 frame-time budgets (including stage-4/5/6 transition and dispatcher spans), and full-table 6-stage skill bands + HARD rungs 1–5.
3. **Full-Alpha sitting:** Title through the Mind's defeat and 60 s Meteor Crater victory roll, Camp, 18 cosmetics, all six core systems, and packed `Scrapkeep.AppImage` accepted across all 11 areas: *core feel, Wardens and bosses, in-run growth, progression across runs, pilots, stages and world, look, sound and music, clarity, difficulty and pacing, stability*.

## Phase 3: Post-alpha expansion (parked until Full-Alpha sitting)

- Item rungs above cobalt (pearl prototypes, gold relics; `ruling bn`), brass boss trophies, rogue hotwire kits, escalating purple Mind offerings, and Camp Work Orders menu.
- Multi-bot scrap crew expansion (`OI-07` / `TADR-011`), `Stamp It HIRED` loop, New Game+ world mutations, richer world-to-world transitions, and post-Mind story continuation (`OI-08`).
- Browser-proof consolidation / Phase 2 retirement (`PD-01` in [PENDING-DECISIONS.md](../../docs/architecture/PENDING-DECISIONS.md), isolated behind Rule `N4` under `ruling er`; `PD-02`–`PD-07` resolved), audio worker-thread strict typing stress check (`synth.gd`, `harmony.gd`, `sfx_bank.gd`, `music_engine.gd`), and beta/release packaging.
