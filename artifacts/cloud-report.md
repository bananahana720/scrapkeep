# Empty road in six parks

New read-only tool `scripts/park-empty-road.mjs`, commit b4fcd099a. `--kinds` names source lines and seeing distances. Nothing changes for players.

Empty: over 125 m with nothing within 40 m. No stop: no job, cache, fight or shop. Sorted by the shortest way.

| Park | Shortest / scrap line / all side places | Longest empty, shortest way | Longest empty, pilot lines | Longest no stop, shortest way | First stop |
|---|---|---|---|---|---|
| flume | 56 / 79 / 100 s | 252 m (92,52)→(200,259) | 210 m (-240,-131)→(-176,52) | 376 m | 174 m |
| sinkhole | 42 / 55 / 66 s | 218 m (-64,-300)→(-64,-82) | 247 m (144,-272)→(58,-90) | 333 m | 93 m |
| islands | 49 / 51 / 90 s | 170 m (0,320)→(0,490) | 379 m (187,168)→(27,501) | 603 m | over 300 m |
| crown | 47 / 47 / 97 s | 156 m (0,274)→(0,430) | same | 548 m | 49 m |
| pit | 35 / 40 / 172 s | none | none | 271 m | 272 m |
| dam | 43 / 50 / 95 s | none | 262 m (0,204)→(-110,406) | none | 32 m |

**Proof**
- `park-empty-road.test.mjs`: 15 pass, 0 fail, planted gaps included.
- `sketch:lint`: 0 findings. `check:node-arch`: passed. `sketch:load`: no script changed.
- Headless, all six parks, no script errors: a check matched 573 of 590 listed things; I settled the other 17 by later visits or by hand. Empty stretches held only ground, rock, edges of listed things, roaming enemies and per-run things.
- This exposed wrong heights in the tool; fixed and tested.

**Not proven**
- Whether rock hides a thing; seeing distance of guard, slick, catch wall, hook post.
- The dam's rogue never came; only its smoke stood there.
- Per-run things are not counted.
- Up to 8 flume pilot waypoints are off the graph.

**Open:** somebody with a screen should ride the worst stretches.
