---
name: verify-warnings-last
description: Check that an attack which has called out keeps its warning sound until it lands, in every order of attacks up to a bound. Use after changing audio.gd, warning_queue.gd, mix_rows.gd, windup_rows.gd, the wind-up code in presentation.gd, a voice limit, or an attack whose warning must last through a flight or a leap, and when a hit "came without a sound".
---

# A warning lasts until its blow

**The promise:** once an attack has called out, its warning sounds until the attack lands or its recording is over, and the attack that lands first stands in front of the others.

**The harm when it breaks:** the player is hit by a blow whose warning went silent, and the death does not read as fair.

## Does your change touch it?

| File under `sketches/core-loop/` | What the check covers there |
| --- | --- |
| `src/presentation/audio.gd` | `attack_warning`, `end_attack_warning`, `_warn_threat`, `_say_warning`, `_play_last`, `advance_warnings`, `_order_warnings`, `_step_releases`, `_stop_held_voice`, `_play_spatial`, `pick_spatial_slot` |
| `src/presentation/warning_queue.gd` | all of it |
| `src/presentation/mix_rows.gd` | `WARNINGS`, `COUNTDOWNS`, `VOICE_LIMIT`, `VOICE_DEFAULT` |
| `src/presentation/presentation.gd`, `windup_rows.gd` | `_on_windup_phase`, `_show_windup`, `_end_windup`, for the Drop Hammer's slam only |
| `src/combat/miniboss.gd` | when the slam says that it strikes |

**Sync commit:** `21d1dda63dbd21c5382b726d2ce27f3862d3163d`. What changed since:

```
git log --oneline 21d1dda63dbd21c5382b726d2ce27f3862d3163d..HEAD -- sketches/core-loop/src/presentation/{audio,warning_queue,mix_rows,presentation,windup_rows}.gd sketches/core-loop/src/combat/miniboss.gd
```

Move the sync commit forward only after you have read those changes and the check still calls the game the way the game calls itself (`presentation.gd` `_show_windup` for a named warning, `audio.gd` `_warn_threat` for a mark). A green run alone is no reason.

## Run it

Set up as in the `verify` skill, step 1, so that the project is imported. Then, from the top of the repository:

```
XDG_DATA_HOME="$PWD/artifacts/local/warnings-last" "${GODOT_BIN:-godot}" --headless --path sketches/core-loop -s res://tests/warning_lasts_test.gd
```

It takes about a minute, most of it for making the sounds. Godot must be 4.7.2. Expect `warning_lasts_test: PASS (6 checks, 5 xfail)`.

## What it does

No verifier reads GDScript, so this plays the real audio director and not a model of it. `tests/warning_lasts_test.gd` writes down every order of a few calls, up to a length, and plays each on a clock of its own. After every 0.1 s it asks whether each attack still on its way is heard.

| Sweep (`SWEEPS`) | Calls | Longest order |
| --- | --- | --- |
| two sides of mortars | mortar right, mortar left, wait | 7 steps of 0.1 s |
| shells in the air | shell, wait | 9 steps of 0.2 s |
| a mixed fight | mortar, shell, instant mark, lane, five small sounds | 5 steps of 0.2 s |
| every player busy | mortar, shell, twenty small sounds | 5 steps of 0.2 s |

Assumed: the ball stands still, every attack is near, no attack is called off, and a recording lasts exactly as long as its file.

`VOICES` is how many warnings of one sound are promised a voice at once. It is written in the test on purpose: a lower limit in the game must turn the check red. Three is `VOICE_DEFAULT`; six is the floor in `_play_spatial` for the general sound of a mark. Only mortars and shells fill their number here: no order asks for six `threat_tick` or `threat_hum`, so for those two a limit of five stays green.

## Known faults, open

These are the five `XFAIL` lines. They are faults in the game, not in the check.

1. **A fourth mortar silences the first.** Left, right, left, right, 0.1 s apart: the fourth `lob_draw` finds three sounding, and `_play_spatial` stops the oldest, which is the one that lands first. It had 0.9 s to go. The same happens to the first of seven shells (`leave_spot`, limit 6) with 0.6 s to go. Four of the lines are this fault. Nobody has yet seen four mortars draw at once in a played fight.
2. **The Drop Hammer leaps in silence.** Its warning is 1.4 s long, as long as the crouch and the leap together. `miniboss.gd` says "strike" at take-off, `_end_windup` stops the sound there, and the blow lands about 0.85 s later.

`XPASS` means a fault is gone: turn that `known_failure` into a `check`, take it out of this list, and change the expected line above.

An `XFAIL` shows only its first fault. If you changed the voice limits, compare the order and the times in the line with the ones above: a new fault can hide behind a known one. That also holds for the Drop Hammer: compare when it goes quiet (0.56 s) and when it lands (1.41 s), to a few hundredths. An `XPASS` does not turn the run red, so read the last line.

## When it is red

The line gives the shortest order that fails, in the order of the calls, then which warning went quiet, when, and how long before its blow. Decide which of the two it is:

- **A real fault:** the same calls in the game would do the same. Follow the order through `_say_warning` and `_play_spatial` and name the line that stops or moves the voice. Report it in the words of the order. Do not raise a bound, shorten a sweep or move the order to `known_failure` to get a pass.
- **A fault of the check:** the test calls something the game never calls, or ends a recording at the wrong time (`_heard` sets `ends`, `_pass` stops it). Show the line in the game that differs, then correct the test.

"has no voice" means the call never sounded at all: look at `_admit` and `MIN_GAP_MS`.

## When the change is meant

- A new kind of warning: add it to `_call`, to one sweep, and to `VOICES`.
- Another number of voices: change `VOICES` and say in the pull request what the player loses or gains.
- Another rule for who stands in front: change `_fault`, and the promise at the top of this page.

Then break the code on purpose and see it go red. These were all caught at the sync commit:

| Break | Caught by |
| --- | --- |
| `warning_queue.gd` `leave`: always `return voice` | two mortars that share a voice: the second goes quiet |
| `warning_queue.gd` `order`: sort by `>` instead of `<` | the first to land stands behind |
| `audio.gd` `_play_spatial`: `>= maxi(1, limit - 1)` | the third mortar silences the first |
| `audio.gd` `pick_spatial_slot`: `allow_blind_steal := true` | a crowd of small sounds takes a mortar's player |

`-- --plant-two-voices` after the command shows a red run without touching the game.

Put the line back, run again, and see the expected result.

## Not covered

- Whether a warning can be **heard** under the music or under another sound. That is level: `mix_rows_test`, `warning_under_blow_test`, `machine_warning_under_blow_test`, and ears.
- How loud a warning is. "Sounds" means that its player runs. The fourth shell in the air and those after it wait at -60 dB until their turn (`COUNTDOWNS`), which is meant, and counts as kept here. Only the first to land is asked not to be silent, and not when another lands within 0.3 s of it.
- A recording that is far shorter than its attack. The Line Cutter calls for 0.5 s and its disc lands after 2 s; this check counts that as kept.
- Warnings that do not come from a place (`play` without a position), such as those of the bosses.
- Called-off attacks (`warning_queue_test`), a moving ball, attacks far away, orders longer than the bounds.
- Who owns the music. That is the model `sketches/core-loop/formal/models/SoundArbiter.tla`.
