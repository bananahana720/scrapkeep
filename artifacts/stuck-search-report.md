# Places where the ball sticks: park_dam and park_flume

A search, not a repair. No game code or game data was changed.

Repeat a place in one command, from the repository root. Put the park and the start from the table at the end:

```
XDG_DATA_HOME="$PWD/artifacts/local/stuck" $GODOT_BIN --headless --audio-driver Dummy --fixed-fps 15 \
  --path sketches/core-loop -s res://tools/qa/stuck_search.gd -- --map=park_dam --at=84.5,1.05,479.5 --dir=1 --speed=30
```

`--dir`: 0 = +x (east), 2 = +z (south), 4 = -x (west), 6 = -z (north), odd numbers between them. `--velocity` starts the ball in the middle of a ride. A line `find: {...}` shows where the ball stuck and what it touched. Other options are at the top of `sketches/core-loop/tools/qa/stuck_search.gd`; `--starts=FILE` writes ground height and slope of every start.

## What was searched

| | Starts | Rides | Finds | Groups | Starts left out |
|---|---|---|---|---|---|
| park_dam | 2,355 | 56,520 | 706 | 83 | 277 too steep, 103 no room for the ball, 1 off the ground |
| park_flume | 7,657 | 183,768 | 1,547 | 206 | 1,328 too steep, 113 no room, 1 off the ground, 9 under the ground |

No ball fell below the ground in either park.

The grid was rolled with copies of the game's own ball in a park that stands still. The top 45 groups (Dam) and 48 groups (Flume) were then rolled again with the real player ball in the running park. The tables hold only places where the real ball did it too, and every start in them gave the find in a freshly started game.

Order: how many rides came from more than 20 m away, weighted by distance to a drawn ride line. "Rides" counts finds in the group.

## Dam: the 20 worst

| # | Place (x, y, z) | Rides | What happens (rides) | What holds the ball | Start that repeats it | Start ground, slope | Cause (my view) |
|---|---|---|---|---|---|---|---|
| 1 | 98, 1.0, 494 | 130 | big loss on a slanted face 125, stops in a notch 5 | `PipeWorks/old_runner` (pipe_works.gd); `PipeWorks/wall_west_north` (pipe_works.gd) | `--at=84.5,1.05,479.5 --dir=1 --speed=30` | 0.0 m, 0° | The square collision box round the old wheel and the wall leave a gap one ball wide. The ball wedges in it. |
| 2 | 90, 1.1, 555 | 51 | big loss at a low edge 51 | `PipeWorks/grate_slide` (pipe_works.gd); `PipeWorks/hall_race` (pipe_works.gd) | `--at=99.5,1.05,569.5 --dir=5 --speed=30` | 0.0 m, 0° | Open edge of the channel floor, about 0.4 m high and flat-fronted. The ball neither climbs it nor slides along it. |
| 3 | 98, 1.1, 552 | 37 | stops in a notch 22, big loss at a low edge 14, trapped 1 | `Destructibles/Destructible_hall_door_out` (destructibles.gd); `PipeWorks/grate_slide` (pipe_works.gd) | `--at=114.5,1.05,539.5 --dir=4 --speed=30` | 0.0 m, 0° | Low edge and underside of the slide beside the hall door. The ball runs under it and stops. |
| 4 | 146, 148, -402 | 37 | stops at a low edge 37 | `Stage1/Ground/Tiles/Tile5_2` (park_terrain.gd); `Stage1/ParkRows/Park_intake_headworks/Collider` (row in park_dam.json, built by park_recipes.gd) | `--at=129.5,143.22,-390.18 --dir=7 --speed=14` | 142.2 m, 18° | Pocket between a 1.8 m concrete ledge and the bank behind it. The ball stops in the corner. |
| 5 | -21, 0.5, 583 | 33 | big loss at a low edge 33 | `PipeWorks/return_wall` (pipe_works.gd); `Stage1/Ground/Tiles/Tile4_8` (park_terrain.gd) | `--at=-20.48,0.52,584.46 --dir=4 --speed=30` | -0.5 m, 2° | Foot of the curved return wall, met from its back; the curve leans over the ball and presses it down. |
| 6 | 77, 1.5, 540 | 22 | big loss at a low edge 22 | `PipeWorks/hall_race` (pipe_works.gd); `Stage1/Ground/Tiles/Tile5_8` (park_terrain.gd) | `--at=69.5,1.05,539.5 --dir=1 --speed=30` | 0.0 m, 0° | Open edge of the channel floor, about 0.4 m high and flat-fronted. The ball neither climbs it nor slides along it. |
| 7 | -15, -0.1, 570 | 14 | big loss at a low edge 13, trapped 1 | `PipeWorks/return_wall` (pipe_works.gd); `Stage1/Ground/Tiles/Tile4_8` (park_terrain.gd) | `--at=-20.81,-0.44,555.03 --dir=1 --speed=0 --velocity=8.53,0.08,10.49` | mid-ride | Foot of the curved return wall, met from its back; the curve leans over the ball and presses it down. |
| 8 | 126, 4.9, 413 | 15 | stops on a slope 15 | `PipeWorks/red_ramp` (pipe_works.gd); `Stage1/Ground/Tiles/Tile5_7` (park_terrain.gd) | `--at=129.5,2.02,434.5 --dir=6 --speed=30` | 1.0 m, 0° | The ground rises under the ramp. The ball jams between the ground and the underside of the ramp. |
| 9 | 53, 1.0, 480 | 15 | big loss at a low edge 15 | `Stage1/Ground/Tiles/Tile5_7` (park_terrain.gd); `Stage1/Ground/Tiles/Tile5_8` (park_terrain.gd) | `--at=54.33,0.51,434.45 --dir=2 --speed=30` | -0.5 m, 10° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 10 | 91, 1.1, 532 | 6 | big loss at a low edge 6 | `PipeWorks/hall_race` (pipe_works.gd); `Stage1/Ground/Tiles/Tile5_8` (park_terrain.gd) | `--at=114.5,20.95,494.5 --dir=3 --speed=14` | 19.9 m, 0° | Open edge of the channel floor, about 0.4 m high and flat-fronted. The ball neither climbs it nor slides along it. |
| 11 | 141, 8.2, 406 | 9 | big loss at a low edge 9 | `PipeWorks/red_ramp` (pipe_works.gd); `Stage1/Ground/Tiles/Tile5_7` (park_terrain.gd) | `--at=144.5,8.54,404.91 --dir=4 --speed=30` | 7.6 m, 23° | Side edge of the ramp plate, at half ball height. |
| 12 | -24, 0.9, 589 | 8 | big loss at a low edge 8 | `PipeWorks/return_wall` (pipe_works.gd); `Stage1/Ground/Tiles/Tile4_8` (park_terrain.gd) | `--at=84.59,31.29,629.0 --dir=4 --speed=14` | 30.4 m, 29° | Foot of the curved return wall, met from its back; the curve leans over the ball and presses it down. |
| 13 | -201, 99, 624 | 21 | trapped 12, stops, nothing in front 9 | `Stage1/Ground/Tiles/Tile3_8` (park_terrain.gd); `Stage1/ParkRows/Landmark_spillway_dam/Collider` (row in park_dam.json, built by park_recipes.gd) | `--at=-200.5,101.05,644.5 --dir=6 --speed=30` | 100.0 m, 0° | REAL TRAP. Gap 2 m wide and over 40 m deep between the west end of the dam and the canyon wall. No direction and no jump frees the ball. |
| 14 | 119, 7.3, 408 | 7 | big loss at a low edge 7 | `PipeWorks/red_ramp` (pipe_works.gd); `Stage1/Ground/Tiles/Tile5_7` (park_terrain.gd) | `--at=114.5,8.54,404.91 --dir=0 --speed=14` | 7.6 m, 23° | Side edge of the ramp plate, at half ball height. |
| 15 | -86, 1.2, 442 | 5 | big loss at a low edge 5 | `Stage1/Ground/Tiles/Tile4_7` (park_terrain.gd) | `--at=-80.5,66.4,269.92 --dir=2 --speed=0` | 65.4 m, 24° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 16 | -44, 114, -127 | 6 | big loss at a low edge 6 | `Stage1/Ground/Tiles/Tile4_4` (park_terrain.gd) | `--at=-50.24,116.11,-150.56 --dir=2 --speed=0` | 115.1 m, 15° | Step between two flat parts of the collision ground; no wall stands there. |
| 17 | -50, 106, 107 | 9 | big loss at a low edge 9 | `Stage1/Ground/Tiles/Tile4_5` (park_terrain.gd) | `--at=-50.5,104.43,104.54 --dir=2 --speed=30` | 103.4 m, 2° | Step between two flat parts of the collision ground; no wall stands there. |
| 18 | -23, -0.6, 517 | 5 | stops in a notch 5 | `Destructibles/Destructible_window_yard_box_3` (destructibles.gd); `Stage1/Ground/Tiles/Tile4_8` (park_terrain.gd) | `--at=-21.77,-0.8,516.94 --dir=6 --speed=0 --velocity=-2.11,0.04,-0.22` | mid-ride | Notch between a yard box and the bank. |
| 19 | 119, 1.4, 495 | 3 | big loss at a low edge 3 | `PipeWorks/hall_race` (pipe_works.gd); `PipeWorks/red_ramp` (pipe_works.gd) | `--at=129.5,15.05,494.5 --dir=4 --speed=0` | 14.0 m, 0° | Channel edge meets the foot of the ramp and makes a corner. |
| 20 | 253, 102, 544 | 6 | big loss at a low edge 6 | `Stage1/Ground/Tiles/Tile6_8` (park_terrain.gd) | `--at=204.5,101.05,464.5 --dir=1 --speed=30` | 100.0 m, 0° | Step between two flat parts of the collision ground; no wall stands there. |

Number 13 is the only real trap that was found and confirmed in the Dam. It stands low because it is far from every drawn way.

## Flume: the 20 worst

| # | Place (x, y, z) | Rides | What happens (rides) | What holds the ball | Start that repeats it | Start ground, slope | Cause (my view) |
|---|---|---|---|---|---|---|---|
| 1 | -176, 19, -13 | 57 | big loss at a low edge 57 | `Stage2/Ground/Tiles/Tile3_4` (park_terrain.gd) | `--at=-172.5,29.07,-67.3 --dir=2 --speed=30` | 28.0 m, 11° | Side of a trestle hollow: tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 2 | -62, 0.3, 166 | 39 | big loss at a low edge 39 | `Stage2/Ground/Tiles/Tile4_6` (park_terrain.gd) | `--at=-67.5,2.36,112.5 --dir=2 --speed=0` | 1.3 m, 0° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 3 | -34, 1.4, 220 | 35 | big loss at a low edge 35 | `Stage2/Ground/Tiles/Tile4_6` (park_terrain.gd) | `--at=-37.5,2.34,112.54 --dir=2 --speed=30` | 1.3 m, 2° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 4 | -58, 1.1, 172 | 33 | big loss at a low edge 33 | `Stage2/Ground/Tiles/Tile4_6` (park_terrain.gd) | `--at=-52.5,-0.06,172.54 --dir=4 --speed=30` | -1.1 m, 2° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 5 | -205, 70, -383 | 28 | stops, nothing in front 12, big loss on a slanted face 9, trapped 7 | `FlumeChute/Deck` (flume_chute.gd); `Stage2/Ground/Tiles/Tile3_2` (park_terrain.gd) | `--at=-213.29,70.0,-401.88 --dir=2 --speed=0 --velocity=5.32,0.0,14.22` | mid-ride | The low end of the chute hangs just above the ground. The ball runs under it and jams against the underside. |
| 6 | -202, 70, -472 | 47 | big loss at a low edge 47 | `FlumeChute/Legs` (flume_chute.gd); `Stage2/Ground/Tiles/Tile3_2` (park_terrain.gd) | `--at=-202.5,70.05,-472.5 --dir=0 --speed=14` | 69.0 m, 0° | Slanted foot of a chute leg. The leg is solid, so a stop is fair; the glancing touch costs more than it should. |
| 7 | -110, 3.4, 87 | 35 | big loss at a low edge 35 | `Stage2/Ground/Tiles/Tile4_5` (park_terrain.gd) | `--at=-112.5,4.13,67.54 --dir=2 --speed=30` | 3.1 m, 2° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 8 | -70, 1.2, 152 | 24 | big loss at a low edge 24 | `Stage2/Ground/Tiles/Tile4_5` (park_terrain.gd) | `--at=-97.5,5.93,22.54 --dir=2 --speed=30` | 4.9 m, 2° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 9 | -82, 3.2, 132 | 23 | big loss at a low edge 23 | `Stage2/Ground/Tiles/Tile4_5` (park_terrain.gd) | `--at=-82.42,3.1,127.5 --dir=2 --speed=30` | 2.0 m, 5° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 10 | -317, 49, -220 | 26 | stops in a notch 26 | `Stage2/Ground/Tiles/Tile3_3` (park_terrain.gd) | `--at=-307.5,66.95,-307.4 --dir=2 --speed=0` | 65.9 m, 6° | Stepped rock face makes a sharp notch. The ball stops in it. |
| 11 | 116, 24, 16 | 18 | big loss at a low edge 18 | `Stage2/Ground/Tiles/Tile5_5` (park_terrain.gd) | `--at=112.62,17.26,97.74 --dir=6 --speed=30` | 16.2 m, 15° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 12 | -269, 70, -534 | 27 | big loss at a low edge 27 | `FlumeChute/Legs` (flume_chute.gd); `Stage2/Ground/Tiles/Tile3_1` (park_terrain.gd) | `--at=-262.5,70.05,-547.5 --dir=3 --speed=30` | 69.0 m, 0° | Slanted foot of a chute leg. The leg is solid, so a stop is fair; the glancing touch costs more than it should. |
| 13 | -24, 5.4, 52 | 36 | big loss at a low edge 32, stops at a low edge 4 | `Stage2/Ground/Tiles/Tile4_5` (park_terrain.gd) | `--at=-7.56,4.24,67.57 --dir=5 --speed=30` | 3.2 m, 5° | Rough hummocky ground on the gorge side. The ball can stop on it. |
| 14 | 120, 70, -457 | 71 | big loss at a low edge 71 | `Stage2/Ground/Tiles/Tile5_2` (park_terrain.gd) | `--at=127.5,70.05,-457.5 --dir=4 --speed=30` | 69.0 m, 0° | Edge of the sunk ground under the trestle wall: a step in the collision ground. |
| 15 | -14, 3.9, 76 | 35 | big loss at a low edge 35 | `Stage2/Ground/Tiles/Tile4_5` (park_terrain.gd) | `--at=-7.56,4.24,67.57 --dir=3 --speed=0` | 3.2 m, 5° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 16 | -260, 45, -141 | 24 | big loss at a low edge 24 | `Stage2/Ground/Tiles/Tile3_4` (park_terrain.gd) | `--at=-262.5,46.11,-157.46 --dir=2 --speed=30` | 45.1 m, 2° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 17 | -104, 3.1, 96 | 20 | big loss at a low edge 20 | `Stage2/Ground/Tiles/Tile4_5` (park_terrain.gd) | `--at=-112.4,21.57,-52.24 --dir=2 --speed=0` | 20.6 m, 15° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 18 | -309, 70, -531 | 27 | big loss at a low edge 27 | `FlumeChute/Legs` (flume_chute.gd); `Stage2/Ground/Tiles/Tile3_1` (park_terrain.gd) | `--at=-322.5,70.05,-532.5 --dir=0 --speed=14` | 69.0 m, 0° | Slanted foot of a chute leg. The leg is solid, so a stop is fair; the glancing touch costs more than it should. |
| 19 | -94, 3.3, 112 | 12 | big loss at a low edge 12 | `Stage2/Ground/Tiles/Tile4_5` (park_terrain.gd) | `--at=-82.46,2.73,112.44 --dir=4 --speed=30` | 1.7 m, 4° | Tooth in the collision ground at the foot of a steep bank: one 2 m triangle stands up about 0.5-1 m in front of the slope. |
| 20 | -248, 70, -500 | 25 | big loss at a low edge 25 | `FlumeChute/Legs` (flume_chute.gd); `Stage2/Ground/Tiles/Tile3_1` (park_terrain.gd) | `--at=-247.5,70.05,-487.5 --dir=6 --speed=30` | 69.0 m, 0° | Slanted foot of a chute leg. The leg is solid, so a stop is fair; the glancing touch costs more than it should. |

Most Flume places have one cause: the collision ground (a height map with 2 m squares) has single triangles that stand out at the foot of steep banks. Steep rock is drawn by a separate skin, so somebody with a screen must check whether a player can see these teeth.

One more, rank 31 in the Flume: a corner of the spillway break room wall and the siphon board holds the ball at -91, 24, 151 (11 rides). `--at=-97.38,22.42,142.53 --dir=2 --speed=0` showed it in the replay.

## Found with the copied ball, not with the real one

The real ball mostly breaks or passes these. Not counted above.

Dam:

- 143, 94, 201: `Destructibles/Destructible_lip_tank_chock_1` (destructibles.gd); `Destructibles/Destructible_lip_tank_chock_4` (destructibles.gd), 43 rides
- 17, 107, 2.8: `Destructibles/Destructible_slot_plank_1` (destructibles.gd); `Stage1/Ground/Tiles/Tile5_5` (park_terrain.gd), 32 rides
- 139, 124, -215: `Destructibles/Destructible_headrace_bar_4` (destructibles.gd); `Destructibles/Destructible_headrace_bar_5` (destructibles.gd), 33 rides
- 117, 124, -215: `Destructibles/Destructible_headrace_bar_1` (destructibles.gd); `Destructibles/Destructible_headrace_bar_2` (destructibles.gd), 18 rides
- 5.8, -2.8, 427: `Stage1/Ground/Tiles/Tile5_7` (park_terrain.gd), 12 rides
- -15, 0.2, 578: `PipeWorks/return_wall` (pipe_works.gd); `Stage1/Ground/Tiles/Tile4_8` (park_terrain.gd), 7 rides
- 18, 106, 13: `Destructibles/Destructible_slot_plank_2` (destructibles.gd); `Destructibles/Destructible_slot_plank_3` (destructibles.gd), 10 rides
- 130, 15, 391: `Destructibles/Destructible_lip_rail` (destructibles.gd); `Stage1/Ground/Tiles/Tile5_7` (park_terrain.gd), 7 rides
- 246, 105, 617: `Stage1/Ground/Tiles/Tile6_8` (park_terrain.gd), 9 rides
- 45, 122, -264: `Destructibles/Destructible_dam_relay_drums` (destructibles.gd), 3 rides
- 21, 106, 20: `Destructibles/Destructible_slot_plank_4` (destructibles.gd); `Stage1/Ground/Tiles/Tile5_5` (park_terrain.gd), 1 rides
- 14, 106, 23: `Destructibles/Destructible_slot_plank_5` (destructibles.gd); `Stage1/Ground/Tiles/Tile5_5` (park_terrain.gd), 1 rides
- 129, 106, 36: `Destructibles/Destructible_headrace_rail` (destructibles.gd), 1 rides

Flume:

- 41, -8.7, 290: `Destructible_wasteway_log_1` (destructibles.gd); `Stage2/Ground/Tiles/Tile5_6` (park_terrain.gd), 14 rides
- -237, 31, -16: ground tile Tile3_4, 27 rides. The replay showed it once; nine rides in fresh games did not.

## Not covered

- Moving lifts, water push and launchers during the grid search (the park stood still).
- Groups below the replayed ones, with the real ball: 38 in the Dam, 158 in the Flume.
- Places that need the harpoon to get out. The jump was tested only where the ball was trapped.
- Anything that needs a picture.

## Proof of the tool

`--plant=1` puts faults into the real park. All PASS in both parks:

| Planted | park_dam | park_flume |
|---|---|---|
| nothing | 0 finds in 24 rides | 0 finds in 24 rides |
| low edge | 6 | 6 |
| pit | 35 finds, 11 of them "trapped" | 39 finds, 15 of them "trapped" |
| hole in the ground | 24 finds, 22 of them "below" | 24 finds, 22 of them "below" |

Copied ball against real ball, 24 rides each: same end in 23 (Dam) and 22 (Flume). The other two Flume rides were put back by the game.
