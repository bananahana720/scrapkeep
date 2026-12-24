# Fast crowd library on older Linux

**For a player:** the library now loads from glibc 2.31 on (before: only 2.43). On this machine (2.39), a crowd step with 100 enemies takes 1.48 ms instead of 1.78 ms.

**For a builder:** `scons zig="python -m ziglang"` builds the Linux library (ziglang 0.13.0). Bearings use float64 like GDScript. Lint rule L61 names a library that asks for more than 2.31.

**Commits:** 415e98756, 830f063fd, 92b95c9ca. The report is a fourth.

**Tests, library loaded**
- horde_native_ulp_parity_test: before 9 of 17 red here (7 where the library loads), now 3
- horde_soa_parity_test: before 4 of 21 red here (2 where it loads), now PASS
- These greens come from a test fix, not from rounding: both tests handed over an outdated callback, now the game's own.
- horde_native_bearing_test (new): PASS on glibc 2.31, 2.39, 2.43. Planted float32 maths: 602 bearings wrong.
- L61: names the old library; planted version caught
- 17 of 20 other crowd tests PASS. horde_presentation, horde_roster and horde_warning are red with the old library too.
- sketch:lint, sketch:load, check:node-arch: pass

**Library step, both on glibc 2.43:** old 33 µs, new 35 µs; whole crowd step unchanged.

**Left red in the ulp test, same with the old library**
- far start speed: library and script both miss the expected value
- a far mag_trapper is pushed aside differently by library and script
- winch_drone never catches the ball in either

**Open**
- The terrain add-on needs a newer libstdc++ (GLIBCXX_3.4.29) than Ubuntu 20.04 has, so the game still breaks there. L61 does not check this.
- The Mac library is not rebuilt and keeps the float32 maths.
- Three Node tests are red: two model budgets, one Moss probe timeout (also with the library off).
- Nobody has looked at a crowd on a screen.
