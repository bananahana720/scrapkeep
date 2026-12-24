# Old enemy reds: all five tests are green

One real game fault: the magnet cart's thrown disc stood 0.29 m deep in the ground. It now lies on it. Only the drawing moved; no fight value changed. The other failures were test faults. No limit was widened.

| Test | Failing check | Fault | Red since | Now |
|---|---|---|---|---|
| enemy_body_cues | chaser glow, 3 | Test: machines warn by lamp and pose | decc5f488 | PASS 33 (3451ee116) |
| enemy_reactions | physics control, 2 | Test: first game inherited an old ball turn | 06d776cfa | PASS 190 (2083bbb6c) |
| enemy_clips | seated enemy and control, 2 | Test: ball never placed, chaser fell through a slope | 06d776cfa | PASS 380 (eb9563af4) |
| off_shift | lamp swarm, 1 | Test: measured an empty box; metal stays 2.07 m away | 5aaeb4f16 | PASS 103 (54ef9b16f) |
| enemy_mag_trapper_windup | stagger, harpoon, 2 | Test: looked for old cart parts | 6452533f5 | PASS 64 (1508992ac) |
| same | disc on the ground, new for the machine | **Game** | 6452533f5 | fixed (1508992ac) |

Every repair has a planted fault that turns it red. Also PASS: machine_bodies 220, enemy_motion 109, enemies_per_world 483, lint, load check.

**Open, also red on the trunk, left alone**
- enemy_mag_trapper_asset: 4 checks (old cart parts, 6550 triangles against 5200).
- enemy_ground_contact: the hooker sinks 0.76 m.
- enemy_mag_trapper_repulse: PASS 17, but with a script error, so not green.

**Not proven**
- Nobody has seen the disc drawn. Please look at it on flat ground and on a slope, and when it flips.
- The fast native crowd library did not load here; the slower script path ran.
- Other tests that mention the magnet cart were not run.
- The import's last pass crashed after importing everything.
- Three trunk tests lacked their `.uid` file; the generated ones are added: cave_vault_leave, convex_faces_repeats, waking_first_words.
