# Core-loop contracts

This file is the seam between the spine and the five modules: the four from wave 2 (combat, build, presentation, world) and the wave-4 boss. [DEMO-SPEC.md](DEMO-SPEC.md) owns the demo's progression rules: heft, plating, the Warden, cores, the codex and the run log. This file owns the seams that carry them. The spine builds the run, owns movement, flow and the shared records, and hands one context object to each module. Modules talk to the spine and to each other only through that context and the `GameEvents` bus. A module never loads, calls or edits a file in another module's folder.

## Ownership

| Owner | May edit | Tests |
| --- | --- | --- |
| Writer A, combat and classes | `src/combat/**` | `tests/combat_*.gd` |
| Writer B, build and growth | `src/build/**` | `tests/build_*.gd` |
| Writer C, audio and feel | `src/presentation/**` | `tests/presentation_*.gd` |
| Writer D, events and stages | `src/world/**` | `tests/world_*.gd` |
| Writer E, the boss (wave 4) | `src/boss/**` | `tests/boss_*.gd` |
| Spine (frozen) | everything else: `project.godot`, `main.tscn`, `.gitignore`, `README.md`, this file, `DEMO-SPEC.md`, `src/game.gd`, `src/core/**`, `src/movement/**`, `src/ui/**`, `tests/spine_*.gd`, `tests/doubles/**` | `tests/spine_*.gd` |

`DESIGN-NOTES.md` has one section per owner. Each writer appends only inside its own section, so the module branches merge without conflicts.

A module needs a spine change, such as a new signal, a new camera hook, a field note or a README line? Put the exact request in the handoff under "requested shared-file changes". The coordinator applies it at integration. Do not edit spine files on a module branch.

Each module folder holds one entry script with `setup(ctx)`: `combat/combat.gd`, `build/build.gd`, `presentation/presentation.gd` and `world/world.gd`. The entry script extends `Node`. The root adds it as a child and calls `setup(ctx)` once, in this fixed order:

1. `world`, which must set `ctx.terrain`.
2. `combat`, which must set `ctx.spawner`.
3. `build`, which sets `ctx.build`.
4. `boss` (`src/boss/boss.gd`), which sets `ctx.boss`. It is set up only when the file exists (`ResourceLoader.exists`), so the run works without it and ends on the summary after stage 3.
5. `presentation`.

`game.gd` asserts that `ctx.terrain` and `ctx.spawner` are set. The codex (`ctx.codex`) exists before any module is set up, so modules can declare their entries in `setup`. The flow starts after every present module is set up. Everything in a module folder may be replaced wholesale, as long as the entry script keeps its path and its obligations below.

## Rules every module follows

- Talk through `ctx` and `GameEvents` only. Do not `preload` another module's files.
- Change run state only through the `run` mutators. Each mutator publishes its own fact, so do not emit `scrap_collected`, `scrap_lost`, `part_gained`, `player_hit`, `player_died`, `enemy_killed`, `milestone_won`, `heft_class_changed` or `core_gained` yourself. The same goes for the codex: call its mutators, and never emit `synergy_discovered` or `interaction_found` directly.
- Emit only the signals your row in the signal table names.
- A signal reports a committed result and applies nothing (TADR-008). Resolve an outcome once, then publish it. Presentation reads the publication.
- Momentum is sacred. Nothing a module does may stop or slow the ball in a way the player did not cause. Pickups, gates, fabricators and launches work at speed. `spine_run_test.gd` measures the gate and the launch, and the integration review looks for any other blocker.
- A foreseen, telegraphed cost from the player's own performance is allowed; an unforeseen stop is not.
- Every new mechanic names in its DESIGN-NOTES line the stage demand it serves (Warden, event, vault, boss phase) and the principle it strains; a mechanic that serves none is parked, not built.
- Heft never changes RigidBody mass, radius, torque or air control. It scales punch, which combat reads; the ball handles the same at every heft (`spine_heft_test.gd`).
- An enemy records its kill (`run.record_kill`) on the same tick its HP reaches 0, and a crushed or killed enemy drops its collision layer on that tick, so nothing solid lingers where a kill already happened.
- Honour `ctx.calm`. While it is true, spawn nothing on your own schedule and apply no world pushes. The spine's momentum tests depend on it. The spawner itself does not check `calm`; callers that spawn on their own schedule do.
- **Stage content runs only in a stage.** Stage content means the director, the flood cycle and its pushes, stage events, the scrap field, fabricators, vaults and stage enemies. It runs only while `ctx.flow.in_stage()` is true, which covers `stage`, `beacon`, `gates` and `launch`.
- **Player-side work runs in play.** Player weapons, build synergies and presentation run while `ctx.flow.in_play()` is true, which adds the boss arena.
- **Stand down on `stage_content_cleared`.** Flow publishes `stage_content_cleared(reason)` on entering the arena, with the reason `arena`, and on each arena retry, with the reason `arena_retry`. Each module then clears its stage content at once, whatever the reason:
  - combat clears stage enemies, which means every node in the groups `enemy`, `enemy_shot` and `telegraph`. The clear runs before the boss module's `enter_arena` on entry and on each retry, so the boss spawns its own pieces after it;
  - world stops its director and flood and parks the stage maps. Parking hides the stage maps and disables their collision until the next `stage_entered`;
  - build clears pickups and fabricators.

  Arena kills pay no scrap from the scrap field, because the scrap field is stage content. The boss module grants any arena scrap itself through `run.add_scrap`.
- Reset on `stage_entered(stage, retry)`. Clear stage content: enemies, gates, events and pickups. Rebuild it for `stage`. After a retry the run state is already restored, so recompute anything derived from `ctx.run.parts`. Flow takes the stage-start checkpoint before it publishes `stage_entered`, so anything a module grants inside that handler is play within the stage, and a retry takes it back.
- Add world children under `ctx.root`.
- Build owns all tuning mods. It calls `tuning.clear_mods()` on every recompute and reapplies every part. Keys that are not F1 sliders (`weapon_damage`, `weapon_rate`, `weapon_range`, `turret_damage` and any similar key) are read with `tuning.mod(key)`, never `tuning.f(key)`.

## The context (`src/core/context.gd`)

| Field | Type | Meaning |
| --- | --- | --- |
| `events` | `GameEvents` node | the bus |
| `run` | `RunState` | the run record; mutators below |
| `tuning` | `Tuning` | movement knobs; `f(key)`, `base(key)`, `set_mod(key, x)`, `mod(key)`, `clear_mods()`, `boost_cooldown_scale` |
| `player` | `PlayerBall` | the ball; hooks below |
| `camera` | `ChaseCamera` | the camera; hooks below |
| `flow` | flow node | read-only: `in_play()`, `in_stage()`, `state_name()`, `stage()`, `stage_def()`, `objective_text()`, `sealed`, `warden`, `punch_now()`, `warden_plating()`, `death_cause`, `death_tip` |
| `terrain` | set by world | the terrain API below |
| `spawner` | set by combat | the spawner API below |
| `build` | set by build | the build module; read it through `has_method`. `build_module()` also reads a build that stored itself with `ctx.set_meta("build", self)` |
| `codex` | `Codex` node | the codex registry below |
| `boss` | set by boss | the boss module; flow calls `enter_arena(entry_velocity)` on it |
| `root` | `Node3D` | parent for world children |
| `rng` | `RandomNumberGenerator` | the run's one seeded stream (seed 20260926) |
| `calm` | `bool` | tests set it; no own-schedule spawns, no world pushes |
| `aim_origin()`, `aim_forward()` | `Vector3` | the camera's centre ray |
| `heading()` | `Vector3` | the level direction the player faces (the view's yaw, no pitch, unit length); the read side of `camera.snap(heading)`. Simulation code calls this, never the camera's basis |
| `hit_stop(seconds)` | method | a short freeze for weight; capped at 60 ms, never stacks, only in play |

Flow states, as `state_name()` returns them: `title`, `class_select`, `stage`, `beacon`, `gates`, `launch`, `boss`, `victory`, `summary` and `dead`. `in_play()` is true for `stage`, `beacon`, `gates`, `launch` and `boss`.

`stage_def()` returns the current row of `src/core/stage_defs.gd`, with these fields:

- `stage`, `name`.
- `threat` (a multiplier) and `event_mix` (event id to weight).
- `scrap_density` (a multiplier).
- `beacon_seconds` and `beacon_radius`, used only by the unsealed presence path.
- `warden_plating` (45, 80, 140), `warden_hp` (800, 2200, 7500) and `warden_hint` (the objective line's last sentence). Every Warden fights on the posture rule; the plating fight, its `warden_fight` key and the lessons were retired by F6 (2026-10-04). `warden_lesson` stays in the rows as `""` and nothing reads it.

Every number there is a starting value; tuning edits `stage_defs.gd`, the heft constants in `run_state.gd` and the part catalogue.

## Run state (`src/core/run_state.gd`)

| Call | Effect | Publishes |
| --- | --- | --- |
| `add_scrap(amount, at)` | adds to mass and to the `scrap` tally; never to `cogs` | `scrap_collected(amount, at, total)`, then `heft_class_changed` if the class rose |
| `add_cogs(amount)` | adds to the `cogs` wallet only; mass, heft and procs are unchanged | nothing |
| `spend_cogs(amount) -> bool` | spends cogs if affordable; short of the price, or a negative amount, spends nothing; mass is unchanged | nothing (the part it buys publishes `part_gained`) |
| `spend_scrap(amount) -> bool` | spends the old `scrap` tally if affordable; only world devices whose `cost` is `scrap` still call it | nothing |
| `lose_scrap(amount, at, cause) -> int` | lowers mass by `amount` (not below 0) and the wallet by what it holds; returns the mass taken | `scrap_lost(taken, at, wallet_total, cause)`, then `heft_class_dropped` if the class fell |
| `add_part(part_id, source)` | appends to `parts` | `part_gained(part_id, source)`, then `heft_class_changed` if the class rose |
| `add_core(source, at)` | adds a stage-scoped bonus core | `core_gained(source, at, count)` |
| `set_max_hp(value)` | new ceiling; a raise heals by the gain | nothing |
| `heal(amount)` | heals up to the ceiling | nothing |
| `damage(amount, source)` | lowers HP | `player_hit(amount, source)`, then `player_died` at 0 |
| `record_kill(kind, at, scrap_value)` | counts a kill | `enemy_killed(kind, at, scrap_value)` |
| `record_milestone(event_id)` | counts an event won | `milestone_won(event_id)` |

These fields and methods are readable:

- `class_def`, a `ClassDef` resource with `id`, `display_name`, `weapon_id`, `special_id`, `color` and `pitch`.
- `death_save_hook` (Callable() -> the hull to live on at, or 0.0 when no earned save is held; run once per lethal hit before `player_died`), the `death_saved(hp)` signal it raises and the `death_save_spent` run-doc field (once per run, survives a save and Continue, never goes back to false), like `ward_hook` and `deflect_hook` beside it in `run_state.gd`.
- `run_id`, `stage`, `hp`, `max_hp`, `cogs` (the spend wallet), `scrap` (the old wallet, now a tally nothing in build spends), `mass`, `parts` (an array of part ids, one entry per stack), `bonus_cores`, `kills`, `events_won`, `run_time`, `stage_time` and `retries`.
- `heft()`, which is `1 + mass * HEFT_PER_MASS + HEFT_PER_PART * parts.size()`, currently `1 + mass/450 + 0.2 * parts.size()`.
- `heft_class()`, which returns 1 to 5 (classes start at heft 1.0, 1.5, 2.2, 3.2 and 4.6), and `heft_progress()`, the share of the way to the next class.
- `gate_tier_bonus()`, which returns 0, 1 or 2 for 0, 1 or 2+ bonus cores. Build reads it when it builds its offers.
- `RunState.roman(n)`, a class numeral for display.

Only flow calls `begin`, `enter_stage`, `snapshot`, `restore`, `use_stage_start` and `advance`.

Cogs (CG1) are the only build currency: Moss's shelf, hook, reroll and charge cells, the drive-through fabricators, and sell-back all move `cogs` through `spend_cogs` and `add_cogs`, priced from the one table `Fabricators.COG_PRICES`. Damage, theft (`lose_scrap`), wear and `recover_mass` never change `cogs`. A scrap piece the magnet takes calls `add_scrap(1, at)`; a gear calls `add_cogs(value)` with no proc and no `scrap_collected` (`scrap_field.cog_values`).

The stage-start snapshot holds `max_hp`, `hp`, `scrap`, `cogs`, `mass`, `bonus_cores`, `parts`, `kills`, `events_won`, the entry position, the entry velocity and the camera yaw. A retry restores all of them, and it changes the heft class silently, with no stinger. The run also keeps the first start of each stage, which `flow.replay_stage(index)` restores. Bonus cores reset when a stage begins. Anything a module derives from parts, such as tuning mods or max HP, must be recomputable from `run.parts`. Make that recompute idempotent. `tuning.clear_mods()` followed by reapplying every part is the pattern.

## GameEvents signals (`src/core/game_events.gd`)

Every signal has a row in `event_kinds.gd` keyed by its name. `spine_event_kinds_test.gd` fails if one is missing, if a row has no sound, or if an objective uses the word "optional".

| Signal | Arguments | Emitted by | Meaning |
| --- | --- | --- | --- |
| `run_started` | `class_id: String` | spine flow | a run began |
| `flow_changed` | `state: String` | spine flow | the flow state changed |
| `stage_entered` | `stage: int, retry: bool` | spine flow | a stage began or was retried; reset stage content now |
| `stage_cleared` | `stage: int` | spine flow | the launch flight ended and the stage is done |
| `run_ended` | `won: bool` | spine flow | the run finished (summary) |
| `death_saved` | `hp: float` | `run_state` | the earned save caught a lethal hit; flow writes `death_save_spent` to the entrance doc (`_on_death_saved`) |
| `beacon_charge_changed` | `fraction: float` | spine flow | beacon charge, 0 to 1; while sealed, the share of the Warden broken; exactly `1.0` once per stage when the gates open |
| `beacon_unsealed` | `stage: int` | spine flow | the Warden broke; the gates open wherever the ball is |
| `warden_sighted` | `stage: int` | spine flow | the ball first comes within `SIGHT_SHARE` (3.5) times the beacon ring's radius of the sealed Warden, before any engagement, once per stage attempt; intro lines and reveal cards play here and clear at `warden_engaged` |
| `warden_engaged` | `stage: int` | spine flow | first sealed ring entry or first strike on the Warden, once per stage attempt |
| `stage_content_cleared` | `reason: String` | spine flow | stage content must stand down now (reason `arena` on entering the boss arena, `arena_retry` on retrying it); quiet, priority 0 |
| `scrap_collected` | `amount: int, at: Vector3, total: int` | `run.add_scrap` | scrap taken |
| `scrap_lost` | `amount: int, at: Vector3, total: int, cause: String` | `run.lose_scrap` | mass taken (a crane theft); total is the wallet |
| `part_gained` | `part_id: String, source: String` | `run.add_part` | a part was added; source is `gate`, `fabricator`, `vault`, `milestone` or similar |
| `heft_class_changed` | `heft_class: int, heft: float` | run mutators | the heft class rose (never on a restore); sound `class_up` |
| `heft_class_dropped` | `heft_class: int, heft: float` | run mutators | the heft class fell after a theft (never on a restore); sound `class_down` |
| `core_gained` | `source: String, at: Vector3, count: int` | `run.add_core` | a bonus core; count is this stage's total |
| `player_hit` | `amount: float, source: String` | `run.damage` | the player took damage |
| `player_died` | none | `run.damage` | HP reached zero |
| `enemy_killed` | `kind: String, at: Vector3, scrap_value: int` | `run.record_kill` | an enemy died; kind `warden` unseals the beacon |
| `milestone_won` | `event_id: String` | `run.record_milestone` | a participatory event was won |
| `synergy_discovered` | `synergy_id: String, category: String, first_time: bool` | `codex.mark_discovered` | a named codex entry fired for the first time this run; first_time means the saved codex had never seen it |
| `interaction_found` | `description: String` | `codex.mark_found` | an unnamed interaction fired for the first time this run |
| `jumped` | `air: bool` | spine ball | a jump; air is the double jump |
| `boosted` | `direction: Vector3` | spine ball | the ground boost fired |
| `dashed` | `direction: Vector3` | spine ball | the air dash fired |
| `landed` | `impact: float` | spine ball | a hard landing, in m/s of fall |
| `bumped` | `at: Vector3, normal: Vector3, speed: float` | spine ball | the ball met a world face that is not a floor (wall, cliff, structure side, ceiling) at `speed` m/s of closing, at least `Contact.BUMP_MIN_SPEED`, at most once per `Contact.BUMP_GAP_S`; `normal` points face to ball |
| `slammed` | `at: Vector3, strength: float, flatness: float` | spine ball | a slam landed; flatness 1 is flat ground |
| `grapple_fired` | `anchor: Vector3` | spine ball | the hook attached |
| `grapple_released` | none | spine ball | the hook let go |
| `mounted` | `at: Vector3, banked_speed: float` | spine ball | a pylon was planted; banked_speed is the speed it arrived with |
| `dismounted` | `velocity: Vector3` | spine ball | left the pylon; the velocity is the slingshot, zero for an E drop |
| `enemy_spawned` | `enemy: Node3D, kind: String` | A | an enemy entered the stage |
| `enemy_struck` | `enemy: Node3D, kind: String, force: float` | A (from `strike`) | a resolved hit; kind is `stomp`, `ram`, `slam`, `arc`, `turret`, `runner` or `synergy` (a build synergy's shockwave, shrapnel, frost ring or blade: resolved as the damage given, never a landing, so no weak point that takes a slam takes it) |
| `enemy_walled` | `enemy: Node3D, at: Vector3, normal: Vector3, speed: float` | the enemy itself (`enemy.gd` `_wall_slam`) | a knock threw the enemy into a world face at `speed` m/s into it, at least `Contact.WALL_SLAM_SPEED`; it staggers, once per knock; presentation only: the knock, the body's path and the damage are unchanged |
| `strike_deflected` | `enemy: Node3D, kind: String, punch: float, plating: float` | A | a hit below plating chipped for 20% |
| `shot_fired` | `weapon_id: String, from: Vector3, to: Vector3` | A | a weapon fired; the segment it drew |
| `special_used` | `special_id: String, at: Vector3` | A | a class special fired |
| `slot_selected` | `slot: String, reason: String` | spine ball (`player_ball._route_slots`) | the skill bar's selection changed; reason `pick`, or the snap back's cause: `cast`, `deselect`, `cancel`, `swap`, `timeout`, `ultimate`, `reset` |
| `slot_cast` | `slot: String, ability_id: String, at: Vector3` | A | slot 2 or 3 committed a cast; the player's router snaps the selection back on it |
| `line_skill_loaded` | `ability_id: String, seconds: float` | A | a line skill cast with no line standing loaded the next bite |
| `line_skill_fired` | `ability_id: String, target: Node3D, at: Vector3, on: String` | A | the line skill fired along the line; on is `body` or `world`; target is null on the world |
| `line_skill_expired` | `ability_id: String` | A | a load ran out with no bite; nothing is refunded |
| `active_fired` | `active_id: String, at: Vector3, count: int` | A (`src/combat/actives`) | F fired the racked active; count is the pieces it launched (rockets in a volley) |
| `ultimate_ready` | `ultimate_id: String` | ultimate (`src/combat/ultimate.gd`, wave P-B B3) | the meter reached full |
| `ultimate_started` | `ultimate_id: String, path: String, from: Vector3, to: Vector3, seconds: float` | ultimate | Q committed a planned path; seconds is wind-up plus flight |
| `ultimate_peak` | `ultimate_id: String, at: Vector3` | ultimate | the flight's middle beat |
| `ultimate_landed` | `ultimate_id: String, at: Vector3, hits: int, damage: float` | ultimate | the landing strike resolved |
| `ultimate_cancelled` | `ultimate_id: String, reason: String, refunded: bool` | ultimate | `recall`, `bail`, `stage` or `death` |
| `reward_offered` | `offers: Array` | B | gates are open or moved; offer records below |
| `reward_chosen` | `part_id: String` | B | a gate was taken, after `run.add_part`; an active offer's id (`active:` + active id, `src/combat/actives/active_offers.gd`, --actives on) is racked instead and never added as a part |
| `element_resolved` | `element_id: String, material_id: String, behaviour: String, at: Vector3` | B | an element met a material (TADR-009); C picks the sound by behaviour (freeze, electrify, shatter) |
| `event_announced` | `event_id: String, seconds_until: float, at: Vector3` | D | a stage event is coming; `at` is where it lands, `Vector3.INF` for one with no single place |
| `event_started` | `event_id: String` | D | it is live |
| `event_ended` | `event_id: String, outcome: String` | D | outcome is `won`, `lost` or `passed` (for ambient events) |
| `event_progress` | `event_id: String, fraction: float` | D | a live participatory event's own progress, 0 to 1, from its model (Hold the Relay: share held; Surge Run: gates taken; Scrap Stampede: hits on the hauler); published on its first live tick, then whenever it has moved at least 0.01, and on reaching 1, before its `event_ended`; quiet, priority 0 (presentation drives the event's music from it and plays no cue) |
| `launched` | `velocity: Vector3` | D | the ball was launched toward the next stage |
| `pressure_changed` | `pressure: float` | D | director pressure, 0 to 1, for music layers |
| `threat_rose` | `tier: int` | D | the director's time tier rose (clamped at +2) |
| `boss_arena_entered` | none | E | the ball is in the arena; the music's Brindle set starts |
| `boss_phase_changed` | `phase: int, name: String` | E | Brindle's phase and its name: 1 to 3 by hull health, then 4, `chase`, for the eject-scooter chase. The HUD toast capitalizes the name. The run log keeps the highest phase |
| `boss_attack_telegraphed` | `attack_id: String, seconds_until: float` | E | an attack is committed and will land in seconds_until |
| `boss_weak_point_hit` | `point_id: String` | E | a strike landed on a weak point (a magnet, a cap, the scooter) |
| `boss_defeated` | none | E | Brindle is beaten; flow enters `victory`, then the summary |

### The Warden, gate and launch handshake

1. **The Warden seals the beacon.**
   - **Spawning.** In play (`not ctx.calm`, or `flow.force_warden` in tests), flow spawns one through `ctx.spawner.spawn_enemy("warden", ctx.terrain.beacon_point(stage))` right after `stage_entered`.
   - **Charge.** Rolling into the ring marks the beacon engaged but adds no charge. Every tick the charge shown is `1 - ctx.spawner.integrity_of(warden)`, capped at 0.99, so `1.0` is only ever published by the unseal.
   - **Unseal.** When `enemy_killed` arrives with kind `warden` and it is this stage's Warden, flow emits `beacon_unsealed(stage)`, enters `gates` and emits `beacon_charge_changed(1.0)`, wherever the ball is. "This stage's Warden" means `integrity_of(warden)` reads 0, or, for a spawner without `integrity_of`, the kill happened within 6 m of where it stood.
   - **Vanished Warden.** If the Warden leaves the tree with no kill recorded, flow unseals the same way, warns once, and adds a `warden_vanished` anomaly to the run log. If the spawner returns no Warden, or the stage is calm, the stage stays on the unsealed presence path: circling inside the ring charges it over `beacon_seconds`, then flow enters `gates` and emits `beacon_charge_changed(1.0)`.
2. B opens its gates and emits `reward_offered(offers)`. Each offer is a Dictionary with these keys: `part_id: String`, `at: Vector3` (the gate's ground centre), `facing: Vector3` (the way through, flat and unit length) and `width: float`. B reads `ctx.run.gate_tier_bonus()` when it builds the offers. B emits `reward_offered` again whenever the gates move. `spine_run_test.gd` drives the ball through `offers[0]` using these records.
3. When the ball rolls through a gate, B calls `run.add_part(id, "gate")` (or, for an active offer, racks it with `combat.actives.take(id, at)`), then emits `reward_chosen(id)`.
4. D launches the ball and emits `launched(velocity)`. D may launch from inside its own `reward_chosen` handler, before flow has heard `reward_chosen`. Flow accepts a launch in either `gates` or `launch`.
5. Flow counts `LAUNCH_FLIGHT` (0.6 s) of flight, emits `stage_cleared`, then enters the next stage. The entry keeps the ball's horizontal speed exactly, turns it onto the new stage's entry heading, keeps the vertical part, and drops the ball in from 14 m above the spawn. After stage 3 it emits `run_ended(true)` instead.

The launch must keep horizontal speed within 15%. Raising a slow ball to a floor speed counts as a gift, not a cost.

## event_kinds schema (`src/core/event_kinds.gd`)

`ROWS[signal_name]` is a Dictionary with these fields:

| Field | Values | Used by |
| --- | --- | --- |
| `group` | `movement`, `combat`, `economy`, `flow`, `event` | music and VFX families |
| `color` | a `Color` from `palette.gd` | HUD, VFX, legend |
| `shape` | `ring`, `diamond`, `square`, `chevron`, `arrow`, `burst`, `bar`, `star`, `cross`, `wave`, `core`, `none` | VFX and HUD glyphs, so colour never carries a fact alone |
| `sound` | a sound id, never empty | C's synth bank; kinds may share an id |
| `hud` | toast wording or `""`; placeholders `{stage}`, `{part}`, `{event}`, `{class}`, `{name}` | HUD toasts |
| `objective` | standing objective wording or `""`; placeholders `{distance}`, `{percent}`, `{punch}`, `{plating}`, `{hint}`; never the word "optional" | the objective line |
| `priority` | 0 ambient, 1 feedback, 2 notable (toast), 3 critical (big toast, stinger on the beat) | HUD, audio mix |

`CODEX_CATEGORIES[category]` gives each codex category a `label`, `color` and `shape`, and says whether it is `reserved` (`npc` and `coop` are, until the demo has either). The Tab codex pages, a discovery banner and a Found line all read it.

Helpers: `EventKinds.row(kind)`, `color(kind)`, `priority(kind)`, `hud(kind, fields)`, `objective(kind, fields)`, `category(id)`, and `TOAST_PRIORITY` (2). C bakes one sound per distinct `sound` id. To change a row, send a shared-file request.

## Spawner API (combat, `ctx.spawner`)

Per-kind stats, transformer ids and `register_part` are documented in `src/combat/README.md`.

- `spawn_enemy(kind: String, at: Vector3, affix_id := "", perch := Vector3.INF, health_scale: float = 1.0) -> Node3D`. `health_scale` multiplies the health the enemy would otherwise spawn with (the Stocktake yard's count 6 and later). The kinds are `chaser`, `lobber`, `miniboss`, `warden` and `vault`, and A may add more. The call adds the enemy under `ctx.root`, wires its damage to `run.damage` and its death to `run.record_kill`, and emits `enemy_spawned`. It does not check `ctx.calm`.
- `strike(enemy: Node3D, kind: String, force: float)` resolves one hit into damage against plating and emits `enemy_struck`, plus `strike_deflected` below plating. The spine calls it for ball contacts: `stomp` (force is fall speed), `ram` (force is speed, at the cruise tier or above) and `slam` (force is knockback after falloff). Combat's own weapons call it too.
- `punch_now() -> float` is the punch the player would land now: ram punch at the ball's planar speed from the cruise tier up, or the current weapon's per-hit damage, whichever is larger.
- `plating_of(enemy) -> float`.
- `shred_of(enemy) -> float` is how much plating that enemy's landed hits have stripped for now; `plating_of`, `resolve`, `would_crush` and the tint already subtract it, floored at 0.
- `integrity_of(enemy) -> float` is HP over max HP, or 1.0 for an invalid enemy.
- `would_crush(enemy, kind, force) -> bool` is true when the enemy has no plating and the hit would kill it.

The spine calls all of these defensively (`has_method`). The fallbacks are integrity 1.0, punch 0, plating 0 and would_crush false. The one exception is the objective line, which shows the stage's `warden_plating` when the spawner cannot say.

### Special cues (`src/combat/special_cues.gd`)

The four kill-first specials (Foreman, Dispatcher, Splitter, Linker) each have a presence loop, a tell and a death sting. A body is a special by its `kind`, a `special` meta or its `elite_affix` meta. `spawn_enemy` calls `SpecialCues.attach(enemy)` before it emits `enemy_spawned`, which gives the body a `special_tell(moment: String)` signal if it has none; a body built outside `spawn_enemy` calls `attach` itself first. Presence and death need no call: `audio.gd` and `machine_fx.gd` start presence on `enemy_spawned` and play the death on the body's `died`. A Splitter rammed at ground level says so with `rammed_at_ground` (a property or a method) or a truthy `split` meta before it dies; sound and effects both read it through `SpecialCues.rammed`. A behaviour calls `SpecialCues.tell(self)` on the tell's first frame and does not emit `special_tell("tell")` itself: the hook emits it once, and `audio.gd` (sound), `special_rig.gd` (clip) and `machine_fx.gd` (effects) all start from that emit, on that frame. It returns "" with a warning for a body nobody listens to. Other moments (the Linker's `cut`) the body emits itself. Sound ids are `<special>_<moment>`, loaded by `sfx_bank.gd` from `assets/audio/specials/`; the audio gate counts a missing one as a placeholder.

Every enemy is in group `enemy`, is on physics layer 3, and implements `knock(direction: Vector3, force: float)` and `flash()`. The ball calls those two for contact physics, so collisions have weight whatever combat does with the damage.

## Terrain API (world, `ctx.terrain`)

Instance methods the spine and other modules may call:

- `height(x, z) -> float`
- `floor_height(x, z) -> float` (height with no overlay down: the ground a ball under an overlay's sheet stands on; the fall rescue reads it)
- `drop_point(x, z, clearance) -> Vector3`
- `top_surface(x, z, radius := 0.0) -> Dictionary` returns `{"point", "normal"}` for the surface a ball rolling at (x, z) stands on now. Only faces built for the stage that nothing moves every tick or breaks count: the stage's ground tiles and its placed park rows' decks and props, plus landed overlay sheets and cave roofs, which count through `height()`. These never count: a moving body, a row the placer marks as moving (`ParkRecipes.moves`, the hanging isle), a destructible, a contraption's door or lift, an activity's device or cache, a Dispatcher's mast and an ice slab. A row an event swaps out counts while it is in place and stops counting once it is parked. With no such face over `height()`, it answers `height()` and its slope. With a `radius`, the normal is the plane fitted to the surface over a disc of that radius, and the point lies on that plane under (x, z), lowered to the disc's lowest sample so a flat disc set there floats nowhere. It returns `{}` while the stage's rows are still placing, or within 2 physics frames of `use()` bringing the stage up or of `surface_moved()`, so the caller asks again on a later tick. With no scene tree it answers `height()` and its slope.
- `surface_moved()` is called by `event_ground.gd` wherever an event moves the current stage's ground: a swap lands or reverts, or a collapse's sheet or a cave roof steps. Terrain then emits `surface_changed`, and anything seated with `top_surface` asks again; activities re-seats its lore plates this way.
- `spawn_point(stage) -> Vector3`
- `entry_heading(stage) -> Vector3` (flat, unit length)
- `beacon_point(stage) -> Vector3` (on the ground; the Warden spawns here on every map)
- `scrap_lines(stage) -> Array` (each entry is `[Vector2 from, Vector2 to]` on the ground plane)
- `scrap_trail(stage) -> Dictionary` (`{points, spacing_m, phrase, rest, gaps}`: the line scrap is laid along to the beat, with no gears or hoops; empty for a stage with none)
- `contains(point) -> bool`
- `rescue_point(near) -> Vector3`
- `material_at(point: Vector3) -> Dictionary`, which returns `{"material": "water" | "concrete" | "sand", "surface_y": float}` or `{}` where unknown. The Dictionary is the settled shape, because ice needs the surface height. D implements it. Until it does, build falls back to `build.register_material("water", provider)`.

Flow calls `spawn_point`, `entry_heading` and `beacon_point` right after `stage_entered`. If D swaps the geometry per stage, do it synchronously inside the `stage_entered` handler. The world layer is physics layer 1; the grapple, pylon and camera all read it.

## Camera hooks (`src/movement/chase_camera.gd`)

- `shoulder_target: float` (0 to 1). Combat sets it: 1 while mounted, 0 otherwise. The rig eases `shoulder_blend` toward it, shortens the arm to 4.2 m and shifts the ball left of the crosshair.
- `punch_fov(amount_degrees, time)` adds field of view that bleeds away over `time`, capped at 20 degrees.
- `kick(direction: Vector3, amount)` knocks the camera along a world direction, and it springs back.
- `shake(amount, time = 0.4)` shakes the camera; the strongest shake wins.
- `motion_scale: float` (0 to 1) is the viewer's Screen shake comfort. Juice sets it; the camera multiplies every punch, kick and shake by it, its own landing shake included.
- `aim_origin()`, `aim_forward()`, `yaw_basis()` and `yaw` are read-only for modules. A module that wants the facing direction calls `ctx.heading()`, not `yaw_basis()`.

Juice follows the player's actions and must never hide the next threat. Keep punches and shakes short.

## Ball hooks (`src/movement/player_ball.gd`)

- `juice_node() -> Node3D` belongs to presentation. It follows the ball and never rotates. Scale it for squash and stretch, and parent trails or speed lines to it. The spine never writes it.
- `pod_mount() -> Node3D` sits beside the juice node and takes only its position, never its basis. The cockpit pod parents here, so squash, stretch and heft never scale the pilot (MOTION-SPEC row 204).
- `roll_node() -> Node3D` rolls with the ball's surface. Parent anything that should stick to the ball there, such as accreted scrap (B). The drawn outline stays the collider's size at every heft class (DECISIONS, 22 Oct, fixed outline).
- `pylon_node() -> Node3D` is the drawn pylon, for plant and eject animation.
- `builtin_squash: bool` is the spine's landing squash. Presentation sets it false when it draws its own.
- `speed_tier() -> int` (0 walk, 1 cruise, 2 fast, 3 blazing), `speed_fraction() -> float`, `shown_position()`, `planar_velocity()`, `ball_position()`.
- `state` (`BallState`: `velocity`, `grounded`, `contact_normal`, `impact`, `tier`) and `kit` (`AugmentKit`: `mounted`, `mount_banked`, `mount_point`, `mount_normal`, `hooked`, `gliding`, `slamming`) are read-only.
- `intent` holds this tick's input. Combat reads `fire_pressed`, `fire_held` and `special_pressed`. The spine fills it.
- `touch_body(body, normal = Vector3.ZERO)` reports a contact the ball's own `enemy_touched` never sees, such as a boss weak part outside the `enemy` group, and runs the ordinary contact. `normal` points from the body to the ball, full 3D; omitted or zero, it is derived as RigidBall derives it, so a drop from above stomps; a given normal is normalized. A freed body is ignored.
- `add_external_accel(accel)` adds a push in m/s², accumulated per physics tick and spent once. It does nothing while the ball is planted, mounted or frozen, and `set_frozen(true)` and `reset_to` drop any push already handed over, so a killing blow's shove never reaches the retry. Its users:
  - the world, for the flood;
  - combat, for the shove of a committed, telegraphed hit;
  - the Warden pulse.

  A foreseen shove is an allowed performance cost. To turn a velocity change into an acceleration, divide it by the physics step actually run (the `delta` your `_physics_process` receives), never by `physics_ticks_per_second`: hit-stop changes `Engine.time_scale`, which would otherwise scale the push.
- `set_velocity_now(velocity)` sets velocity. Only D's launch uses it. The launch calls it every tick during the flight, as a rail, not once.
- `smash_landing: Node3D` is the enemy a harpoon smash is landing on, set for the whole of that landing's contact and shockwave strikes and null otherwise. Combat reads it to tell a smash from an ordinary contact; nothing else writes it.
- `crush_check` (a Callable) is wired by `game.gd` to `ctx.spawner.would_crush`. A bow sensor a metre past the shell asks it for each enemy met from the cruise tier up. On yes, the ball ignores that enemy for 0.3 s and reports one `ram` strike, with no knock, shockwave or hit-stop.

## Flow seams (`src/core/flow.gd`)

- `force_warden` is a test knob: it seals calm stages.
- **The boss flow.**
  - **Arena entry.** After stage 3's launch flight, flow emits `stage_cleared(3)`. If `ctx.boss` exists it then enters `boss`, calls `ctx.boss.enter_arena(entry_velocity)` with the ball's velocity, and keeps an arena-entry checkpoint (the stage-3-end snapshot) once the call returns. The boss module builds its arena under `ctx.root`, places the ball keeping that velocity (entry must keep speed within 15%), and emits `boss_arena_entered`. The world's terrain API and the stage fall rescue are not used in the arena; the arena rescue (E's `floor_y()` and `rescue_point()`, below) is.
  - **Win.** `boss_defeated` in `boss` leads to `victory` for 2.5 s (plus the boss's rout and sign-on flourishes' hold, at most 2.0 s more, from `flow.victory_plan`; the victory card waits over the world while the rout plays), then the summary and `run_ended(true)`.
  - **Death.** A death in `boss` leads to `dead` only in a storeless flow (tests and bots); a store-bearing game ends the run on the summary. In a storeless flow, holding R in play restores the arena-entry checkpoint and calls `enter_arena` again; on the storeless death screen R does nothing, T calls `replay_stage(3)` and restores the first stage-3 start the run kept, and N starts a new run.
  - **Boss seams.** The boss module sets `ctx.flow.boss_active` and `ctx.flow.boss_plating` (hull plating 120) on entry. The storeless death screen reads `boss_active` for offering T; its words are the run's `death_cause` and `death_tip`, as RUN OVER's are. `flow.in_arena` is read-only.
  - **Live boss reads (owner: E).** The boss module implements `live_plating() -> float`, the plating of whatever stands in the way right now (150 in a charge, 0 in a stun, the scooter's in the chase), and `objective_text() -> String`, the objective for the current phase ("" to use the standing one). Flow reads both through `boss_plating_now()` for the objective line. Without them flow falls back to `boss_plating` and the standing objective.
  - **Arena fall rescue (owner: E, the boss module).** The boss module implements `floor_y() -> float` and `rescue_point() -> Vector3`. Every tick in `boss`, flow checks the ball against `floor_y()`. Below it, flow puts the ball at `rescue_point()` keeping its horizontal speed, with no damage, like the stage rescue. If the boss module lacks either method, flow warns once and uses 40 m below the arena-entry checkpoint as the floor and the entry position as the landing.
- `discovery_burst(at)` grants 20 scrap times the stage at a discovery. The codex calls it, once per entry per run.

## Codex (`src/core/codex.gd`, `ctx.codex`)

The codex is saved to `user://codex.json` with the keys `discovered` (ids), `found` (descriptions) and `found_categories`. It is the demo's only meta-progression. Storage failures never throw: the codex keeps working in memory and sets `last_error`.

- An entry declared with an unknown category is not registered, and the codex warns once. Discovering an undeclared id also warns once, and the id files under `build` everywhere: the bus fact, the log line and the pages.
- A retry rewinds the run to the stage start, burst scrap included. The codex rewinds with it: entries first discovered or found during the retried attempt can fire again, and pay their burst again. The saved codex is never rewound.
- The arena is its own attempt. On `stage_content_cleared("arena")` the codex sets the stage-3 attempt aside; on `"arena_retry"` it rewinds only what the fight discovered. A T replay (`stage_entered` with retry) rewinds both.
- An owner calls `mark_discovered` every time its entry fires and leaves the once-per-attempt rule to the codex; a local once-per-run guard would keep a rewound entry from firing again and drop it from the run log.

- `declare({id, category, name, hint, clue, text})` registers an entry at setup, and a repeat declare is harmless. The categories are `build` (owned by B), `world` (owned by D), `enemy` (owned by A), and the reserved `npc` and `coop`.
- `mark_discovered(id, at := Vector3.ZERO, participants := ["player"]) -> bool` is called by the entry's owner every time it fires. The first call in a run publishes `synergy_discovered(id, category, first_time)`, grants the treasure burst at `at` and appends a line to `user://codex-log.ndjson`. It returns whether the saved codex had never seen the entry.
- `mark_found(text, category := "world", participants := ["player"]) -> bool` does the same for an unnamed interaction, publishing `interaction_found(text)`.
- `file_note(id) -> bool` files a lore plate's field note: it makes the note known as `mark_known` does, adding it to the run's list and the codex log, then publishes `lore_found(id)` the first time the profile has it. It returns whether the note was new, and it grants no burst.
- The read API is `known(id)`, `discovered()`, `found()`, `found_category(text)`, `discovered_this_run()`, `name_of(id)`, `entries(category := "")`, which returns `{id, category, name, known, hint, clue, text}` records, and `completion(category)`, from 0 to 1.

Each codex log line holds `kind`, `run_id`, `stage`, `stage_ticks`, `category`, `id` or `text`, `participants`, `parts` and `heft`.

## Run log (`src/core/run_log.gd`)

At every death and at the end of a run, the spine appends one cumulative record to `user://runs.ndjson`. It shares the codex log's `run_id`. The record holds:

- `run_id`, `class` and `outcome` (`won`, `lost`, `died` or `abandoned`).
- `stages`, one entry per stage with `stage`, `ticks_to_warden_engaged` (the stage clock at `warden_engaged`), `ticks_to_warden_break`, `heft_at_exit`, `part_ids_at_exit`, `bonus_cores`, `deaths` (each `{x, y, z, ticks}`), `events_joined` and `events_won`.
- `codex`, the ids discovered this run.
- `brindle_phase_reached`, which stays null until wave 4 sets it.
- `arena`, present once the arena is entered: `entries` (entry plus each arena retry) and `deaths`, each `{x, y, z, ticks, run_ticks, phase}` with `ticks` on the arena clock, `run_ticks` on the run's and `phase` Brindle's. Arena deaths are never filed under stage 3.
- `anomalies`, the seam faults the run met (`{stage, kind, ticks}`, such as `warden_vanished`).
- `flow_share` (the fraction of measured ticks at speed tier 2 or above, null before any measured tick), `dead_stops`, `bites` (`line_state_changed` `latched_body`), `smashes` (`smash_lands`), `breaks` (`broke`, a count per cause, `unspecified` when the cause is empty), `verb_fails` (`verb_failed`, a count per verb) and `prompts_shown` (`prompt_shown`, one per key prompt drawn, counted on its rising edge). Flow share and dead stops come from `RunLog.Traversal`, fed from each stage's start to its Warden engagement and accumulated across stages and retries; the detector restarts at each stage entry. Definitions are in `design-v3/TRAVERSAL.md`. The chain record (`design-v3/HOOK-CHAIN.md`) adds `chains` (one `{links, pivots, combo, paid}` per `chain_end`, read from the last row of `player.chain.finished`), `best_combo` (the largest combo at a `chain_end`) and `misses` (`chain_miss`); all three count in the arena as bites and smashes do. The smash damage record adds `smash_damage` (the damage delivered by smash landings, read from combat's delivered-damage ledger between the landing's first `enemy_struck` and `smash_lands`) and `smash_damage_by_fight` (one slot per Warden fight, opened at `warden_engaged` or the arena's entry and closed at `stage_cleared` or death; a smash outside a fight counts in the total only); both count in the arena.
- `events_joined` lists an event only when the ball entered it: `event_started` for a member of `EventDirector.PARTICIPATORY` (`scrap_stampede`, `surge_run`, `hold_the_relay`). Timer events (the flood, the dust squall, terrain changes) no longer count, and the altar and the cache publish other signals and are not counted.

The record comes from bus signals and run state only. Records are cumulative and a run with retries writes several, so a reader takes the last line per `run_id`. Within a stage record, `deaths` accumulate across retries, and `ticks_to_warden_break` is the latest attempt's. A run that moved on since its last line and is then left, because a new run starts or the game closes, gets one last line with outcome `abandoned` and `abandoned_in` (`stage` or `arena`); that line and the `arena` block are how a reader sees a run that stopped in the arena or mid-stage.

## UI regions (`src/ui/screen_regions.gd`)

During play the screen is four horizontal bands, as shares of the visible height, and nothing drawn in one band reaches another:

| Band | Height | Holds |
| --- | --- | --- |
| `top` | 0 to 14% | screen titles, the objective line with its core pips, the run status |
| `toasts` | 15 to 29% | notable facts, at most 2 at once, and the hold-R restart meter |
| `prompts` | 62 to 84%, 6% side margins | world-attached prompts such as fabricators |
| `bottom` | 86 to 100% | the HUD: speed, heft and the key hints |

- The middle between `toasts` and `prompts` is the play view and the reticle. A reward gate's name is not a band prompt: it is the gate's own `WorldPrompt` (`owner_placed`, `src/build/reward_gates.gd`), which the gate positions every frame at its own crossbar point, 6 px under it, centred on the gate's column. It is never slotted, moved aside or clamped to a band or a shared row, and the HUD neither places nor hides it. **One exception:** a name never draws in the top band, because the HUD's cards are above it (the name is a Label under a 3D node, drawn beneath the HUD's canvas layer): when the crossbar point is inside the top band, the name moves straight down its own gate's column to the band's lower edge, never sideways, and returns to the crossbar point once that is below the band. Names hide while the game is not in play (the run ended, a menu paused the game). One type size (`WorldPrompt.SIGN_NAME_SIZE`, a cap height of 14 px or more on a 1280x720 window). The fit is `RewardGates.fit_names`, a pure rule over screen numbers. A gate's room is the distance to the nearest other gate's column less 12 px. A name wider than its room takes two rows (split at the space nearest its middle) before anything hides. If two names still overlap, the gate farther from the ball hides its name only (a tie on distance, in 1 m steps, goes to the gate already shown, then the lower index). A shown name hides as soon as it overlaps another shown name at all, and a hidden name returns only with 32 px clear. A name on two rows goes back to one row only with 16 px to spare. So a pixel of camera sway cannot flip the layout. When the ball crosses a symmetric row's centre line the name follows the nearer gate once the ball is clearly nearer it (distance compared in 1 m steps, the gate already shown wins a tie): one swap per crossing, never a flicker. The effect lines (the first detail line and any star line) show whole or not at all, only under a one-row name and only when they fit the room (16 px to spare to come back).
- A toast whose words are already showing is not repeated; the showing one stays up for another full beat.
- A module that labels something in the world uses `src/ui/world_prompt.gd` (a `Label`), sets its text and colour, and calls `attach(anchor, offset, reach)`. It never uses a `Label3D` for words. The HUD places every prompt each frame, nearest first, at most 3 (`MAX_PROMPTS`), under its anchor's column where there is room, clamped inside `prompts`, never overlapping another prompt, except a prompt with `owner_placed` set, which its owner places and the HUD skips (a reward gate's name, above). A fabricator's prompt is a band prompt.
- **Words that keep off a gate's name** (groups `word_keep_clear` and `speech_keep_clear`). A node that draws something words must not cover joins a group and has `keep_clear_rects() -> Array[Rect2]`, rects in viewport pixels. There are two groups because their readers differ. `word_keep_clear` is what sound words keep off; its one reader is `player_fx.gd`, which arrives with branch `w42/word-room` together with the other members (the HUD's reticle, ball, target tags, prompts, part name and danger mark, the flourish pieces, the screens). `speech_keep_clear` is what the speech bubble (`moss_bubble.gd`) keeps off: it eases down, never up, below any rect it would cover and stops above the prompts band. The reticle, the ball and the target tags pass under a speech line all the time, so they are not in the bubble's group. The reward gates (`reward_gates.gd`) join both: each rect is a shown gate name with its effect lines, and a gate behind the camera, off the screen's sides or with its name hidden gives none.
- Grey panel pickup lines (`src/ui/pickup_lines.gd`) rise from the top edge of `bottom` at its left, over the speed and cogs readouts, in at most two rows; `presentation/panel_fx.gd` says what each line says and when (its `popped` signal), and a prompt stands clear of the lines while they show (PF-14).
- Screens (title, class select, death, summary), the field notes and the tuning panel draw only while flow is out of play or the game is paused, when the HUD bands are hidden.
- Presentation's discovery banner follows the same rule: it belongs in `toasts` or in the middle view, never in `top` or `prompts`.

## Tests

- Name module tests `tests/combat_*.gd`, `tests/build_*.gd`, `tests/presentation_*.gd` and `tests/world_*.gd`.
- Drive contacts physically when the test is about contacts. `spine_stomp_test.gd` drops and rolls the real ball onto a target: a contact is classified and sized from the motion the ball had going into it (`player.pre_contact_velocity`), because the live velocity is already the solver's bounce.
- A test extends `SceneTree`, prints one line per check in the form `[check] detail -> PASS` or `-> FAIL`, then a final `<name>: PASS` line, and quits 0 or 1.
- Never print a line that starts with `ERROR` or `FAIL`. The smoke runner treats those as failures.
- Build the game with `Game.new()`, set `test_mode = true`, add it to `root` and wait for `flow` to be set. Test mode writes the codex and run logs to a per-process folder, removed when the game leaves the tree. Drive input with `Intent.Scripted` (`hold` and `press`). Set `ctx.calm` when measuring speed.
- `game.bot_driven` means no human answers a prompt. Setting `test_mode` sets it, and `tools/bot_driver.gd` sets it for every bot run. While it is set the hot-wire screen never opens or pauses the tree; a pending offer stays pending unless the driver answers it (the completionist fits, every other policy recycles). A test that plays the human at the screen clears it after setting `test_mode`, as `ui_hotwire_screen_test` does.
- `tests/doubles/spine_spawner_double.gd` is a spawner that follows A's plating rule, so spine tests don't depend on combat. The smoke runner reads only `tests/*.gd`, so helpers go in subfolders.
- Rules, tables and state machines that need no scene are unit cases, not tests. A case is `tests/unit/NAME_case.gd`: it extends `RefCounted` and has `func run(t) -> void`, where `t` is `tests/support/t.gd` (`check(label, ok, detail)`, `eq(label, got, want)`, `near(label, got, want, tolerance)`). `tests/unit_suite_test.gd` runs every case in one Godot process and fails when a check fails, a case does not load or fewer than 3 cases exist. A case never references `res://src/game.gd`, never adds a node to a tree and never reads the clock. A scenario test is still right for a seam that needs a real `Game`. New tests use `tests/support/t.gd` rather than defining their own `_report` or `_check`.
- `npm run sketch:smoke` runs every sketch's import, a 300-frame boot and every test. All the `spine_*` tests must keep passing with your module installed.

## Ability slots

The HUD's ability bar (`src/ui/ability_bar.gd`) draws one input, an ordered array of slot records. Order is the bar's, left to right: weapon (LMB), movement (RMB), special (F), smash (Ctrl), as `VISUAL-LANGUAGE.md` section 7 lays it out.

| Field | Type | Meaning |
| --- | --- | --- |
| `slot` | String | `weapon`, `movement`, `special` or `smash` |
| `id` | String | the ability id from the class row, such as `grapple` or `overdrive_blast` |
| `icon` | String | an Icons id (below): `ab_<pilot>_<role>`, the role being `weapon`, `move`, `special` or `smash` |
| `key` | String | a key glyph id: `key_lmb`, `key_rmb`, `key_f`, `key_ctrl` |
| `cooldown_frac` | float, 0 to 1 | the share of the recharging charge still to go; 0 when every charge is in |
| `pool` | string, optional | the slot whose charges this one spends (its own name unless the row names another) |
| `refill` | string, optional | `time` for a cooldown (the bar draws a clock), `contact` for pressure only rolling and contact refill (the bar draws an empty charge: dashed frame, hollow pips); absent reads as `time` |
| `charges` | int, 0 to `max_charges` | charges stocked now |
| `max_charges` | int, 1 or more | the stockpile cap; pips show under the key only when it is above 1 |
| `state` | String | one of `ready`, `cooling`, `active`, `unavailable` |
| `gauge` | float, 0 to 1 | the fill of a charging hold-gauge-release; the reticle's gauge ring shows the fullest |

- `ready` means pressing the key does the thing now. `cooling` means no charge is in. `active` means the ability is running or its gauge is charging. `unavailable` means the key does nothing useful now.
- The bar tells the states apart by shape as well as colour. `ready` has a solid frame. `cooling` with a `time` refill is a clock: a petrol wedge that shrinks clockwise from twelve under the icon, with a sand hand at its edge; `cooling` with a `contact` refill is an empty charge, a dashed frame over the pool's hollow pips. During the set piece the marks dim and solid plates stay behind them. `active` has a doubled frame in the class colour and a lifted slot. `unavailable` has a faded icon struck through. A slot going from `cooling` to `ready` swells once, and the swell and the charge pips wear the class row's `shape`.
- **Publisher (W3).** `player.abilities.slots()` (`src/core/ability_state.gd`). The HUD reads it every frame through `src/ui/ability_slots.gd`, which names icons and keys the Icons way. An `icon` that is not an Icons id becomes `ab_<pilot>_<role>`, the pilot being the class row's `display_name` in lower case. A `key` label such as `LMB` or `F` becomes `key_lmb` or `key_f`. A record that then fails `AbilitySlots.valid_slot` empties the bar and warns once.
- **Reticle gauge.** While any slot's `gauge` is above 0, a ring round the reticle fills clockwise from twelve, linearly, in the class colour. It closes when the gauge is full.
- A slot `key` may also be a glyph id (`key_*`, `pad_*`), which `normalized()` passes through.
- `ui_ability_slots_test.gd` checks all three pilots' records, a charging special and its ring, the release to cooling, the normaliser and the swell.

### The skill bar (design-v3/SKILL-BAR.md, wave P-B B1, 2026-10-10)

- **Slots.** `AbilityState.SLOTS` is `weapon, movement, special, smash, line`; `BAR` is `weapon, special, line` (keys 1, 2, 3), `CHIPS` is `movement, smash` (Shift, Ctrl, never selectable). `ULTIMATE` stays out of `SLOTS`; `SWAPPABLE` is `SLOTS` plus it. Each `slots()` record also carries `number` (1 to 3, 0 for a chip), `group` (`bar` or `chip`), `selected` and `select_left`.
- **Selection.** `abilities.selected` is the slot left click casts; the weapon is home. Only the player's router (`player_ball._route_slots`, which runs before `_read_grammar` on the player's physics tick, ahead of combat's) changes it, through `select(name) -> String` (`""` or the refusal) and `snap_back(reason)`, and it alone publishes `slot_selected`. A left click on a picked slot 2 or 3 is ORed into `intent.special_*` or `intent.line_*` and `fire_*` is cleared, so the weapon never sees it. A scripted source that writes `special_*` or `line_*` directly still drives a kit test; bots pick with `slot_pick`.
- **Casts.** Combat's `_step_special` keeps the gauge path and adds a tap path for a row with no `charge_max`; `_step_line` casts the line skill through the `_line_skills` table. Both publish `slot_cast(slot, id, at)` when a cast commits, and the router snaps back on it. A row with `pool` spends that slot's charges (Tally's gather plate and link clips spend slot 1's pressure).
- **Line skill.** On a standing line it fires now along it; with none it loads the next bite for the row's `load_seconds`. `combat.line_load()` is `{id, fraction, left}` or `{}`.
- **Injected hooks.** `player.set_piece_phase` (a Callable answering `idle`, `windup`, `flight` or `recover`) is the ultimate unit's to set; while it answers anything but `idle` the router swallows every input but `move`, `jump_*` and `ultimate_pressed`. `player.snap_slots(reason)` is the one door for a snap back from outside the router.

## Icons

`Icons.texture(id) -> Texture2D` (`src/ui/icons.gd`) loads `res://assets/icons/<id>.svg` when it exists, imported or not. All 70 ids have their SVG now (`ui_contract_test.gd` checks it). Otherwise it returns a 64 px procedural placeholder, white on clear, drawn from a signed-distance glyph. `Icons.tint(id, color)` gives the modulate to draw with: the fact's colour on a placeholder, and only its alpha on an SVG, which carries its own colours (a bone glyph on a charcoal backplate with one accent). An id outside the list still draws a placeholder picked by its prefix, so a new ability shows before its SVG and its contract line land.

The ids are the 70 of `VISUAL-LANGUAGE.md` section 5, which owns each one's meaning and drawing. `ui_contract_test.gd` fails if this list and the registry disagree.

- **Class emblems.** `cls_sable`, `cls_rivet`, `cls_kest`.
- **Abilities.**
  - Sable: `ab_sable_weapon`, `ab_sable_move`, `ab_sable_special`, `ab_sable_smash`, `ab_sable_vault`, `ab_sable_mount`.
  - Rivet: `ab_rivet_weapon`, `ab_rivet_move`, `ab_rivet_special`, `ab_rivet_smash`.
  - Kest: `ab_kest_weapon`, `ab_kest_move`, `ab_kest_special`, `ab_kest_smash`, `ab_kest_glide`, `ab_kest_cloak`.
- **Key glyphs.** `key_lmb`, `key_rmb`, `key_f`, `key_ctrl`, `key_space`, `key_shift`, `key_e`, `key_q`, `key_r`, `key_tab`. Any other key is drawn as a keycap from its id: key_1 reads 1, key_n reads N (`src/ui/keycap.gd`). The menus draw their number keys (1 to 3) and the N, C and T keys this way until those keys have SVGs.
- **Item categories.** `cat_damage`, `cat_mobility`, `cat_defense`, `cat_utility`, `cat_charge`, `cat_transform`.
- **Elements.** `el_frost`, `el_arc`, `el_kinetic`.
- **Triggers.** `trg_on_hit`, `trg_on_kill`, `trg_on_smash`, `trg_on_rebound`, `trg_on_vault`, `trg_on_charge_release`, `trg_on_cloak_break`, `trg_on_land`, `trg_on_speed_tier_up`, `trg_on_pickup`, `trg_on_damage_taken`, `trg_timed`.
- **Threat types.** `thr_instant`, `thr_wave`, `thr_projectile`, `thr_lane`.
- **Objectives.** `obj_beacon`, `obj_warden`, `obj_gate`, `obj_fabricator`, `obj_vault`, `obj_event`.
- **Resources.** `res_scrap`, `res_heft`, `res_health`, `res_core`, `res_timer`, `res_difficulty`.
- **Factions.** `fac_fleet`, `fac_reactor`, `fac_swarm`, `fac_mind`.

The event_kinds shapes (`ring`, `diamond`, `chevron` and the rest) are glyphs, not files: `Icons.shape(name)` draws them, and a toast wears its row's shape.

### Where the HUD uses them

- **Top band.**
  - The run status shows stage pips, `fac_fleet` for the arena, `res_timer` in mono digits, and `res_difficulty` beside a ramp of rising steps in the `threat_rose` colour with the word THREAT, the lowest step always lit and one more per threat tier (never a filled bar, which reads as health). `rising()` is true for the 1.5 s a newly lit step blinks.
  - The objective shows its `obj_` icon ringed by the Warden's broken share, at most five words, and the core diamonds. While a lock stands it shows two bars: punch (`cat_damage`) over plating (`cat_defense`, hatched), with a white notch at the plating.
- **Toast band.** It holds the stage card (`obj_beacon` and the stage name, or `fac_fleet` for Brindle) or one toast, then a first-run callout or the hold-R meter (`key_r`). This supersedes the UI regions table above: one toast at a time (`ScreenRegions.TOAST_ROWS` is 1).
- **Bottom band.** Left to right: the speed chevrons, health as a tank gauge (`res_health`), the ability bar, the heft dial (`res_heft`) and scrap (`res_scrap`). This replaces the speed line and the key hints.
- **Play view.**
  - Contextual key glyphs sit beside the ball or the grapple target: `key_e` with `ab_sable_mount`, `key_rmb` with `ab_sable_move` and `key_space` with `ab_sable_vault`.
  - Edge markers use `obj_warden`, `obj_beacon` or `obj_gate`.
- **Menus.** Class cards use `cls_<pilot>`, and every button draws its key's cap.
- **Type.** Noto Sans Bold for words and Noto Sans Mono Bold for numbers, vendored in `assets/fonts/` with `OFL.txt` and `PROVENANCE.txt` (`src/ui/ui_fonts.gd`).

### World prompt parts

A world prompt (`src/ui/world_prompt.gd`) shows an icon and a title of at most three words at range, and adds its detail lines within 12 m of the ball (`DETAIL_RANGE`). A reward gate's name is an `owner_placed` prompt: no icon, its name on one row or two, and its effect lines under it only while its gate says they fit (the gate-name rule in the screen-regions section above).

- **Structured.** An owner calls `prompt.set_parts(title, detail, icon)`:
  - `title` is at most three words.
  - `detail` is lines joined by `\n`.
  - `icon` is an Icons id: `obj_gate` for a reward gate (its `owner_placed` name draws no icon), `obj_fabricator` for a fabricator, `obj_vault` for the vault, or `fac_fleet` for a Brindle readout.
- **Parsed.** Until the owner calls it, the text it sets is parsed.
  - The first line is the title. Text after a colon, and words past the third, move to the front of the detail. The remaining lines are the detail.
  - The icon is `obj_vault` for a title starting "Vault", `obj_fabricator` for "FABRICATING..." or a detail that names a price in scrap, and `obj_gate` otherwise.
- **Unchanged.** The prompt's `text` stays what the owner wrote, so owners and tests that read it keep working. The HUD places the drawn size (`shown_extent()`) in the prompts band as before. An `owner_placed` prompt is the exception: its gate sets `name_rows`, `detail_shown`, `position` and `size` each frame.

## Threat grammar

- `src/combat/threat_grammar.gd` owns all hostile and friendly ground/air danger shapes. Every attack commits its exact shape once; damage and telegraph consume the same committed geometry.
- Colour meanings are enforced by `src/core/colour_meanings.gd` and `tests/colour_meanings_test.gd`: hazard red for danger, pilot/class colour for yours, mint (`#8BF0D3`) strictly for "act here", uranium-green (`#9dff3c`) for ancient/relic, brass for boss facts, and purple (`#D936B0`) strictly for Foreman's Kindness.

## Classes and abilities

- `src/combat/pilot_defs.gd`, `src/combat/ability_state.gd`, and `src/combat/weapon_driver.gd` own the six pilots (Tarn, Tally, Cannon, Rivet, Loom, Sable), their four ability slots (`weapon`, `move`, `special`, `smash`), charge floors (`>= 0.4 s` cooldown floor), and skill-cadence weapon drivers.
- All enemy knockbacks and pulls enter through `PlayerBall.crowd_control()` so unstoppable movement windows and poise rules stay centralized.

## Loot, build and shop

- `src/build/parts.gd`, `src/build/items.gd`, `src/build/item_gen.gd`, and `src/build/shop.gd` own part pools, maker pairs/sets, rarity rungs (cobalt top ordinary rung in alpha, `ruling bn`), hot-wire trade-offs, and Moss's shop bay.
- Reward arches (`src/build/reward_gates.gd`) have no collider and grant on crossing; shop rerolls, locks, and purchases publish through `RunState` and `GameEvents`.

## World, stages and hero assets

- `src/core/worlds.gd`, `src/world/park/park_map.gd`, and `src/world/park/park_schema.gd` own the three-world, six-stage open park pipeline (Spillway Dam/Flume, Dig Pit/Sinkhole, Highdraft Islands/Crown).
- `src/presentation/hero_assets.gd`, `src/presentation/ball_looks.gd`, and `src/presentation/bake_look.gd` own pilot cutaway rigs, props, and material bakes under `tools/prim_census_pin.tsv`.

## Enemies and bosses

- `src/combat/enemy.gd`, `src/combat/counter.gd`, `src/combat/warden.gd`, and `src/boss/` (`boss.gd`, `arena.gd`, `waking.gd`, `mind.gd`, `fight_phases.gd`) own enemy packs, Wardens, and world bosses.
- Entering a boss arena fires `stage_content_cleared` so stage hazards, floods, and chasers stand down cleanly; arena fall rescue belongs to the boss module.

## UI, workshop, pause, interact and ceremony

- `src/ui/hud.gd`, `src/ui/workshop.gd`, `src/ui/screens.gd`, `src/ui/edge_markers.gd`, and `src/world/interact.gd` own HUD layout, Camp/workshop menus, pause/settings, bound-glyph prompts, and reward ceremonies under [LEGIBILITY.md](design-v3/LEGIBILITY.md) section 13.
- Juice and presentation (`src/presentation/juice.gd`, `vfx.gd`, `audio.gd`, `set_director.gd`) are strictly read-only subscribers of `GameEvents` and `RunState`.

## Persistence: run store, profile and sitting notes

- `src/core/safe_store.gd`, `src/core/run_store.gd`, and `src/core/profile.gd` own atomic save/backup persistence, Continue snapshots, unlock transactions, and settings under `EarnedSave.tla` and `RunFlow.tla`.
- `--sitting-notes` silently logs stuck, wedged, hitch, and F8 markers under `user://sitting-notes/` (`ruling cg`). Never write to Andrew's live save directory from automated tests.
