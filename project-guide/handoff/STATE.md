# Wave state: live baseline, open tails and carried reds

Live branch heads change continuously (`git status`, `git log --oneline -n 10`). This page records the canonical promotion baseline (`npm run check:docs` validates `## Wave facts` via `scripts/wave-state.mjs`), active post-milestone calibration tails, and the carried-reds policy. Order of remaining milestones: [ROADMAP.md](ROADMAP.md). Open inquiries and Gate assumptions: [OPEN-INQUIRIES.md](OPEN-INQUIRIES.md).

## Wave facts

| Fact | Value |
| --- | --- |
| Last promotion | wave 51, main ba4b8bef, direct |
| Open stage | main |
| Live board | none |
| Red team | cautious |
| Compare against | full-alpha-ba4b8bef (26 Nov ruling eq; prior 48-seed baseline w46-s1-ba46f103 on ahana) |

Under [ruling ep](DECISIONS.md) and [ruling eq](DECISIONS.md), work runs directly in flat `main` mode (`Open stage` is `main`, `Live board` is `none`) instead of legacy `stage/alpha-w<N>` wave stacking. Historical wave-by-wave promotion notes (Waves 1–50) live in `git log --first-parent main`.

## Current baseline (Wave 51 Full-Alpha on `main` + `reduce_architectural_entropy` branch, `ruling eq`)

- **Worlds 1–3 unparked & polished (`ba4b8bef`..`HEAD` on `reduce_architectural_entropy` reconciled with `origin/main` `0d422144b` under `ruling es`):** Graphic-novel visual/HUD elevation across Spillway, Dig, and Highdraft (ink outlines, Four-Hand `ScrapFrame` UI, Nixie buff rail, boss plates, flourishes, Pilot Select, ending sequence, contraptions), cutaway heroic pilot weapons (`rulings dm, en`), Patch (7th pilot) active behind the hidden unlock trail (`HIDDEN_PILOTS`/`HIDDEN_SHELLS`), ability mutations & kit-swap relics (`ruling eg`), heft-scaled destructibles (`ruling eh`), Molten Slag & Steam element chains, `120 ms` input buffers with slam-plant cancels, Wave 52 Elevation Batches `E-1`–`E-5` (kinetic push-forward `Redline`/`Dunk` API, W52 compounding synergies `slag_vent -> furnace_core` & `pack_relay -> command_grid`, cross-faction hazards + `4.0 s` player-bait bridge `environment_baited_kill`, canon-safe neutral Old Works utility haulers `neutral_works.gd`, Normal-mode behavioral `EliteAffixes` with `0` HP scaling), Round 6 **Experience-First Full-Domain Elevation** (`XP-1`–`XP-5` + `#203` remediation), and `origin/main` striped `--telegraph=tape` default (`83b25f467`, closing `UF-03` under `ruling es`). Under `ruling es`, `find_in_fight_test` passed solo cleanly (`47.9 s`) after one load flake under concurrent 18-thread `npm test` and remains held in `KNOWN-FAILING.tsv` pending two consecutive full gates (`GATE.md:52`), alongside single-source UF-01 `15 px` caption floor (`WordBudget.CAPTION_MIN_PX`).
- **Audio, posture calibration & formal proofs:** Sound V4 arbiter/DJ + Hybrid Stem-Context Lyria 3.5 -> `htdemucs` 3-stem `AceSequencer` pipeline across Worlds 1–3; World 1–3 Warden and boss posture calibration under `rulings ct, cu, cv` (`posture_bands_mind_test` graduated at `29.6 s` grown, `2.25x`, `0` camper); **11/11 TLA+ formal models** synced through `286b73401` (`drifted: NONE`) and live TLC verified across `37,655,100` distinct states and `98/98` gate-pinned mutants (`107/107` total mutants, `.agents/skills/scrapkeep-verify-formal/`); Mac Studio and Linux `ahana` `run_tier_test` determinism pins synced; packed Linux `Scrapkeep.AppImage` + 4-action `.desktop` launcher (`SITTING_LOOP_FLAGS` parity) verified; **ruling `er`** (`1 Dec 2026`) closed `PD-01`–`PD-06` (`TADR-013` Accepted, `TADR-003/004/007/008/009` amended, `PD-06` pruned/moved) and ratified sitting defaults in [RELEASE-CERTIFICATION-DOSSIER.md](../../docs/architecture/RELEASE-CERTIFICATION-DOSSIER.md).
- **Calibration tails (`OI-06`):** Prior 48-seed `w46-s1-ba46f103` on `ahana` held `w1`, `warden-fairness` (21/21 pools), `strong-build-shows`, `novice-deaths`, and `brindle-stop-tax` green with four narrow tails. Batch E-5 targeted 24-seed CRN on Mac Studio (`144` jobs, `0` errors) measured `w2:learner5` `66.7%` (CP 95% `[44.7%, 84.4%]`), `w2:expert` `91.7%` (`>=85%` PASS), `w2:expertTop` `100.0%` (`>=97%` PASS), `brindle` **`0/24`** Learner deaths `<45 s` (PASS), and `brindle:expertTop` `91.7%` (CP 95% `[73.0%, 99.0%]`, within 24-seed binomial noise); `ChallengeDials` held unchanged pending 48-seed `ahana` confirmation ([OPEN-INQUIRIES.md](OPEN-INQUIRIES.md) `OI-06`).
- **Full-Alpha sitting readiness (`rulings dt, ef, es`):** `node scripts/alpha-bands.mjs` evaluates the Stages 1–6 fault-seeded RVTM (`0` placeholders, `0` overdue `KNOWN-FAILING.tsv` rows after `bot_fairness_test` graduation, with `find_in_fight_test` green solo on Mac Studio and held pending two consecutive full gates per `GATE.md:52`; [GATE.md](GATE.md)). Every band/bot run must start from a stamped import (`node scripts/import-stamp.mjs import`; never copy `.godot` across worktrees, [LESSONS.md](LESSONS.md) `L71`).

## Carried reds and side ledgers

A promotion carries a failing Godot test only while listed in [KNOWN-FAILING.tsv](KNOWN-FAILING.tsv) with `kind`, `cause`, `owner`, `added`, `review`, and explicit `check` label (`rulings bq, dx`; [GATE.md](GATE.md)):

- **Solo & bare-base verification (`L51–L52`):** Rerun any failure alone before classifying; verify base-reds on bare `main`. No new `flake` rows are added (`ruling dx`).
- **Review-date gate:** Expired review dates (`node scripts/known-failing.mjs --promotion`) hold formal sitting/milestone tallies until fixed or coordinator-redated ([PENDING-DECISIONS.md](../../docs/architecture/PENDING-DECISIONS.md#pd-07)). `skill_band_test` hull order is informational (`ruling bi`).
- **Player-feel & UI ledgers:** Open player-read issues live in [PLAY-FINDINGS.tsv](PLAY-FINDINGS.tsv) (`ruling cn`; closed in batch at the release film, `ruling dz`) and UI legibility misses in [UI-FINDINGS.tsv](UI-FINDINGS.tsv) (`npm run sketch:ui-audit`). Compare music-sensitive runs with matching Ogg state (gitignored ACE Oggs vs procedural synth fallback).
