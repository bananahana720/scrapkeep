import not clean (second pass: SIGABRT; the first pass left 4,939 imported files). No test is called red here.

# Stuck places in park_dam and park_flume, on a8c9dc8bd

- **A: 40 of 41 old places are still there, one moved, none is gone.** (The first push of this report called Flume 3 and Dam 7 gone. That was wrong.)
- **B: at 18 of 20 ground teeth the solid ground stands more than 0.3 m above the drawing within 3 m; at 13 it does so by 0.3 m or more where the ball touches it.**
- **C: 15 more places per park. One is a second gap at the Dam that traps a rolling ball; a jump frees it.**

**The ground is not new against the old report.** `ground.bin`, `cliffs.res`, `cliff_mask.bin` and the four `region_h_*.bin` of both parks are byte for byte the same on accca08cc2 and on a8c9dc8bd. The later bake wrote the same heights again. If the teeth were to be gone, that change is not in this commit. New for the ball are only: the whole ground is one body (100 tiles before), and the Dam's `return_wall` stands elsewhere.


## A. The 41 old places again

Real player ball, running park, each ride in a park entered anew, same start and same push. No start lay in the ground or more than 1 m above it, so none was moved.

STILL THERE: a find within 9 m of the old place, the limit of the tool's own replay; the furthest was 5.7 m. A place without a find in three rides was looked up in the search of part C before it got its word. "Speed" is 0.1 s before and at the find; for a stop it is the highest speed in the 2 s before the ball stood still, and the speed when the stop was called.

- Dam 7: the return wall was moved (`park_dam.json`), and the ball now catches at the new end of it.
- Flume 3: the old start and the two beside it pass within 1 m and lose too little speed to count. The search still finds 36 rides that catch there (35 before), and the real ball does it from another start, also in a freshly started game.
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
| 7 | -15, -0.1, 570 | MOVED | big loss at a low edge | 29.4 → 10.4 | `Ground/Tiles/Tile4_8`; `PipeWorks/return_wall` | -13.1, 0.3, 576.6 (6.9 m) | the old start and 1 m to either side show nothing; from the search: `--at=-5.5,0.36,584.46 --dir=5 --speed=30` |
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
| 3 | -34, 1.4, 220 | STILL THERE | big loss at a low edge | 18.1 → 1.6 | `Ground/Tiles/Tile4_6` | -34.4, 1.4, 219.4 (0.7 m) | the old start and 1 m to either side show nothing; from the search: `--at=-37.5,2.94,97.54 --dir=2 --speed=30` |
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

All 20 places where only ground tiles hold the ball. **At 18 of them the solid ground stands more than 0.3 m higher than the drawing somewhere within 3 m; at 13 it does so by 0.30 m or more (to the centimetre) right where the ball touches it.** There the ball stops in front of or above the drawn rock, on something the picture shows lower or not at all. The two others: Dam 9 is drawn as it is solid; at Flume 1 the drawing stands higher than the solid ground.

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
| Flume 3 | **0.75** at -36.5, 218.5 (rock skin, 68°; 0.28) | none | +0.34 | 24 % |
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

## C. The search again on a8c9dc8bd

| | Starts | Rides | Finds | Groups (old report) | Not named in the old report | of these ridden with the real ball | shown by it |
|---|---|---|---|---|---|---|---|
| park_dam | 2,355 | 56,520 | 676 | 85 (83) | 50 | 50 | 41 |
| park_flume | 7,657 | 183,768 | 1,513 | 200 (206) | 166 | 29 | 26 |

**"New" means not named in the old report (further than 9 m from every place in it), not new in the park.** The old report named only its worst groups, and the ground is the same, so nearly all of these must have been there before. Only the three at the `return_wall` that stands elsewhere now can come from a change I know of. No ride fell below the ground. The order is that of the old report; "Rank" is the place among all groups of the park. "Again: no" means the real ball showed it in the replay, but not in a second round of three rides.

### Dam: the 15 worst that the old report does not name

| Rank | Place | Rides | What happens | Speed before → after, m/s | What it touched | Start | Again |
|---|---|---|---|---|---|---|---|
| 26 | -1.6, 1.1, 613.7 | 4 | big loss at a low edge | 17.7 → 8.3 | `Ground/Tiles/Tile4_8`; `PipeWorks/return_wall` | `--at=13.63,0.99,598.54 --dir=3 --speed=0 --velocity=-13.95,-0.13,13.4` | yes |
| 27 | -18.9, 108.7, 53.9 | 4 | big loss at a low edge | 11.7 → 5.0 | `Ground/Tiles/Tile4_5` | `--at=-35.48,132.61,149.5 --dir=6 --speed=0` | no |
| 28 | 117.1, 21.0, 486.2 | 2 | big loss at a low edge | 12.8 → 2.1 | `PipeWorks/high_kick`; `PipeWorks/roof_west` | `--at=99.5,29.95,494.5 --dir=7 --speed=14` | yes |
| 29 | 110.7, 1.0, 523.9 | 2 | big loss, nothing in front | 12.6 → 5.3 | `Ground/Tiles/Tile5_8`; `PipeWorks/hall_race` | `--at=129.5,15.05,494.5 --dir=3 --speed=0` | yes |
| 30 | 60.7, 1.1, 470.3 | 2 | big loss at a low edge | 13.5 → 6.5 | `Ground/Tiles/Tile5_7` | `--at=54.5,1.05,584.5 --dir=6 --speed=30` | yes |
| 33 | -14.7, 1.2, 608.5 | 5 | big loss at a low edge | 29.2 → 13.7 | `Ground/Tiles/Tile4_8`; `PipeWorks/return_wall` | `--at=-5.5,1.03,599.46 --dir=3 --speed=30` | yes |
| 34 | -9.7, 2.0, 615.4 | 3 | stops at a slanted face | - | `Ground/Tiles/Tile4_8`; `PipeWorks/return_wall` | `--at=-140.5,1.2,613.96 --dir=1 --speed=0` | no |
| 36 | -83.0, 3.9, 575.7 | 3 | big loss at a low edge | 22.1 → 3.3 | `Activities/Activity_trade_safe/trade_1_ward_counter_1/KindnessSolid` | `--at=-84.08,-3.3,552.37 --dir=2 --speed=0 --velocity=-0.07,5.49,27.29` | yes |
| 40 | 32.7, 97.6, 198.2 | 2 | big loss at a low edge | 15.5 → 0.3 | `Ground/Tiles/Tile5_6` | `--at=189.5,85.99,224.91 --dir=5 --speed=14` | no |
| 41 | 144.3, 160.3, -477.5 | 2 | big loss at a low edge | 13.1 → 1.1 | `Ground/Tiles/Tile5_2` | `--at=144.5,152.83,-420.18 --dir=6 --speed=14` | yes |
| 43 | 140.1, 110.9, -61.4 | 1 | big loss at a low edge | 20.1 → 7.5 | `World/Pigs_headrace_pigs/Hump` | `--at=189.5,134.32,-120.45 --dir=3 --speed=14` | yes |
| 44 | 114.9, 20.9, 556.6 | 1 | big loss at a low edge | 10.0 → 4.9 | `PipeWorks/roof_west`; `PipeWorks/spill_chute`; `PipeWorks/wall_south` | `--at=249.32,101.2,539.32 --dir=4 --speed=30` | yes |
| 45 | 131.8, 88.2, 219.8 | 1 | big loss at a low edge | 18.5 → 8.5 | `Ground/Tiles/Tile5_6` | `--at=114.82,95.44,149.54 --dir=2 --speed=0` | yes |
| 46 | 82.2, 1.2, 560.2 | 1 | big loss at a low edge | 29.0 → 12.1 | `Ground/Tiles/Tile5_8`; `PipeWorks/hall_race` | `--at=234.5,101.05,629.5 --dir=4 --speed=30` | yes |
| 47 | -111.6, 1.1, 456.6 | 1 | big loss at a low edge | 14.6 → 4.7 | `Ground/Tiles/Tile4_7` | `--at=-125.28,-1.53,494.61 --dir=6 --speed=14` | no |
| 68 | 200.6, 100.8, 629.5 | 2 | trapped | 14.2 → 0.7 | `Ground/Tiles/Tile6_8`; `Landmark_spillway_dam/Collider` | `--at=249.11,101.7,434.52 --dir=2 --speed=14` | yes |

### Flume: the 15 worst that the old report does not name

| Rank | Place | Rides | What happens | Speed before → after, m/s | What it touched | Start | Again |
|---|---|---|---|---|---|---|---|
| 12 | -357.9, 70.1, -543.5 | 34 | big loss at a low edge | 11.0 → 4.6 | `FlumeChute/Legs`; `Ground/Tiles/Tile2_1` | `--at=-352.5,70.05,-532.5 --dir=5 --speed=14` | yes |
| 20 | -269.8, 70.1, -510.3 | 26 | big loss at a low edge | 13.6 → 6.6 | `FlumeChute/Legs`; `Ground/Tiles/Tile3_1` | `--at=-277.5,70.05,-502.5 --dir=7 --speed=14` | yes |
| 21 | -280.6, 70.1, -515.0 | 22 | big loss at a low edge | 13.0 → 2.0 | `FlumeChute/Legs`; `Ground/Tiles/Tile3_1` | `--at=-337.5,70.05,-517.5 --dir=0 --speed=30` | yes |
| 23 | 18.4, 1.7, 130.4 | 11 | big loss at a low edge | 12.9 → 2.9 | `Ground/Tiles/Tile5_5` | `--at=22.5,1.15,217.54 --dir=6 --speed=14` | yes |
| 25 | -412.6, 110.1, -652.4 | 24 | big loss at a low edge | 29.1 → 7.4 | `Ground/Tiles/Tile2_0` | `--at=-412.5,110.05,-667.5 --dir=2 --speed=30` | yes |
| 26 | -75.6, 2.2, 142.3 | 16 | big loss at a low edge | 29.0 → 12.0 | `Ground/Tiles/Tile4_5` | `--at=-67.41,1.33,142.56 --dir=4 --speed=30` | yes |
| 29 | -430.0, 110.1, -617.6 | 10 | big loss at a low edge | 13.5 → 6.3 | `FlumeChute/Deck`; `Ground/Tiles/Tile2_1` | `--at=-472.49,110.4,-652.49 --dir=1 --speed=0` | yes |
| 32 | -291.5, 70.1, -520.0 | 20 | big loss at a low edge | 30.0 → 8.9 | `FlumeChute/Legs`; `Ground/Tiles/Tile3_1` | `--at=-292.5,70.05,-517.5 --dir=7 --speed=30` | yes |
| 33 | -331.5, 49.7, -229.9 | 12 | big loss at a low edge | 13.8 → 3.3 | `Ground/Tiles/Tile2_3` | `--at=-307.52,49.51,-232.4 --dir=4 --speed=14` | yes |
| 35 | -487.5, 110.1, -583.6 | 17 | big loss at a low edge | 29.7 → 7.3 | `Ground/Tiles/Tile1_1` | `--at=-487.5,110.05,-577.5 --dir=6 --speed=30` | yes |
| 36 | -122.3, 4.3, 65.7 | 14 | big loss at a low edge | 31.4 → 15.3 | `Ground/Tiles/Tile4_5` | `--at=-127.39,19.86,-37.28 --dir=2 --speed=30` | yes |
| 37 | 11.8, 2.5, 120.2 | 7 | big loss at a low edge | 13.8 → 4.4 | `Ground/Tiles/Tile5_5` | `--at=-52.5,2.34,112.54 --dir=0 --speed=14` | yes |
| 38 | 140.4, 54.7, -255.2 | 26 | big loss at a low edge | 13.2 → 5.6 | `Ground/Tiles/Tile5_3` | `--at=157.5,52.51,-247.23 --dir=5 --speed=0` | yes |
| 39 | -258.3, 70.1, -504.8 | 12 | big loss at a low edge | 13.7 → 2.4 | `FlumeChute/Legs`; `Ground/Tiles/Tile3_1` | `--at=-187.5,70.05,-472.5 --dir=5 --speed=30` | yes |
| 41 | -206.4, 70.1, -401.6 | 9 | big loss at a low edge | 28.7 → 11.6 | `FlumeChute/Legs`; `Ground/Tiles/Tile3_2` | `--at=-217.55,69.69,-412.44 --dir=1 --speed=30` | yes |

The last Dam row is outside the 15 but worth a look: a gap about 2 m wide between the east end of the dam and the canyon wall, the twin of Dam 13. Eight directions did not free the ball, a jump did.


## Tool and checks

`stuck_search.gd` compiled as it was. The ground is one body now, so it names the tile by the place of the touch. New: `--places=` (part A) and `--drawn=` (part B); how to call them stands at the top of the file. No game code or game data was changed.

- `--plant=1`: 4 of 4 PASS in the Dam and in the Flume (nothing planted 0 finds; low edge, pit and hole all found).
- `npm run -s sketch:lint`: pass, 0 findings
- `npm run -s check:node-arch`: passed
- `npm run -s sketch:load -- --base origin/t3/trunk`: 1 changed file loads

`libhorde_stepper` did not load on this Linux; no crowd was part of the proof.

## Open

- Nobody has seen these places. Somebody with a screen should look at Dam 16 and 17 and Flume 10, 13, 14 and 15 first.
- 137 Flume groups that the old report does not name were not ridden with the real ball.
- Lifts, water push and launchers stood still during the search, as in the old one.
