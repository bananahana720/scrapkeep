# The river never slows a ball

**For a player:** After the Warden, a ball the water has fetched keeps its speed when it is thrown. The water only turns a fast ball toward the way out. Thrown the other way, the ball rolls freely until it is slower than 1.5 m/s. Both parks share one rule and one strength (14 m/s, 16 m/s2); the Dam yard had 10 and 9. The code is in `dam_ride.gd`.

**One exception:** a ball nobody threw is still held when it slides back off a bank, up to 14 m/s. Without this, resting balls stayed in the Dam's dip. A slow sideways knock on a ball the water already carries can look like a bounce and is held too.

**Resting balls**, 286 starts per park, old against new: Dam 192 / 208 arrive, Flume 171 / 175, sooner on average. Two that arrived before did not in that one run.

**Tests**
- `river_never_slows_test` (new; 60, 90, 120 Hz): PASS (858 checks). Old formula planted: FAIL (149 of 268). Throw check off: FAIL (70 of 268).
- `exit_ball_test`: PASS (121 checks) at each rate. Wider sets: one red, a 45 m/s ball at the Dam, same with the old code.
- `flume_exit`, `dam_ride`, `dam_ride_dry`, `dam_warden`, `river_objective`: PASS.
- **`ride_aim_test`: FAIL (4), `world_launch_test`: FAIL (2)**, with the same numbers on the old code. Not fixed.
- `world_momentum_test`: FAIL (1 of 331), same on the old code.
- `sketch:lint` 0 findings; `sketch:load` loads all, but lists removed names in tests not touched here.

**Open**
- The river's own current in the shallows before the Dam still brakes a ball thrown back. Not changed.
- The import wrote no stamp: the engine aborts on exit. The native crowd library does not load here.
- Somebody with a screen should look at the faster pull in the Dam yard.
