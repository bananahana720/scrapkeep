# Dam and Flume: where the ball sticks

Nothing changes for players. Builders get a search tool, `sketches/core-loop/tools/qa/stuck_search.gd`. The 20 worst places per park, each with a one-command repeat, are in `artifacts/stuck-search-report.md`.

**Searched:** 240,288 rides from 10,012 starts. Dam: 706 finds in 83 groups. Flume: 1,547 in 206. No ball fell below the ground.

**Dam**
- Worst: the old wheel's square collision box and the hall wall leave a gap one ball wide (98, 1, 494).
- Next: channel edges, slide, return wall and red ramp.
- One real trap: the gap between the dam's west end and the canyon (-201, 99, 624). Neither steering nor jumping frees the ball.

**Flume**
- Mostly single triangles of collision ground, standing up at the foot of banks. They cost the ball over half its speed.
- The ball jams under the chute's low end (-205, 70, -383) and in a rock notch (-317, 49, -220).

**Tests**
- Planted faults, both parks: PASS. The pit was found; the clean floor gave 0 finds.
- All 40 commands gave their find in a fresh game with the real player ball.
- `sketch:lint`: pass, 0 findings. `check:node-arch`: passed. `sketch:load`: 1 changed script loads.

**Not proven**
- Moving lifts, water push and launchers stood still in the grid search.
- Only the top 45 Dam and 48 Flume groups were rolled with the real ball; 15 of these did not repeat reliably and are listed apart.
- Harpoon escapes were not tried.
- Somebody with a screen must check whether the ground teeth are visible.

**Open**
- The repairs.
- The Godot import aborts at its end here (the native crowd library does not load); the game runs.
- Three missing `.uid` files of existing tests are included.

Commit: tool `fb9c5b1c9`, reports in the last commit.
