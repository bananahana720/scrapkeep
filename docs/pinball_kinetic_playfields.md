# Kinetic pinball pieces: physics audit, the arena flipper and ideas

## 1. Physics & Geometry Audit Summary

Audited against Scrapkeep `t3/trunk` (`sketches/core-loop/`):

- **Collision Layers & Geometry:**
  - Layer 1 (`WORLD_MASK = 1`): Solid `StaticBody3D` world geometry checked by `RigidBall`, `Bolts` raycasts, `Projectile` cover rays, and `BallRules.world_face()` (required for `EnemyBase._wall_slam()`).
  - Layer 2: `RigidBall` (`mass = 6.0`, `RADIUS = 1.0`, `gravity = 26.0`, `cruise = 14.0`, `physics_ticks_per_second = 90`).
  - Layer 3: `EnemyBase` (`CharacterBody3D`, `GRAVITY = 26.0`, `KNOCK_DECAY = 16.0`, `WALL_SLAM_SPEED = 8.0`).
- **Player Momentum & Impulse Contract:**
  - `DamageRule.shove()` strips backward force above `KEEP_SPEED = 6.0 m/s` (ideal for pass-through drums like `FenderRun`, too restrictive for solid rebound bumpers).
  - Kinetic toys use `PlayerBall.add_velocity(dv)` + `PlayerBall.match_roll()` (with explicit speed floor `post_speed >= max(pre_speed, min_exit_speed)` so slow balls get punched harder and fast rolling balls never lose momentum) and `PlayerBall.add_external_accel()` (zero `set_velocity_now()`, zero camera clamping).
- **Enemy Knockback & Pinball Chain Gaps Closed:**
  - `EnemyBase._apply_knock()` only replaces horizontal `_knock` if `push.length() > current_knock.length()`, which previously prevented weaker secondary toy hits from redirecting flying enemies. Added narrow public `EnemyBase.redirect_knock()`, `knocked_speed()`, `apply_field_velocity()`, and `clear_field_velocity()`.
  - Incrementing `knocks` on every toy rebound automatically re-arms `EnemyBase._wall_slam()` and enemy-to-enemy bowling deduplication keys.

---

## 2. Pieces

Every piece drives both where the player stands and how enemies fly.

### The arena flipper (`ArenaFlipperToy`), playable in `src/dev/pinball_toybox.tscn`

   - `9.0 m` tapered steel bat on a solid hinge post with super-linear lever-arm sweet-spot scaling (`1.0x -> 1.6x` toward the tip).
   - Triggered by integrated floor **Pressure Plate** (with `2.15 m / 2.65 m` spatial hysteresis + 5-segment floor conduit cooldown gauge), elevated **Shot Switch Target** (`PinballShotTarget`, snipeable from across the arena), or fast roll-on **Auto-Spring**.
   - Deterministic `prev_angle -> next_angle` swept-sector hit detection across `60 / 90 / 120 Hz` swats entire enemy squads across the table, vaults riding players into controlled aerials, and bats mortar shells.

### Ideas, not built

1. **Kinetic Spinner (`PinballSpinnerConfig`)** — *Bounce & Ricochet*
   - Free-spinning brass gantry vane (`4.4 m` wide). Rolling through or shooting it adds angular velocity (up to `540 RPM`, viscous decay `exp(-0.42 * dt)`). Above `150 RPM` it physically swats enemies trying to pass, multiplies scrap drops in a `9.5 m` radius (`1.5x / 2.0x / 2.5x` semaphore flags via `build.give_cogs`).
2. **Pneumatic Plunger Pad (`PlungerConfig`)** — *Launchers & Flippers*
   - Recessed spring-loaded coil launcher (`2.4 m` platen over 4 helical springs + side `PinballShotTarget` release latch). Player roll-on launches immediately onto a ballistic arc (`add_velocity`, `drag_compensation = 1.08`) without braking momentum; enemies trigger a `0.25 s` mechanical click-snare before being catapulted along a `KNOCK_DECAY = 16.0`-compensated trajectory into walls or high hazards.
3. **Electromagnet Orbit Well (`ElectromagnetWellConfig`) & Lane Diverter Gate (`DiverterGateConfig`)** — *Traps & Diverters*
   - Copper-coil pylon (`11.5 m` enter / `12.6 m` exit hysteresis) that slingshots the player around the pylon via `DamageRule.never_brake()` without stalling, captures up to 8 enemies + bolts + mortar shells into a weight-inverse tangential orbit, and reverses polarity (auto at `2.1 s` or instantly when the coil core is shot!) to fling supercharged projectiles and enemies outward.
   - Shot-flipped **Lane Diverter Gate** (`±30°` hinged steel baffle) dynamically routes flipper throws between two distinct playfield lanes.

---

## 3. Running the flipper's test bowl

Open `sketches/core-loop/src/dev/pinball_toybox.tscn` in Godot 4.7.2 and press **F6**, or run `pinball` in the developer console. The numbers are in `src/world/pinball/arena_flipper_config.gd`. The screen lists the keys.
