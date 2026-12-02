# Architecture Map

Canonical current-state topology, module ownership, dependency boundaries, formal verification invariants, and enforced architecture guards for Scrapkeep.

## Scope and Authority

- **Project instructions & operating rules**: [AGENTS.md](../../AGENTS.md), [GEMINI.md](../../GEMINI.md), [CONTRIBUTING.md](../../CONTRIBUTING.md), [ORCHESTRATOR.md](../../ORCHESTRATOR.md), [STATE.md](../../project-guide/handoff/STATE.md), and [DECISIONS.md](../../project-guide/handoff/DECISIONS.md).
- **Engineering ADR baseline**: [adr/README.md](../../adr/README.md) (`TADR-001` through [TADR-013](../../adr/TADR-013-park-terrain-and-warden-kinds.md); aligned under `ruling er` with `0` open cards in [PENDING-DECISIONS.md](./PENDING-DECISIONS.md)).
- **Continuous entropy-reduction & certification suite**:
  - [OPTIMIZATION-POOL.md](./OPTIMIZATION-POOL.md) — ranked, closed-loop refactoring backlog verified against the Deletion Test.
  - [PROGRESS.md](./PROGRESS.md) — quantitative baseline (`aa5c74047`), serial integration ledger, and live entropy deltas.
  - [PENDING-DECISIONS.md](./PENDING-DECISIONS.md) — product, ADR, and file-deletion escalations reserved for Andrew's go-ahead.
  - [RELEASE-CERTIFICATION-DOSSIER.md](./RELEASE-CERTIFICATION-DOSSIER.md) — merge-queue triage, TAYF flag CRN, `KNOWN-FAILING.tsv` verification, Four-Pillar empirical receipts, 11/11 live TLC proofs, `OI-06` CRN calibration, and human decision sheet.

---

## Repository Surface Topology

| Surface | Root Paths | Scale at Baseline (`aa5c74047`) | Role & Boundary Contract |
| --- | --- | --- | --- |
| **Godot Alpha Game** | `sketches/core-loop/src/`, `sketches/core-loop/main.tscn`, `sketches/core-loop/assets/` | `575` `.gd` scripts + `1` `.tscn` (`185,491` LOC across `src/`) | Primary 3-world roguelite (`Godot 4.7.2.stable`, Jolt 3D physics, typed GDScript). Governed by 7-tier target layer DAG, `sketch:lint`, `sketch:fast`, and 11 TLA+ specs. |
| **Godot Lab & Capture Tools** | `sketches/core-loop/tools/`, `sketches/core-loop/tests/` | `179` tool `.gd` scripts (`53,577` LOC) + `tests/*.gd` | Headless test batch driver, bot harnesses (`bot_driver.gd`), park/look/perf probes, and capture rigs. `src/` must never import `res://tools/` (`L7`, except guarded `SELF_PLAY` in `game.gd`) or `res://tests/`. |
| **Node Gate, CI & Lint Toolchain** | `scripts/`, `.github/workflows/ci.yml`, `scripts/hooks/pre-push.mjs`, `tools/` | `94` non-test `.mjs` scripts + `72` test suites | Fast PR lane (`sketch-fast.mjs`), shard/promotion gates (`scripts/gate/`), structural & lexical lint (`sketch-lint.mjs`, `token-diff.mjs`, `deep-sweep.mjs`), doc/skill/agent validators, and `<9s` pre-push gate. |
| **Preserved Browser Proofs** | `src/*.js` (`/`), `src/orchard/*.js` (`/orchard.html`), `server/` | Yard `3,233` LOC; Orchard `4,406` LOC; `server/` `569` LOC | Historical standalone proofs + local lead-capture API (`server/index.js`). Kept strictly separate from Godot and from each other until consolidation is approved ([PD-01](./PENDING-DECISIONS.md#pd-01)). Orchard enforces `simulation.js -> models.js -> scene.js -> main.js`. |
| **Sitting Kit Web App** | `project-guide/handoff/sitting-kit/` | `serve.mjs` (`173` LOC) + `index.html` (`515` LOC) | Local HTTP review surface for Andrew's World 1 sitting verdicts. |
| **Agent Host Customization** | `.agents/`, `.claude/`, `GEMINI.md`, `CLAUDE.md` | `12` skills, subagents, scoped rules, `safety-gate.mjs` | Cross-host skills (including `scrapkeep-dev-console`), `PreToolUse` mechanical safety hooks (`.agents/hooks/safety-gate.mjs`), and two-way `.claude` parity enforced by `npm run check:agents` and `npm run check:skills`. |

---

## Godot Core-Loop Module Ownership

All paths below are relative to `sketches/core-loop/src/` unless prefixed with `tools/`.

| Layer / Directory | Files / LOC (`aa5c74047`) | Authoritative State & Domain Responsibilities | Key Entry / Hub Modules |
| --- | --- | --- | --- |
| **`boot/`** (Entry Leaf) | `2` files | Cold-start splash card, threaded load of `res://src/game.gd`, shader warmup, quit policy handoff. | `boot/boot.gd` |
| **`core/`** (`L0` Foundation) | `56` files (`~19.5k` LOC) | Run state machine (`TITLE`/`CLASS`/`CAMP`/`STAGE`/`BEACON`/`GATES`/`ARENA`/`OVER`/`WON`), `RunState` live run ledger, atomic JSON/NDJSON persistence (`SafeStore`, `Profile`, `RunStore`, `SettingsStore`, `ScrapbookStore`, `Progress`, `Codex`, `RunLog`), `GameEvents` signal bus, `Bindings`, `ClassDef`, `AbilityState`, `UpgradeTree`, `Companion`, stage definition tables, `Palette` constants, `WordBudget.CAPTION_MIN_PX` (`15 px` caption-floor single source of truth shared by `UiTokens.CAPTION` and `CodexBanner`). | `core/flow.gd`, `core/run_state.gd`, `core/safe_store.gd`, `core/profile.gd`, `core/progress.gd`, `core/game_events.gd`, `core/word_budget.gd` |
| **`movement/`** (`L1` Physics) | `16` files (`~4.9k` LOC) | Jolt `RigidBody3D` sphere authority (`RigidBall`), pure physics rules (`BallRules`, `BallState`), grapple/pylon/vault/slam/blink/glide (`Augments`, `Harpoon`, `Grip`), frame-smoothed `shown_position()` (`PlayerBall`), spring-arm camera (`ChaseCamera`). | `movement/player_ball.gd`, `movement/rigid_ball.gd`, `movement/augments.gd`, `movement/chase_camera.gd` |
| **`build/`** (`L1` Domain Build) | `30` files (`~11.8k` LOC) | Item/part/mutation/hotwire/burden definitions and weighted deterministic offer rolls (`Parts`, `Items`, `ItemGen`, `PartDef`), pilot relics (`Relics`), synergies & evolutions (`Synergies`, `MakerSets`), stat folding (`BuildSheet`, `StatCache`), trigger bus (`Triggers`, `ItemEffects`), economy & world pickups (`Shop`, `Fabricators`, `RewardGates`, `ScrapField`, `Consumables`), surface element matrix (`Elements`, `ElementField`). | `build/build.gd`, `build/parts.gd`, `build/build_sheet.gd`, `build/element_field.gd` |
| **`combat/`** (`L2` Combat Sim) | `113` files (`44,866` LOC) | Enemy lifecycle & `DamageDoor` 8-stage hit pipeline (`combat.gd`, `enemy.gd`, `damage_door.gd`), pack AI (`counter.gd`, `fleet.gd`, `pack_pressure.gd`), player projectiles & cadence (`bolts.gd`, `weapon_driver.gd`, `pattern.gd`, `weapons.gd`), pilot combat kits (`rivet_kit.gd`, `kest_kit.gd`, `tarn_claw.gd`, `ultimate.gd`, `actives/*`), committed telegraphs (`telegraph.gd`, `telegraph_record.gd`, `threat_grammar.gd`), stage Wardens & 4-chunk posture (`warden.gd`, `boss_posture.gd`). | `combat/combat.gd`, `combat/bolts.gd`, `combat/weapon_driver.gd`, `combat/warden.gd`, `combat/telegraph_record.gd` |
| **`boss/`** (`L3` Arena Sim) | `19` files (`7,744` LOC) | World 1 Brindle 3-phase hull + chase scooter (`boss.gd`, `boss_rules.gd`), World 2 Waking & World 3 Mind arena bosses (`stub_boss.gd`, `waking*.gd`, `mind*.gd`, `weak_points.gd`), arena geometry & committed `Hazard` shapes (`arena.gd`, `hazard.gd`, `boss_contract.gd`). | `boss/boss.gd`, `boss/stub_boss.gd`, `boss/arena.gd`, `boss/hazard.gd` |
| **`world/`** (`L3` World & Parks) | `112` files (`35,148` LOC) | Stage lifecycle, launch rail & bay (`world.gd`, `launch.gd`, `bay.gd`), hybrid heightfield/hole/trimesh terrain (`terrain.gd`, `park/park_terrain.gd`, `park/park_map.gd`, `park/park_schema.gd`, `park/park_recipes.gd`), dynamic stage events & flood director (`event_director.gd`, `events/*`), heft destructibles (`destructibles.gd`), neutral Old Works utility haulers (`neutral_works.gd`), yard locks & overtime bell (`stage_locks.gd`, `overtime.gd`), contraptions, pockets & camp (`activities.gd`, `contraptions.gd`, `camp_*.gd`). | `world/world.gd`, `world/terrain.gd`, `world/event_director.gd`, `world/destructibles.gd`, `world/neutral_works.gd`, `world/stage_locks.gd` |
| **`presentation/`** (`L4` View/Audio) | `125` files (`58,047` LOC) | Presentation coordinator (`presentation.gd`), Sound V4 deck arbiter & melody lease (`audio.gd`, `music_arbiter.gd`, `melody_lease.gd`, `deck_moves.gd`, `ace_sequencer.gd`, `music_engine.gd`, `sfx_bank.gd`, `foley_audio.gd`), pooled VFX (`fx_library.gd`, `player_fx.gd`, `vfx.gd`), 3D scenery/looks (`hero_assets.gd`, `park_props.gd`, `*_scenery.gd`), camera juice & cutaways (`juice.gd`, `flourish_player.gd`, `launch_take.gd`). | `presentation/presentation.gd`, `presentation/audio.gd`, `presentation/fx_library.gd`, `presentation/hero_assets.gd` |
| **`ui/`** (`L5` Screens/HUD) | `87` files (`27,845` LOC) | Design tokens, fonts, Four-Hands `ScrapFrame` & carrier primitives (`ui_tokens.gd`, `ui_fonts.gd`, `scrap_frame.gd`, `ui_draw.gd`, `icons.gd`, `key_glyphs.gd`), app screens & sub-pages (`screens.gd`, `customize_page.gd`, `settings_pages.gd`, `logbook_page.gd`, `work_orders_page.gd`), play HUD (`hud.gd`, `aim_reticle.gd`, `edge_markers.gd`, `ability_bar.gd`, `boss_plate.gd`), modals (`pause_menu.gd`, `workshop.gd`, `reward_view.gd`). | `ui/screens.gd`, `ui/hud.gd`, `ui/pause_menu.gd`, `ui/ui_tokens.gd`, `ui/ui_draw.gd` |
| **`game.gd`** (`L6` Composition Root) | `1` file (`1,318` LOC) | Top-level scene composition root wiring `Context`, `Flow`, `World`, `PlayerBall`, `Combat`, `Build`, `Presentation`, `Screens`, `Hud`, and `PauseMenu`, plus the runtime-only `if dev and not test_mode` hook into `src/dev/dev_console.gd`. | `game.gd` |
| **`dev/`** (Dev Console Leaf) | `src/dev/` | Runtime-only developer console, overlay, command dispatch, and headless agent CLI lever (`scripts/dev-console.mjs`). Enforced via `LAYER_ALLOW.dev` and the non-compile-time `game -> dev` seam in `scripts/sketch-lint-arch.mjs` (`isAllowedLayerEdge`: `fromMod === "game" && toMod === "dev" && !compileTime`). | `dev/dev_console.gd`, `dev/dev_overlay.gd` |
| **`tools/`** (Lab/Test Leaf) | `179` files (`53,577` LOC) | Warm-batch test runner (`test_batch_driver.gd`), autonomous play bots (`bot_driver.gd`), visual/perf capture harnesses (`look_harness.gd`, `perf_bench.gd`, `w12_side_*.gd`). | `tools/test_batch_driver.gd`, `tools/bot_driver.gd` |

---

## Cross-Module Dependency Baseline and Target Layer DAG

<a id="dependency-matrix"></a>

### Measured 11x11 Directory Dependency Matrix (`aa5c74047`, `unique_file_pairs / total_edge_sites`)

Static scan across all `755` Godot files (`preload`, `load`, `ResourceLoader.load*`, `extends`, `.tscn` `ext_resource`, indirect `load` tables, and `9` global `class_name` symbols). Bold entries mark upward or cross-boundary edges outside the target DAG:

| FROM \ TO | `boot` | `core` | `movement` | `build` | `combat` | `boss` | `world` | `presentation` | `ui` | `game.gd` | `tools` |
| --- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **`boot`** | 1/1 | 2/2 | . | . | . | . | . | . | **1/1** | *(via `main.tscn`)* | . |
| **`core`** | . | 112/116 | **8/8** | **19/26** | **15/15** | **6/6** | **7/18** | **11/11** | **4/4** | . | . |
| **`movement`** | . | 12/12 | 30/30 | . | **6/6** | . | . | . | . | . | . |
| **`build`** | . | 28/28 | 4/4 | 75/75 | **12/12** | . | **5/5** | **4/4** | **6/6** | . | . |
| **`combat`** | . | 84/105 | 53/54 | 19/19 | 264/273 | **5/7** | **8/8** | **51/51** | **3/3** | . | . |
| **`boss`** | . | 22/50 | 7/7 | 2/2 | 17/26 | 34/34 | **1/1** | **14/14** | **3/3** | . | . |
| **`world`** | . | 83/92 | 11/11 | 14/15 | 31/31 | **5/5** | 240/245 | **58/61** | **19/19** | . | . |
| **`presentation`** | . | 114/170 | 18/18 | 16/16 | 53/53 | 8/8 | 24/24 | 244/269 | **22/22** | . | . |
| **`ui`** | . | 162/162 | 12/12 | 23/23 | 6/6 | . | 9/9 | 29/29 | 350/350 | . | . |
| **`game.gd`** | . | 25/25 | 7/7 | 3/3 | 1/1 | 1/1 | 2/2 | 17/19 | 21/21 | . | **1/1** |
| **`tools`** | . | 132/135 | 97/97 | 36/36 | 88/91 | 22/23 | 81/87 | 139/143 | 16/16 | 83/84 | 74/74 |

<a id="compile-time-sccs"></a>

### Baseline Compile-Time Circular Dependency Cycles (`6` SCCs — All `6/6` Eliminated; `L11a = 0`)

1. **`SCC-1` (`combat <-> presentation`, 7 files)**: `combat/roster.gd` -> `{roster_dig,roster_highdraft,roster_specials,threat_grammar}.gd` -> `presentation/enemy_motion.gd` -> `presentation/bake_look.gd` -> `combat/threat_grammar.gd` & `combat/roster.gd`. *(Eliminated in `UP-3` `20c4cc656`.)*
2. **`SCC-2` (`core <-> combat`, 2 files)**: `core/challenge_dials.gd:19` (`preload("res://src/combat/pack_pressure.gd")`) <-> `combat/pack_pressure.gd` (`class_name ChallengeDials`). *(Eliminated in `CS-1` `ed03d8bef`.)*
3. **`SCC-3` (`boss <-> presentation`, 2 files)**: `boss/arena.gd:5` <-> `presentation/arena_bowl_dress.gd:5`. *(Eliminated in `UP-3` `20c4cc656`.)*
4. **`SCC-4` (`build <-> world`, 3 files)**: `build/consumables.gd:5` -> `world/interact.gd:24` -> `world/cracked_cache.gd:11` -> `build/consumables.gd`. *(Eliminated in `SW-1` `ee25d0410`..`823d2b56a`.)*
5. **`SCC-5` (`movement <-> combat`, 5-6 files — threaded `ResourceLoader` deadlock)**: `movement/player_ball.gd:24-25` -> `combat/{combat,weapons}.gd` -> `combat/rivet_kit.gd:7` -> `movement/player_ball.gd`. *(Eliminated in `CS-2` `4f981cc22`.)*
6. **`SCC-6` (intra-`ui`, 2 files)**: `ui/controls_diagram.gd:8` <-> `ui/field_notes.gd:10`. *(Eliminated in `UP-1` `a5624f827`.)*
- **Deferred `load()` two-file pairs (`4` -> `2`)**: `presentation/crew_lamp.gd <-> crew_lamp_field.gd` and `presentation/codex_banner.gd <-> codex_style.gd` *(eliminated in `UP-1` `a5624f827`)*; remaining `2`: `world/camp_sandbox.gd <-> ui/camp_enemy_picker.gd` and `world/bowl_approach.gd <-> world/survey_posts.gd`.

<a id="target-layer-dag"></a>

### Enforced Target 7-Tier Acyclic Layer DAG

Enforced monotonically via [scripts/sketch-lint.mjs](../../scripts/sketch-lint.mjs) and [scripts/sketch-lint-arch.mjs](../../scripts/sketch-lint-arch.mjs) (`L7`, `L8`–`L10`, `L11a` compile-time cycle ratchet, `L11b` upward-edge ratchet + unconditional `res://tests/*.gd` ban, and `L12` cross-file private `_` reach-in ratchet; codified in [TADR-012](../../adr/TADR-012-enforced-architecture-and-toolchain.md)):

```mermaid
flowchart TD
  boot["boot (Entry Leaf: allow-listed boot card + main.tscn)"] --> game["L6: game.gd (Composition Root)"]
  tools["tools (Lab Leaf: src + tools only, 0 tests)"] --> game
  game --> ui["L5: ui (Screens, HUD, Modals, Design Tokens)"]
  ui --> pres["L4: presentation (Audio, VFX, 3D Looks, Cutaways)"]
  pres --> boss["L3a: boss (Arena Bosses)"]
  pres --> world["L3b: world (Parks, Terrain, Events, Destructibles, Locks)"]
  boss --> combat["L2: combat (Enemies, Projectiles, Kits, Wardens, Telegraphs)"]
  world --> combat
  combat --> move["L1a: movement (RigidBall, Augments, PlayerBall, ChaseCamera)"]
  combat --> build["L1b: build (Parts, Relics, Synergies, StatCache, Elements, Economy)"]
  build --> move
  move --> core["L0: core (Flow, RunState, SafeStore, Profile, Events, Schemas)"]
  build --> core
```

- **Enforced upward-edge ratchet (`L11b`)**: reduced from `315` upward `src -> src` edge sites + `12` `tools -> res://tests/` sites (`aa5c74047`) to **`291`** (`3e8b944fb`), then reconciled to **`317`** upward sites + **`0`** unconditional `res://tests/*.gd` imports after merging `origin/main` `0d422144b` presentation-craft modules (`cand/full-alpha-rc`). `src/dev/` sits above `game` as a leaf allowed to inspect all layers (`LAYER_ALLOW.dev`), while `game -> dev` is permitted strictly as a runtime `load()` seam (`!compileTime`, guarded by `if dev and not test_mode`).
- **Enforced cross-file private `_` reach-in ratchet (`L12`)**: reduced from `908` genuine non-virtual sites (`aa5c74047`) to **`468`** (`-440` / `-48.5%`, `3e8b944fb`).

---

## Historical ADR Alignment Reality

Current implementation alignment against [adr/README.md](../../adr/README.md) (`TADR-001`..`TADR-013`):

| ADR | Settled Intent | Live `sketches/core-loop` Implementation Reality | Governance Disposition |
| --- | --- | --- | --- |
| [TADR-001](../../adr/TADR-001-engine-language-platforms.md) | Godot 4.7.2, typed GDScript, Win11 + Linux x64 | Godot `4.7.2.stable` + Linux `Scrapkeep.AppImage`; Mac Studio is the active Gate machine (`ruling eb`, `PlatformPin`). Hub fields (`ctx`, `boss`, `store`) still need stricter static types. | Tighten hub static types in refactoring batches; platform reality documented in [DEVICES.md](../../project-guide/handoff/DEVICES.md). |
| [TADR-002](../../adr/TADR-002-runtime-model.md) | Hybrid composition, single tick coordinator, sim/view separation | `game.gd` + `flow.gd` own session lifecycle, while `83` scripts define independent `_physics_process` and `151` sim edges import `presentation/`/`ui/`. | Ratchet sim -> view edges (`L11b`) and private reach-ins (`L12`) toward zero new leaks. |
| [TADR-003](../../adr/TADR-003-content-pipeline.md), [TADR-008](../../adr/TADR-008-ability-contract.md), [TADR-009](../../adr/TADR-009-element-material-interactions.md) | Immutable gameplay definitions & element table (`.tres` amended to `const` + JSON) | Gameplay definitions use immutable typed GDScript `const` tables + `73` `src/world/park/*.json` files validated by `content_registry.gd` and `park_schema.gd` alongside `.tres` visual/theme assets. | Aligned (`PD-04` amended `2026-12-01` under `ruling er`). |
| [TADR-004](../../adr/TADR-004-persistence.md) | Multi-file atomic JSON persistence & earned `Spare Frame` | Atomic temp+backup JSON via `SafeStore` across `profile.json`, `run.json`, `settings.json`, `codex.json`, `runs.ndjson`, `scrapbook/`; `EarnedSave.tla` and `Rewards.tla` verified. | Aligned (`PD-05` amended `2026-12-01` under `ruling er`). |
| [TADR-005](../../adr/TADR-005-networking-scope.md) | Offline solo play | `0` network dependencies in `sketches/core-loop`; browser proofs remain isolated behind Rule `N4`. | Aligned (`PD-01` ratified `2026-12-01` under `ruling er`). |
| [TADR-006](../../adr/TADR-006-physics-authority-and-verification.md) | Rigid Jolt bodies + statistical verification; interpolation owed | `RigidBall` owns Jolt authority; `game.gd:162` sets `PHYSICS_INTERPOLATION_MODE_OFF` and uses `PlayerBall.shown_position()` enforced by `sketch-lint` `L8`–`L10`. | Fully aligned and mechanically guarded. |
| [TADR-007](../../adr/TADR-007-sketch-promotion-and-playtest-traceability.md) | Canonical production Godot codebase (`sketches/core-loop`) & sitting/TLA+ traceability | `sketches/core-loop` *is* the shipped Full-Alpha game (`ruling eq`), with `sitting-kit/`, `sitting_notes.gd`, `STATE.md`, and 11/11 TLA+ formal proofs owning traceability. | Aligned (`PD-03` amended `2026-12-01` under `ruling er`). |
| [TADR-010](../../adr/TADR-010-open-stages-and-event-director.md) | Open stages & single encounter event director | Implemented across `world/director.gd` (spawns/credit packs) and `world/event_director.gd` (park events/floods, proven in `ParkFlood.tla` & `HazardCycle.tla`). | Aligned in behavior; keep director boundaries encapsulated. |
| [TADR-011](../../adr/TADR-011-scrap-bot-crew.md) & [TADR-013](../../adr/TADR-013-park-terrain-and-warden-kinds.md) | Scrap-bot crew (`Accepted`) + 1.6 km parks & 3 Warden kinds (`Accepted`) | Both are shipped in `sketches/core-loop` (`LAUNCH_TABLE := "park"`), cleanly numbered `TADR-011` and `TADR-013`. | Aligned (`PD-02` renumbered & accepted `2026-12-01` under `ruling er`). |
| [TADR-012](../../adr/TADR-012-enforced-architecture-and-toolchain.md) | Enforced architecture boundaries and canonical toolchain | 7-tier GDScript DAG (`L11a`/`L11b`/`L12`), Node/web/env rules (`N1`–`N5`), and centralized `check:docs`/`check:project` live. | Aligned and mechanically guarded. |

---

## Formal Invariant, Pin, and Determinism Boundaries

<a id="formal-invariants"></a>

Every refactoring batch MUST preserve RNG draw order, physics tick order, signal emission order, posture/band timings (`rulings ct, cu, cv`), `/no-comments` lexical rules, and two mechanical pin sets:

1. **11 TLA+ Formal Models** ([SKILL.md](../../.agents/skills/scrapkeep-verify-formal/SKILL.md) + [model-receipts.mjs](../../scripts/gate/model-receipts.mjs)) covering **38 unique `sketches/core-loop/src/` `.gd` files** (`11/11` `drifted: NONE`, live TLC verified `37,655,100` distinct states / `98/98` gate-pinned mutants, `107/107` total mutants):
   - `run-always-ends` (`RunFlow.tla`, sync `3fad857c8`): `build/build.gd`, `core/flow.gd`, `core/run_state.gd`, `game.gd`, `presentation/launch_take.gd`, `ui/pause_menu.gd`, `ui/screens.gd`
   - `rewards-banked-once` (`Rewards.tla`, sync `3fad857c8`): `core/{flow,profile,progress,run_state,run_store,safe_store}.gd`, `game.gd`
   - `hazards-hit-everyone` (`HazardCycle.tla`, sync `0fe7c0dfc`): `combat/silt_boil.gd`, `world/events/{hazard_hits,natural,storm_seek}.gd`
   - `flood-never-held` (`ParkFlood.tla`, sync `3e8b944fb`): `world/event_director.gd`
   - `destructibles-safe` (`Destructibles.tla`, sync `286b73401`): `build/{build,scrap_field}.gd`, `core/{context,flow,run_state}.gd`, `game.gd`, `movement/{augments,player_ball}.gd`, `world/{contraptions,destructibles,world}.gd`
   - `yard-lock-safe` (`YardLock.tla`, sync `3fad857c8`): `build/parts.gd`, `combat/{combat,weapons}.gd`, `core/{beacon,flow}.gd`, `game.gd`, `movement/{player_ball,rigid_ball}.gd`, `world/{lock_rows,overtime,stage_locks,world}.gd`
   - `earned-save-safe` (`EarnedSave.tla`, sync `3fad857c8`): `boot/boot.gd`, `core/{flow,run_state,run_store,safe_store}.gd`, `game.gd`, `ui/pause_menu.gd`
   - `deferred-effects-safe` (`DeferredEffects.tla`, sync `3fad857c8`): `build/shot_bits.gd`, `combat/{bolts,combat,damage_door,effects}.gd`, `core/flow.gd`
   - `brindle-presses` (`BrindleReel.tla`, sync `465769205`): `boss/{boss,boss_rules}.gd`
   - `sound-arbiter-safe` (`SoundArbiter.tla`, sync `3e8b944fb`): `presentation/{ace_sequencer,audio,deck_moves,melody_lease,music_arbiter}.gd`
   - `weapon-cadence-safe` (`WeaponCadence.tla`, sync `3fad857c8`): `combat/{combat,weapon_driver}.gd`
   - *Rule*: Any diff touching any of these 38 files triggers drift failure in `model-receipts.mjs` unless modeled transitions/guards are verified unchanged and the matching `.agents/skills/scrapkeep-verify-formal/references/*coverage.md` sync commit + line citations are updated on integration.
2. **Byte/Content SHA & Lint Baseline Pins**:
   - [scripts/gate/display-run.mjs](../../scripts/gate/display-run.mjs) (`watchedTools`) SHA-256 pins `tools/{water_flow_stills,offscreen_window,offscreen_probe,dam_look_capture}.gd`.
   - `tests/boss_pickup_asset_test.gd` SHA-pins `boss/boss.gd:_spawn_pickup`.
   - `scripts/sketch-lint.mjs` + `scripts/sketch-lint.baseline.json` pin `LIGHT_OWNERS` (`L6`), `SIM_READS` (`L8`), and `WORD_RULES` (`W6`/`W7`).
   - Warm-batch Godot tests (`tools/test_batch_driver.gd`) share one engine process; all new or touched static caches must clear in `reset_for_tests()` and pass `--shuffle`.

---

## Shared Toolchain, CI Budgets, and Environment Contracts

- **CI Pipeline** ([.github/workflows/ci.yml](../../.github/workflows/ci.yml)):
  - `lint` job (`5s` per check via `scripts/ci/check-budget.mjs`): `lint:js`, `format-changed.mjs --base`, `sketch:lint`, `check:project`, `check:skills`, `check:briefs`.
  - `docs` job (`5s` budget): [scripts/check-docs.mjs](../../scripts/check-docs.mjs) (validates root `*.md`, `adr/**`, `docs/**`, `artifacts/**/README.md` relative links & `#anchors`, `check:skills`, `check:agents`, `wave-state`, `known-failing` / `weekly-list`, and `DECISIONS.md` ruling letters).
  - `node-tests` job (`60s` per shard, 2 shards, `--shuffle --seed`, `SCRAPKEEP_WHOLE_TESTS=1`).
  - `web-build` job (`20s` `vite build` + `10s` `check:build`).
  - `godot-affected` job (`240s` wall budget wrapping `sketch-fast.mjs --budget 120` with `.godot` tree-hash cache); `godot-full` (`merge_group` / `workflow_dispatch`, 8 duration-balanced shards).
- **Pre-Push Gate** ([scripts/hooks/pre-push.mjs](../../scripts/hooks/pre-push.mjs)): `<9s` hard budget (`HOOK_BUDGET_S = 9`, `PASS_UNDER_LOAD` only when peak 1-min load `>= 0.5 * cpus`).
- **Godot Headless Save Isolation Contract**:
  - Never touch live user data (`~/.local/share/godot/app_userdata/core-loop` on Linux; `~/Library/Application Support/Godot/app_userdata/core-loop` on macOS).
  - Because macOS Godot resolves `user://` from `HOME` rather than `XDG_DATA_HOME`, every command running Godot on Mac Studio must export an absolute `GODOT_BIN="/Users/<user>/Applications/Godot_4.7.2.app/Contents/MacOS/Godot"` **before** overriding `HOME="$PWD/artifacts/local/godot-home" XDG_DATA_HOME="$PWD/artifacts/local/xdg-data"`.
