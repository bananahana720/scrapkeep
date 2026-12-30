---
name: verify-stuck-places
description: Send robot players through Scrapkeep's parks to find places where the ball gets stuck, wedged, hangs in the air or falls through the ground, then look at each place and fix it. Use after changing ground, walls, props, ramps, gates, collision or movement, and when asked to hunt for stuck spots, holes or softlocks.
---

# Find the places where a ball gets caught

Set up as in the `verify` skill, step 1.

## 1. Send the robots

```
node scripts/robots.mjs --parks 1 --seconds 60                  the park you changed
node scripts/robots.mjs --parks 1,2,3,4,5,6 --seeds 1,2         a full round, for the background
```

They play without a picture, in the parks a player gets. Four robots of 60 seconds took five minutes in the cloud, so run a round in the background, and nothing drawn beside it. `penned` means the ball kept rolling but did not leave a small circle for 25 seconds; a locked yard and the Warden's fight do not count. The list shows the worst place first: what happened, where, how often, and which robots. Exit 0 means the robots played, not that the park is clean; read the list. Exit 3 means a robot crashed: read its `play.log` first, that is a finding too.

No finding is weak proof. Robots prefer the road, so run more `--seeds` and `--kinds random` before you call a park clean.

## 2. Ask the shapes themselves

These try edges no robot happened to touch. Run them from `sketches/core-loop` with an own absolute `XDG_DATA_HOME` under `artifacts/local/`; the first lines of each file name the options and whether it needs a drawn run.

The parks' map names, from 1 to 6: `park_dam`, `park_flume`, `park_pit`, `park_sinkhole`, `park_islands`, `park_crown`. Check that a sweep names the pieces it tried: a filter that matches nothing also reports no faults.

- `tools/qa/snag_sweep.gd` rolls a ball against every solid thing and lists the edges that take its speed.
- `tools/qa/invisible_walls.gd` and `tools/qa/collision_sweep.gd` list solids that nobody sees.
- `tools/qa/drawn_without_body.gd` lists ground that is drawn but holds no ball.

## 3. Look before you fix

A robot may also wait on purpose or play badly, so each place is only a lead. The list prints how to go there: start `agent-play.mjs` in that park, then `act --at=x,z,heading`. Look around, then play there: roll in slowly and fast, jump, and try to get out. Without a graphics card a park's picture loses the solid world; go by `--debug` there (place and speed after each act) and leave the look for a PC. Decide: a real trap, a robot's mistake, or a place meant to hold the ball.

It is a real trap when a player who rolls and jumps does not get out within a few seconds, or a rolling ball loses speed on something they cannot see.

## 4. Fix one place at a time

The ground gives way, never the ball: do not slow, steer or place the ball, and do not touch the camera. A solid thing lower than the ball lies flush, or keeps 95 % of the ball's speed, or breaks. Moving the layout needs `npm run park:bake`.

## 5. Prove it

1. Run the same command again: same parks, seeds, kinds and seconds. The place must be gone and no new one there. A robot plays differently once the ground changes, so its absence alone is not proof.
2. Roll into the place yourself with `agent-play.mjs`, from the direction the robot came, slow and fast. Look at the pictures.
3. Add a test that fails on the old shape, if the fault could come back.

Report every place: fixed, robot's mistake, or left open, with its position.
