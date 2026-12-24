# Cloud test run: the Pit's lifting plates

Test run only: no game code and no test changed. Commit under test: `635459599399c998618bea6abc3cf839d6cb58b5`.

**Done: all 7 lines, 21 commands. 12 as expected, 9 not as expected (seam0, seam1, set0, set1, ramps, seam0f, seam1f, set0f, set1f).**

Set-up facts:
- `node scripts/import-stamp.mjs import` exited 1 twice: "the second import was not clean (exit SIGABRT); no stamp written". The same engine pass run directly exited 134 (Aborted) after the editor layout loaded. All 4,964 imported output files that the `.import` files name exist, so the tests were run on that import.
- The native `horde_stepper` library does not load here (needs GLIBC 2.43); no music files.
- Each command ran with `timeout 1500` and its own `XDG_DATA_HOME` under `artifacts/local`.
- The 120 Hz seam commands of line 6 are each split in two (`set_in down` and `up_slow up_fast`), because whole ones would not finish within 25 minutes. Same balls and checks.
- The old rig of line 2 was swapped in for that line only and put back; this file is the branch's only change. `sketch:lint` and `check:node-arch` passed before the first commit; `sketch:load` was not run.
- Not covered here: anything that needs a screen or sound, and `seam` or `set_in` cases at 90 Hz.

| line | name | arguments | must be | exit | minutes | result |
|---|---|---|---|---|---|---|
| 1 | seam0 | `60 skip0 seam set_in down up_slow up_fast` | green | 1 | 24.6 | not as expected |
| 1 | seam1 | `60 skip1 seam set_in down up_slow up_fast` | green | 1 | 24.4 | not as expected |
| 2 | seamold0 | `60 skip0 seam set_in   (old rig from 514432ea)` | red | 1 | 6.2 | as expected |
| 2 | seamold1 | `60 skip1 seam set_in   (old rig from 514432ea)` | red | 1 | 5.5 | as expected |
| 3 | in0 | `60 skip0 up_slow up_fast roll_in` | green | 0 | 6.2 | as expected |
| 3 | in1 | `60 skip1 up_slow up_fast roll_in` | green | 0 | 6.1 | as expected |
| 4 | set0 | `60 skip0 set_in` | green | 1 | 6.6 | not as expected |
| 4 | set1 | `60 skip1 set_in` | green | 1 | 7.3 | not as expected |
| 5 | ramps | `ramp` | green | 1 | 4.6 | not as expected |
| 6 | in0f | `120 skip0 up_slow up_fast roll_in` | green | 0 | 9.2 | as expected |
| 6 | in1f | `120 skip1 up_slow up_fast roll_in` | green | 0 | 9.1 | as expected |
| 6 | seam0f | `120 skip0 seam set_in down` | green | 1 | 9.8 | not as expected |
| 6 | seam0f_up | `120 skip0 seam up_slow up_fast` | green | 0 | 18.6 | as expected |
| 6 | seam1f | `120 skip1 seam set_in down` | green | 1 | 9.7 | not as expected |
| 6 | seam1f_up | `120 skip1 seam up_slow up_fast` | green | 0 | 18.5 | as expected |
| 6 | set0f | `120 skip0 set_in` | green | 1 | 9.4 | not as expected |
| 6 | set1f | `120 skip1 set_in` | green | 1 | 9.4 | not as expected |
| 7 | keys0 | `60 skip0 down up_slow up_fast keys` | green | 0 | 13.4 | as expected |
| 7 | keys1 | `60 skip1 down up_slow up_fast keys` | green | 0 | 15.2 | as expected |
| 7 | keys0f | `120 skip0 down up_slow up_fast keys` | green | 0 | 21.3 | as expected |
| 7 | keys1f | `120 skip1 down up_slow up_fast keys` | green | 0 | 21.0 | as expected |

## Line 1: seam0 (`60 skip0 seam set_in down up_slow up_fast`), exit 1: not as expected

```
[the Pit stands its hoist]  -> PASS
[skip 0 down, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 down, lies at the crest, at 60 Hz: 187 balls, -0.83 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.9 m/s at most
[skip 0 up fast, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 up fast, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 0 up fast, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 0 up fast, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 up fast, lies at the crest, at 60 Hz: 187 balls, -0.88 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 8.1 m/s at most
[skip 0 up slow, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 up slow, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 0 up slow, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 0 up slow, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 up slow, lies at the crest, at 60 Hz: 187 balls, -0.89 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 5.3 m/s at most
[skip 0 set in, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 set in, lies at the crest, at 60 Hz: in the open again] 73 of 187: 41 out -6 beside, key none; 41 out -4 beside, key none; 41 out +4 beside, key none; 41 out +6 beside, key none; 42 out -6 beside, key none; 42 out -4 beside, key none -> FAIL
[skip 0 set in, lies at the crest, at 60 Hz: never pinched] 77 of 187: 41 out -6 beside, key none: 3.5 s; 41 out -4 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +6 beside, key none: 3.5 s; 42 out -6 beside, key none: 3.5 s; 42 out -4 beside, key none: 3.5 s -> FAIL
[skip 0 set in, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 set in, lies at the crest, at 60 Hz: 187 balls, -0.83 m under the ground at deepest (its middle), in the open after 2.2 s at most, given 9.5 m/s at most
pit_under_test: FAIL (2 of 17 checks)
```

40 lines before the first failing check:

```
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=34518 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
[silent] trace_seen screen
[skip 0 down, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 down, lies at the crest, at 60 Hz: 187 balls, -0.83 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.9 m/s at most
[skip 0 up fast, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 up fast, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 0 up fast, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 0 up fast, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 up fast, lies at the crest, at 60 Hz: 187 balls, -0.88 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 8.1 m/s at most
[skip 0 up slow, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 up slow, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 0 up slow, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 0 up slow, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 up slow, lies at the crest, at 60 Hz: 187 balls, -0.89 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 5.3 m/s at most
[silent] pair_setup opening
[silent] pair_setup opening
[silent] pair_setup opening
[silent] pair_setup opening
[skip 0 set in, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
```

## Line 1: seam1 (`60 skip1 seam set_in down up_slow up_fast`), exit 1: not as expected

```
[the Pit stands its hoist]  -> PASS
[skip 1 down, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 down, lies at the crest, at 60 Hz: 187 balls, -0.83 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.9 m/s at most
[skip 1 up fast, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 up fast, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 1 up fast, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 1 up fast, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 up fast, lies at the crest, at 60 Hz: 187 balls, -0.88 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 8.1 m/s at most
[skip 1 up slow, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 up slow, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 1 up slow, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 1 up slow, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 up slow, lies at the crest, at 60 Hz: 187 balls, -0.89 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 5.3 m/s at most
[skip 1 set in, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 set in, lies at the crest, at 60 Hz: in the open again] 75 of 187: 41 out -6 beside, key none; 41 out -4 beside, key none; 41 out +4 beside, key none; 41 out +8 beside, key none; 42 out -6 beside, key none; 42 out -4 beside, key none -> FAIL
[skip 1 set in, lies at the crest, at 60 Hz: never pinched] 81 of 187: 41 out -10 beside, key none: 1.1 s; 41 out -6 beside, key none: 3.5 s; 41 out -4 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +8 beside, key none: 3.5 s; 42 out -10 beside, key none: 1.3 s -> FAIL
[skip 1 set in, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 set in, lies at the crest, at 60 Hz: 187 balls, -0.68 m under the ground at deepest (its middle), in the open after 1.7 s at most, given 9.5 m/s at most
pit_under_test: FAIL (2 of 17 checks)
```

40 lines before the first failing check:

```
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=34075 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
[skip 1 down, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 down, lies at the crest, at 60 Hz: 187 balls, -0.83 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.9 m/s at most
[skip 1 up fast, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 up fast, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 1 up fast, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 1 up fast, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 up fast, lies at the crest, at 60 Hz: 187 balls, -0.88 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 8.1 m/s at most
[skip 1 up slow, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 up slow, lies at the crest, at 60 Hz: in the open again] 0 of 187:  -> PASS
[skip 1 up slow, lies at the crest, at 60 Hz: never pinched] 0 of 187:  -> PASS
[skip 1 up slow, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 up slow, lies at the crest, at 60 Hz: 187 balls, -0.89 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 5.3 m/s at most
[silent] pair_setup opening
[silent] flight_long screen
[silent] pair_setup opening
[silent] flight_long screen
[silent] pair_setup opening
[skip 1 set in, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
```

## Line 2: seamold0 (`60 skip0 seam set_in   (old rig from 514432ea)`), exit 1: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 0 set in, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 set in, lies at the crest, at 60 Hz: in the open again] 98 of 187: 40 out -12 beside, key none; 40 out -10 beside, key none; 40 out -8 beside, key none; 40 out -6 beside, key none; 40 out -4 beside, key none; 40 out -2 beside, key none -> FAIL
[skip 0 set in, lies at the crest, at 60 Hz: never pinched] 107 of 187: 38 out -8 beside, key none: 1.1 s; 38 out +8 beside, key none: 1.0 s; 39 out -8 beside, key none: 1.1 s; 39 out +8 beside, key none: 1.0 s; 40 out -12 beside, key none: 3.5 s; 40 out -10 beside, key none: 3.5 s -> FAIL
[skip 0 set in, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 set in, lies at the crest, at 60 Hz: 187 balls, -0.71 m under the ground at deepest (its middle), in the open after 1.6 s at most, given 8.9 m/s at most
pit_under_test: FAIL (2 of 5 checks)
```

40 lines before the first failing check:

```
ERROR: Can't open dynamic library: sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
   at: open_dynamic_library (drivers/unix/os_unix.cpp:1066)
ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: open_library (core/extension/gdextension.cpp:811)
ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: load_extensions (core/extension/gdextension_manager.cpp:333)
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

WARNING: instance_reset_physics_interpolation() is deprecated.
     at: _instance_reset_physics_interpolation_bind_compat_104269 (servers/rendering/rendering_server.compat.inc:62)
     GDScript backtrace (most recent call first):
         [0] make_render (res://src/world/park/park_terrain.gd:407)
         [1] build (res://src/world/terrain.gd:252)
         [2] setup (res://src/world/world.gd:213)
         [3] _module (res://src/game.gd:1659)
         [4] _prepare_world (res://src/game.gd:1113)
         [5] prepare (res://src/game.gd:545)
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=33676 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
[silent] trace_seen air
[skip 0 set in, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
```

## Line 2: seamold1 (`60 skip1 seam set_in   (old rig from 514432ea)`), exit 1: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 1 set in, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 set in, lies at the crest, at 60 Hz: in the open again] 92 of 187: 40 out -8 beside, key none; 40 out -6 beside, key none; 40 out +4 beside, key none; 40 out +6 beside, key none; 40 out +8 beside, key none; 41 out -12 beside, key none -> FAIL
[skip 1 set in, lies at the crest, at 60 Hz: never pinched] 101 of 187: 38 out -8 beside, key none: 1.0 s; 38 out +8 beside, key none: 1.0 s; 39 out -8 beside, key none: 1.0 s; 39 out +8 beside, key none: 1.0 s; 40 out -8 beside, key none: 3.5 s; 40 out -6 beside, key none: 3.5 s -> FAIL
[skip 1 set in, lies at the crest, at 60 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 set in, lies at the crest, at 60 Hz: 187 balls, -0.88 m under the ground at deepest (its middle), in the open after 1.6 s at most, given 8.1 m/s at most
pit_under_test: FAIL (2 of 5 checks)
```

40 lines before the first failing check:

```
ERROR: Can't open dynamic library: sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
   at: open_dynamic_library (drivers/unix/os_unix.cpp:1066)
ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: open_library (core/extension/gdextension.cpp:811)
ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: load_extensions (core/extension/gdextension_manager.cpp:333)
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

WARNING: instance_reset_physics_interpolation() is deprecated.
     at: _instance_reset_physics_interpolation_bind_compat_104269 (servers/rendering/rendering_server.compat.inc:62)
     GDScript backtrace (most recent call first):
         [0] make_render (res://src/world/park/park_terrain.gd:407)
         [1] build (res://src/world/terrain.gd:252)
         [2] setup (res://src/world/world.gd:213)
         [3] _module (res://src/game.gd:1659)
         [4] _prepare_world (res://src/game.gd:1113)
         [5] prepare (res://src/game.gd:545)
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=34794 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
[skip 1 set in, lies at the crest, at 60 Hz: never pushed into the ground] 0 of 187:  -> PASS
```

## Line 3: in0 (`60 skip0 up_slow up_fast roll_in`), exit 0: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 0 up fast, rolled in, at 60 Hz: never pushed into the ground] 0 of 72:  -> PASS
[skip 0 up fast, rolled in, at 60 Hz: in the open again] 0 of 72:  -> PASS
[skip 0 up fast, rolled in, at 60 Hz: never pinched] 0 of 72:  -> PASS
[skip 0 up fast, rolled in, at 60 Hz: not hit by it] 0 of 72:  -> PASS
UNDER skip 0 up fast, rolled in, at 60 Hz: 72 balls, -0.90 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 0 up slow, rolled in, at 60 Hz: never pushed into the ground] 0 of 72:  -> PASS
[skip 0 up slow, rolled in, at 60 Hz: in the open again] 0 of 72:  -> PASS
[skip 0 up slow, rolled in, at 60 Hz: never pinched] 0 of 72:  -> PASS
[skip 0 up slow, rolled in, at 60 Hz: not hit by it] 0 of 72:  -> PASS
UNDER skip 0 up slow, rolled in, at 60 Hz: 72 balls, -0.87 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
pit_under_test: PASS (9 checks)
```

## Line 3: in1 (`60 skip1 up_slow up_fast roll_in`), exit 0: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 1 up fast, rolled in, at 60 Hz: never pushed into the ground] 0 of 72:  -> PASS
[skip 1 up fast, rolled in, at 60 Hz: in the open again] 0 of 72:  -> PASS
[skip 1 up fast, rolled in, at 60 Hz: never pinched] 0 of 72:  -> PASS
[skip 1 up fast, rolled in, at 60 Hz: not hit by it] 0 of 72:  -> PASS
UNDER skip 1 up fast, rolled in, at 60 Hz: 72 balls, -0.90 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 1 up slow, rolled in, at 60 Hz: never pushed into the ground] 0 of 72:  -> PASS
[skip 1 up slow, rolled in, at 60 Hz: in the open again] 0 of 72:  -> PASS
[skip 1 up slow, rolled in, at 60 Hz: never pinched] 0 of 72:  -> PASS
[skip 1 up slow, rolled in, at 60 Hz: not hit by it] 0 of 72:  -> PASS
UNDER skip 1 up slow, rolled in, at 60 Hz: 72 balls, -0.84 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
pit_under_test: PASS (9 checks)
```

## Line 4: set0 (`60 skip0 set_in`), exit 1: not as expected

```
[the Pit stands its hoist]  -> PASS
[skip 0 set in, lies, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 set in, lies, at 60 Hz: in the open again] 4 of 153: 41 out -6 beside, key none; 41 out -4 beside, key none; 41 out +4 beside, key none; 41 out +6 beside, key none -> FAIL
[skip 0 set in, lies, at 60 Hz: never pinched] 4 of 153: 41 out -6 beside, key none: 3.5 s; 41 out -4 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +6 beside, key none: 3.5 s -> FAIL
[skip 0 set in, lies, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 set in, lies, at 60 Hz: 153 balls, -0.84 m under the ground at deepest (its middle), in the open after 0.8 s at most, given 7.7 m/s at most
[skip 0 set in, keys, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 set in, keys, at 60 Hz: in the open again] 4 of 153: 41 out -6 beside, key right; 41 out -4 beside, key jump; 41 out +4 beside, key left; 41 out +6 beside, key right -> FAIL
[skip 0 set in, keys, at 60 Hz: never pinched] 4 of 153: 41 out -6 beside, key right: 3.5 s; 41 out -4 beside, key jump: 3.5 s; 41 out +4 beside, key left: 3.5 s; 41 out +6 beside, key right: 3.5 s -> FAIL
[skip 0 set in, keys, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 set in, keys, at 60 Hz: 153 balls, -0.83 m under the ground at deepest (its middle), in the open after 0.8 s at most, given 0.0 m/s at most
[skip 0 set in, rolls, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 set in, rolls, at 60 Hz: in the open again] 6 of 153: 41 out -6 beside, key none; 41 out -4 beside, key none; 41 out -2 beside, key none; 41 out +2 beside, key none; 41 out +4 beside, key none; 41 out +6 beside, key none -> FAIL
[skip 0 set in, rolls, at 60 Hz: never pinched] 6 of 153: 41 out -6 beside, key none: 3.5 s; 41 out -4 beside, key none: 3.5 s; 41 out -2 beside, key none: 3.5 s; 41 out +2 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +6 beside, key none: 3.5 s -> FAIL
[skip 0 set in, rolls, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 set in, rolls, at 60 Hz: 153 balls, -0.79 m under the ground at deepest (its middle), in the open after 0.8 s at most, given 2.7 m/s at most
pit_under_test: FAIL (6 of 13 checks)
```

40 lines before the first failing check:

```
ERROR: Can't open dynamic library: sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
   at: open_dynamic_library (drivers/unix/os_unix.cpp:1066)
ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: open_library (core/extension/gdextension.cpp:811)
ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: load_extensions (core/extension/gdextension_manager.cpp:333)
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

WARNING: instance_reset_physics_interpolation() is deprecated.
     at: _instance_reset_physics_interpolation_bind_compat_104269 (servers/rendering/rendering_server.compat.inc:62)
     GDScript backtrace (most recent call first):
         [0] make_render (res://src/world/park/park_terrain.gd:407)
         [1] build (res://src/world/terrain.gd:252)
         [2] setup (res://src/world/world.gd:213)
         [3] _module (res://src/game.gd:1659)
         [4] _prepare_world (res://src/game.gd:1113)
         [5] prepare (res://src/game.gd:545)
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=27780 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
[silent] trace_seen screen
[silent] pair_setup opening
[skip 0 set in, lies, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
```

## Line 4: set1 (`60 skip1 set_in`), exit 1: not as expected

```
[the Pit stands its hoist]  -> PASS
[skip 1 set in, lies, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 set in, lies, at 60 Hz: in the open again] 4 of 153: 41 out -4 beside, key none; 41 out +2 beside, key none; 41 out +4 beside, key none; 41 out +6 beside, key none -> FAIL
[skip 1 set in, lies, at 60 Hz: never pinched] 4 of 153: 41 out -4 beside, key none: 3.5 s; 41 out +2 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +6 beside, key none: 3.5 s -> FAIL
[skip 1 set in, lies, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 set in, lies, at 60 Hz: 153 balls, -0.76 m under the ground at deepest (its middle), in the open after 0.8 s at most, given 8.1 m/s at most
[skip 1 set in, keys, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 set in, keys, at 60 Hz: in the open again] 4 of 153: 41 out -4 beside, key jump; 41 out +2 beside, key back; 41 out +4 beside, key left; 41 out +6 beside, key right -> FAIL
[skip 1 set in, keys, at 60 Hz: never pinched] 5 of 153: 41 out -4 beside, key jump: 3.5 s; 41 out +2 beside, key back: 3.5 s; 41 out +4 beside, key left: 3.5 s; 41 out +6 beside, key right: 3.5 s; 41 out +8 beside, key jump: 1.1 s -> FAIL
[skip 1 set in, keys, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 set in, keys, at 60 Hz: 153 balls, -0.76 m under the ground at deepest (its middle), in the open after 1.0 s at most, given 0.0 m/s at most
[skip 1 set in, rolls, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 set in, rolls, at 60 Hz: in the open again] 5 of 153: 41 out -4 beside, key none; 41 out -2 beside, key none; 41 out +2 beside, key none; 41 out +4 beside, key none; 41 out +6 beside, key none -> FAIL
[skip 1 set in, rolls, at 60 Hz: never pinched] 5 of 153: 41 out -4 beside, key none: 3.5 s; 41 out -2 beside, key none: 3.5 s; 41 out +2 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +6 beside, key none: 3.5 s -> FAIL
[skip 1 set in, rolls, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 set in, rolls, at 60 Hz: 153 balls, -0.80 m under the ground at deepest (its middle), in the open after 0.8 s at most, given 2.6 m/s at most
pit_under_test: FAIL (6 of 13 checks)
```

40 lines before the first failing check:

```
ERROR: Can't open dynamic library: sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
   at: open_dynamic_library (drivers/unix/os_unix.cpp:1066)
ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: open_library (core/extension/gdextension.cpp:811)
ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: load_extensions (core/extension/gdextension_manager.cpp:333)
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

WARNING: instance_reset_physics_interpolation() is deprecated.
     at: _instance_reset_physics_interpolation_bind_compat_104269 (servers/rendering/rendering_server.compat.inc:62)
     GDScript backtrace (most recent call first):
         [0] make_render (res://src/world/park/park_terrain.gd:407)
         [1] build (res://src/world/terrain.gd:252)
         [2] setup (res://src/world/world.gd:213)
         [3] _module (res://src/game.gd:1659)
         [4] _prepare_world (res://src/game.gd:1113)
         [5] prepare (res://src/game.gd:545)
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=28381 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
[skip 1 set in, lies, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
```

## Line 5: ramps (`ramp`), exit 1: not as expected

```
[the Pit stands its hoist]  -> PASS
RAMP 0 ball set at (-15.77, -98.95, 211.98), key none: out, last at (-34.5, -99.0, 209.6)
RAMP 0 ball set at (-15.77, -98.95, 211.98), key ahead: out, last at (-28.3, -99.0, 175.1)
RAMP 0 ball set at (-15.77, -98.95, 211.98), key back: out, last at (-28.1, -100.2, 247.0)
RAMP 0 ball set at (15.77, -98.95, 211.98), key none: out, last at (34.5, -99.0, 209.6)
RAMP 0 ball set at (15.77, -98.95, 211.98), key ahead: out, last at (28.2, -99.0, 175.1)
RAMP 0 ball set at (15.77, -98.95, 211.98), key back: out, last at (24.5, -99.7, 245.8)
RAMP 0 ball set at (0.00, -98.95, 212.00), key none: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key ahead: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key back: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key none: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key ahead: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key back: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key none: KEPT, last at (-9.0, -99.0, 205.2)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key ahead: KEPT, last at (-9.0, -99.0, 205.5)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key back: KEPT, last at (-9.0, -99.0, 205.2)
RAMP 0 ball set at (9.00, -98.95, 203.00), key none: KEPT, last at (9.0, -99.0, 205.2)
RAMP 0 ball set at (9.00, -98.95, 203.00), key ahead: KEPT, last at (9.0, -99.1, 205.4)
RAMP 0 ball set at (9.00, -98.95, 203.00), key back: KEPT, last at (9.0, -99.0, 205.2)
[ramp 0 lets out a ball that was set into it, at 60 Hz] 12 of 18: 43.0 out -0.0 beside, key none; 43.0 out -0.0 beside, key ahead; 43.0 out -0.0 beside, key back; 43.0 out +0.0 beside, key none; 43.0 out +0.0 beside, key ahead; 43.0 out +0.0 beside, key back -> FAIL
RAMP 1 ball set at (43.02, -98.95, 239.23), key none: out, last at (45.4, -99.0, 220.5)
RAMP 1 ball set at (43.02, -98.95, 239.23), key ahead: out, last at (79.9, -99.0, 226.9)
RAMP 1 ball set at (43.02, -98.95, 239.23), key back: out, last at (9.2, -99.4, 229.9)
RAMP 1 ball set at (43.02, -98.95, 270.77), key none: out, last at (45.3, -99.0, 289.5)
RAMP 1 ball set at (43.02, -98.95, 270.77), key ahead: out, last at (79.9, -99.0, 283.1)
RAMP 1 ball set at (43.02, -98.95, 270.77), key back: out, last at (8.3, -100.1, 283.3)
RAMP 1 ball set at (43.00, -98.95, 255.00), key none: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key ahead: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key back: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key none: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key ahead: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key back: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (52.00, -98.95, 246.00), key none: KEPT, last at (49.8, -99.0, 246.0)
RAMP 1 ball set at (52.00, -98.95, 246.00), key ahead: KEPT, last at (49.4, -99.1, 246.0)
RAMP 1 ball set at (52.00, -98.95, 246.00), key back: KEPT, last at (49.8, -99.0, 246.0)
RAMP 1 ball set at (52.00, -98.95, 264.00), key none: KEPT, last at (49.8, -99.0, 264.0)
RAMP 1 ball set at (52.00, -98.95, 264.00), key ahead: KEPT, last at (49.6, -99.1, 264.0)
RAMP 1 ball set at (52.00, -98.95, 264.00), key back: KEPT, last at (49.8, -99.0, 264.0)
[ramp 1 lets out a ball that was set into it, at 60 Hz] 12 of 18: 43.0 out -0.0 beside, key none; 43.0 out -0.0 beside, key ahead; 43.0 out -0.0 beside, key back; 43.0 out +0.0 beside, key none; 43.0 out +0.0 beside, key ahead; 43.0 out +0.0 beside, key back -> FAIL
RAMP 0 ball set at (-15.77, -98.95, 211.98), key none: out, last at (-34.7, -99.0, 209.5)
RAMP 0 ball set at (-15.77, -98.95, 211.98), key ahead: out, last at (-29.0, -99.0, 175.5)
RAMP 0 ball set at (-15.77, -98.95, 211.98), key back: out, last at (-28.9, -100.0, 246.6)
RAMP 0 ball set at (15.77, -98.95, 211.98), key none: out, last at (34.6, -99.0, 209.6)
RAMP 0 ball set at (15.77, -98.95, 211.98), key ahead: out, last at (29.0, -99.0, 175.5)
RAMP 0 ball set at (15.77, -98.95, 211.98), key back: out, last at (24.7, -99.6, 245.7)
RAMP 0 ball set at (0.00, -98.95, 212.00), key none: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key ahead: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key back: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key none: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key ahead: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key back: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key none: KEPT, last at (-9.0, -99.0, 205.2)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key ahead: KEPT, last at (-9.0, -99.0, 205.4)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key back: KEPT, last at (-9.0, -99.0, 205.2)
RAMP 0 ball set at (9.00, -98.95, 203.00), key none: KEPT, last at (9.0, -99.0, 205.2)
RAMP 0 ball set at (9.00, -98.95, 203.00), key ahead: KEPT, last at (9.0, -99.1, 205.3)
RAMP 0 ball set at (9.00, -98.95, 203.00), key back: KEPT, last at (9.0, -99.0, 205.2)
[ramp 0 lets out a ball that was set into it, at 90 Hz] 12 of 18: 43.0 out -0.0 beside, key none; 43.0 out -0.0 beside, key ahead; 43.0 out -0.0 beside, key back; 43.0 out +0.0 beside, key none; 43.0 out +0.0 beside, key ahead; 43.0 out +0.0 beside, key back -> FAIL
RAMP 1 ball set at (43.02, -98.95, 239.23), key none: out, last at (45.4, -99.0, 220.4)
RAMP 1 ball set at (43.02, -98.95, 239.23), key ahead: out, last at (79.5, -99.0, 226.0)
RAMP 1 ball set at (43.02, -98.95, 239.23), key back: out, last at (9.400001, -99.0, 229.3)
RAMP 1 ball set at (43.02, -98.95, 270.77), key none: out, last at (45.4, -99.0, 289.6)
RAMP 1 ball set at (43.02, -98.95, 270.77), key ahead: out, last at (79.5, -99.0, 284.0)
RAMP 1 ball set at (43.02, -98.95, 270.77), key back: out, last at (8.400001, -100.0, 283.8)
RAMP 1 ball set at (43.00, -98.95, 255.00), key none: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key ahead: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key back: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key none: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key ahead: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key back: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (52.00, -98.95, 246.00), key none: KEPT, last at (49.8, -99.0, 246.0)
RAMP 1 ball set at (52.00, -98.95, 246.00), key ahead: KEPT, last at (49.5, -99.1, 246.0)
RAMP 1 ball set at (52.00, -98.95, 246.00), key back: KEPT, last at (49.8, -99.0, 246.0)
RAMP 1 ball set at (52.00, -98.95, 264.00), key none: KEPT, last at (49.8, -99.0, 264.0)
RAMP 1 ball set at (52.00, -98.95, 264.00), key ahead: KEPT, last at (49.7, -99.1, 264.0)
RAMP 1 ball set at (52.00, -98.95, 264.00), key back: KEPT, last at (49.8, -99.0, 264.0)
[ramp 1 lets out a ball that was set into it, at 90 Hz] 12 of 18: 43.0 out -0.0 beside, key none; 43.0 out -0.0 beside, key ahead; 43.0 out -0.0 beside, key back; 43.0 out +0.0 beside, key none; 43.0 out +0.0 beside, key ahead; 43.0 out +0.0 beside, key back -> FAIL
RAMP 0 ball set at (-15.77, -98.95, 211.98), key none: out, last at (-34.9, -99.0, 209.5)
RAMP 0 ball set at (-15.77, -98.95, 211.98), key ahead: out, last at (-29.4, -99.0, 175.6)
RAMP 0 ball set at (-15.77, -98.95, 211.98), key back: out, last at (-29.3, -99.9, 246.5)
RAMP 0 ball set at (15.77, -98.95, 211.98), key none: out, last at (34.9, -99.0, 209.6)
RAMP 0 ball set at (15.77, -98.95, 211.98), key ahead: out, last at (29.4, -99.0, 175.7)
RAMP 0 ball set at (15.77, -98.95, 211.98), key back: out, last at (25.2, -99.4, 245.5)
RAMP 0 ball set at (0.00, -98.95, 212.00), key none: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key ahead: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key back: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key none: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key ahead: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key back: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key none: KEPT, last at (-9.0, -99.0, 205.2)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key ahead: KEPT, last at (-9.0, -99.0, 205.3)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key back: KEPT, last at (-9.0, -99.0, 205.2)
RAMP 0 ball set at (9.00, -98.95, 203.00), key none: KEPT, last at (9.0, -99.0, 205.2)
RAMP 0 ball set at (9.00, -98.95, 203.00), key ahead: KEPT, last at (9.0, -99.1, 205.3)
RAMP 0 ball set at (9.00, -98.95, 203.00), key back: KEPT, last at (9.0, -99.0, 205.2)
[ramp 0 lets out a ball that was set into it, at 120 Hz] 12 of 18: 43.0 out -0.0 beside, key none; 43.0 out -0.0 beside, key ahead; 43.0 out -0.0 beside, key back; 43.0 out +0.0 beside, key none; 43.0 out +0.0 beside, key ahead; 43.0 out +0.0 beside, key back -> FAIL
RAMP 1 ball set at (43.02, -98.95, 239.23), key none: out, last at (45.4, -99.0, 220.1)
RAMP 1 ball set at (43.02, -98.95, 239.23), key ahead: out, last at (79.4, -99.0, 225.6)
RAMP 1 ball set at (43.02, -98.95, 239.23), key back: out, last at (9.400001, -99.0, 229.3)
RAMP 1 ball set at (43.02, -98.95, 270.77), key none: out, last at (45.4, -99.0, 289.9)
RAMP 1 ball set at (43.02, -98.95, 270.77), key ahead: out, last at (79.3, -99.0, 284.4)
RAMP 1 ball set at (43.02, -98.95, 270.77), key back: out, last at (8.6, -99.9, 284.3)
RAMP 1 ball set at (43.00, -98.95, 255.00), key none: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key ahead: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key back: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key none: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key ahead: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (43.00, -98.95, 255.00), key back: KEPT, last at (43.0, -99.0, 255.0)
RAMP 1 ball set at (52.00, -98.95, 246.00), key none: KEPT, last at (49.8, -99.0, 246.0)
RAMP 1 ball set at (52.00, -98.95, 246.00), key ahead: KEPT, last at (49.6, -99.0, 246.0)
RAMP 1 ball set at (52.00, -98.95, 246.00), key back: KEPT, last at (49.8, -99.0, 246.0)
RAMP 1 ball set at (52.00, -98.95, 264.00), key none: KEPT, last at (49.8, -99.0, 264.0)
RAMP 1 ball set at (52.00, -98.95, 264.00), key ahead: KEPT, last at (49.7, -99.1, 264.0)
RAMP 1 ball set at (52.00, -98.95, 264.00), key back: KEPT, last at (49.8, -99.0, 264.0)
[ramp 1 lets out a ball that was set into it, at 120 Hz] 12 of 18: 43.0 out -0.0 beside, key none; 43.0 out -0.0 beside, key ahead; 43.0 out -0.0 beside, key back; 43.0 out +0.0 beside, key none; 43.0 out +0.0 beside, key ahead; 43.0 out +0.0 beside, key back -> FAIL
pit_under_test: FAIL (6 of 7 checks)
```

40 lines before the first failing check:

```
         [4] _prepare_world (res://src/game.gd:1113)
         [5] prepare (res://src/game.gd:545)
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=28484 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
RAMP 0 ball set at (-15.77, -98.95, 211.98), key none: out, last at (-34.5, -99.0, 209.6)
RAMP 0 ball set at (-15.77, -98.95, 211.98), key ahead: out, last at (-28.3, -99.0, 175.1)
RAMP 0 ball set at (-15.77, -98.95, 211.98), key back: out, last at (-28.1, -100.2, 247.0)
RAMP 0 ball set at (15.77, -98.95, 211.98), key none: out, last at (34.5, -99.0, 209.6)
RAMP 0 ball set at (15.77, -98.95, 211.98), key ahead: out, last at (28.2, -99.0, 175.1)
RAMP 0 ball set at (15.77, -98.95, 211.98), key back: out, last at (24.5, -99.7, 245.8)
[silent] trace_seen screen
RAMP 0 ball set at (0.00, -98.95, 212.00), key none: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key ahead: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key back: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key none: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key ahead: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (0.00, -98.95, 212.00), key back: KEPT, last at (0.0, -99.0, 212.0)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key none: KEPT, last at (-9.0, -99.0, 205.2)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key ahead: KEPT, last at (-9.0, -99.0, 205.5)
RAMP 0 ball set at (-9.00, -98.95, 203.00), key back: KEPT, last at (-9.0, -99.0, 205.2)
RAMP 0 ball set at (9.00, -98.95, 203.00), key none: KEPT, last at (9.0, -99.0, 205.2)
RAMP 0 ball set at (9.00, -98.95, 203.00), key ahead: KEPT, last at (9.0, -99.1, 205.4)
RAMP 0 ball set at (9.00, -98.95, 203.00), key back: KEPT, last at (9.0, -99.0, 205.2)
```

## Line 6: in0f (`120 skip0 up_slow up_fast roll_in`), exit 0: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 0 up fast, rolled in, at 120 Hz: never pushed into the ground] 0 of 72:  -> PASS
[skip 0 up fast, rolled in, at 120 Hz: in the open again] 0 of 72:  -> PASS
[skip 0 up fast, rolled in, at 120 Hz: never pinched] 0 of 72:  -> PASS
[skip 0 up fast, rolled in, at 120 Hz: not hit by it] 0 of 72:  -> PASS
UNDER skip 0 up fast, rolled in, at 120 Hz: 72 balls, -0.98 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 0 up slow, rolled in, at 120 Hz: never pushed into the ground] 0 of 72:  -> PASS
[skip 0 up slow, rolled in, at 120 Hz: in the open again] 0 of 72:  -> PASS
[skip 0 up slow, rolled in, at 120 Hz: never pinched] 0 of 72:  -> PASS
[skip 0 up slow, rolled in, at 120 Hz: not hit by it] 0 of 72:  -> PASS
UNDER skip 0 up slow, rolled in, at 120 Hz: 72 balls, -0.93 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
pit_under_test: PASS (9 checks)
```

## Line 6: in1f (`120 skip1 up_slow up_fast roll_in`), exit 0: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 1 up fast, rolled in, at 120 Hz: never pushed into the ground] 0 of 72:  -> PASS
[skip 1 up fast, rolled in, at 120 Hz: in the open again] 0 of 72:  -> PASS
[skip 1 up fast, rolled in, at 120 Hz: never pinched] 0 of 72:  -> PASS
[skip 1 up fast, rolled in, at 120 Hz: not hit by it] 0 of 72:  -> PASS
UNDER skip 1 up fast, rolled in, at 120 Hz: 72 balls, -0.97 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 1 up slow, rolled in, at 120 Hz: never pushed into the ground] 0 of 72:  -> PASS
[skip 1 up slow, rolled in, at 120 Hz: in the open again] 0 of 72:  -> PASS
[skip 1 up slow, rolled in, at 120 Hz: never pinched] 0 of 72:  -> PASS
[skip 1 up slow, rolled in, at 120 Hz: not hit by it] 0 of 72:  -> PASS
UNDER skip 1 up slow, rolled in, at 120 Hz: 72 balls, -0.95 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
pit_under_test: PASS (9 checks)
```

## Line 6: seam0f (`120 skip0 seam set_in down`), exit 1: not as expected

```
[the Pit stands its hoist]  -> PASS
[skip 0 down, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 120 Hz: in the open again] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 120 Hz: never pinched] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 120 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 down, lies at the crest, at 120 Hz: 187 balls, -0.94 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.7 m/s at most
[skip 0 set in, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 set in, lies at the crest, at 120 Hz: in the open again] 73 of 187: 41 out -4 beside, key none; 41 out -2 beside, key none; 41 out +4 beside, key none; 41 out +6 beside, key none; 41 out +8 beside, key none; 42 out -6 beside, key none -> FAIL
[skip 0 set in, lies at the crest, at 120 Hz: never pinched] 74 of 187: 41 out -4 beside, key none: 3.5 s; 41 out -2 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +6 beside, key none: 3.5 s; 41 out +8 beside, key none: 3.5 s; 42 out -6 beside, key none: 3.5 s -> FAIL
[skip 0 set in, lies at the crest, at 120 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 set in, lies at the crest, at 120 Hz: 187 balls, -0.93 m under the ground at deepest (its middle), in the open after 1.0 s at most, given 10.8 m/s at most
pit_under_test: FAIL (2 of 9 checks)
```

40 lines before the first failing check:

```
   at: open_library (core/extension/gdextension.cpp:811)
ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: load_extensions (core/extension/gdextension_manager.cpp:333)
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

WARNING: instance_reset_physics_interpolation() is deprecated.
     at: _instance_reset_physics_interpolation_bind_compat_104269 (servers/rendering/rendering_server.compat.inc:62)
     GDScript backtrace (most recent call first):
         [0] make_render (res://src/world/park/park_terrain.gd:407)
         [1] build (res://src/world/terrain.gd:252)
         [2] setup (res://src/world/world.gd:213)
         [3] _module (res://src/game.gd:1659)
         [4] _prepare_world (res://src/game.gd:1113)
         [5] prepare (res://src/game.gd:545)
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=29906 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
[silent] trace_seen screen
[skip 0 down, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 120 Hz: in the open again] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 120 Hz: never pinched] 0 of 187:  -> PASS
[skip 0 down, lies at the crest, at 120 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 down, lies at the crest, at 120 Hz: 187 balls, -0.94 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.7 m/s at most
[skip 0 set in, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
```

## Line 6: seam0f_up (`120 skip0 seam up_slow up_fast`), exit 0: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 0 up fast, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 up fast, lies at the crest, at 120 Hz: in the open again] 0 of 187:  -> PASS
[skip 0 up fast, lies at the crest, at 120 Hz: never pinched] 0 of 187:  -> PASS
[skip 0 up fast, lies at the crest, at 120 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 up fast, lies at the crest, at 120 Hz: 187 balls, -0.95 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 8.1 m/s at most
[skip 0 up slow, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 0 up slow, lies at the crest, at 120 Hz: in the open again] 0 of 187:  -> PASS
[skip 0 up slow, lies at the crest, at 120 Hz: never pinched] 0 of 187:  -> PASS
[skip 0 up slow, lies at the crest, at 120 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 0 up slow, lies at the crest, at 120 Hz: 187 balls, -0.95 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 5.3 m/s at most
pit_under_test: PASS (9 checks)
```

## Line 6: seam1f (`120 skip1 seam set_in down`), exit 1: not as expected

```
[the Pit stands its hoist]  -> PASS
[skip 1 down, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 120 Hz: in the open again] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 120 Hz: never pinched] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 120 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 down, lies at the crest, at 120 Hz: 187 balls, -0.94 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.7 m/s at most
[skip 1 set in, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 set in, lies at the crest, at 120 Hz: in the open again] 73 of 187: 41 out -4 beside, key none; 41 out -2 beside, key none; 41 out +2 beside, key none; 41 out +4 beside, key none; 41 out +8 beside, key none; 42 out -6 beside, key none -> FAIL
[skip 1 set in, lies at the crest, at 120 Hz: never pinched] 74 of 187: 41 out -4 beside, key none: 3.5 s; 41 out -2 beside, key none: 3.5 s; 41 out +2 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +8 beside, key none: 3.5 s; 42 out -6 beside, key none: 3.5 s -> FAIL
[skip 1 set in, lies at the crest, at 120 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 set in, lies at the crest, at 120 Hz: 187 balls, -0.89 m under the ground at deepest (its middle), in the open after 1.0 s at most, given 10.3 m/s at most
pit_under_test: FAIL (2 of 9 checks)
```

40 lines before the first failing check:

```
WARNING: instance_reset_physics_interpolation() is deprecated.
     at: _instance_reset_physics_interpolation_bind_compat_104269 (servers/rendering/rendering_server.compat.inc:62)
     GDScript backtrace (most recent call first):
         [0] make_render (res://src/world/park/park_terrain.gd:407)
         [1] build (res://src/world/terrain.gd:252)
         [2] setup (res://src/world/world.gd:213)
         [3] _module (res://src/game.gd:1659)
         [4] _prepare_world (res://src/game.gd:1113)
         [5] prepare (res://src/game.gd:545)
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=31486 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
[skip 1 down, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 120 Hz: in the open again] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 120 Hz: never pinched] 0 of 187:  -> PASS
[skip 1 down, lies at the crest, at 120 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 down, lies at the crest, at 120 Hz: 187 balls, -0.94 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.7 m/s at most
[silent] pair_setup opening
[silent] pair_setup opening
[silent] pair_setup opening
[silent] flight_long air
[silent] flight_long screen
[silent] pair_setup opening
[skip 1 set in, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
```

## Line 6: seam1f_up (`120 skip1 seam up_slow up_fast`), exit 0: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 1 up fast, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 up fast, lies at the crest, at 120 Hz: in the open again] 0 of 187:  -> PASS
[skip 1 up fast, lies at the crest, at 120 Hz: never pinched] 0 of 187:  -> PASS
[skip 1 up fast, lies at the crest, at 120 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 up fast, lies at the crest, at 120 Hz: 187 balls, -0.95 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 8.1 m/s at most
[skip 1 up slow, lies at the crest, at 120 Hz: never pushed into the ground] 0 of 187:  -> PASS
[skip 1 up slow, lies at the crest, at 120 Hz: in the open again] 0 of 187:  -> PASS
[skip 1 up slow, lies at the crest, at 120 Hz: never pinched] 0 of 187:  -> PASS
[skip 1 up slow, lies at the crest, at 120 Hz: not hit by it] 0 of 187:  -> PASS
UNDER skip 1 up slow, lies at the crest, at 120 Hz: 187 balls, -0.95 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 5.3 m/s at most
pit_under_test: PASS (9 checks)
```

## Line 6: set0f (`120 skip0 set_in`), exit 1: not as expected

```
[the Pit stands its hoist]  -> PASS
[skip 0 set in, lies, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 set in, lies, at 120 Hz: in the open again] 5 of 153: 41 out -4 beside, key none; 41 out -2 beside, key none; 41 out +4 beside, key none; 41 out +6 beside, key none; 41 out +8 beside, key none -> FAIL
[skip 0 set in, lies, at 120 Hz: never pinched] 5 of 153: 41 out -4 beside, key none: 3.5 s; 41 out -2 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +6 beside, key none: 3.5 s; 41 out +8 beside, key none: 3.5 s -> FAIL
[skip 0 set in, lies, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 set in, lies, at 120 Hz: 153 balls, -0.93 m under the ground at deepest (its middle), in the open after 0.6 s at most, given 7.5 m/s at most
[skip 0 set in, keys, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 set in, keys, at 120 Hz: in the open again] 5 of 153: 41 out -4 beside, key jump; 41 out -2 beside, key boost; 41 out +4 beside, key left; 41 out +6 beside, key right; 41 out +8 beside, key jump -> FAIL
[skip 0 set in, keys, at 120 Hz: never pinched] 5 of 153: 41 out -4 beside, key jump: 3.5 s; 41 out -2 beside, key boost: 3.5 s; 41 out +4 beside, key left: 3.5 s; 41 out +6 beside, key right: 3.5 s; 41 out +8 beside, key jump: 3.5 s -> FAIL
[skip 0 set in, keys, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 set in, keys, at 120 Hz: 153 balls, -0.94 m under the ground at deepest (its middle), in the open after 0.6 s at most, given 0.0 m/s at most
[skip 0 set in, rolls, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 set in, rolls, at 120 Hz: in the open again] 5 of 153: 41 out -4 beside, key none; 41 out -2 beside, key none; 41 out +4 beside, key none; 41 out +6 beside, key none; 41 out +8 beside, key none -> FAIL
[skip 0 set in, rolls, at 120 Hz: never pinched] 5 of 153: 41 out -4 beside, key none: 3.5 s; 41 out -2 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +6 beside, key none: 3.5 s; 41 out +8 beside, key none: 3.5 s -> FAIL
[skip 0 set in, rolls, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 set in, rolls, at 120 Hz: 153 balls, -0.93 m under the ground at deepest (its middle), in the open after 0.6 s at most, given 3.9 m/s at most
pit_under_test: FAIL (6 of 13 checks)
```

40 lines before the first failing check:

```
ERROR: Can't open dynamic library: sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
   at: open_dynamic_library (drivers/unix/os_unix.cpp:1066)
ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: open_library (core/extension/gdextension.cpp:811)
ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: load_extensions (core/extension/gdextension_manager.cpp:333)
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

WARNING: instance_reset_physics_interpolation() is deprecated.
     at: _instance_reset_physics_interpolation_bind_compat_104269 (servers/rendering/rendering_server.compat.inc:62)
     GDScript backtrace (most recent call first):
         [0] make_render (res://src/world/park/park_terrain.gd:407)
         [1] build (res://src/world/terrain.gd:252)
         [2] setup (res://src/world/world.gd:213)
         [3] _module (res://src/game.gd:1659)
         [4] _prepare_world (res://src/game.gd:1113)
         [5] prepare (res://src/game.gd:545)
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=30102 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
[silent] trace_seen screen
[skip 0 set in, lies, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
```

## Line 6: set1f (`120 skip1 set_in`), exit 1: not as expected

```
[the Pit stands its hoist]  -> PASS
[skip 1 set in, lies, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 set in, lies, at 120 Hz: in the open again] 5 of 153: 41 out -4 beside, key none; 41 out -2 beside, key none; 41 out +2 beside, key none; 41 out +4 beside, key none; 41 out +8 beside, key none -> FAIL
[skip 1 set in, lies, at 120 Hz: never pinched] 5 of 153: 41 out -4 beside, key none: 3.5 s; 41 out -2 beside, key none: 3.5 s; 41 out +2 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +8 beside, key none: 3.5 s -> FAIL
[skip 1 set in, lies, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 set in, lies, at 120 Hz: 153 balls, -0.91 m under the ground at deepest (its middle), in the open after 0.6 s at most, given 7.5 m/s at most
[skip 1 set in, keys, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 set in, keys, at 120 Hz: in the open again] 5 of 153: 41 out -4 beside, key jump; 41 out -2 beside, key boost; 41 out +2 beside, key back; 41 out +4 beside, key left; 41 out +8 beside, key jump -> FAIL
[skip 1 set in, keys, at 120 Hz: never pinched] 5 of 153: 41 out -4 beside, key jump: 3.5 s; 41 out -2 beside, key boost: 3.5 s; 41 out +2 beside, key back: 3.5 s; 41 out +4 beside, key left: 3.5 s; 41 out +8 beside, key jump: 3.5 s -> FAIL
[skip 1 set in, keys, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 set in, keys, at 120 Hz: 153 balls, -0.91 m under the ground at deepest (its middle), in the open after 0.6 s at most, given 0.0 m/s at most
[skip 1 set in, rolls, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 set in, rolls, at 120 Hz: in the open again] 5 of 153: 41 out -4 beside, key none; 41 out -2 beside, key none; 41 out +2 beside, key none; 41 out +4 beside, key none; 41 out +8 beside, key none -> FAIL
[skip 1 set in, rolls, at 120 Hz: never pinched] 5 of 153: 41 out -4 beside, key none: 3.5 s; 41 out -2 beside, key none: 3.5 s; 41 out +2 beside, key none: 3.5 s; 41 out +4 beside, key none: 3.5 s; 41 out +8 beside, key none: 3.5 s -> FAIL
[skip 1 set in, rolls, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 set in, rolls, at 120 Hz: 153 balls, -0.91 m under the ground at deepest (its middle), in the open after 0.6 s at most, given 3.9 m/s at most
pit_under_test: FAIL (6 of 13 checks)
```

40 lines before the first failing check:

```
ERROR: Can't open dynamic library: sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
   at: open_dynamic_library (drivers/unix/os_unix.cpp:1066)
ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: open_library (core/extension/gdextension.cpp:811)
ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
   at: load_extensions (core/extension/gdextension_manager.cpp:333)
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

WARNING: instance_reset_physics_interpolation() is deprecated.
     at: _instance_reset_physics_interpolation_bind_compat_104269 (servers/rendering/rendering_server.compat.inc:62)
     GDScript backtrace (most recent call first):
         [0] make_render (res://src/world/park/park_terrain.gd:407)
         [1] build (res://src/world/terrain.gd:252)
         [2] setup (res://src/world/world.gd:213)
         [3] _module (res://src/game.gd:1659)
         [4] _prepare_world (res://src/game.gd:1113)
         [5] prepare (res://src/game.gd:545)
         [6] _ready (res://src/game.gd:487)
SCRAPKEEP_MENU_READY ms=29800 profile=default pilots=1/7 stages=6
[silent] first_words left
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/title/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_named (res://src/presentation/audio.gd:2692)
         [2] _menu_home (res://src/presentation/audio.gd:2678)
         [3] _flush_flow (res://src/presentation/audio.gd:7108)
         [4] _process (res://src/presentation/audio.gd:1434)
WARNING: ACE music: missing sketches/core-loop/assets/music_ace/dig_upper/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2224)
         [1] _ace_stage (res://src/presentation/audio.gd:2333)
         [2] _flush_flow (res://src/presentation/audio.gd:7021)
         [3] _process (res://src/presentation/audio.gd:1434)
[the Pit stands its hoist]  -> PASS
[silent] pair_setup opening
[skip 1 set in, lies, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
```

## Line 7: keys0 (`60 skip0 down up_slow up_fast keys`), exit 0: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 0 down, keys, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 down, keys, at 60 Hz: in the open again] 0 of 153:  -> PASS
[skip 0 down, keys, at 60 Hz: never pinched] 0 of 153:  -> PASS
[skip 0 down, keys, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 down, keys, at 60 Hz: 153 balls, -0.83 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 0 up fast, keys, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 up fast, keys, at 60 Hz: in the open again] 0 of 153:  -> PASS
[skip 0 up fast, keys, at 60 Hz: never pinched] 0 of 153:  -> PASS
[skip 0 up fast, keys, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 up fast, keys, at 60 Hz: 153 balls, -0.83 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 0 up slow, keys, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 up slow, keys, at 60 Hz: in the open again] 0 of 153:  -> PASS
[skip 0 up slow, keys, at 60 Hz: never pinched] 0 of 153:  -> PASS
[skip 0 up slow, keys, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 up slow, keys, at 60 Hz: 153 balls, -0.81 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
pit_under_test: PASS (13 checks)
```

## Line 7: keys1 (`60 skip1 down up_slow up_fast keys`), exit 0: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 1 down, keys, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 down, keys, at 60 Hz: in the open again] 0 of 153:  -> PASS
[skip 1 down, keys, at 60 Hz: never pinched] 0 of 153:  -> PASS
[skip 1 down, keys, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 down, keys, at 60 Hz: 153 balls, -0.85 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 1 up fast, keys, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 up fast, keys, at 60 Hz: in the open again] 0 of 153:  -> PASS
[skip 1 up fast, keys, at 60 Hz: never pinched] 0 of 153:  -> PASS
[skip 1 up fast, keys, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 up fast, keys, at 60 Hz: 153 balls, -0.85 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 1 up slow, keys, at 60 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 up slow, keys, at 60 Hz: in the open again] 0 of 153:  -> PASS
[skip 1 up slow, keys, at 60 Hz: never pinched] 0 of 153:  -> PASS
[skip 1 up slow, keys, at 60 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 up slow, keys, at 60 Hz: 153 balls, -0.81 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
pit_under_test: PASS (13 checks)
```

## Line 7: keys0f (`120 skip0 down up_slow up_fast keys`), exit 0: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 0 down, keys, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 down, keys, at 120 Hz: in the open again] 0 of 153:  -> PASS
[skip 0 down, keys, at 120 Hz: never pinched] 0 of 153:  -> PASS
[skip 0 down, keys, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 down, keys, at 120 Hz: 153 balls, -0.91 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 0 up fast, keys, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 up fast, keys, at 120 Hz: in the open again] 0 of 153:  -> PASS
[skip 0 up fast, keys, at 120 Hz: never pinched] 0 of 153:  -> PASS
[skip 0 up fast, keys, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 up fast, keys, at 120 Hz: 153 balls, -0.94 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 0 up slow, keys, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 0 up slow, keys, at 120 Hz: in the open again] 0 of 153:  -> PASS
[skip 0 up slow, keys, at 120 Hz: never pinched] 0 of 153:  -> PASS
[skip 0 up slow, keys, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 0 up slow, keys, at 120 Hz: 153 balls, -0.92 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
pit_under_test: PASS (13 checks)
```

## Line 7: keys1f (`120 skip1 down up_slow up_fast keys`), exit 0: as expected

```
[the Pit stands its hoist]  -> PASS
[skip 1 down, keys, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 down, keys, at 120 Hz: in the open again] 0 of 153:  -> PASS
[skip 1 down, keys, at 120 Hz: never pinched] 0 of 153:  -> PASS
[skip 1 down, keys, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 down, keys, at 120 Hz: 153 balls, -0.91 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 1 up fast, keys, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 up fast, keys, at 120 Hz: in the open again] 0 of 153:  -> PASS
[skip 1 up fast, keys, at 120 Hz: never pinched] 0 of 153:  -> PASS
[skip 1 up fast, keys, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 up fast, keys, at 120 Hz: 153 balls, -0.93 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
[skip 1 up slow, keys, at 120 Hz: never pushed into the ground] 0 of 153:  -> PASS
[skip 1 up slow, keys, at 120 Hz: in the open again] 0 of 153:  -> PASS
[skip 1 up slow, keys, at 120 Hz: never pinched] 0 of 153:  -> PASS
[skip 1 up slow, keys, at 120 Hz: not hit by it] 0 of 153:  -> PASS
UNDER skip 1 up slow, keys, at 120 Hz: 153 balls, -0.93 m under the ground at deepest (its middle), in the open after 0.0 s at most, given 0.0 m/s at most
pit_under_test: PASS (13 checks)
```
