"""Units of round 48, read by make-round.py. Each unit was scoped at `fd91070db` by a read-only scout and checked by a second read-only agent; both are on one scope page per unit (`scope-r48-<unit>.md`). V8 sends three hand-copied material jobs through the helper that already owns each, pinned by a new material test; K3 deletes group constants and a function the game never uses and moves seven word caps to the test helper that reads them; D7 rewrites the line citations of three park stage pages as names and adds a guard; G34 fixes the gate scripts' date arguments and the machine lock's queue order; T16 closes four small test gaps."""
import pathlib
import runpy

_R45 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r45.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R45["COMMON"]
POOL = _R45["POOL"]
EXTRA = _R45["EXTRA"]
SCOPES_AT = "5c378745c15c9c2cefb515ec11bf9ca95ad3bfa9"
SCOPED_AT = "fd91070db"

KNOWN_REDS = (
    " `project-guide/handoff/KNOWN-FAILING.tsv` at your base lists the tests that are red on `main`, each with the checks that fail: a red whose failing checks are exactly the ones its row names is not yours. "
    "Any other red you see, run alone on your branch and on the base before you call it yours or old."
)

BUGFIX_PIN = (
    "Where a part fixes a gap in a check, its new check fails on the base by design: the rules page's \"pin the behaviour first and see it pass on the unchanged code\" does not apply to that part. Show the new check failing on the base (or on an uncommitted plant) and passing on your head, and quote the failing line in the pull request. "
)

COMMENT_RULE = (
    "A stale comment is deleted whole or left as it is: the coordinator's tool counts every changed comment line as an added comment, so never reword one. "
)


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r48-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must add binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`; your base also holds units S10 and G33, so `git diff --stat {SCOPED_AT} " + BASE + "` shows what moved since. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit."
    )


FLIGHT = (
    "Other units are in flight, and each owns its files until it lands: "
    "unit C15 (`src/boss/mind_attacks.gd` and its move to `src/combat`, `src/combat/boss_attacks.gd`, `src/boss/boss_rules.gd`, the `CONTACT_KINDS` reads in `src/boss`, every file that names the deck's path, among them line 12 of `tests/highdraft_combat_test.gd`); "
    "unit T15 (`src/presentation/ambient_life.gd`, `work_machines.gd`, `voice_synth.gd`, `src/combat/projectile.gd`, `tools/test_batch_driver.gd`, `tests/test_batch_reset_test.gd`, `tests/unit/model_loads_case.gd`); "
    "unit V7 (the `_weak_parts` lines of `src/boss/stub_boss.gd`, `waking.gd` and `mind.gd`, and `src/presentation/w50_asset_hooks.gd`); "
    "unit B11 (`tests/bot_skill_bar_test.gd`, `tests/weapon_driver_test.gd`, `tests/bot_cadence_band_test.gd`, `tests/unit/bot_driver_sources_case.gd`, `scripts/challenge/gates-lib.mjs` and its test); "
    "unit E4 (`src/core/run_state.gd`, `src/build/consumables.gd`, `src/core/companion.gd`, `src/world/trade_pockets.gd`, `src/build/build.gd`, `tests/w50_systems_opt_regression_test.gd`, `tests/build_clock_test.gd`, `tests/unit/run_state_writers_case.gd`, the run state rows of `CONTRACTS.md`); "
    "unit V8 (`src/presentation/craft/craft_lookdev.gd`, `src/presentation/craft_prop_meshes.gd`, `src/presentation/craft/enemy_boss_craft.gd`, `src/presentation/craft/camp_craft_meshes.gd`, `src/presentation/craft/craft_showcase_assembly.gd`, `src/presentation/arena_bowl_yard.gd`, `tests/palette_materials_pin_test.gd`, the new `tests/support/resource_digest.gd` and `tests/craft_materials_pin_test.gd`); "
    "unit K3 (`src/presentation/grapple_rig.gd`, `src/core/groups.gd`, `src/combat/enemy.gd`, `src/combat/ally_husk.gd`, `src/combat/grapple_mutations.gd`, `src/build/element_field.gd`, `src/combat/drill_crew.gd`, `src/core/pilot_story.gd`, `tests/support/pilot_story_check.gd`, and the tests its scope names: `grapple_muts_test`, `tally_ghost_shift_test`, `unit/world_constants_case`, `dig_combat_test`, `highdraft_combat_test` lines 338-339, `lore_tone_satire_test`, `w50_all_worlds_map_standard_test`, `w50_story_arcs_test`); "
    "unit D7 (the stage pages `1-park_dam.md`, `2-park_flume.md`, `3-park_pit.md` and line 3 of `5-park_islands.md` under `design-v3/park/stages/`, comment lines 119-120 of `tests/park_weather_test.gd`, the new `tests/unit/code_citations_case.gd`); "
    "unit G34 (`scripts/gate/tally.mjs`, `scripts/gate/release-gate-receipt.mjs`, `scripts/gate/sitting-producers.test.mjs`, `scripts/lib/machine-lock.mjs`, `scripts/sketch-smoke.test.mjs`); "
    "and unit T16 (`tests/probe_dig_floor_drop_test.gd`, `tests/park_events_ancient_test.gd`, `tests/park_park_flume_test.gd`, `tests/restart_parity_worlds_test.gd`, `tests/park_schema_test.gd`, `tests/unit/bmb_seams_case.gd`, `src/combat/warden_reactor.gd`, `tests/dam_gates_test.gd`, `tests/warden_ratchet_test.gd`). "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "V8": dict(
        branch="entropy/v8-material-helpers-reused",
        findings="The row `VM-11` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("V8") + "\n\n"
            "**Why.** The six material factories in `src/presentation` each build a different material and stay apart, but three helper jobs inside them are copied by hand, and each copy does exactly what an existing helper does: `make_weathered_pbr` repeats `enrich_standard_pbr`; ten sites duplicate and rename a preset as `CraftLookdev.duplicate_preset` does; two (three with the arena yard) repeat `CraftPropMeshes.weather_existing_material`'s grain and plate. Nothing a player sees changes: every material must come out property for property the same.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) Move the resource digest walker (`_resource`, `_walk`, `_hash`, `_hash_bytes`) from `tests/palette_materials_pin_test.gd` unchanged into a new `tests/support/resource_digest.gd` (static functions only, no static var; give each function another file calls a public name, since `palette_materials_pin_test` calls the hash directly), with the platform check and the pin-compare loop beside it so both pin tests call it; do not add another `RECORDED_ON` block (LEAD-197). `palette_materials_pin_test`'s pins stay byte for byte. "
            "(2) Pin first: a new `tests/craft_materials_pin_test.gd` pins every material the slice touches, on the unchanged code, with the check's case list (about 30 cases; the scope's longer list is not needed) plus `CampCraftMeshes.turntable_material()`; it leaves out `craft_shader_material`, which this unit does not change. `arena_bowl_yard.gd` has no class name: preload it and free the yard node the test makes. Record its pins on this Mac (macOS arm64), see it pass on the unchanged code, and commit it alone. "
            "(3a) `make_weathered_pbr` ends with `return enrich_standard_pbr(mat, normal_scale, triplanar_scale)` and loses the lines that helper sets. "
            "(3b) The preset duplicates in `camp_craft_meshes.gd` (`_sandstone_shader_mat`) and the five `craft_showcase_assembly.gd` getters call `CraftLookdev.duplicate_preset`. Leave `craft_shader_material`'s three lines in `enemy_boss_craft.gd` (its `ShaderMaterial.new()` fallback stays; dropping it is not approved). You may fold `make_unmasked_variant` too, only with a pin case per preset. "
            "(3c) The grain-and-plate copies in `weathered_material`, `brindle_armour_material` and `arena_bowl_yard.gd` call `weather_existing_material`; the new `CraftPropMeshes` preload in `enemy_boss_craft.gd` makes no L16 cycle (the check ran it); delete `arena_bowl_yard.gd`'s `PaletteMaterials` preload in the same commit, since its only readers are in the replaced block. "
            "(4) Both pin tests pass after part 3 with no pin edited. "
            "Keep the scope's leave list: `spillway_scenery`, `destructibles`, `pilot_gear_kit`, the flash-guard cache code, and `weathered_material`'s `use_plate` parameter. Commit the `.gd.uid` file of each new script (lint L18). " + COMMENT_RULE
        ),
        done="`make_weathered_pbr` calls `enrich_standard_pbr`; `camp_craft_meshes.gd` and `craft_showcase_assembly.gd` hold no hand-written duplicate-and-rename of a preset; `weathered_material`, `brindle_armour_material` and `arena_bowl_yard.gd` hold no copy of the grain-and-plate block; `craft_shader_material` is unchanged (its `duplicate(false)` in `enemy_boss_craft.gd` is the one expected hit of a search for that call in the three files); `palette_materials_pin_test` and the new `craft_materials_pin_test` pass on your head with no pin changed since the pin commit; the walker lives once, in `tests/support/resource_digest.gd`; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the V8 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `craft_materials_pin_test`, `palette_materials_pin_test`, `contraptions_materials_test`, `craft_lookdev_shader_test`, `craft_pipeline_integration_test`, `step5_enemy_boss_craft_test`, `vista_atmosphere_test`, `enemy_deflector_asset_test`, `fub_enemy_materials_test`, `table_invariants_test` and `unit_suite_test`.",
    ),
    "K3": dict(
        branch="entropy/k3-names-only-tests-use",
        findings="The rows `LEAD-248`, `LEAD-172` and `LEAD-185` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("K3") + "\n\n"
            "**Why.** Some names in `src` have no producer or no consumer in the game: groups nothing adds to or nothing reads, an empty reset function, and seven word caps only the test helper reads. Deleting or moving them removes code the game never runs. Nothing a player sees or hears changes: every group deleted is empty in every scene, tool and data file.\n\n"
            "**This is a delete unit.** Hard limit 4's exception for a brief that names what to delete applies to these deletions, and only these: `GrappleRig._reset()` and its one test call; `Groups.SPECTATOR`, `can_leave_husk`'s `is_spectator` parameter, the `or is_spectator` test, `ally_husk.gd`'s then-unread `Groups` preload, and the `ringed_out or spectator` half in `enemy.gd`; `POWERED_PROP_GROUP` with the whole `if` at `grapple_mutations.gd` line 195 (the group check and the `get_meta(\"powered\", false)` read, which has no producer) and its entry in the line-205 list; `CREATED_SURFACE_GROUP` and its `add_to_group`; `RUBBLE_WALL_GROUP` and the loop in `drill_crew.gd` that only a test's fake wall reaches (after the pin below). Run a fresh caller search for each before you delete it, and give the search and its count in the pull request.\n\n"
            "**Test expectations you may change, and only these** (each counts or checks something this unit deletes; say so in the pull request with the search): `tests/unit/world_constants_case.gd`'s \"Groups holds twelve group names\" becomes \"Groups holds eleven group names\" with 11; its scan control `seen.size() >= 20` becomes `>= 15` in part 3's commit, the first `*GROUP` deletion (src holds exactly 20 values at the base, so any deletion turns the old floor red); its `Groups.SPECTATOR` pin goes; `tests/tally_ghost_shift_test.gd`'s \"spectator ineligible\" check goes, and its other `can_leave_husk` calls drop their third argument; `tests/dig_combat_test.gd`'s \"drill_crew core-jet baited into rubble wall opens shortcut\" check is replaced by part 6's pin, which reads the real destructible's `state_of(id) == \"shattered\"` instead of the fake wall.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) `GrappleRig._reset`. (2) `Groups.SPECTATOR`. (3) `POWERED_PROP_GROUP`; `grapple_mutations.gd` is a covered file of the deferred-effects formal model, so say in the pull request that the change alters no modelled behaviour. (4) `CREATED_SURFACE_GROUP`. "
            "(5) The seven word caps move from `src/core/pilot_story.gd` to `tests/support/pilot_story_check.gd` with the same names and values; their test readers read `PilotStoryCheck`; and the three labels that say `PilotStory.validate` say `PilotStoryCheck.validate`. "
            "(6) Last, and separable: pin the drill crew's core jet breaking a real `Destructibles` in `tests/dig_combat_test.gd` (the check gives the fixture), see it pass on the unchanged code and commit it alone, then delete `RUBBLE_WALL_GROUP` and its loop (through its `opened += 1`; keep `return opened`). Keep the name `_open_rubble_shortcuts` and do not edit `_go_live`: `tests/enemy_drill_crew_asset_test.gd` pins its hash. If the pin cannot be made to pass on the unchanged code, report `BLOCKED` for part 6 only and land the rest. "
            "Leave `PILLAR_GROUP` (it has a producer, and its one test reader fails loudly), `Display.frame_smoothing`, the raw group strings in tests and tools, and the two `-26.0` effect rows; give the scope's reasons in the pull request. Report as new leads the `LoreRows` word caps only tests read, `tools/clip_dump.gd`'s dead `is_in_group(\"enemies\")` half and `Enemy.is_fleet_husk_eligible`'s copy of `can_leave_husk`. "
            "Do not edit `scripts/sketch-lint.baseline.json` unless the rewrite step only removes entries. In `tests/tally_ghost_shift_test.gd`, delete the comment at line 201 whole, and lines 24-25 whole or not at all. " + COMMENT_RULE
        ),
        done="A fresh `git grep -n -P '\\b(SPECTATOR|RUBBLE_WALL_GROUP|POWERED_PROP_GROUP|CREATED_SURFACE_GROUP)\\b|GrappleRig\\._reset|PilotStory\\.(TITLE_WORDS|PAYOFF_NAME_WORDS|CALL_WORD_CAP|EXCHANGE_WORD_CAP|STAGE_MEMO_WORD_CAP|LOSS_MEMO_WORD_CAP|NOTE_WORDS)\\b|PilotStory\\.validate' -- sketches/core-loop/src sketches/core-loop/tests sketches/core-loop/tools` prints nothing (a hit in a dated page is not yours); `can_leave_husk` takes `(kind, ringed_out)`; the drill crew pin passed on the unchanged code; only the expectations named above changed; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the K3 files named above; `tests/highdraft_combat_test.gd` is shared with C15, which edits its line 12, and you edit lines 338-339 only."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `grapple_muts_test`, `tally_ghost_shift_test`, `unit_suite_test`, `dig_combat_test`, `enemy_drill_crew_asset_test`, `highdraft_combat_test`, `lore_tone_satire_test`, `w50_all_worlds_map_standard_test`, `w50_story_arcs_test`, `world_route_test` and every other test the scope lists for a changed file.",
    ),
    "D7": dict(
        branch="entropy/d7-stage-pages-cite-names",
        findings="The rows `LEAD-261`, `LEAD-266`, `LEAD-267`, `LEAD-268` and `LEAD-269` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("D7") + "\n\n"
            "**Why.** The park stage pages cite code by line number, and a line number goes stale whenever a file changes; two citations name a symbol that is gone. Unit D6 fixed the sinkhole page. This unit rewrites the dam, flume and pit pages the same way and adds a guard so the rule holds. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** "
            "(1) to (3) Rewrite every `file.gd:N` token and every bare continuation token (the check lists the 17 continuations by page and line) in `3-park_pit.md`, `2-park_flume.md` and `1-park_dam.md` as a symbol name, one commit per page. Resolve each token at the commit that added it (`git log -S'<token>' --reverse --format=%h -- <page> | head -1`, then `git show <c>:<path>`), never against the line at the tip. Where the cited line was a comment the comment sweep deleted, name the symbol that implements the rule only if one clearly does; otherwise drop the `:N`, keep the file name, and list the token in the pull request. Keep every page's line count; edit no heading, no line inside a json fence and no line inside a marker block; add no new code fence. Change the dam page's `terrain.gd` `_grid_height` to `grid_height`. "
            "(4) In `5-park_islands.md` line 3, change `_load` to `load_glb` after you confirm it is what skips a missing shell; it can share part 3's commit. "
            "(5) Delete comment lines 119-120 of `tests/park_weather_test.gd` whole. "
            "(6) The guard: a new `tests/unit/code_citations_case.gd` (with its `.gd.uid`), run by `unit_suite_test`, refuses a `file.gd:N` citation on the pages it covers (the three pages and the sinkhole page, with the sinkhole's ruled history tokens allowed by name) and checks that each \"`symbol` in `file.gd`\" citation names a symbol the file holds. Every read goes through `tests/support/source_scan.gd`; its source roots are `res://src`, `res://tools` and `res://tests`; its shape 2 accepts `()` inside or after the backticks, with a planted control for both. The case asserts a non-zero floor on the symbols it checks (at least the count it prints on the base, about 80) so it fails when it reads nothing, and reports that count in the pull request. The symbol rule reads every stage page under `design-v3/park/stages/` and every `src/world/park/park_*.json`, listed by path in the case, since `SourceScan` lists only `.gd` files. The ruled history tokens are the sinkhole page's four (lines 352 twice, 436 and 487) and no others: rewrite flume line 401 and dam lines 320 and 323 too. Plants for each rule fail it. "
            + BUGFIX_PIN +
            "Never name a K3 delete candidate in a rewritten citation (the check lists them); if one is the only true name, keep the file name only and report it. "
            "(7) No code: give the reasons in the pull request for leaving `ATTACK-READS.md` (the check's reason: the page is already mixed and the rest is its own unit), LEAD-268 (list every `ships` reader; flipping it changes the packed registry and the budget audit) and LEAD-269. " + COMMENT_RULE
        ),
        done="`git grep -n -P '\\.gd:\\d' -- sketches/core-loop/design-v3/park/stages/1-park_dam.md sketches/core-loop/design-v3/park/stages/2-park_flume.md sketches/core-loop/design-v3/park/stages/3-park_pit.md` prints nothing; each of the 17 continuations the check lists is rewritten; each page keeps its line count; the new case passes on your head and fails on an uncommitted plant of each rule; `tests/park_weather_test.gd` changes by two deleted comment lines only; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the D7 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `unit_suite_test`, `park_weather_test`, `park_schema_test`, `park_park_flume_test` (it reads the flume page's marker blocks) and `park_park_islands_test`. Also run `npm run check:docs` and `npm run check:project`.",
    ),
    "G34": dict(
        branch="entropy/g34-gate-dates-and-lock-order",
        findings="The rows `LEAD-221`, `LEAD-222` and `LEAD-223` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G34") + "\n\n"
            "**Why.** Two gate scripts parse `--today` by hand and quietly fall back to the real date on an empty or `=` value; no test proves the tally's date reaches its ledger check; and the machine lock can let a newer waiter pass an older one when a live claim has a name that is not a ticket. Nothing a player sees or hears changes; the gate tools change on purpose.\n\n"
            "**This unit changes tool behaviour on purpose.** `tally.mjs` takes its arguments through `parseCliArgs` from `scripts/lib/cli.mjs`: it accepts `--today=D`, refuses an empty value and refuses unknown arguments with exit 2. `release-gate-receipt.mjs` keeps its own `parseReceiptArgs` (do not move it to `parseCliArgs`: it would lose its `--head` check and its `--out` default) and adds `rejectEmptyEquals: true`, so `--today=` and `--out=` now exit 2 (`--head=` and `--plan=` already did). Say each change in the pull request. One expected message changes, and only this one: in `scripts/gate/sitting-producers.test.mjs`, the `[]` case of \"release-gate: tally.mjs refuses a --today that is not a real YYYY-MM-DD day with exit 2\" matches `/--today requires a value/`; its exit 2 and empty stdout stay asserted.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-221 and LEAD-222: both scripts' date arguments, and a test that gives the tally its own ledger and plan in a temporary folder made with `withTempDir` and proves `--today` reaches `checkLedger` (name the planted plan file plainly, for example `plan.md`). "
            "(2) LEAD-223: `slotsAhead` checks the ticket pattern before the order, so a live claim that is not a ticket blocks every slot whatever its name; the name test gains the planted name `claim-54321-abc123`. "
            "(3) LEAD-223's test gaps (tests only): extend \"independent runs share slots and reclaim a killed holder\" so a newer, faster waiter cannot pass an older one, and check a waiter keeps its ticket after the quiet-hold give-back. With correct code the order is deterministic; under a planted order break the failure is very likely, not certain, so report the plant's failures over several runs. Leave any part of it that cannot run fast and deterministically, and say why. "
            + BUGFIX_PIN + COMMENT_RULE
        ),
        done="`tally.mjs` parses arguments through `parseCliArgs`; `release-gate-receipt.mjs` keeps `parseReceiptArgs` with `rejectEmptyEquals: true`; an empty `--today=` on either script, an empty `--out=` on the receipt and an unknown argument on the tally exit 2; the ledger test fails if `today` is dropped from the ledger call (show it with an uncommitted plant); the name test with `claim-54321-abc123` fails on the base; the only changed expectation is the one named above; no comment added; every Node check passes.",
        flight=FLIGHT.format(own="You own the G34 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/gate/gate.test.mjs scripts/gate/pc.test.mjs scripts/gate/sitting-producers.test.mjs scripts/sketch-smoke.test.mjs` (the first two run the real tally). Give each long Node run a time limit; on 4 December 2026 one `npm test` hung for two hours on a test that passed alone in two seconds.",
    ),
    "T16": dict(
        branch="entropy/t16-small-test-gaps",
        findings="The rows `LEAD-276`, `LEAD-265`, `LEAD-209` and `LEAD-210` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T16") + "\n\n"
            "**Why.** Four small test gaps: a comment and three guards that went stale when unit W9 moved `apply_swap`; a park schema check that hides a park file's load error; a ball reach-in scan with no positive control; and a closed reach-in scan that misses the quoted `get(\"_charging\")` form, while `warden_reactor.gd` itself reads the Warden's private state. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-276: delete header lines 3-6 of `tests/probe_dig_floor_drop_test.gd` whole (keep line 7) and the three always-true `\"swaps\" in` guards; each test keeps its result on every map it runs. "
            "(2) LEAD-265: `park_schema_test.gd` reports each park file's load error with `ParkSchema.describe`, and `_home_rows()` is deleted; the check \"a missing park file reads no home rows\" becomes \"a missing park file is a load error\" (say in the pull request why that is not a weakening: the old check tested the deleted helper). "
            "(3) LEAD-209: hoist the two ball reach-in patterns of `tests/unit/bmb_seams_case.gd` to constants and add planted controls through `SourceScan.search`. The case's own file is scanned, so split every planted private name inside a string (`\"ball._\" + \"rigid\"`), as the check gives it; show that the real scans still pass. "
            "(4) LEAD-210, two commits: (4a) add the quoted `\"_charging\"` and `\"_pulse_clock\"` to the closed reach-in list and its scan pattern in place; do not extract the loop into a helper. (4b) `warden_reactor.gd` reads `is_charging()` and `pulse_clock()` instead of the private names, `dam_gates_test.gd`'s `Reactor` gains `is_charging()` and `warden_ratchet_test.gd`'s `Mount` gains both; delete the two `allowed` entries for `._charging` and `._pulse_clock` in `bmb_seams_case.gd`, which then have no reader; the `warden._charge_time` write stays and is named in the pull request as a reach-in left on purpose. Before you edit, list the stand-ins that reach `WardenReactor.step` or `on_charge` among the test files that name `warden_reactor.gd` or `mount_driver` (the check's wide search prints mostly unrelated hits); at the base they are only those two. "
            + BUGFIX_PIN +
            "Run the plants in their own call (`--test unit_suite_test --test park_schema_test`) and revert them before the plain call and the focused extra call; the plain call picks many tests through `warden_reactor.gd` and runs long. " + COMMENT_RULE
        ),
        done="`git grep -n -P 'map_gorge\\.gd apply_swap|\"swaps\" in ' -- sketches/core-loop/tests` prints nothing; `_home_rows` has no definition or caller; `bmb_seams_case.gd` has planted controls that fail on a plant and the real scans pass; the closed scan forbids the quoted `_charging` and `_pulse_clock`; `git grep -n -P 'warden\\.(_charging|_pulse_clock)\\b' -- sketches/core-loop/src` prints nothing; no other expectation changed; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the T16 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `unit_suite_test`, `park_schema_test`, `probe_dig_floor_drop_test`, `park_events_ancient_test`, `park_park_flume_test`, `restart_parity_worlds_test`, `dam_gates_test`, `warden_ratchet_test`, `warden_reactor_test`, `park_reactor_contact_grace_test` and `park_reactor_rhythm_test`.",
    ),
}
