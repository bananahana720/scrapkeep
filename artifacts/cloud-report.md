Import not clean: the second pass crashed (SIGABRT). 4,936 files are there, slightly under the expected 4,960.

**For a player:** a part of the last boss or of Brindle that was hidden because the camera was inside it is drawn again when that rule ends. Fix 3f91e1761, branch `claude/boss-parts-drawn-again-2`.

**For a builder:** `BossModel.give_back()` returns only what the rule took. Layers set since stay. Each part is given back once.
- `mind_dress.gd`: had the fault. Also when the camera cuts further than 34 m away, or there is no camera.
- `mind_gloves.gd`: same call, same repair; its gloves normally leave with it.
- `brindle_view.gd`: had it for hidden hull parts and for `rout_fade`.

**New test** `boss_parts_drawn_again_test`: PASS (37 checks). Without the give-back: FAIL (15 of 37).

**Existing tests**, trunk and branch: 124 of the Mind, bosses and Brindle, 114 green, the same 10 red with the same failing lines:
- boss_codex_detectors: `[floor 1 broken] got 1, want 2`
- boss_phase_hold: `allows a burst through all four phases` (6)
- boss_telegraph: `[cued follow-ups]`
- boss_solid_motion: `sit, brush, roll`, `waking built solid parts` (6)
- brindle_beats: `[26b one card says a pilot joined`
- brindle_breach: `[the scrap toast leaves the boss plate clear]`
- brindle_flume_ride_sounds: `telegraph at four sites` and 2 more
- brindle_foundry: `[no sheet stands higher than 0.3 m`
- challenge_dials_brindle: `[wall stun enters]` and 2 more
- posture_bands_mind: `ratio 1.82`, `grown 39.0 s, pin 30.8 s`

10 more tests of the touched files: 9 green; ink_outline has one script error (line 494), also on trunk. Lint and load check pass. The native crowd library did not load.

**Not proven:** the fault was not replayed in a live fight. On the normal way out the arena is freed in the same frame as the dress, so the likeliest sight of it is a far camera cut. Somebody with a screen should look at both victory scenes.

**Open:** the 10 red tests on trunk.
