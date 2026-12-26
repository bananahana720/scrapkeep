# Kinetic Pinball Playfields — Audit, Design Catalog & Toybox Prototype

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
  - `EnemyBase._apply_knock()` only replaces horizontal `_knock` if `push.length() > current_knock.length()`, which previously prevented weaker secondary toy hits from redirecting flying enemies. Added narrow public `EnemyBase.redirect_knock()`, `knocked_speed()`, `is_field_capturable()`, `apply_field_velocity()`, and `clear_field_velocity()`.
  - Incrementing `knocks` on every toy rebound automatically re-arms `EnemyBase._wall_slam()` and enemy-to-enemy bowling deduplication keys.
- **Native Weapon Ricochet Synergy:**
  - `Bolts.on_world_hit` runs immediately before `Bolts._glance()`, so Slingshots and Pop Bumpers grant `extra_bounces` and front-hemisphere homing without modifying `bolts.gd`.

---

## 2. Kinetic Playfield Catalog (Zero Decorative Props)

Every playfield element below directly drives both player combat positioning and enemy physics. The **Top 4** are implemented and playable in `sketches/core-loop/scenes/debug/pinball_toybox.tscn`; the remaining 3+ designs are specified for Stage/Park expansion.

### Top 4 Implemented in `scenes/debug/pinball_toybox.tscn`

1. **Giant Pop Bumper (`PopBumperToy` · `pop_bumper_default.tres`)** — *Bounce & Ricochet*
   - Omnidirectional solenoid mushroom bell (`core_radius = 1.65 m`, `trigger_radius = 2.05 m`, `blast_radius = 5.8 m`).
   - Triggers on player contact, enemy contact (accelerating chains), or weapon shot hit (`1.25x` amplified blast + bolt ricochet).
   - Momentum-preserving radial reflection for the player with corner-entrapment escape (`PinballMath.apply_corner_escape`).
2. **Triangular Slingshot (`SlingshotToy` · `slingshot_default.tres`)** — *Bounce & Ricochet*
   - Three-post welded triangular kicker (`face_length = 6.4 m`) with articulated spring-whip elastic bands and `>>>` directional chevrons.
   - Swept-segment face detection prevents 60 m/s tunneling at 60 Hz; preserves player tangent velocity + skate boost, flings enemies across lanes, **force-ricochets player bolts with front-hemisphere homing (`1.45x` damage, `1.35x` speed)**, and bats enemy mortar shells.
3. **Giant Arena Flipper (`ArenaFlipperToy` · `arena_flipper_default.tres`)** — *Launchers & Flippers*
   - `9.0 m` tapered steel bat on a solid hinge post with super-linear lever-arm sweet-spot scaling (`1.0x -> 1.6x` toward the tip).
   - Triggered by integrated floor **Pressure Plate** (with `2.15 m / 2.65 m` spatial hysteresis + 5-segment floor conduit cooldown gauge), elevated **Shot Switch Target** (`PinballShotTarget`, snipeable from across the arena), or fast roll-on **Auto-Spring**.
   - Deterministic `prev_angle -> next_angle` swept-sector hit detection across `60 / 90 / 120 Hz` swats entire enemy squads across the table, vaults riding players into controlled aerials, and bats mortar shells.
4. **Kickout Saucer (`KickoutSaucerToy` · `kickout_saucer_default.tres`)** — *Traps & Diverters*
   - Recessed glowing scoop dish with a rear 110° backstop hood and 5 animated directional floor lane chevrons (`15 m`).
   - Briefly swallows a slow/entering player ball (closed-form critically-damped `add_external_accel`, weapons unlocked, instant jump/boost early breakout) or any capturable enemy, spins & charges (`0.65 s`), and violently cannons them down the glowing lane.
   - Shooting an occupied saucer triggers instant **Overload** (`1.25x` speed, `1.45x` bowling damage). Ejected enemies become living bowling balls with strict per-actor spatial + time re-entry hysteresis.

### Phase 2 Expansion Specs (Designed by Parallel Subagents)

5. **Kinetic Spinner (`PinballSpinnerConfig`)** — *Bounce & Ricochet*
   - Free-spinning brass gantry vane (`4.4 m` wide). Rolling through or shooting it adds angular velocity (up to `540 RPM`, viscous decay `exp(-0.42 * dt)`). Above `150 RPM` it physically swats enemies trying to pass, multiplies scrap drops in a `9.5 m` radius (`1.5x / 2.0x / 2.5x` semaphore flags via `build.give_cogs`), and sends floor conduit pulses every 2 revolutions to shave cooldowns and overcharge linked bumpers and slingshots.
6. **Pneumatic Plunger Pad (`PlungerConfig`)** — *Launchers & Flippers*
   - Recessed spring-loaded coil launcher (`2.4 m` platen over 4 helical springs + side `PinballShotTarget` release latch). Player roll-on launches immediately onto a ballistic arc (`add_velocity`, `drag_compensation = 1.08`) without braking momentum; enemies trigger a `0.25 s` mechanical click-snare before being catapulted along a `KNOCK_DECAY = 16.0`-compensated trajectory into bumpers or high hazards.
7. **Electromagnet Orbit Well (`ElectromagnetWellConfig`) & Lane Diverter Gate (`DiverterGateConfig`)** — *Traps & Diverters*
   - Copper-coil pylon (`11.5 m` enter / `12.6 m` exit hysteresis) that slingshots the player around the pylon via `DamageRule.never_brake()` without stalling, captures up to 8 enemies + bolts + mortar shells into a weight-inverse tangential orbit, and reverses polarity (auto at `2.1 s` or instantly when the coil core is shot!) to fling supercharged projectiles and enemies outward.
   - Shot-flipped **Lane Diverter Gate** (`±30°` hinged steel baffle) dynamically routes saucer/flipper ejections between two distinct playfield lanes.

---

## 3. Running & Tuning the Toybox Prototype

1. Open `sketches/core-loop/scenes/debug/pinball_toybox.tscn` in Godot 4.7.2 and press **F6** (Run Current Scene).
2. Tune any impulse, lift, blast radius, chain multiplier, or cooldown directly in the `.tres` presets under `sketches/core-loop/resources/pinball/`:
   - `pop_bumper_default.tres`
   - `slingshot_default.tres`
   - `arena_flipper_default.tres`
   - `kickout_saucer_default.tres`
3. **Controls:** `WASD` Roll · `Mouse` Aim · `LMB` Shoot Bumpers, Slingshots, Flipper Switches & Saucers · `Space` Jump / Saucer Breakout · `Shift` Boost · `R` Respawn Squad · `T` Add Wave · `F` Reset Ball · `Tab` Toggle HUD.
