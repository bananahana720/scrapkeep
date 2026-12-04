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

*Built/archived: `W1-01`–`W1-10`, `W1-11` (built PR 852; PC film stills 025, 044 in Gate PC lane), `W1-12`–`W1-15`, `W1-16` (PR 1069), `W1-17`, `W1-21`–`W1-29`, `W1-31` (PR 1101), `W1-32`–`W1-43`, `W1-44` (PR 816), `W1-46`–`W1-48`, `W1-81`–`W1-93`, `W1-100`–`W1-102`, `W1-107` (PR 1071), `W1-108`–`W1-112`, `W1-113`, `W1-114`, `W1-115` (`fd2987afc`), `W1-116`, `W1-117`, `W1-118` (built `fd2987afc` headless/synthetic proof; live GPU `hud_contrast_capture` outside headless Mac), `W1-119` (`fd2987afc`), `W1-146`, `W1-147` (`dd98bf9c1`, Linux & Mac `run_tier_test` pins), `W1-148`–`W1-155`, `W1-157` (`63c262b09`), `W1-158`–`W1-160`, `W1-161` (`fd2987afc`), `W1-162` (`fd2987afc`), `W1-164` (`28ed3f4b8`) (see [Archived World-1 sitting & completed cards](#archived-world-1-sitting--completed-cards)).*

| ID | What the player gets | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| W1-18 | Power read: lab run where a bot uses part abilities & buys toward a maker pair to measure 16 parts vs 3 | `tools/sysaudit/` (lab only) | S | lab report | SA-B |
| W1-19 | Quit during launch under comic swipe and Continue verified on rendered build | PC lane run only | S | one rendered quit + Continue receipt | [SA-F](#sa-f) |
| W1-20 | Re-measure dense-fight frame findings alone on idle RTX 4080 (107 s hitch, CPU p99) | PC lane run only | S | MangoHud / frame probe on idle 4080 | PF-44, PF-45 |
| W1-30 | Re-land difficulty stack fixes (pocket entry fairness, ultimate crowd count, flume small-ball band) | `src/core/challenge_dials.gd` | L | 24-seed w1 band read | difficulty-plan.md |
| W1-45 | Twin-line grapple prototype (PR 771) awaits Andrew's feel check | `src/movement/harpoon.gd` | M | waits on Andrew | PR 771 |
| W1-94 | Fleet work crews in field (stamping, tallying) — parked until after sitting so they do not read as enemies | `src/world/ambient_life.gd` | M | waits on Andrew (after sitting) | AMBIENT-LIFE.md |
| W1-103 | Survey posts (`--posts=on`, built in `survey_posts.gd`) + optional critter den/chalk note/sluice wheel if posts read well | `src/world/survey_posts.gd` | M | `survey_posts_test`; PC frame receipt | 14 Nov stakes pick |
| W1-104 | Brindle bowl approach POIs (pieces 1–3 built behind `--approach=on`; pieces 4–7 rim lockers, scooter shed, parade deck, release pile open) | `src/world/bowl_approach.gd`, `src/boss/arena.gd` | M | `bowl_approach_test`; PC frame receipt | 14 Nov concept |
| W1-105 | Brindle cued slag ring preview band at sound cue (**held for Andrew's ruling** — `OPEN-INQUIRIES.md`) | `src/boss/boss.gd` (`_step_reprise`) | S | waits on Andrew; preview == committed test | PF-16 hit 4 |
| W1-106 | Brindle hook turn visible hull brace at ratchet cue (**held for Andrew's ruling** — `OPEN-INQUIRIES.md`) | `src/boss/boss.gd`, `src/boss/requisition.gd` | S | waits on Andrew; brace clip test | PF-16 hit 5 |
| W1-120 | Design call: should same-tick pickup always apply armour before damage? | `src/core/run_state.gd` (`_damage_armored`) | S | `contact_orders_all_test` unpinned | F-C (PR 1092) |
| W1-121 | Ruling `ea` call for Andrew: launch backfill for rewards settled in profile without unlock | `src/core/progress.gd` (`backfill_rewards`) | S | waits on Andrew; backfill test | rewards R-1 |
| W1-156 | Launch guide rings match slow-entry ramp path (parked draft PR 1171, 0.17–0.25 m off inside 3.2 m ring) | `src/world/launch.gd` (`path_point`) | M | waits on Andrew (3rd round) | w44 audit |
| W1-163 | Re-sync hazard TLA+ model coverage line against `natural.gd` commits (`cand/full-alpha-rc` synced at `3f7061280`; post-ToM `natural.gd` re-sync handled by `F3` / M5 TLC pass) | `.agents/skills/scrapkeep-verify-formal/references/hazard-coverage.md` | S | fresh TLC receipt | w44 audit |

### World 1 now: from the gameplay critique (12 November 2026)

*Built/archived: `W1-60` (superseded by `ruling es`), `W1-61`, `W1-62`, `W1-63` (PR 1046), `W1-64`–`W1-68`, `W1-69` (PR 910), `W1-70`, `W1-71` (PR 901), `W1-72`, `W1-73` (PR 928), `W1-74` (PR 925), `W1-75` (PR 901), `W1-76` (PR 925), `W1-77` (PR 1046), `W1-78`, `W1-79` (PR 928), `W1-82`.*

*All World 1 gameplay-critique rows built or superseded (`W1-60` archived under `ruling es`).*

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

*Built: `SG-01` (`new_world_cost_test.gd`), `SG-02` (`084ef0394`), `SG-03` (`084ef0394`), `SG-04` (`084ef0394`), `SG-05` (`kind_wiring_test.gd`), `SG-06` (`pocket_library.gd`, `29551e2e4`), `SG-07` (`084ef0394`), `SG-08` (`084ef0394`, headless per-map spec/load/reset proofs), `SG-09` (`084ef0394`), `SG-10` (`084ef0394`), `SG-11` (`084ef0394`), `SG-12`, `SG-13` (`prim_census`), `SG-14`, `SG-15`, `SG-16`.*

*All 16 scaling-groundwork rows built.*

### Scaling: feature depth (built behind a flag, or after the sitting)

*Built: `FD-06` (`FightPhases`, `waking.gd`, `mind.gd`, `miniboss.gd`), `FD-07` (`lore_rows.gd` W2/W3), `FD-08` (`W48-FIX` `PF-41`–`PF-43` code/tests green; sitting/release film open), `FD-09` (`phase_music.gd`), `FD-11` (`lock_rows.gd`), `FD-12` (`warden.gd` `on_chunk_lost` / `2299e206d`).*

| ID | What the player gets later | Files | Size | When | Source |
| --- | --- | --- | --- | --- | --- |
| FD-01 | Run modifiers (`--run-modifiers=on`, starting with `short crew`; rename `overtime` seed per `ruling cx`) | `src/core/shift_board.gd` | M | behind flag / post-sitting | `shift_board.gd` |
| FD-02 | Stage variants (`dam_night_shift`, `flume_backwash` park JSON variants) | `assets/park/park_dam/`, `park_flume/`, `stage_modifier.gd` | L | post-sitting | `map-audit.md` |
| FD-03 | Shift-board punch cards past 3 with unlock-gated anticipation | `src/core/shift_board.gd` | M | post-sitting | `ROADMAP.md` |
| FD-04 | Pearl/gold rarity schema rows with zero drop weight (content post-alpha, `ruling bn`) | `src/build/item_gen.gd` | S | post-alpha | `ROADMAP.md` |
| FD-05 | The Mind's purple offerings (temp buff, permanent item) | spec first | M | post-alpha | 23 Oct cards |
| FD-10 | Bible questions before W2: scrap-bot crew (`TADR-011`) & respec opportunity | `feature-fit.md`, `OPEN-INQUIRIES.md` | S | waits on Andrew | `feature-fit.md` |
| FD-13 | Every boss's phase floors pay overflow as a reel (partly built: Brindle `W1-61` landed; Waking & Mind phase-floor overflow reel post-sitting) | `src/boss/` | M | per boss / post-sitting | `gameplay-critique.md` |
| FD-14 | First won fight of every world's first stage pays a part | reward gate rows | S | per world / post-sitting | `gameplay-critique.md` |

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

*Built: `FX-01` (PR 912, `3e6999b5e` Andrew's pick; PC `fx_capture`/`stress_capture` in PC lane), `FX-02` (PR 912; PC `fx_capture` contrast read in PC lane), `FX-03`, `FX-04`, `FX-05` (PR 935; P1 stress capture in PC lane), `FX-06`, `FX-07`, `FX-08` (PR 885), `FX-09`, `FX-20` (`colour_meanings_test`), `FX-21` (`fx_budget_test`), `FX-22`, `FX-23` (`fd2987afc` `word_room_test.gd`; `w1 fight film` PC-only), `FX-24` (`fd2987afc`, `waking_mind_phase_preview_test.gd`), `FX-25`, `FX-26` (PR 941), `FX-29` (PR 962 + `83b25f467` `--telegraph=tape` default; `mark_cover_capture.gd` in PC lane).*

| ID | What the player gets | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| FX-27 | Brindle & Warden landings (built PR 1057; open for Brindle hull flash & PC still) | `src/boss/requisition.gd`, `boss.gd`, `warden.gd` | S-M | boss/Warden telegraph tests; PC still | FX-05 review |
| FX-28 | `near_whoosh` ducks `threat_tear` (built PR 1059; open for PC mixsim read > 0 dB) | `src/presentation/mix_rows.gd`, `sfx_bank.gd` | S | PC mixsim skipper seed 1 | PC job T |

### UI audit gaps (13 November 2026)

*Built: `UA-01`, `UA-03`, `UA-04`, `UA-05`, `UA-06`, `UA-07`, `UA-08`, `UA-09`.*

| ID | What the player gets | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| UA-02 | Colour-independent shape carriers (partly built PR 1090 / `28ed3f4b8` / `83b25f467`; stripes on soft telegraphs + combat/boss blast-ring check + CVD stills open) | `src/ui/gauge.gd`, `src/combat/threat_grammar.gd`, `src/combat/combat.gd` | L | `colour_cvd_test`; CVD stills | principle P2 |

### The Mac as the gate machine (17 November 2026)

*Closed: `MG-01` (`ea88b74d0`, `9b01f6791`), `MG-02` (child `HOME` auto-isolation + `bot_*_test.gd` + tools), `MG-04` (`08c8db14a`, `9111ec924`, `20c5ff290`, `5ff13459f`), `MG-06` (`15c6ce823`), `MG-07` (`prim_census_run.gd` final-tick scan, `press_latency_capture.gd` symlink guard, `audio.gd` `INVALID_ID` `"skip"`, `frame_log_test.gd`), `MG-08` (`press_latency_capture.gd` settle/freeze + `_rest_ball` + `answering_frames`, `press_latency_measure_test.gd` 44/44 green; `display-run.mjs --offscreen` refuses un-watched `press_latency_capture.gd` on Mac), `MG-09` (`e338159e8`, `2785ea1fc`), `MG-10` (`2df53514e`, `7242a8590`), `MG-12` (`shard.mjs` `BOT_ALONE`, `101d60011`), `MG-13` (PR 1115), `MG-14` (PR 1113), `MG-16` (`15c6ce823`), `MG-17` (`# PLANT` switches in `sketch-fast.mjs` + `t.gd`), `MG-18` (4 Rewards TLC fixtures + `syncMovesWithoutFixtures` in `model-receipts.mjs`), `MG-19` (`2c7f7f7c9`, `303ed5afc`, `cd6fbc55e`), `MG-20` (`known_failure` API in `t.gd` + `sketch-fast.mjs`), `MG-21` (`63c262b09`), `MG-22` (`28ed3f4b8`), `MG-23` (`15c6ce823`, `5499094f6`).*

| ID | What is owed | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| MG-03 | 48-seed Mac vs Linux posture sweep at one commit (`OI-06` in `OPEN-INQUIRIES.md`) | posture tests, Mac + Linux | M | paired 48-seed sweep | PR 1103 |
| MG-05 | Graded Mac frame reading (packed Mac build needs Andrew's go-ahead) | `scripts/frametime-check.mjs`, `sketch-export.mjs` | M | waits on Andrew | PR 1100 |
| MG-11 | Boss line-leading (`PackPressure.lead_aim`, built PR 1122): band read + lock-beat cue owed | `src/combat/pack_pressure.gd`, `src/boss/boss.gd` | M | `brindle-worst-minute` & `brindle-stop-tax` >= 2.0 | W1-31 read |
| MG-15 | Verify boom lay-ahead never pins a rolling, turning ball (`ruling cu`; unit-verified in `lay_ahead_test.gd`; 24-seed turning-bot / fast-rider check tracked on `W1-133` `G2`) | `src/combat/boom_tender.gd`, `jolt_layer.gd` | S | 24-seed turning-bot pass | w43 review |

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

### Wave 46 World 1 Demo Catalysts & Sitting Cut (21 November 2026)

*Completed in Wave 45 / Wave 46 / M4: `W45-A`–`W45-D`, `W46-15`, `W46-16`, `W46-18` (`0ebe5865a`, `54b62e2dd`, `mend_ward_post.glb`, `prim_census_pin.tsv` cleared). Full blueprint in [WORLD1-DEMO-CATALYST.md](sketches/core-loop/design-v3/WORLD1-DEMO-CATALYST.md) (`ruling ei`).*

| ID | What it gives | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| W46-C1 | 2010 vinyl/album-cover pop, dawn-shade sky rim, 3-act lighting story & living gig-poster Title (`W1-47`; built in code/tests; PC 4080 stills in C4 PC lane) | `bake_look.gd`, `title_stage.gd`, `screens.gd`, presets | M | `prim_census_test`, `colour_cvd_test`, 4080 stills | `ruling ei` |
| W46-C2 | Postcard districts, hydro-boost channels, concave Flume Warden basin, Brindle horizon smoke & seamless launches (built in code/tests; PC 4080 stills in C4 PC lane) | `park_dam.json`, `park_flume.json`, `contraptions.gd`, `launch.gd` | L | `snag_sweep` 0, `park_fight_bowl_test` >= 2 m | `ruling ei` |
| W46-C3 | Slapstick worker roster, Brindle true boss duel (`MG-11`, `ruling ed`, `W1-61`) & Moss's Last Call (`W1-73`) (built in code/tests; PC 4080 stills in C4 PC lane) | `lock_rows.gd`, `boss.gd`, `pack_pressure.gd`, `shop.gd` | L | `boss_lead_line_test`, `brindle-worst-minute`, 4080 stills | `ruling ei` |
| W46-C4 | Purple Foreman's Kindness (`ruling ci`), defaced billboards, cute babble call-ins & living Camp (built in code/tests; PC `sound-levels` / `first-timer-read` in C4 PC lane) | `stake_devices.gd`, `caller_tile.gd`, `lore_rows.gd`, `camp_hub.gd` | M-L | `sketch:lint`, `words-on-screen`, `sound-levels` | `ruling ei` |
| W46-C5 | Replay engine: *Dam Night Shift*, `overtime`/`crew_short` seeds, rotating sites & HARD Rungs 1–5 (built in code/tests; 4080 Night Shift capture in C4 PC lane & `EarnedSave.tla` TLC verified in M5) | `shift_board.gd`, `stage_modifier.gd`, `activities.gd`, `run_tier.gd` | M | `park_variety_test`, `EarnedSave.tla` TLC PASS | `ruling ei` |
| W46-S1 | Sitting spine, final `ruling cu`/`cy` Souls-like calibration, 4080 capture, release film & packed Linux build (calibration & `ruling es` RVTM landed `09ef8f2b0`; 4080 capture, C4 `eye.mjs` release film & C5 `Scrapkeep.AppImage` in C4/C5 PC lane) | `challenge_dials.gd`, `PLAY-FINDINGS.tsv`, export | L | `sketch:world1-bands --sitting` `READY` (35/35) | `rulings cu, cy, dz, ef, ei` |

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

### Archived World-1 sitting & completed cards

*Non-dispatch archive preserving anchors for World-1-only sitting cards superseded by `ruling es` (`cand/full-alpha-rc`) and completed UI/input cards.*

| Archived Family | Disposition | Preserved Anchors & Verification Summary |
| --- | --- | --- |
| Superseded World-1-only sitting gates | Superseded by `ruling es` | <a id="w1-60"></a>`W1-60` (World 1 Brindle end default moved behind explicit `--final-world=1`; `--profile=sitting*` now defaults to Full-Alpha Worlds 1–3 via `SITTING_SET`), <a id="w1-145"></a>`W1-145` ([card](docs/promises/W1-145.md); World-1-only `world1-bands --sitting` replaced by Full-Alpha `scripts/alpha-bands.mjs` Stages 1–6 RVTM). |
| Completed cold-player input & transition cards | Built & verified | <a id="w1-06"></a>`W1-06`, <a id="w1-68"></a>`W1-68`, <a id="w1-112"></a>`W1-112`, <a id="w1-150"></a>`W1-150`–<a id="w1-155"></a>`W1-155`, <a id="w1-158"></a>`W1-158`–<a id="w1-160"></a>`W1-160` (`tom_input_rebind_pad_test.gd`, `tom_transitions_test.gd`, `sketch-lint` `L16`, `check:docs` Sitting Kit guard). |
