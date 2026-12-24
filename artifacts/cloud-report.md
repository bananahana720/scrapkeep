# Cloud test run: the Pit's lifting plates

Test run only: no game code and no test changed. Commit under test: `635459599399c998618bea6abc3cf839d6cb58b5`.

**Progress: lines 1 to 3 of 7 done.**

Set-up facts:
- `node scripts/import-stamp.mjs import` exited 1 twice: "the second import was not clean (exit SIGABRT); no stamp written". The same engine pass run directly exited 134 (Aborted) after the editor layout loaded. All 4,964 imported output files that the `.import` files name exist, so the tests were run on that import.
- The native `horde_stepper` library does not load here (needs GLIBC 2.43); no music files.
- Each command ran with `timeout 1500` and its own `XDG_DATA_HOME` under `artifacts/local`.

| line | name | arguments | must be | exit | minutes | result |
|---|---|---|---|---|---|---|
| 1 | seam0 | `60 skip0 seam set_in down up_slow up_fast` | green | 1 | 24.6 | not as expected |
| 1 | seam1 | `60 skip1 seam set_in down up_slow up_fast` | green | 1 | 24.4 | not as expected |
| 2 | seamold0 | `60 skip0 seam set_in   (old rig from 514432ea)` | red | 1 | 6.2 | as expected |
| 2 | seamold1 | `60 skip1 seam set_in   (old rig from 514432ea)` | red | 1 | 5.5 | as expected |
| 3 | in0 | `60 skip0 up_slow up_fast roll_in` | green | 0 | 6.2 | as expected |
| 3 | in1 | `60 skip1 up_slow up_fast roll_in` | green | 0 | 6.1 | as expected |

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
