---
name: scrapkeep-verify-formal
description: "Verify Scrapkeep invariants across 11 TLA+ specs (RunFlow, Rewards, HazardCycle, ParkFlood, Destructibles, YardLock, EarnedSave, DeferredEffects, BrindleReel, SoundArbiter, WeaponCadence) with TLC. Use when editing flow.gd, launch_take.gd, game.gd, profile.gd, safe_store.gd, run_store.gd, progress.gd, storm_seek.gd, natural.gd, hazard_hits.gd, event_director.gd, destructibles.gd, stage_locks.gd, overtime.gd, combat.gd, bolts.gd, boss.gd, boss_rules.gd, weapon_driver.gd, music_arbiter.gd, melody_lease.gd, deck_moves.gd, audio.gd, or ace_sequencer.gd, or when asked to formally verify; qualifying tests stay in scrapkeep-verify, and playing the game stays in scrapkeep-verify-game."
---

# Verify invariants with formal TLA+ models

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. Runs finite-state TLC checks across 11 TLA+ specs (`F=.agents/skills/scrapkeep-verify-formal`); real-time physics and rendering stay in Godot tests (`scrapkeep-verify`).

## 1. Drift check & TLC run

1. Run `git diff --stat <sync commit> -- <files>` using `<files>` and `<sync commit>` from the model's coverage page (`scripts/gate/model-receipts.mjs` parses the same fields, including uncommitted edits). (VFM-09)
2. On non-empty diff, check modified covered functions for new callers/transitions (VFM-05, VFM-06). Flip moved guard constants in `models/make-*-configs.sh` or update the model *before* running TLC.
3. Regenerate scripted configs: `for s in $F/models/make-*.sh; do bash "$s"; done` (`WeaponCadence.tla` uses static `models/weaponcadence-*.cfg`). (design choice)
4. Run all 11 gate receipts (needs Java + `tla2tools-1.7.4.jar`, `project-guide/handoff/DEVICES.md`): `node scripts/gate/model-receipts.mjs --jar "$TLA2TOOLS" --out <scratch-dir>` (or `--row <row-id>`). Fails on dirty source or missing mutant breaks (VFM-03, VFM-07).
5. Single config outside `sketches/`: `java -XX:+UseParallelGC -cp "$TLA2TOOLS" tlc2.TLC -workers 4 -metadir /tmp/tlc-out -config $F/models/<cfg>.cfg $F/models/<Spec>.tla` (run `rewards-reach` probes individually; `-continue` crashes TLC 1.7.4). Always run reachability probes (`reach-*` / `-reach*`) after model changes (VFM-08, VFM-10).

## 2. Counterexample replay

1. Translate `today-*` traces using the model's coverage table (VFM-02) and replay in place against Godot (VFM-13): `"$GODOT_BIN" --headless --path sketches/core-loop --script $F/replay/<script>.gd` (isolated `HOME`/`XDG_DATA_HOME`; run sync commit as control, VFM-09).
2. If real code blocks the step, model the guard constant (with a `broken-*` config) and add a lesson; if it reproduces, log in findings and update `make-*.sh` + sync commit after fixing (VFM-01, VFM-03, VFM-04, VFM-11, VFM-12, VFM-14).

## 3. Models index

| Model | Receipt row | Generator | Coverage & findings |
| --- | --- | --- | --- |
| `RunFlow.tla` | `run-always-ends` | `make-configs.sh` | [coverage.md](references/coverage.md), [findings.md](references/findings.md) |
| `Rewards.tla` | `rewards-banked-once` | `make-rewards-configs.sh` | [rewards-coverage.md](references/rewards-coverage.md), [rewards-findings.md](references/rewards-findings.md) |
| `HazardCycle.tla` | `hazards-hit-everyone` | `make-hazard-configs.sh` | [hazard-coverage.md](references/hazard-coverage.md) |
| `ParkFlood.tla` | `flood-never-held` | `make-flood-configs.sh` | [flood-coverage.md](references/flood-coverage.md), [flood-findings.md](references/flood-findings.md) |
| `Destructibles.tla` | `destructibles-safe` | `make-destructibles-configs.sh` | [destructibles-coverage.md](references/destructibles-coverage.md), [destructibles-findings.md](references/destructibles-findings.md) |
| `YardLock.tla` | `yard-lock-safe` | `make-yardlock-configs.sh` | [yardlock-coverage.md](references/yardlock-coverage.md), [yardlock-findings.md](references/yardlock-findings.md) |
| `EarnedSave.tla` | `earned-save-safe` | `make-earnedsave-configs.sh` | [earnedsave-coverage.md](references/earnedsave-coverage.md), [rewards-findings.md](references/rewards-findings.md) |
| `DeferredEffects.tla` | `deferred-effects-safe` | `make-deferred-configs.sh` | [deferred-coverage.md](references/deferred-coverage.md), [deferred-findings.md](references/deferred-findings.md) |
| `BrindleReel.tla` | `brindle-presses` | `make-brindlereel-configs.sh` | [brindlereel-coverage.md](references/brindlereel-coverage.md) |
| `SoundArbiter.tla` | `sound-arbiter-safe` | `make-sound-configs.sh` | [sound-coverage.md](references/sound-coverage.md), [sound-findings.md](references/sound-findings.md) |
| `WeaponCadence.tla` | `weapon-cadence-safe` | static `weaponcadence-*.cfg` | [weaponcadence-coverage.md](references/weaponcadence-coverage.md) |

## Lessons & host adapter

- [references/lessons.md](references/lessons.md) (`VFM-01` onward); re-sync models via `/pstack:maintain-formal-verification-skill`.
- Run TLC in the foreground (`run_command` / Bash).
