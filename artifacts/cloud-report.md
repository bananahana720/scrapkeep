import not clean (second pass: SIGABRT; the first pass left 4,939 imported files). No test is called red here.

# Stuck places in park_dam and park_flume, on a8c9dc8bd

**39 of 41 old places are still there.** Dam 19 of 20, Flume 20 of 21 (with rank 31).

**The ground is not new against the old report.** `ground.bin`, `cliffs.res`, `cliff_mask.bin` and the four `region_h_*.bin` of both parks are byte for byte the same on accca08cc2 and on a8c9dc8bd. The later bake wrote the same heights again. If the teeth were to be gone, that change is not in this commit. New for the ball are only: the whole ground is one body (100 tiles before), and the Dam's `return_wall` stands elsewhere.


## A. The 41 old places again

Real player ball, running park, each ride in a park entered anew, same start and same push. No start lay in the ground or more than 1 m above it, so none was moved.

STILL THERE: a find within 9 m of the old place, the limit of the tool's own replay; the furthest was 5.7 m. GONE: three rides without one. No place is MOVED. "Speed" is 0.1 s before and at the find; for a stop it is the highest speed in the 2 s before the ball stood still, and the speed when the stop was called.

- Dam 7 is gone most likely because the return wall was moved.
- Flume 3: all three rides passed within 1 m of it and lost no half of their speed. Its ground is unchanged, so it may still catch a ball that comes in another way.
- Dam 13 is still the real trap: eight directions and eight jumps did not free the ball.


### Dam

| # | Old place | Result | What happens | Speed before → after, m/s | What it touched | Find (distance from the old place) | Start |
|---|---|---|---|---|---|---|---|
| 1 | 98, 1, 494 | STILL THERE | stops in a notch | 30.0 → 0.0 | `Ground/Tiles/Tile5_8`; `PipeWorks/old_runner`; `PipeWorks/wall_west_north` | 97.8, 1.0, 488.9 (5.2 m) | same |
| 2 | 90, 1.1, 555 | STILL THERE | big loss at a low edge | 28.8 → 9.2 | `Ground/Tiles/Tile5_8`; `PipeWorks/hall_race` | 87.0, 1.2, 557.0 (3.6 m) | same |
| 3 | 98, 1.1, 552 | STILL THERE | big loss at a low edge | 12.9 → 0.5 | `Ground/Tiles/Tile5_8`; `PipeWorks/grate_slide` | 94.4, 1.0, 551.6 (3.6 m) | same |
| 4 | 146, 148, -402 | STILL THERE | stops at a low edge | 3.3 → 0.1 | `Ground/Tiles/Tile5_2`; `Park_intake_headworks/Collider` | 145.9, 148.1, -402.1 (0.2 m) | same |
| 5 | -21, 0.5, 583 | STILL THERE | big loss at a low edge | 30.0 → 14.6 | `Ground/Tiles/Tile4_8`; `PipeWorks/return_wall` | -23.3, 1.6, 585.0 (3.2 m) | same |
| 6 | 77, 1.5, 540 | STILL THERE | big loss at a low edge | 29.9 → 12.0 | `Ground/Tiles/Tile5_8`; `PipeWorks/hall_race` | 72.9, 1.2, 542.8 (5.0 m) | same |
| 7 | -15, -0.1, 570 | GONE | no find in 3 rides | - | - | rides passed at 5.3, 6.3, 4.3 m | same, and 1 m to either side |
| 8 | 126, 4.9, 413 | STILL THERE | stops on a slope | 30.0 → 0.0 | `Ground/Tiles/Tile5_7`; `PipeWorks/red_ramp` | 129.5, 4.9, 413.2 (3.5 m) | same |
| 9 | 53, 1, 480 | STILL THERE | big loss at a low edge | 26.3 → 6.0 | `Ground/Tiles/Tile5_7`; `Ground/Tiles/Tile5_8` | 53.7, 0.9, 479.8 (0.7 m) | same |
| 10 | 91, 1.1, 532 | STILL THERE | big loss at a low edge | 18.1 → 8.9 | `Ground/Tiles/Tile5_8`; `PipeWorks/hall_race` | 94.4, 1.1, 529.3 (4.3 m) | same |
| 11 | 141, 8.2, 406 | STILL THERE | big loss at a low edge | 30.0 → 13.6 | `Ground/Tiles/Tile5_7`; `PipeWorks/red_ramp` | 140.9, 8.9, 405.1 (1.2 m) | same |
| 12 | -24, 0.9, 589 | STILL THERE | big loss at a low edge | 24.6 → 5.8 | `Ground/Tiles/Tile4_8`; `PipeWorks/return_wall` | -25.0, 1.1, 591.8 (3.0 m) | same |
| 13 | -201, 99, 624 | STILL THERE | trapped | 30.0 → 0.4 | `Ground/Tiles/Tile3_8`; `Landmark_spillway_dam/Collider` | -201.0, 99.2, 624.6 (0.6 m) | same |
| 14 | 119, 7.3, 408 | STILL THERE | big loss at a low edge | 13.6 → 6.3 | `Ground/Tiles/Tile5_7`; `PipeWorks/red_ramp` | 118.8, 8.4, 405.3 (3.0 m) | same |
| 15 | -86, 1.2, 442 | STILL THERE | big loss at a low edge | 37.3 → 15.1 | `Ground/Tiles/Tile4_7` | -86.2, 1.3, 441.9 (0.2 m) | same |
| 16 | -44, 114, -127 | STILL THERE | big loss at a low edge | 14.1 → 3.4 | `Ground/Tiles/Tile4_4` | -44.2, 114.5, -126.5 (0.7 m) | same |
| 17 | -50, 106, 107 | STILL THERE | big loss at a low edge | 30.0 → 10.9 | `Ground/Tiles/Tile4_5` | -50.5, 106.1, 106.8 (0.5 m) | same |
| 18 | -23, -0.6, 517 | STILL THERE | stops in a notch | 4.2 → 0.2 | `Destructibles/Destructible_window_yard_box_3`; `Ground/Tiles/Tile4_8` | -23.4, -0.6, 516.6 (0.6 m) | same |
| 19 | 119, 1.4, 495 | STILL THERE | big loss at a low edge | 7.3 → 1.7 | `Ground/Tiles/Tile5_8`; `PipeWorks/hall_race` | 119.4, 1.4, 494.8 (0.4 m) | same |
| 20 | 253, 102, 544 | STILL THERE | big loss at a low edge | 9.3 → 4.3 | `Ground/Tiles/Tile6_8` | 253.2, 102.1, 544.0 (0.2 m) | 1 m to the right: `--at=203.79,101.05,465.21 --dir=1 --speed=30` |

### Flume

| # | Old place | Result | What happens | Speed before → after, m/s | What it touched | Find (distance from the old place) | Start |
|---|---|---|---|---|---|---|---|
| 1 | -176, 19, -13 | STILL THERE | big loss at a low edge | 29.9 → 14.2 | `Ground/Tiles/Tile3_4` | -172.5, 18.4, -9.7 (4.8 m) | same |
| 2 | -62, 0.3, 166 | STILL THERE | big loss at a low edge | 13.9 → 2.3 | `Ground/Tiles/Tile4_6` | -62.5, 0.3, 165.5 (0.7 m) | same |
| 3 | -34, 1.4, 220 | GONE | no find in 3 rides | - | - | rides passed at 0.5, 0.5, 0.9 m | same, and 1 m to either side |
| 4 | -58, 1.1, 172 | STILL THERE | big loss at a low edge | 29.9 → 11.5 | `Ground/Tiles/Tile4_6` | -57.9, 0.1, 172.6 (1.1 m) | same |
| 5 | -205, 70, -383 | STILL THERE | stops at a slanted face | 15.2 → 0.5 | `FlumeChute/Deck`; `Ground/Tiles/Tile3_2` | -207.5, 70.0, -382.7 (2.5 m) | same |
| 6 | -202, 70, -472 | STILL THERE | big loss at a low edge | 14.0 → 6.2 | `FlumeChute/Legs`; `Ground/Tiles/Tile3_2` | -201.6, 70.5, -472.0 (0.7 m) | same |
| 7 | -110, 3.4, 87 | STILL THERE | big loss at a low edge | 29.3 → 14.1 | `Ground/Tiles/Tile4_5` | -112.5, 3.7, 81.8 (5.7 m) | same |
| 8 | -70, 1.2, 152 | STILL THERE | big loss at a low edge | 15.7 → 7.5 | `Ground/Tiles/Tile4_5` | -70.4, 1.1, 151.7 (0.5 m) | same |
| 9 | -82, 3.2, 132 | STILL THERE | big loss at a low edge | 30.0 → 12.7 | `Ground/Tiles/Tile4_5` | -82.4, 3.2, 131.9 (0.4 m) | same |
| 10 | -317, 49, -220 | STILL THERE | stops in a notch | 9.0 → 0.1 | `Ground/Tiles/Tile3_3` | -317.1, 48.7, -220.2 (0.4 m) | same |
| 11 | 116, 24, 16 | STILL THERE | big loss at a low edge | 17.1 → 8.2 | `Ground/Tiles/Tile5_5` | 114.0, 24.4, 12.4 (4.1 m) | same |
| 12 | -269, 70, -534 | STILL THERE | big loss at a low edge | 20.8 → 5.9 | `FlumeChute/Legs`; `Ground/Tiles/Tile3_1` | -269.3, 70.1, -535.0 (1.1 m) | same |
| 13 | -24, 5.4, 52 | STILL THERE | big loss at a low edge | 27.9 → 9.5 | `Ground/Tiles/Tile4_5` | -20.6, 6.5, 54.4 (4.4 m) | same |
| 14 | 120, 70, -457 | STILL THERE | big loss at a low edge | 29.7 → 12.2 | `Ground/Tiles/Tile5_2` | 120.1, 70.2, -457.5 (0.6 m) | same |
| 15 | -14, 3.9, 76 | STILL THERE | big loss at a low edge | 11.1 → 4.8 | `Ground/Tiles/Tile4_5` | -11.7, 4.1, 71.8 (4.8 m) | same |
| 16 | -260, 45, -141 | STILL THERE | big loss at a low edge | 29.3 → 14.3 | `Ground/Tiles/Tile3_4` | -262.5, 45.5, -142.2 (2.8 m) | same |
| 17 | -104, 3.1, 96 | STILL THERE | big loss at a low edge | 18.9 → 8.8 | `Ground/Tiles/Tile4_5` | -106.5, 3.3, 91.9 (4.8 m) | same |
| 18 | -309, 70, -531 | STILL THERE | big loss at a low edge | 13.8 → 6.2 | `FlumeChute/Legs`; `Ground/Tiles/Tile3_1` | -313.1, 70.1, -529.2 (4.5 m) | same |
| 19 | -94, 3.3, 112 | STILL THERE | big loss at a low edge | 29.0 → 12.8 | `Ground/Tiles/Tile4_5` | -93.7, 3.5, 112.3 (0.5 m) | same |
| 20 | -248, 70, -500 | STILL THERE | big loss at a low edge | 29.2 → 14.3 | `FlumeChute/Legs`; `Ground/Tiles/Tile3_1` | -247.6, 70.2, -500.1 (0.4 m) | same |
| 31 | -91, 24, 151 | STILL THERE | stops at a slanted face | 10.6 → 0.0 | `Activities/Secret_spillway_break_room2`; `Destructibles/Destructible_siphon_board_2`; `Ground/Tiles/Tile4_5` | -91.2, 24.3, 150.9 (0.4 m) | same |

## B. Solid ground against the drawing

All 19 places where only ground tiles hold the ball. **At 17 of them the solid ground stands more than 0.3 m higher than the drawing somewhere within 3 m; at 12 it does so by 0.30 m or more (to the centimetre) right where the ball touches it.** There the ball stops in front of or above the drawn rock, on something the picture shows lower or not at all. The two others: Dam 9 is drawn as it is solid; at Flume 1 the drawing stands higher than the solid ground.

Heights in metres, measured straight up and down. In brackets: what is drawn there, slope of the solid face, and the same gap measured square to that face; on a steep face the upright number looks worse than the gap is. "At the touch": + is solid above the drawing. Last column: share of the points that are more than 0.3 m apart either way.

| Place | Solid higher than drawn, largest | Solid lower than drawn, largest | At the touch | Points over 0.3 m |
|---|---|---|---|---|
| Dam 9 | none | 0.06 at 51.5, 481.0 (dam_training_wall_east, 57°; 0.03) | -0.04 | 0 % |
| Dam 15 | **0.46** at -86.5, 442.5 (rock skin, 52°; 0.28) | **0.51** at -88.5, 442.5 (floor, 45°; 0.36) | +0.34 | 8 % |
| Dam 16 | **0.90** at -45.5, -124.5 (rock skin, 60°; 0.45) | **0.75** at -47.0, -126.0 (rock skin, 75°; 0.20) | +0.53 | 15 % |
| Dam 17 | **1.38** at -53.0, 107.0 (rock skin, 72°; 0.42) | 0.08 at -50.0, 108.0 (rock skin, 11°; 0.08) | +0.35 | 26 % |
| Dam 20 | **0.50** at 252.0, 544.0 (rock skin, 28°; 0.44) | 0.27 at 255.5, 542.5 (floor, 28°; 0.23) | +0.30 | 16 % |
| Flume 1 | none | **0.65** at -174.5, -9.5 (floor, 34°; 0.54) | -0.05 | 1 % |
| Flume 2 | **0.92** at -65.0, 167.0 (rock skin, 75°; 0.24) | 0.02 at -65.0, 164.5 (rock skin, 66°; 0.01) | +0.36 | 28 % |
| Flume 4 | **0.78** at -60.5, 172.5 (rock skin, 72°; 0.24) | none | +0.30 | 19 % |
| Flume 7 | **0.78** at -114.5, 82.5 (rock skin, 72°; 0.24) | 0.06 at -114.5, 83.5 (rock skin, 74°; 0.02) | +0.24 | 18 % |
| Flume 8 | **0.79** at -73.0, 153.0 (rock skin, 73°; 0.24) | 0.16 at -70.5, 152.0 (rock skin, 44°; 0.12) | +0.05 | 9 % |
| Flume 9 | **0.78** at -84.5, 133.5 (rock skin, 75°; 0.21) | none | +0.30 | 22 % |
| Flume 10 | **3.87** at -319.0, -219.0 (rock skin, 84°; 0.39) | 0.27 at -316.5, -219.5 (rock skin, 2°; 0.27) | +0.86 | 25 % |
| Flume 11 | **0.40** at 116.5, 13.5 (rock skin, 58°; 0.21) | **0.80** at 116.0, 11.0 (rock skin, 59°; 0.41) | +0.11 | 6 % |
| Flume 13 | **1.02** at -21.5, 55.5 (rock skin, 61°; 0.49) | none | +0.94 | 42 % |
| Flume 14 | **0.99** at 118.5, -456.5 (rock skin, 45°; 0.70) | **0.47** at 120.0, -456.0 (rock skin, 49°; 0.31) | +0.32 | 22 % |
| Flume 15 | **0.65** at -11.7, 71.7 (rock skin, 59°; 0.33) | 0.21 at -13.5, 73.5 (rock skin, 43°; 0.15) | +0.65 | 29 % |
| Flume 16 | **1.02** at -264.5, -141.5 (rock skin, 73°; 0.30) | **0.32** at -262.0, -139.5 (rock skin, 61°; 0.16) | +0.30 | 11 % |
| Flume 17 | **0.64** at -108.5, 90.5 (rock skin, 64°; 0.28) | **0.33** at -108.5, 92.0 (rock skin, 72°; 0.10) | +0.22 | 4 % |
| Flume 19 | **0.81** at -96.5, 112.5 (rock skin, 73°; 0.24) | **0.46** at -94.0, 114.5 (rock skin, 72°; 0.14) | -0.05 | 6 % |

- Drawn height: the highest upward face within 4 m of the solid ground among the floor tiles, the rock skins and the works lying on the ground. Not counted: plants, loose stones and litter (none is solid, and a headless engine does not know where most of them lie), and things high above.
- Where rock is drawn, the game leaves the floor tile out, and so did I. The floor halves its 1 m cells the other way than the solid ground, as `park_terrain.gd` says; I took that from there and did not see it. It matters only in the middle of a cell, where "floor" stands in the table.
- Dam 4 is not in the list: a concrete ledge and the bank hold the ball together.
- The drawing is the same as on accca08cc2 too, see the top.

## Open

Part C is running.
