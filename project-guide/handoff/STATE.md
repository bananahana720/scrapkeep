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

## Current baseline (Wave 51 Full-Alpha on `main`, `ruling eq`)

- **Worlds 1–3 unparked & polished (`ba4b8bef`..`HEAD`):** Graphic-novel visual/HUD elevation across Spillway, Dig, and Highdraft (ink outlines, Four-Hand `ScrapFrame` UI, Nixie buff rail, boss plates, flourishes, Pilot Select, ending sequence, contraptions), cutaway heroic pilot weapons (`rulings dm, en`), Patch (7th pilot) active behind the hidden unlock trail (`HIDDEN_PILOTS`/`HIDDEN_SHELLS`), ability mutations & kit-swap relics (`ruling eg`), heft-scaled destructibles (`ruling eh`), Molten Slag & Steam element chains, and `120 ms` input buffers with slam-plant cancels.
- **Audio, posture calibration & formal proofs:** Sound V4 arbiter/DJ + Hybrid Stem-Context Lyria 3.5 -> `htdemucs` 3-stem `AceSequencer` pipeline across Worlds 1–3; World 1–3 Warden and boss posture calibration under `rulings ct, cu, cv` (`posture_bands_mind_test` graduated at `29.6 s` grown, `2.25x`, `0` camper); **11/11 TLA+ formal models** synced and passing live TLC (`.agents/skills/scrapkeep-verify-formal/`); Mac Studio and Linux `ahana` `run_tier_test` determinism pins synced; packed Linux `Scrapkeep.AppImage` + 4-action `.desktop` launcher verified.
- **Open 48-seed calibration tails (`w46-s1-ba46f103` on `ahana`):** World 1 `w1` (`6.3% / 58.3% / 97.9% / 97.9%`), `warden-fairness` (21/21 pools), `strong-build-shows`, `novice-deaths`, and `brindle-stop-tax` are green. Four narrow tails remain tracked for pre-sitting tuning ([OPEN-INQUIRIES.md](OPEN-INQUIRIES.md) `OI-06`): `w2:learner5` `72.9%` (band `30–60%`), `w2:expert` `83.3%` (`>=85%`), `brindle` 2 learner deaths `<45 s`, and `brindle:expertTop` `95.8%` (`>=97%`).
- **World 1 sitting readiness (`ruling dt, ef`):** `npm run sketch:world1-bands -- --sitting --head <sha>` evaluates the 35 active `gate` rows across all 11 areas ([GATE.md](GATE.md)). Every band/bot run must start from a stamped import (`node scripts/import-stamp.mjs import`; never copy `.godot` across worktrees, [LESSONS.md](LESSONS.md) `L71`).

## Carried reds and side ledgers

A promotion carries a failing Godot test only while listed in [KNOWN-FAILING.tsv](KNOWN-FAILING.tsv) with `kind`, `cause`, `owner`, `added`, `review`, and explicit `check` label (`rulings bq, dx`; [GATE.md](GATE.md)):

- **Solo & bare-base verification (`L51–L52`):** Rerun any failure alone before classifying; verify base-reds on bare `main`. No new `flake` rows are added (`ruling dx`).
- **Review-date gate:** Expired review dates (`node scripts/known-failing.mjs --promotion`) hold formal sitting/milestone tallies until fixed or coordinator-redated ([PENDING-DECISIONS.md](../../docs/architecture/PENDING-DECISIONS.md#pd-07)). `skill_band_test` hull order is informational (`ruling bi`).
- **Player-feel & UI ledgers:** Open player-read issues live in [PLAY-FINDINGS.tsv](PLAY-FINDINGS.tsv) (`ruling cn`; closed in batch at the release film, `ruling dz`) and UI legibility misses in [UI-FINDINGS.tsv](UI-FINDINGS.tsv) (`npm run sketch:ui-audit`). Compare music-sensitive runs with matching Ogg state (gitignored ACE Oggs vs procedural synth fallback).
