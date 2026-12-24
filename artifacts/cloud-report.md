**Import not clean** (second pass crashed, first complete). `horde_stepper` missing.

**Repaired, on `claude/hunt-bosses-2`**
1. Brindle's charge presses a shielded ball through the bowl floor (`boss.gd:1824`). `brindle_shield_charge_test`: `59.0 m out -> FAIL`, now `PASS (45 checks)`. 21bc86cab
2. After any boss win, a ball over the edge falls forever (`flow.gd`, VICTORY). `boss_win_fall_test`: `494.0 m under the net -> FAIL`, now `PASS (36 checks)`. d87a205fe
3. Dying to Brindle's slag, flood or crate raises a script error (`boss.gd:397`). `brindle_death_test`: `Nonexistent function 'step_lamps' in base 'Nil' -> FAIL`, now `PASS (61 checks)`. e4ba257fc

Lint, load check and node-arch pass.

**Open, your decision**
- A ball held still 3 m above the Mind's floor at the rim was not hit in 20 s (phases 3 and 4). It lays marks, but they pass underneath. In random play a ball on its hook went 43 s without a mark. Hanging there does no damage, so the fight can still be won. A repair changes reach or feel.

**Already red, same on trunk**
- `spine_run_test`: `[timeout] run stalled in flow state gates, phase approach -> FAIL`
- `bot_stub_boss_test`: `[victory through driver contacts] state victory, 0 contacts … -> FAIL`
- `stub_boss_phase_test`: `[world 2 posture published] 0 posture_changed -> FAIL`
- `spine_worlds_test`: `[timeout] scenario 2 stalled in boss at stage 2 -> FAIL`

Red, not compared with trunk: `boss_solid_motion_test` 6 of 37, `[waking built solid parts] -> FAIL`.

**Clean**
Death and retry, phase changes mid-attack and random play on all three bosses: no other stall or error.

**Not proven**
Only skimmed: `requisition.gd`, `mind_dress.gd`, `codex_entries.gd`, end of `weak_part.gd`. No second full pass.

**Needs a screen**
Brindle's hull passing over a shielded ball; the ball being set back during the win scene.
