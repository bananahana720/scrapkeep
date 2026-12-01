# Scrapkeep execution backlog

Active Full-Alpha backlog and archived heavy-lane catalogue. Live state lives in [STATE.md](project-guide/handoff/STATE.md); rulings live in [DECISIONS.md](project-guide/handoff/DECISIONS.md); open questions awaiting Andrew live in [OPEN-INQUIRIES.md](project-guide/handoff/OPEN-INQUIRIES.md); architecture ownership lives in [ARCHITECTURE-MAP.md](docs/architecture/ARCHITECTURE-MAP.md). Under ruling `ep`, active game work runs flat on `main` (`Open stage: main`).

## Navigation

- [Task contract](#task-contract)
- [World 1 and scaling backlog (12 November 2026)](#world-1-and-scaling-backlog-12-november-2026)
  - [World 1 now: ready to build](#world-1-now-ready-to-build)
  - [World 1 now: from the gameplay critique (12 November 2026)](#world-1-now-from-the-gameplay-critique-12-november-2026)
  - [World 1 after the sitting (already ruled to wait)](#world-1-after-the-sitting-already-ruled-to-wait)
  - [Scaling groundwork: ready now, world 1 unchanged](#scaling-groundwork-ready-now-world-1-unchanged)
  - [Scaling: feature depth](#scaling-feature-depth-built-behind-a-flag-or-after-the-sitting)
  - [Scaling: the area blueprint for worlds 2 and 3](#area-blueprint)
  - [World 1 effects critique rows (12 November 2026)](#world-1-effects-critique-rows-12-november-2026)
  - [UI audit gaps (13 November 2026)](#ui-audit-gaps-13-november-2026)
  - [The Mac as the gate machine (17 November 2026)](#the-mac-as-the-gate-machine-17-november-2026)
  - [World 1 promises (17 November 2026)](#world-1-promises-17-november-2026)
  - [Wave 46 World 1 Demo Catalysts & Sitting Cut (21 November 2026)](#wave-46-world-1-demo-catalysts--sitting-cut-21-november-2026)
- [Archived heavy-lane catalogue (Sept–Nov 2026)](#task-catalogue) (`HF`, `S0`, `TH`, `SC`, `FR`, `JL`, `DF`, `AT`, `CS`, `SA`, `Q-E*`/`Q-P*`)

## Task contract

Every active card table uses the `scripts/card-runner.mjs` schema (`### <Section>` + `| ID | What the player gets | Files | Size | Proof | Source |`). `Size` is `XS`/`S`/`M`/`L` (`card-runner.mjs` only auto-dispatches `S` and `M` cards that are not marked `built`, `done`, `fenced`, `owned`, or waiting on Andrew/PC-only captures). All active game cards run flat on `main` (`ruling ep`) with focused tests, `npm run sketch:fast -- --base main`, and one independent review on Gemini 4 Neon at high effort (`AGENTS.md` Rules 4 and 11).

---

## World 1 and scaling backlog (12 November 2026)

### World 1 now: ready to build

*Built/stacked and archived in git history: `W1-01`–`W1-05`, `W1-07`–`W1-10`, `W1-12`–`W1-15`, `W1-17`, `W1-21`–`W1-29`, `W1-32`–`W1-43`, `W1-46`–`W1-48`, `W1-81`–`W1-93`, `W1-100`–`W1-102`, `W1-108`–`W1-111`, `W1-117`, `W1-148`, `W1-149`.*

| ID | What the player gets | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| W1-06 | Ability row explains itself: greyed slot shows why (cooldown sweep or empty charge), stack count reads as count, arc gauge named once | `src/ui/hud.gd` ability bar UI | S | HUD test; LEGIBILITY §13 | PF-21 |
| W1-11 | Pickup stat lines stay off the fight (HUD edge, not over enemies or gate feet) | pickup line UI | S | film stills 025, 044 | PF-14 |
| W1-16 | Ultimate prompt has its own clear moment (lobber half already landed in PR 845) | `src/ui/hud.gd`, `first_steps.gd` | S | focused test | PF-19 |
| W1-18 | Power read: lab run where a bot uses part abilities & buys toward a maker pair to measure 16 parts vs 3 | `tools/sysaudit/` (lab only) | S | lab report | SA-B |
| W1-19 | Quit during launch under comic swipe and Continue verified on rendered build | PC lane run only | S | one rendered quit + Continue receipt | [SA-F](#sa-f) |
| W1-20 | Re-measure dense-fight frame findings alone on idle RTX 4080 (107 s hitch, CPU p99) | PC lane run only | S | MangoHud / frame probe on idle 4080 | PF-44, PF-45 |
| W1-30 | Re-land difficulty stack fixes (pocket entry fairness, ultimate crowd count, flume small-ball band) | `src/core/challenge_dials.gd` | L | 24-seed w1 band read | difficulty-plan.md |
| W1-31 | Calibrate w1 Novice <= 15%, Brindle worst-minute >= dam Warden, flume opening not a rest (`ruling cu`) | `src/core/challenge_dials.gd`, `src/boss/boss.gd` | M | 48-seed w1 band read | difficulty-plan.md |
| W1-44 | Pilot select opens on the first unlocked pilot | `src/ui/screens.gd` | S | pilot select test | PF-40 |
| W1-45 | Twin-line grapple prototype (PR 771) awaits Andrew's feel check | `src/movement/harpoon.gd` | M | waits on Andrew | PR 771 |
| W1-94 | Fleet work crews in field (stamping, tallying) — parked until after sitting so they do not read as enemies | `src/world/ambient_life.gd` | M | waits on Andrew (after sitting) | AMBIENT-LIFE.md |
| W1-103 | Survey posts (`--posts=on`, built in `survey_posts.gd`) + optional critter den/chalk note/sluice wheel if posts read well | `src/world/survey_posts.gd` | M | `survey_posts_test`; PC frame receipt | 14 Nov stakes pick |
| W1-104 | Brindle bowl approach POIs (pieces 1–3 built behind `--approach=on`; pieces 4–7 rim lockers, scooter shed, parade deck, release pile open) | `src/world/bowl_approach.gd`, `src/boss/arena.gd` | M | `bowl_approach_test`; PC frame receipt | 14 Nov concept |
| W1-105 | Brindle cued slag ring preview band at sound cue (**held for Andrew's ruling** — `OPEN-INQUIRIES.md`) | `src/boss/boss.gd` (`_step_reprise`) | S | waits on Andrew; preview == committed test | PF-16 hit 4 |
| W1-106 | Brindle hook turn visible hull brace at ratchet cue (**held for Andrew's ruling** — `OPEN-INQUIRIES.md`) | `src/boss/boss.gd`, `src/boss/requisition.gd` | S | waits on Andrew; brace clip test | PF-16 hit 5 |
| W1-107 | Brindle eject commits ground mark through shared warning code | `src/boss/boss.gd` (`_begin_eject`) | S | eject mark test | sound twins review |
| W1-112 | Timed pickup expiry shows/sounds a clear fail cue instead of ending silently | `src/world/activities.gd` (`objective_limit`) | S | expiry cue test | w43 sitting run |
| W1-113 | Detour row result tick matches named site by id | `src/core/objectives.gd`, `src/ui/objective_view.gd` | S | mismatched-cache test | PF-54 review |
| W1-114 | WASD workshop menu move plays menu sound like pad move | `src/ui/workshop.gd`, `src/presentation/audio.gd` | S | `camp_menu_generic_sounds_test` covers WASD | PR 1086 review |
| W1-115 | Jolt mat first pulse leads ball by full warn time; mat conforms to slopes | `src/combat/jolt_layer.gd` | S | lay-ahead slope & first-pulse test | PR 1088 review |
| W1-116 | Hostile wave reach dash differs from harmless bone ring; `stance()` rejects unknown colour | `src/combat/threat_grammar.gd` | S | wave dash & unknown-stance tests | PR 1090 review |
| W1-118 | Textured HUD marks hold 3:1 contrast; `hud_contrast_capture` reads `draw_string` words | `src/ui/hud.gd`, `tools/hud_contrast_capture.gd` | M | `hud_contrast_capture` green | UA-04 |
| W1-119 | Sound/colour test follow-ups (new run danger floor, mix-gap guard warning, `MIN_GAP_MS`, slate ink plant) | `audio.gd`, `music_engine.gd`, `sound_share_list_test.gd` | S | one test per item | PR 1095/1096 review |
| W1-120 | Design call: should same-tick pickup always apply armour before damage? | `src/core/run_state.gd` (`_damage_armored`) | S | `contact_orders_all_test` unpinned | F-C (PR 1092) |
| W1-121 | Ruling `ea` call for Andrew: launch backfill for rewards settled in profile without unlock | `src/core/progress.gd` (`backfill_rewards`) | S | waits on Andrew; backfill test | rewards R-1 |
| W1-146 | Worthwhile payout/cache on flume `gap_table` top, readable from rim road | `src/world/park/park_flume.json` | S | `park_gap_table_climb_test`; `park_scrap_lines_test` | PR 1119 |
| W1-147 | Re-read Linux `BASE_SCHEDULE` in `run_tier_test` after `gap_table` | `sketches/core-loop/tests/run_tier_test.gd` | XS | `run_tier_test` on Linux | PR 1119 |
| W1-150 | Reward arch crossing checks horizontal miss under crossbar so jumping balls collect (draft PR 1165 PASS+NOTES) | `src/build/reward_gates.gd` | S | `reward_gate_crossing_test` | w44 audit |
| W1-151 | Mend ward refuses full-health hull without charging a core (draft PR 1166 PASS+NOTES) | `src/world/stake_devices.gd` (`can_take`) | S | `stake_mend_refusal_test` | w44 audit |
| W1-152 | `bot_fairness_test` names unmeasured stop tax cleanly instead of `float(null)` error (draft PR 1167 PASS+NOTES) | `tools/bot_fairness.gd`, `tests/bot_fairness_test.gd` | S | `bot_fairness_baseline_test` | w44 audit |
| W1-153 | Edge marker for announced event stays visible while event waits for clear ground (draft PR 1168 PASS+NOTES) | `src/ui/edge_markers.gd` | S | `ui_edge_marker_incoming_test` | w44 audit |
| W1-154 | First-run slam lesson hides while grapple line stands (draft PR 1169 PASS+NOTES) | `src/ui/first_steps.gd`, `src/movement/player_ball.gd` | S | `first_steps_hook_test` | w44 audit |
| W1-155 | Device prompts draw actual bound Interact glyph instead of hardcoded E (draft PR 1170 PASS+NOTES) | `src/world/device.gd`, `interactables.gd`, `activities.gd` | S | `interact_prompt_binding_test` | w44 audit |
| W1-156 | Launch guide rings match slow-entry ramp path (parked draft PR 1171, 0.17–0.25 m off inside 3.2 m ring) | `src/world/launch.gd` (`path_point`) | M | waits on Andrew (3rd round) | w44 audit |
| W1-157 | Follow-ups to W1-150: fabricator crossing & `bot_flume_gate0_test` share gate rule | `src/build/fabricators.gd`, `src/build/reward_gates.gd` | S | fabricator crossing test | PR 1165 review |
| W1-158 | Follow-ups to W1-151: ward gauge/label/refusal/nearly-full-hull price | `src/world/stake_devices.gd`, `src/world/interact.gd` | S-M | device-level test | PR 1166 review |
| W1-159 | Follow-ups to W1-153: unused `left` field, HUD warning line during hold, ring-offer mark | `src/ui/edge_markers.gd`, `src/ui/hud.gd` | S | `ui_edge_marker_incoming_test` | PR 1168 review |
| W1-160 | Follow-ups to W1-155: camp stations & remaining world props read bound Interact glyph | `src/world/camp_*.gd`, `ambush_altar.gd`, `bet_crate.gd` | S-M | rebound-key & pad camp test | PR 1170 review |
| W1-161 | Follow-ups to W1-154: harpoon smash vs slam lesson retirement, mounted Ctrl, held Ctrl | `src/movement/player_ball.gd`, `src/ui/first_steps.gd` | S | `first_steps_hook_test` | PR 1169 review |
| W1-162 | Flood clearance-margin hold (`PF-3` in `flood-findings.md`): parked ball 6 m outside footprint cannot stall flood | `src/world/events/natural.gd` (`_park_clear`) | M | flood margin fixture test | w44 audit / PF-3 |
| W1-163 | Re-sync hazard TLA+ model coverage line against `natural.gd` commits | `.agents/skills/scrapkeep-verify-formal/references/hazard-coverage.md` | S | fresh TLC receipt | w44 audit |
| W1-164 | 4-kill loss after first stamp shows helpful next-step hint without dropping 5-kill anti-farm floor | `src/core/progress.gd`, `src/core/shift_board.gd` | S | 4-kill & 5-kill summary test | w44 audit |

### World 1 now: from the gameplay critique (12 November 2026)

*Built/stacked: `W1-61`, `W1-62`, `W1-64`, `W1-65`, `W1-66`, `W1-67`, `W1-70`, `W1-72`, `W1-78`, `W1-82`.*

| ID | What the player gets | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| W1-60 | World 1 sitting build ends run won on Brindle defeat with summary, stamps & HARD rung 1 | `src/core/flow.gd` | S | sitting flow test | critique (Andrew 12 Nov) |
| W1-63 | Dam yard crew lock opens onto a single part moment inside 2 minutes (pairs with W1-77) | `src/world/reward_gates.gd`, `stage_locks.gd` | S | reward gate test | critique |
| W1-68 | First deflected strike teaches plating read (slate pulse + speed streak), retires once beaten | `src/ui/first_steps.gd`, `src/combat/combat.gd` | S | plating lesson test | critique |
| W1-69 | Dim second objective row + edge marker names rescue cage / nearest unvisited site off-Warden | `src/core/objectives.gd`, `src/ui/objective_view.gd` | S | objective detour test | critique |
| W1-71 | Seeded multi-variant call-in lines (2–3 variants per World 1 row) | `src/core/lore_rows.gd` | S | lore rows test | critique |
| W1-73 | Moss's last call docks at Slag Bowl mouth (completes nearest maker set + cog-fed boss consumable) | `src/core/flow.gd`, `src/build/shop.gd` | M | shop & flow test | critique |
| W1-74 | Paid chain >= 3 drops stepped scrap burst; census counts chain length & ultimates | `src/combat/chain.gd` | S | chain payout test | critique |
| W1-75 | Foreman memo on every stage card and above crew tip on death screen | `src/world/events/stage_modifier.gd`, `src/ui/screens.gd` | S | memo & word-budget test | critique |
| W1-76 | Shift dash counted in census; Dam gains one blazing-tier-only jump | `assets/park/park_dam/`, census script | M | census rerun; map check | critique |
| W1-77 | Boost prompt waits until first fast tier; start pick moves to yard crew clear (with W1-63) | `src/ui/key_glyphs.gd`, `src/presentation/opening_beats.gd` | S | opening beats test | critique |
| W1-79 | Moss's locked hook shelf carries to next stage and HUD pins required heft class | `src/world/shop.gd`, `src/ui/hud.gd` | S | shop test | critique finding 14 |

### World 1 after the sitting (already ruled to wait)

| ID | What | Source |
| --- | --- | --- |
| W1-50 | Quit at open gates preserves cleared stage (save at break with loot marked paid) | [SA-F](#sa-f) |
| W1-51 | Rim kicker launches ball out of Slag Bowl toward the Dig under swipe (T7) | `transitions-audit.md` |
| W1-80 | Admiral's Crest grants a one-line passive carried into World 2 (with parked cobalt pick, `ruling ap`) | `gameplay-critique.md` finding 14 |
| W1-52 | Dam launch rides up face and over crest with reservoir in view (T8) | `transitions-audit.md` |
| W1-53 | Authored concave Warden yard with berm rim in place of half bowl | `map-audit.md` unit 8 |
| W1-54 | Reactive works lever: valve draining a lobber ledge | `map-audit.md` unit 9 |
| W1-55 | Dam perf remainders (`f4045` riser, Warden break/engage spikes, seed 3 `f14k`) | `STATE.md` |
| W1-56 | Type the four audio files worker threads run + cold two-thread stress test | issue 593 |
| W1-57 | Enemy arrivals on the musical grid | `difficulty-plan.md` |
| W1-58 | Second cog sink on main route for players skipping Moss | `economy/README.md` |

### Scaling groundwork: ready now, world 1 unchanged

*Built: `SG-01` (`new_world_cost_test.gd`), `SG-05` (`kind_wiring_test.gd`), `SG-12`, `SG-13` (`prim_census`), `SG-14`, `SG-15`, `SG-16`.*

| ID | What it makes cheaper | Files | Size | Proof that world 1 is unchanged | Source |
| --- | --- | --- | --- | --- | --- |
| SG-02 | World rows own `final`, `scenery`, `world_one_rules`, `ending_log` (removes `[1,2,3]` & `"mind"` checks) | `src/core/worlds.gd`, `flow.gd`, `game.gd`, `screens.gd` | M | fixed-seed bot record; `world_table_test` | scaling audit |
| SG-03 | Shared helpers/constants for `alpha_defs.gd`, `park_defs.gd`, `slice_defs.gd` | `src/core/*_defs.gd` | S-M | `stage_table_test`, `alpha_table_test` | scaling audit |
| SG-04 | `park_schema.gd` reads stage map from stage table; `pocket_draw.gd` reads `ctx.stages` | `src/world/park/park_schema.gd`, `pocket_draw.gd` | S | `pocket_library_test`, `park_schema_test` | scaling audit |
| SG-06 | Pocket library supports `pockets/w<N>/` or `worlds` key (defaulting to World 1) | `src/world/pockets/pocket_library.gd`, `pocket_draw.gd` | S | identical fixed-seed draw across 6 maps | scaling audit |
| SG-07 | Move hot-wire cap (`world <= 1`) and panel drop table into `worlds.gd` columns | `src/build/parts.gd`, `panels.gd`, `worlds.gd` | S | parts & panels tests | scaling audit |
| SG-08 | Move per-map `world_fx_specs.gd` & `ambient_kinds.gd` beside park JSONs | `src/presentation/world_fx/world_fx_specs.gd`, `ambient_kinds.gd` | M | identical per-map specs; dam still unchanged | scaling audit |
| SG-09 | `content_registry.gd` validates stage tables, roster, pockets & world rows | `src/core/content_registry.gd`, `tests/content_registry_reach_test.gd` | M | registry tests green | scaling audit |
| SG-10 | Derive or document `alpha_defs.gd` `PARTS` whitelist | `src/core/alpha_defs.gd`, `src/build/parts.gd` | S-M | identical offer pool per stage | scaling audit |
| SG-11 | Maintain registered-tables checklist in `design-v3/ALPHA-PLAN.md` kept true by SG-01/SG-05 | `sketches/core-loop/design-v3/ALPHA-PLAN.md` | S | `check:docs` | scaling audit |

### Scaling: feature depth (built behind a flag, or after the sitting)

| ID | What the player gets later | Files | Size | When | Source |
| --- | --- | --- | --- | --- | --- |
| FD-01 | Run modifiers (`--run-modifiers=on`, starting with `short crew`; rename `overtime` seed per `ruling cx`) | `src/core/shift_board.gd` | M | behind flag / post-sitting | `shift_board.gd` |
| FD-02 | Stage variants (`dam_night_shift`, `flume_backwash` park JSON variants) | `assets/park/park_dam/`, `park_flume/`, `stage_modifier.gd` | L | post-sitting | `map-audit.md` |
| FD-03 | Shift-board punch cards past 3 with unlock-gated anticipation | `src/core/shift_board.gd` | M | post-sitting | `ROADMAP.md` |
| FD-04 | Pearl/gold rarity schema rows with zero drop weight (content post-alpha, `ruling bn`) | `src/build/item_gen.gd` | S | post-alpha | `ROADMAP.md` |
| FD-05 | The Mind's purple offerings (temp buff, permanent item) | spec first | M | post-alpha | 23 Oct cards |
| FD-06 | Three-phase Waking & Mind fights + two-phase W2/W3 mini-bosses | `src/boss/waking.gd`, `mind.gd`, `fight_phases.gd` | L | Full-Alpha W2/W3 | `ROADMAP.md` |
| FD-07 | Staged story beats for Worlds 2 and 3 | `design-v3/STORY-MAP.md` | M | Full-Alpha W2/W3 | `ROADMAP.md` |
| FD-08 | World 2 stuck spots (`PF-41` sinkhole pin, `PF-42` Dig Warden, `PF-43` exit gate) | World 2 maps & bots | M | Full-Alpha W2 | `PLAY-FINDINGS.tsv` |
| FD-09 | Data-driven per-world music sections & boss phase tracks | `src/presentation/phase_music.gd`, `music_engine.gd`, `music_rows.gd` | M | Full-Alpha | `SOUND-BIBLE.md` |
| FD-10 | Bible questions before W2: scrap-bot crew (`TADR-011`) & respec opportunity | `feature-fit.md`, `OPEN-INQUIRIES.md` | S | waits on Andrew | `feature-fit.md` |
| FD-11 | Per-world lock rings carry lesson kinds in late waves | `src/world/lock_rows.gd` | S | per world | `gameplay-critique.md` |
| FD-12 | Per-world Wardens escalate per chunk lost | `src/combat/warden.gd` | S | per world | `gameplay-critique.md` |
| FD-13 | Every boss's phase floors pay overflow as a reel | `src/boss/` | M | per boss | `gameplay-critique.md` |
| FD-14 | First won fight of every world's first stage pays a part | reward gate rows | S | per world | `gameplay-critique.md` |

<a id="area-blueprint"></a>

### Scaling: the area blueprint for worlds 2 and 3 (19 November 2026)

Blueprint in [AREA-BLUEPRINT.md](sketches/core-loop/design-v3/park/AREA-BLUEPRINT.md). Order: `AB-01` now; `AB-03` → `AB-02` after sitting; `AB-09` → `AB-04`/`AB-05` for Worlds 2–3.

| ID | What it gives | Files | Size | When | Source |
| --- | --- | --- | --- | --- | --- |
| AB-01 | Locate & check in 71 approved journey/park concept pictures (or log missing) | `sketches/core-loop/design-v3/park/journeys/` | S | now | concept inventory |
| AB-02 | Area-card printer covering all 31 World 1 regions with unassigned check | `tools/`, `src/world/park/regions.gd` | S-M | post-sitting | `AREA-BLUEPRINT.md` |
| AB-03 | Written boundary-ownership rule + overlap check in `park_regions_test.gd` | `AREA-BLUEPRINT.md`, `tests/park_regions_test.gd` | S | post-sitting | idea inventory |
| AB-04 | `regions.json` for stages 3–6 (Pit, Sinkhole, Islands, Crown), 1 stage/PR | `assets/park/park_*/regions.json` | M | Full-Alpha W2/W3 | `ROADMAP.md` |
| AB-05 | Area cards + concept art boards for Dig & Highdraft areas | `design-v3/boards/` | M | Full-Alpha W2/W3 | concept inventory |
| AB-06 | Speed-platformer traversal checks (fork-to-rejoin, notice, speed tier >= 2 share) | `tools/`, `design-v3/TRAVERSAL.md` | M | post-sitting | [CS-04](#cs-04) |
| AB-07 | Join 9-step area loop to `SG-11` registered-tables checklist | `AREA-BLUEPRINT.md`, `ALPHA-PLAN.md` | S | with SG-11 | `AREA-BLUEPRINT.md` |
| AB-08 | Card session with Andrew on unused ideas (bought allies, slam plate, lap-time vault, etc.) | `DECISIONS.md` | S | waits on Andrew | idea inventory |
| AB-09 | Prove 9-step blueprint loop on one Pit area with before/after stills on fixed seed | `assets/park/park_pit/regions.json`, `park_pit.json` | M | first W2 row | PR 1173 review |

### World 1 effects critique rows (12 November 2026)

*Built: `FX-03`, `FX-04`, `FX-06`, `FX-07`, `FX-09`, `FX-20` (`colour_meanings_test`), `FX-21` (`fx_budget_test`), `FX-22`, `FX-25`.*

| ID | What the player gets | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| FX-01 | Ink-outlined two-tone kill starburst + 1-frame flash + pilot-coloured shards (taste pick A/B/C to Andrew) | `vfx.gd`, `event_kinds.gd`, `audio.gd`, `fx_library.gd` | M | PC `fx_capture.gd` & `stress_capture.gd` | E1 |
| FX-02 | Ink core on hit sparks, 2x ink-star stun halo, ink outline on damage numbers | `fx_library.gd`, `damage_numbers.gd` | S-M | PC `fx_capture.gd` contrast >= 60 on sand | E2 |
| FX-05 | Hostile mark landing: ink crack ring, dust kick, 1-frame attacker hazard flash | `src/combat/threat_grammar.gd`, `windup_poses.gd` | M | P1 stress capture; telegraph tests | E5; PF-16 |
| FX-08 | Rout named once (`ROUTED` stamp vs victory card vs arrival card) | `src/core/worlds.gd`, `flourish_rows.gd`, `spillway_story.gd` | S | word budget test; LEGIBILITY §13 | E9; `ruling cx` |
| FX-23 | Single word stamper for player/armour/panel/flourish words | `src/presentation/player_fx.gd` | M | density test; w1 fight film | E8; PF-26 |
| FX-24 | Boss phase preview & beats driven by rows for Waking & Mind | `src/combat/fight_phases.gd`, `flourish_rows.gd` | M | with FD-06 | E3 |
| FX-26 | Crew projectiles & jolt pulses emit FX-05 landing; mag trapper discs flash | `telegraph.gd`, `bola_thrower.gd`, `line_cutter.gd`, `jolt_layer.gd`, `mag_trapper.gd` | S | `landing_owner_test`, `landing_mark_test` | FX-05 review |
| FX-27 | Brindle & Warden landings (built PR 1057; open for Brindle hull flash & PC still) | `src/boss/requisition.gd`, `boss.gd`, `warden.gd` | S-M | boss/Warden telegraph tests; PC still | FX-05 review |
| FX-28 | `near_whoosh` ducks `threat_tear` (built PR 1059; open for PC mixsim read > 0 dB) | `src/presentation/mix_rows.gd`, `sfx_bank.gd` | S | PC mixsim skipper seed 1 | PC job T |
| FX-29 | Clear/edges telegraph looks so indicators stop hiding attackers (taste pick + PC capture) | `src/combat/threat_grammar.gd`, `threat_mark.gdshaderinc`, `tuning.gd` | S-M | `telegraph_clear_look_test`; `mark_cover_capture.gd` | Andrew 13 Nov |

### UI audit gaps (13 November 2026)

*Built: `UA-01`, `UA-03`, `UA-04`, `UA-05`, `UA-06`, `UA-07`, `UA-08`, `UA-09`.*

| ID | What the player gets | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| UA-02 | Colour-independent shape carriers (partly built PR 1090; stripes on soft telegraphs + combat/boss blast-ring check open) | `src/ui/gauge.gd`, `src/combat/threat_grammar.gd`, `src/combat/combat.gd` | L | `colour_cvd_test`; CVD stills | principle P2 |

### The Mac as the gate machine (17 November 2026)

*Closed: `MG-13` (PR 1115), `MG-14` (PR 1113).*

| ID | What is owed | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| MG-01 | Root-cause macOS shutdown noise or enforce periodic Linux leak shard | `scripts/sketch-smoke.mjs`, `scripts/gate/shard.mjs` | M | planted leak fails on Mac or Linux shard | PR 1099/1103 |
| MG-02 | Move 10 remaining child-spawning tests from XDG-only to `ChildRuns.home_env` | `tests/bot_*_test.gd`, `tests/trees/child_runs.gd` | S | isolated child folders on macOS | PR 1103 |
| MG-03 | 48-seed Mac vs Linux posture sweep at one commit (`OI-06` in `OPEN-INQUIRIES.md`) | posture tests, Mac + Linux | M | paired 48-seed sweep | PR 1103 |
| MG-04 | Fix load-only failures at 12-wide (`audio_achievement_test`, `audio_rescue_test`, `scenery_teardown_test`, `growth_pays_test`, `pick_card_clarity_test`, `scatter.gd:224`) | named tests, `src/world/scatter.gd` | M | 5 clean full-suite runs | w43 gate |
| MG-05 | Graded Mac frame reading (packed Mac build needs Andrew's go-ahead) | `scripts/frametime-check.mjs`, `sketch-export.mjs` | M | waits on Andrew | PR 1100 |
| MG-06 | Refuse leftover `PIN_RECORD=1`; update vignette/props Linux pins | `tests/support/pin_hash.gd`, `tools/park_props_plan.gd` | S | `PIN_RECORD=1` fails loudly | PR 1099 |
| MG-07 | Prim census last-tick scan, symlink scratch guard, audio `"now"` row, `frame_log_test` gaps | `tools/prim_census_run.gd`, `press_latency_capture.gd`, `audio.gd` | S | one test each | PR 1100–1103 |
| MG-08 | Stabilize `pilots_back`/`pilot_move` & investigate 5.7 ms `haul` in latency capture | `tools/press_latency_capture.gd` | S | 5/5 clean tries | PR 1102 |
| MG-09 | Title-to-pilot-select latency < 100 ms (currently 133–141 ms from 6x 3D pilot previews) | `src/ui/screens.gd` | M | `press_latency_capture` < 100 ms | UA-08 |
| MG-10 | Quiet refusal cue < 100 ms for no-op Ctrl/E press | `src/movement/player_ball.gd`, interact path | S | `press_latency_capture` passes both | UA-08 |
| MG-11 | Boss line-leading (`PackPressure.lead_aim`, built PR 1122): band read + lock-beat cue owed | `src/combat/pack_pressure.gd`, `src/boss/boss.gd` | M | `brindle-worst-minute` & `brindle-stop-tax` >= 2.0 | W1-31 read |
| MG-12 | Diagnose `world1_run_test` Brindle stall under high CPU load | `tests/world1_run_test.gd`, `scripts/gate/shard.mjs` | S | 20/20 passes under load >= 14 | w43 gate |
| MG-15 | Verify boom lay-ahead never pins a rolling, turning ball (`ruling cu`) | `src/combat/boom_tender.gd`, `jolt_layer.gd` | S | 24-seed turning-bot pass | w43 review |
| MG-16 | `sketch-lint` ratchet against new hardcoded park/map/pilot string-ID comparisons | `scripts/sketch-lint.mjs` | S | fails on planted compare | PR 1124–1139 audit |
| MG-17 | Run declared `# PLANT --plant=...` switches in `sketch-fast` when test changes | `scripts/sketch-fast.mjs`, `tests/support/t.gd` | M | uncaught plant reported | PR 1124–1139 audit |
| MG-18 | Require matching `scripts/gate/fixtures/tlc/` update when TLA+ coverage sync line moves | `scripts/gate/model-receipts.mjs` | S | sync-only edit fails | PR 1124–1139 audit |
| MG-19 | Doc-record hygiene checks (shared evidence home, `project-guide/` walk, ruling citation format) | `scripts/check-docs.mjs` | M | each check fails on plant | PR 1124–1139 audit |
| MG-20 | Distinct `known_failure` API in `tests/support/t.gd` separate from `skip` | `tests/support/t.gd`, `scripts/sketch-fast.mjs` | S | newly passing xfail reported | PR 1124–1139 audit |
| MG-21 | Enforce fault-switch writes allowed only from test fixtures | `scripts/sketch-lint.mjs` | S | write from `src/` fails | comment audit |
| MG-22 | Assert `park_map.gd` cache reads happen only on main thread | `src/world/park/park_map.gd` | S | off-thread read fails | comment audit |
| MG-23 | Give each telegraph warning its own identity in `bot_fairness.gd` | `tools/bot_fairness.gd` | S-M | paired same-cause tells matched separately | comment audit |

### World 1 promises (17 November 2026)

Fifteen player-facing promise cards tracked in [docs/promises/README.md](docs/promises/README.md) and [docs/promises/GAPS.tsv](docs/promises/GAPS.tsv).

| ID | What the player gets | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| W1-131 | Drawn frames on Mac never pop up over Andrew's screen | [card](docs/promises/W1-131.md); `scripts/gate/display-run.mjs` | M | 0 on-screen samples / focus steals | C5 |
| W1-132 | Every change has numeric before/after proof and a review file | [card](docs/promises/W1-132.md); `scripts/proof/` | L | tool tests with planted regressions | C4, C6, C7 |
| W1-133 | Every pack threatens a straight-rolling ball while a turning ball rides through | [card](docs/promises/W1-133.md); crew scripts | L | done-read `fast-threat` | A70, B7, B10 |
| W1-134 | Crews arrive visibly through culverts, ledges, water, or winch lines (never pop in) | [card](docs/promises/W1-134.md); `src/combat/arrival.gd` | L | done-read `arrivals-seen` | A70 |
| W1-135 | Holding grapple swing pays at every site; 1 fight/map won from height | [card](docs/promises/W1-135.md); `src/movement/harpoon.gd` | L | done-read `hook-pays` | A70, B9 |
| W1-136 | Every crew machine reads at a glance against sand and shade | [card](docs/promises/W1-136.md); `bake_look.gd`, `ball_looks.gd` | L | done-read `machines-read` | B1, B7, C2 |
| W1-137 | Clear landing cues & obstacles; camera never snaps over rim contacts | [card](docs/promises/W1-137.md); `landing_cue.gd`, `chase_camera.gd` | L | done-read `landing-read` | B1, B9 |
| W1-138 | Danger & loot outshine sand in sun and shade; crisp bursts & white hit flash | [card](docs/promises/W1-138.md); world look & effects | L | done-read `meanings-outshine-sand` | B1, C4, A72 |
| W1-139 | Minibosses, Wardens & Brindle press a straight-rolling ball; Brindle presses while reeling | [card](docs/promises/W1-139.md); boss & miniboss scripts | L | `boss-fast-threat`; `brindle-worst-minute` | A70; `ruling ed` |
| W1-140 | Fight clear lights up the exit and rewards | [card](docs/promises/W1-140.md); `clear_guide.gd`, reward arches | M | done-read `clear-guide` | B1, B6 |
| W1-141 | Every place on Dam, Flume & Slag Bowl has a purpose and ride rhythm | [card](docs/promises/W1-141.md); regions & park JSONs | L | done-read `map-regions` | B6, A70, B9 |
| W1-142 | Works are alive: pay scrap to trigger contraptions; they turn on a stopped ball | [card](docs/promises/W1-142.md); contraptions, devices | L | done-read `works-turn` | A70 |
| W1-143 | Zero unfinished stand-ins on any pilot or screen | [card](docs/promises/W1-143.md); prim census, Rivet shell | M | done-read `stand-ins-everywhere` | A70, C2 |
| W1-144 | Zero handover hitches; clean shutdown | [card](docs/promises/W1-144.md); handover & teardown | M | done-read `handover-frames` | B1 |
| W1-145 | Every promise holds for every pilot on Andrew's installed Linux build | [card](docs/promises/W1-145.md); gate plan, Sitting Kit | M | `sketch:world1-bands --sitting` READY | C4 |

### Wave 46 World 1 Demo Catalysts & Sitting Cut (21 November 2026)

*Completed in Wave 45 / Wave 46: `W45-A`–`W45-D`, `W46-15`, `W46-16`. Full blueprint in [WORLD1-DEMO-CATALYST.md](sketches/core-loop/design-v3/WORLD1-DEMO-CATALYST.md) (`ruling ei`).*

| ID | What it gives | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| W46-C1 | 2010 vinyl/album-cover pop, dawn-shade sky rim, 3-act lighting story & living gig-poster Title (`W1-47`) | `bake_look.gd`, `title_stage.gd`, `screens.gd`, presets | M | `prim_census_test`, `colour_cvd_test`, 4080 stills | `ruling ei` |
| W46-C2 | Postcard districts, hydro-boost channels, concave Flume Warden basin, Brindle horizon smoke & seamless launches | `park_dam.json`, `park_flume.json`, `contraptions.gd`, `launch.gd` | L | `snag_sweep` 0, `park_fight_bowl_test` >= 2 m | `ruling ei` |
| W46-C3 | Slapstick worker roster, Brindle true boss duel (`MG-11`, `ruling ed`, `W1-61`) & Moss's Last Call (`W1-73`) | `lock_rows.gd`, `boss.gd`, `pack_pressure.gd`, `shop.gd` | L | `boss_lead_line_test`, `brindle-worst-minute`, 4080 stills | `ruling ei` |
| W46-C4 | Purple Foreman's Kindness (`ruling ci`), defaced billboards, cute babble call-ins & living Camp | `stake_devices.gd`, `caller_tile.gd`, `lore_rows.gd`, `camp_hub.gd` | M-L | `sketch:lint`, `words-on-screen`, `sound-levels` | `ruling ei` |
| W46-C5 | Replay engine: *Dam Night Shift*, `overtime`/`crew_short` seeds, rotating sites & HARD Rungs 1–5 | `shift_board.gd`, `stage_modifier.gd`, `activities.gd`, `run_tier.gd` | M | `park_variety_test`, `EarnedSave.tla` TLC PASS | `ruling ei` |
| W46-S1 | Sitting spine, final `ruling cu`/`cy` Souls-like calibration, 4080 capture, release film & packed Linux build | `challenge_dials.gd`, `PLAY-FINDINGS.tsv`, export | L | `sketch:world1-bands --sitting` `READY` (35/35) | `rulings cu, cy, dz, ef, ei` |
| W46-18 | Modelled mend ward post replacing `BoxMesh` stand-in in `tools/prim_census_pin.tsv` | `src/world/activities.gd`, ward post GLB, `prim_census_pin.tsv` | S | `prim_census_test` green, 0 `Ward_*` stand-ins | Opus 5.5 3D unit |

---

<a id="proposed-first-sprint"></a>
<a id="task-catalogue"></a>
<a id="asset-production-cards-16-september-2026"></a>
<a id="systems-audit-add-on-11-november-2026"></a>
<a id="open-questions"></a>

## Archived heavy-lane catalogue (Sept–Nov 2026)

All foundation, handoff, Jev Lab, direction-foundation, asset-tooling, comps-study, systems-audit, and heavy-lane question records below are **historical and closed/parked** (full verbatim card prose preserved in git history prior to DC-2; execution receipts in [TRACKING.md](TRACKING.md) and `docs/project/tracking/EVENTS-0058-0627.md`). Explicit `<a id="..."></a>` anchors preserve every cross-reference across the repo.

### Completed & parked card families

| Family | Status | Preserved Anchors & Summary |
| --- | --- | --- |
| Publication & Sprint 0 | Done | <a id="pub-01"></a>`PUB-01` (private repo publication); <a id="s0-01"></a><a id="s0-02"></a><a id="s0-03"></a><a id="s0-04"></a><a id="s0-05"></a><a id="s0-06"></a><a id="s0-07"></a><a id="s0-08"></a><a id="s0-09"></a><a id="s0-10"></a><a id="s0-11"></a><a id="s0-12"></a><a id="s0-13"></a><a id="s0-14"></a>`S0-01`–`S0-14` (Operational Sprint 0 Godot 4.7.2 & TADR-002/004/005 native smoke proofs). |
| Foundation & Handoff | Done | <a id="hf-01"></a><a id="hf-02"></a><a id="hf-03a"></a><a id="hf-03b"></a><a id="hf-04a"></a><a id="hf-04b"></a><a id="hf-05"></a><a id="hf-06a"></a><a id="hf-06b"></a><a id="hf-07a"></a><a id="hf-07b"></a><a id="hf-08"></a><a id="hf-09"></a><a id="hf-10"></a>`HF-01`–`HF-10` (foundation architecture, persistence, save recovery, migration); <a id="pd-01"></a><a id="pd-02"></a><a id="pd-03"></a>`PD-01`–`PD-03` (production art/UI/sound briefs); <a id="np-01"></a>`NP-01` (native proof repair); <a id="nq-01"></a>`NQ-01` (native qualification). |
| Technical Bible & Schemas | Done | <a id="th-01"></a><a id="th-02"></a><a id="th-03"></a><a id="th-04"></a><a id="th-05"></a><a id="th-06"></a><a id="th-07"></a><a id="th-08"></a><a id="th-09"></a><a id="th-10"></a><a id="th-11"></a><a id="th-12"></a><a id="th-13"></a><a id="th-14"></a><a id="th-15"></a><a id="th-16"></a><a id="th-17"></a><a id="th-18"></a><a id="th-19"></a><a id="th-20"></a><a id="th-21"></a><a id="th-22"></a><a id="th-23"></a><a id="th-24"></a><a id="th-25"></a><a id="th-26"></a><a id="th-27"></a><a id="th-28"></a><a id="th-29"></a><a id="th-30"></a><a id="th-31"></a>`TH-01`–`TH-31` (technical contracts & audit); <a id="sc-01"></a><a id="sc-02"></a><a id="sc-03"></a><a id="sc-04"></a><a id="sc-05"></a><a id="sc-06"></a><a id="sc-07"></a><a id="sc-08"></a>`SC-01`–`SC-08` (authored schema specs); <a id="fr-01"></a><a id="fr-02"></a><a id="fr-03"></a><a id="fr-04"></a><a id="fr-05"></a><a id="fr-06"></a><a id="fr-07"></a><a id="fr-08"></a><a id="fr-09"></a><a id="fr-10"></a><a id="fr-11"></a>`FR-01`–`FR-11` (formal specs); <a id="tl-01"></a><a id="tl-02"></a><a id="tl-03"></a><a id="tl-04"></a>`TL-01`–`TL-04` (tooling specs). |
| Browser & Art/Sound Batch | Parked / Superseded | <a id="lg-01"></a><a id="lg-02"></a><a id="lg-03"></a><a id="lg-04"></a><a id="lg-05"></a><a id="lg-07"></a>`LG-01`–`LG-05`, `LG-07` (lightning browser proof); <a id="ar-01"></a><a id="ar-02"></a><a id="ar-03"></a><a id="ar-04"></a><a id="ar-05"></a><a id="ar-06"></a><a id="ar-07"></a><a id="ar-08"></a>`AR-01`–`AR-08` (art reference batch); <a id="art-01"></a><a id="art-02"></a><a id="art-03"></a><a id="art-04"></a><a id="art-05"></a><a id="art-06"></a><a id="art-07"></a><a id="art-08"></a><a id="art-09"></a><a id="art-10"></a><a id="art-11"></a><a id="art-12"></a><a id="art-13"></a><a id="art-14"></a><a id="art-15"></a><a id="art-16"></a><a id="art-17"></a><a id="art-18"></a><a id="art-19"></a><a id="art-20"></a><a id="art-21"></a><a id="art-22"></a><a id="art-23"></a><a id="art-24"></a><a id="art-25"></a><a id="art-26"></a><a id="art-27"></a><a id="art-28"></a><a id="art-29"></a>`ART-01`–`ART-29` (16 Sept asset cards); <a id="snd-01"></a><a id="snd-02"></a><a id="snd-03"></a><a id="snd-04"></a><a id="snd-05"></a>`SND-01`–`SND-05` (sound batch). |
| Jev Lab, Direction & Tooling | Done | <a id="jl-00"></a><a id="jl-01"></a><a id="jl-02"></a><a id="jl-03"></a><a id="jl-04"></a><a id="jl-05"></a><a id="jl-05b"></a><a id="jl-05c"></a><a id="jl-06"></a><a id="jl-07"></a><a id="jl-08"></a><a id="jl-09"></a><a id="jl-10"></a><a id="jl-11"></a><a id="jl-12"></a><a id="jl-13"></a><a id="jl-14"></a><a id="jl-15"></a><a id="jl-16"></a><a id="jl-17"></a><a id="jl-18"></a><a id="jl-18b"></a><a id="jl-18c"></a><a id="jl-19"></a><a id="jl-20"></a><a id="jl-21"></a><a id="jl-21b"></a><a id="jl-22"></a><a id="jl-23"></a><a id="jl-24"></a><a id="jl-25"></a><a id="jl-26"></a><a id="jl-27"></a><a id="jl-28"></a><a id="jl-29"></a><a id="jl-30"></a><a id="jl-31"></a>`JL-00`–`JL-31` (Jev Lab program); <a id="df-01"></a><a id="df-02"></a><a id="df-03"></a><a id="df-04"></a><a id="df-05"></a>`DF-01`–`DF-05` (`TADR-006`–`TADR-010` & Bible harmonization); <a id="at-01"></a><a id="at-02"></a>`AT-01`–`AT-02` (asset budgets & Blender fur/accessory kit). |
| Comps & Systems Audit | Done | <a id="L6361"></a><a id="cs-01"></a>`CS-01` (RoR2 & Isaac), <a id="cs-02"></a>`CS-02` (Gunfire Reborn), `CS-03` (Roboquest), <a id="cs-04"></a>`CS-04` (3D speed platformers, `design-v3/research/comps/speed3d/README.md`); <a id="sa-a"></a>`SA-A` (systems map), `SA-B` (economy), <a id="sa-c"></a>`SA-C` (depth/feel), <a id="sa-d"></a>`SA-D` (feature fit), <a id="sa-e"></a>`SA-E` (first 15 min), <a id="sa-f"></a>`SA-F` (break-it audit). |
| Heavy-Lane Questions | Reconciled in `TRACKING.md` | Engineering: <a id="q-e01"></a>`Q-E01`, <a id="q-e03"></a>`Q-E03`, <a id="q-e04"></a>`Q-E04`, <a id="q-e05"></a>`Q-E05`, <a id="q-e06"></a>`Q-E06`, <a id="q-e07"></a>`Q-E07`, <a id="q-e08"></a>`Q-E08`, <a id="q-e09"></a>`Q-E09`, <a id="q-e10"></a>`Q-E10`, <a id="q-e11"></a>`Q-E11`, <a id="q-e12"></a>`Q-E12`, <a id="q-e13"></a>`Q-E13`, <a id="q-e14"></a>`Q-E14`. Product: <a id="q-p01"></a>`Q-P01`, <a id="q-p02"></a>`Q-P02`, <a id="q-p03"></a>`Q-P03`, <a id="q-p04"></a>`Q-P04`, <a id="q-p05"></a>`Q-P05`, <a id="q-p06"></a>`Q-P06`, <a id="q-p07"></a>`Q-P07`, <a id="q-p08"></a>`Q-P08`, <a id="q-p09"></a>`Q-P09`, <a id="q-p10"></a>`Q-P10`, <a id="q-p11"></a>`Q-P11`, <a id="q-p12"></a>`Q-P12`, <a id="q-p13"></a>`Q-P13`, <a id="q-p14"></a>`Q-P14`, <a id="q-p15"></a>`Q-P15`, <a id="q-p16"></a>`Q-P16`, <a id="q-p17"></a>`Q-P17`, <a id="q-p18"></a>`Q-P18`, <a id="q-p19"></a>`Q-P19`, <a id="q-p20"></a>`Q-P20`, <a id="q-p21"></a>`Q-P21`, <a id="q-p22"></a>`Q-P22`, <a id="q-p23"></a>`Q-P23`, <a id="q-p24"></a>`Q-P24`, <a id="q-p25"></a>`Q-P25`, <a id="q-p26"></a>`Q-P26`, <a id="q-p27"></a>`Q-P27`, <a id="q-p28"></a>`Q-P28`, <a id="q-p29"></a>`Q-P29`, <a id="q-p30"></a>`Q-P30`, <a id="q-p31"></a>`Q-P31`, <a id="q-p32"></a>`Q-P32`, <a id="q-p33"></a>`Q-P33`, <a id="q-p34"></a>`Q-P34`, <a id="q-p35"></a>`Q-P35`, <a id="q-p36"></a>`Q-P36`, <a id="q-p37"></a>`Q-P37`, <a id="q-p38"></a>`Q-P38`, <a id="q-p39"></a>`Q-P39`, <a id="q-p40"></a>`Q-P40`, <a id="q-p41"></a>`Q-P41`, <a id="q-p42"></a>`Q-P42`, <a id="q-p43"></a>`Q-P43`, <a id="q-p44"></a>`Q-P44`, <a id="q-p45"></a>`Q-P45`, <a id="q-p46"></a>`Q-P46`, <a id="q-p47"></a>`Q-P47`, <a id="q-p48"></a>`Q-P48`. |
