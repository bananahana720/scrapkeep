# The Pit Warden wakes on purpose

Branch `claude/pit-wake-on-purpose`, code at a13ed5d84.

**For the player:** the fight starts only when the ball climbs a ramp's upper half, touches a plate, or rams the cage at 8 m/s or more. Rolling by, lying near him or shooting starts nothing and costs him nothing. A shot at the sleeper shakes his cage, taps, and shows the arrow over the nearer plate. After Continue he is awake, but has all four pieces again, as before.

**Tests:**
- pit_wake: 51/51 at 60 and at 120 ticks, Continue 6/6. Planted old distance rule: 24 red. Shots wake, nothing saved, drifting wakes: each red.
- pit_fight 74/74 (in parts), pit_crowd 15/15, pit_reads 37/37 at 60, 90 and 120, pit_lens 8/8, pit_ramp 5/5, run_continue_warden 46/46.
- park_warden_wiring: pass; it now also wakes the sleeper with the ball at his place.
- Bot, two play styles: starts the fight at 20 s and 186 s, wins both.

**Where "near" started something:** the fight (130 m; the 42 m ring, wider in overtime); a hit from any distance; falling ore (80 m). These now wait until he is awake. Left alone: his name card (about 147 m), the yard crew (190 m), its sentry (310 m), other jobs' markers hidden close to him.

**Not proven, open:**
- warden_guard_goes and warden_peace_kinds are not on this branch, trunk or main: not run.
- 10 of 60 random straight rolls still wake him: 7 through the cage, 3 up a ramp.
- stage_locks: 1 red ("one rack stands on the road"), the same on the old code.
- The import's second pass crashed, so it has no stamp. The fast crowd library did not load.
- Someone with a screen must judge whether the arrow is seen from far away.
