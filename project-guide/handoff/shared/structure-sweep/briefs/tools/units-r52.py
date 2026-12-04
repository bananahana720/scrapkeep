"""Units of round 52, read by make-round.py. Each unit was scoped at `0843f6bc1` by a read-only scout and checked by a second read-only agent; both are on one scope page per unit (`scope-r52-<unit>.md`). K6 deletes a constant only tests read and the ingot names and keys nothing reads, and drives the ingot readout from one tier list; G38 folds six hand copies of a flag check into the shared helper and deletes two parser options only their own test uses; B13 deletes three warm-up caches nothing reads and records why the surviving statics are safe to share; G39 closes small gaps in the reset lint and two source-scan cases; T20 moves twelve more tests onto the shared source reader and one test's source checks into a unit case."""
import pathlib
import runpy

_R45 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r45.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
_R48 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r48.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R45["COMMON"]
POOL = _R45["POOL"]
EXTRA = _R45["EXTRA"]
KNOWN_REDS = _R48["KNOWN_REDS"]
COMMENT_RULE = _R48["COMMENT_RULE"]
SCOPES_AT = "b8eb76a664fd96ee94d0f0fa5860590ec59400e1"
SCOPED_AT = "0843f6bc1"
ZSH = " In zsh, write `${T}:path` with braces in every `git show` and `git grep`; `$T:s...` is read as a zsh modifier and silently shows the wrong file."


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r52-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        "Your base is the commit the scope was made at. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = (
    "Other units are in flight, and each owns its files until it lands: "
    "unit C15 (`src/boss/mind_attacks.gd` and its move to `src/combat`, `src/combat/boss_attacks.gd`, `src/combat/combat.gd`, `src/combat/cannon_kit.gd`, `relic_swaps.gd`, `ultimate.gd`, `src/boss/boss.gd`, `boss_rules.gd`, `mind.gd`, `waking.gd`, `src/presentation/harmony.gd`, `quiet_gun.gd`, `tools/attack_sheet_core.gd`, `CONTRACTS.md`, `ARCHITECTURE.md`, `src/combat/README.md` and the tests that name the deck's path, among them `tests/threat_sites_test.gd`, `tests/highdraft_combat_test.gd` and `tests/kit_cue_level_test.gd`); "
    "unit V9 (`src/presentation/w50_asset_hooks.gd`, `tests/unit/world_reach_ins_case.gd`); "
    "unit B12 (the tree-pick lines of `tools/bot_driver.gd`, the new `tools/bot_tree_picks.gd`, `tools/bot_run.gd`, `tools/self_play.gd`, `tools/alpha_capture.gd`, `tests/trees/tree_bot_run.gd`, `tests/tree_bot_test.gd`, `tests/late_offer_test.gd`, `tests/bot_cadence_band_test.gd`, `scripts/challenge/gates-lib.test.mjs`); "
    "unit D8 (the park stage pages under `design-v3/park/stages/`, `design-v3/PARK.md`, `tools/blender/park/dam_dressing.py`, `isle_ride_pieces.py`, `tests/park_recipes_dam_dressing_test.gd`, `tests/unit/code_citations_case.gd`, `scripts/ci/dated-records.json`); "
    "unit W12 (`src/combat/warden.gd`, the `_anchor_fight` lines of `tools/bot_driver.gd`, `tools/perf_bench.gd`, `tools/stress_capture.gd`, `tools/warden_states_capture.gd`, `tests/unit/bmb_seams_case.gd`, `tests/player_fx_test.gd` and the Warden tests, among them every `telegraph_timing_*` test); "
    "unit K5 (`src/presentation/craft_prop_meshes.gd`, the `weathered_material` calls in `src/boss/arena.gd`, `src/world/contraptions.gd`, `stake_devices.gd` and `survey_posts.gd`, `tests/craft_materials_pin_test.gd`, `src/presentation/vfx.gd`, `tools/fx_capture.gd`, `tests/kill_look_test.gd`, `tests/combat_juice_elevation_test.gd`); "
    "unit T19 (`tests/sound_own_recipes_test.gd`, `tests/device_props_asset_test.gd`, `tests/wear_trail_flashes_test.gd`, `tests/park_reactor_entry_test.gd`, `scripts/ci/selection-mutation.test.mjs`); "
    "and this round's units K6 (`src/core/secrets.gd`, `src/build/fabricators.gd`, `src/build/shop.gd`, `src/ui/shop_counter.gd`, `tests/w50_ui_stage_d_test.gd`, `tests/w50_systems_opt_regression_test.gd`, `tests/first_win_secrets_test.gd`, `tests/spillway_finds_test.gd`, `tests/w50_pockets_w2w3_test.gd`), "
    "G38 (`scripts/lib/cli.mjs`, `scripts/ci/format-changed.mjs`, `scripts/ensure-node-modules.mjs`, `scripts/hooks/pre-push.mjs`, `scripts/sketch-fast.mjs`, `scripts/token-diff.mjs` and the `.test.mjs` file beside each), "
    "B13 (`src/combat/dispatcher.gd`, `tests/unit/mesh_primitive_owners_case.gd`), "
    "G39 (`scripts/sketch-lint.mjs`, `scripts/sketch-lint.test.mjs`, `tests/unit/world_constants_case.gd`, `tests/unit/basis_from_direction_case.gd`) "
    "and T20 (`tests/ambient_view_test.gd`, `tests/enemy_anchor_crew_asset_test.gd`, `tests/enemy_burrower_asset_test.gd`, `tests/enemy_drill_crew_asset_test.gd`, `tests/enemy_lamp_swarm_asset_test.gd`, `tests/enemy_line_cutter_asset_test.gd`, `tests/fub_enemy_materials_test.gd`, `tests/line_view_test.gd`, `tests/set_piece_lines_test.gd`, `tests/ultimate_knobs_test.gd`, `tests/work_machines_test.gd`, `tests/world_fx_dressing_test.gd`, `tests/attack_budget_test.gd`, `tests/unit/combat_helper_owners_case.gd`). "
    "Units G37, K4 and T18 have landed, so their files are free. "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "K6": dict(
        branch="entropy/k6-ingot-tiers-and-log-cap",
        findings="The rows `LEAD-306` and `LEAD-167` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("K6") + "\n\n"
            "**Why.** `Secrets.LOG_WORD_CAP` has no reader in `src`, and the three tests that read it bound the log by the field-note cap, which is the same 40. `Fabricators.INGOT_NAMES` and the `ingot_name` and `rarity` keys of the scrap and press results are read by nothing, and the ingot readout in `shop_counter._build_fab` writes the three tiers out by hand a third time, with a colour per tier that the tile never reads. Nothing a player sees, hears or saves changes.\n\n"
            "**This is a delete unit.** Hard limit 4's exception for a brief that names what to delete applies to these deletions, and only these: `Secrets.LOG_WORD_CAP`; `Fabricators.INGOT_NAMES`; the `ingot_name` and `rarity` keys of `Fabricators.scrap_part`'s result; the `rarity` key of `Shop.scrap_to_ingot`'s result; the per-tier `Palette` colour in `_build_fab`'s spec list and the readout record's `color` key.\n\n"
            "**The parts, as the check settles them.** One commit per part, the pins first. "
            "(1) Pins that pass on the unchanged code: in `tests/w50_ui_stage_d_test.gd`, right after the fab face opens and before the scrap press, read `ws.counter.tile_for(\"ingot_readout\", i).rec` for i in 0 to 2 as `[tier, rarity, name]`, expect `[[1, \"common\", \"Common ingots\"], [2, \"rare\", \"Rare ingots\"], [3, \"relic\", \"Relic ingots\"]]`, and check that `tile_for(\"ingot_readout\", 3)` is null; say in the pull request that the name is also the tile's screen-reader name. In `_test_run_state_ingots_and_overrides` of `tests/w50_systems_opt_regression_test.gd` add `_t.eq(\"every ingot tier has a rarity word\", Fabricators.INGOT_RARITY.keys(), RunState.INGOT_TIERS)`. These are equivalence pins: they pass on the base by design, so show them passing before and after. "
            "(2) The readout loops `for tier: int in RunState.INGOT_TIERS` and takes `Fabricators.INGOT_RARITY[tier]`; the record is the same without `color`; delete the unread names and keys listed above. "
            "(3) LEAD-306: delete `LOG_WORD_CAP` and write `ContentRegistry.FIELD_NOTE_WORD_CAP` in the three `mini(...)` bounds and in the comparison of `w50_pockets_w2w3_test.gd` that names the constant, renaming only that one check's label to name the field-note cap; say the rename in the pull request. "
            "Do not call the `run_state.gd` load loop (LEAD-156) proven: it was never traced, and it is only the reason `Fabricators.tier_of` stays untyped. "
            "Leave, and list in the report with the scope's reasons: `WeaponDriver.set_cooldown_s` and `cooldown_s()`, `MicroMutations.cross_synergy_count`, `_cross_counts` and `note_cross`, `tier_of`'s untyped parameter, and `tests/kinetic_sheet_capture_test.gd`. " + COMMENT_RULE
        ),
        done="`git grep -n -P '\\b(LOG_WORD_CAP|INGOT_NAMES|ingot_name)\\b' -- sketches/core-loop` prints nothing; the readout shows the same three tiles, order, names, detail line, frame and icon colour and plate serial, now from `RunState.INGOT_TIERS`; the scrap results keep `ok`, `reason`, `tier`, `ingots` and `bark`, and the press results are unchanged; the two new pins pass before and after; no check label changed except the one renamed in part 3; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the K6 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `w50_ui_stage_d_test`, `w50_systems_opt_regression_test`, `w50_isaac_economy_test`, `first_win_secrets_test`, `spillway_finds_test`, `w50_pockets_w2w3_test`, `ui_workshop_shop_test`, `colour_cvd_test`, `lore_tone_satire_test` and `run_save_bytes_test`, plus any test the scope lists that the plain call did not pick.",
    ),
    "G38": dict(
        branch="entropy/g38-one-flag-value-check",
        findings="The rows `LEAD-299` and `LEAD-300` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G38") + "\n\n"
            "**Why.** Six hand copies of `flagValue`'s rule, in five scripts, behave exactly like `flagValue` (the check compared them over every flag and found no difference), so they fold into the one owner with no change in what any tool accepts, refuses or prints. `parseCliArgs`'s `multi` and `allowPositionals` options serve only their own test. Nothing a player sees or hears changes.\n\n"
            "**This is a delete unit.** Hard limit 4's exception for a brief that names what to delete applies to these deletions, and only these: the `multi` and `allowPositionals` options of `parseCliArgs` in `scripts/lib/cli.mjs` with every branch that serves them, and the `cli.test.mjs` inputs and assertions that cover only them (the `--tag` inputs, `pos1`, `--` and `--raw`, the `tags` and `positionals` keys, and the `['--tag']` missing-value assertion). Retarget the `['--tag','-x']` assertion to a flag the test still declares, as the check says. The delete removes about 29 lines of `cli.mjs` (77 to 48), not 20.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) Equivalence pins that pass on the unchanged code, exactly as the scope's part 1 lists them: they pass on the base by design, so show them passing before and after the fold instead of failing on the base. "
            "(2) LEAD-299: fold the six single-dash copies into `flagValue`, importing it beside `isMain`. "
            "(3) LEAD-300: the delete above. Do not reword the `cli.test.mjs` test title beyond dropping `multi values` and `positionals`. "
            "Rerun the caller searches the check gives (three real importers of `parseCliArgs`: `dated-records.mjs`, `gate/tally.mjs` and `godot-home.mjs`; `worktree-sandbox.mjs` has an unrelated function of the same name) and paste them with their counts into the pull request. "
            "`.agents/hooks/safety-gate.mjs` imports `cli.mjs`, and the push hook, the format check and the worktree setup run on every push: before you push, run `node scripts/hooks/pre-push.mjs --base origin/entropy/gate`, `node scripts/ci/format-changed.mjs --base origin/entropy/gate` and `node scripts/ensure-node-modules.mjs --worktree .` and show they still run. "
            "Leave the four `--`-only copies, `sketch-lint.mjs`'s optional `--layers`, `sketch-fast.mjs`'s `--shard` and `--seed`, `dev-console.mjs`'s `--out` and `parseReceiptArgs`, with the scope's reasons in the report; name the scan guard only as an option. Unit G37 has landed, so `scripts/hooks/pre-push.test.mjs` is free. Do not edit `pool.tsv` or `STRUCTURE-SWEEP.md`; the Gate closes the rows. " + COMMENT_RULE
        ),
        done="No hand-written copy of the single-dash check remains in the five scripts (show the `git grep`); every parser accepts, refuses and prints exactly what it did, and the part-1 pins pass before and after; `git grep -n -P 'allowPositionals|\\bmulti\\b' -- scripts/lib/cli.mjs scripts/lib/cli.test.mjs` prints nothing; the push hook, format check and worktree setup still run; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the G38 files named above."),
        checks=NODE_CHECKS.format(node_exception=", except one plain call of `npm run sketch:fast -- --base " + BASE + "` after your last commit, because `scripts/sketch-fast.mjs` changes", base=BASE) + KNOWN_REDS + " Also run `node --test` on each changed `.test.mjs` file and on `scripts/dated-records.test.mjs`. Give each long Node run a time limit; on 4 December 2026 one `npm test` hung for two hours on a test that passed alone in two seconds.",
    ),
    "B13": dict(
        branch="entropy/b13-dispatcher-warm-caches",
        findings="The rows `LEAD-301` and `LEAD-303` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("B13") + "\n\n"
            "**Why.** `Dispatcher.warm_shared` builds a mast mesh cache and a pod mesh nothing reads, and a pod material only so that the shared grain textures get built; the game draws the mast and pod from `EnemyBossCraft`. One direct `PaletteMaterials.solid(...)` call keeps the grain warm-up. Nothing a player sees or hears changes.\n\n"
            "**This is a delete unit.** Hard limit 4's exception for a brief that names what to delete applies to these deletions, and only these: the static vars `_mast_meshes`, `_pod_mesh` and `_pod_mat`; the static funcs `_get_pod_mesh`, `_get_pod_mat`, `_append_box` and `_get_mast_meshes` in `src/combat/dispatcher.gd`; the `warm_shared` lines that call the two mesh getters; and the `\"src/combat/dispatcher.gd\": [\"_append_box\"],` row of `tests/unit/mesh_primitive_owners_case.gd`.\n\n"
            "**The parts, as the check settles them.** "
            "(1) LEAD-301, one commit: the delete above, with `warm_shared` keeping its name and one direct `PaletteMaterials.solid(Palette.BRASS, 0.6)` call in place of the pod material. Rewrite the lint lists with the command below (never by hand) and confirm the only change is the removal of the three L14 entries for `_mast_meshes`, `_pod_mat` and `_pod_mesh`. "
            "Prove the grain warm-up with a probe in your own checkout after the import step: a SceneTree script under `artifacts/local/`, headless, `HOME` set to a scratch folder there, that preloads `res://src/combat/dispatcher.gd` and `res://src/presentation/palette_materials.gd` itself (neither has a global class name), calls `PaletteMaterials.reset_for_tests()`, then `Dispatcher.warm_shared()`, and prints whether the three grain textures are built; run it before and after and put both outputs in the pull request. "
            "(2) LEAD-303, no code: put the scope's trace of the eight surviving statics in the pull request (six in `dispatcher.gd`: `_body_shape`, `_deck_shape`, `_column_shapes`, `_special_cues`, `_special_cues_checked` and `_warmed`; two in `activities.gd`: `_shared_graphs` and `_wall`) (who writes each, that no test frees, edits or counts what it holds, and why it is safe to share), naming all four readers of `_shared_graphs`, `director.gd` among them. "
            "Under hard limit 1, say that `warm_shared` now does less work, so the first-frame dig warm-up can finish sooner, and that `dig_combat_test`'s checks are upper bounds. "
            "Do not edit `src/combat/combat.gd` (unit C15's), `tests/dig_combat_test.gd` (its call still compiles; leave its stale comment whole), `tools/test_batch_driver.gd`, `activities.gd` or the survey pages. Report as a delete candidate, not deleted: the lazy `special_cues` load and its dead `else` branch in `_voice`, and the same pattern in `foreman.gd`, `linker.gd` and `splitter.gd`. " + COMMENT_RULE
        ),
        done="`git grep -n -P '\\b(_mast_meshes|_get_mast_meshes|_pod_mesh|_get_pod_mesh|_pod_mat|_get_pod_mat)\\b' -- sketches/core-loop` prints nothing and `_append_box` remains only in `vista_megastructures.gd` and its own row; the probe shows the three grain textures built by `warm_shared` before and after; the lint lists lose exactly the three dispatcher entries; the LEAD-303 trace is in the pull request; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the B13 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " About 54 tests name `dispatcher.gd`, so start the plain call in the background with a long wait and wait for it to finish. The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names each of `unit_suite_test`, `dig_combat_test`, `enemy_dispatcher_test`, `enemy_dispatcher_flush_test`, `step5_enemy_boss_craft_test`, `anim_tell_fit_test`, `pilot_live_craft_and_motion_test` and `palette_materials_pin_test` that the plain call did not pick. Also run `node scripts/ci/format-changed.mjs --base origin/entropy/gate`.",
    ),
    "G39": dict(
        branch="entropy/g39-reset-lint-and-scan-gaps",
        findings="The rows `LEAD-302`, `LEAD-171` and `LEAD-177` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G39") + "\n\n"
            "**Why.** The reset lint (L14) already follows calls, but a callee's parameter never gets the value the caller passed, so a reset made by `set_water_calm(false)` or `publish(1.0)` is not credited and two lint entries stand that should not; and two source-scan cases miss a ray mask built from an expression, a ternary layer in a local, and `abs` beside `absf`. Nothing a player sees or hears changes, and no file under `src` changes.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-302, in `strictResets` of `scripts/sketch-lint.mjs`: keep the existing pass as it is, and for each same-file call site inside a reached body whose argument list has no nested parentheses, add one more pass over the callee's body with the parameters substituted, one binding per call site and one level only, never for the driver's own calls. Reduce only the exact substituted forms `X if true else Y` to X and `X if false else Y` to Y. The parameter regex needs the JavaScript `m` flag, or comes from `gdFunctions`' declaration match; say that a default value with parentheses cuts the list, which is harmless for the two real sites. Add the node controls the check names (setter with a ternary and pass-through setter) in a new test, `L14 credits a reset made through a same-file call with a fixed argument`, which defines its own file, driver and `found()` and `key()` helpers like the L21 test does, and show that both empty cases give `L14 ... 1` on the unchanged lint. In the same commit the lint lists lose exactly the two entries for `density.gd:last_published` and `spillway_scenery.gd:flow_scale`, by the rewrite command below; state the counts the lint prints before and after: L14 baseline entries 134 to 132, and raw L14 plus L21 findings 135 to 133 at the base (the scope's 136 came from a scratch scan you cannot rerun). "
            "(2) LEAD-171 and LEAD-177, `tests/unit/world_constants_case.gd`: the ray mask tail, the fixture lines and counts, and the ternary alternative exactly as the check gives them; change only the duplicate-group label, not the check. State the accepted widening (a last argument such as `MASKS[0]`, `-1` or `0xFF`, and `0 if a else MODE_MASK[m]`; none in `src` today). "
            "(3) Gate ruling: do the optional part 3 in `tests/unit/basis_from_direction_case.gd`, with the planted `abs(...) < 0.8` control that gives 0 on the base and the label that quotes `absf` and `0.9` reworded; the `src` scan must stay on the same three owners. "
            "Unit C15 also changes the lint lists in another block: before your push, merge the newest `origin/entropy/gate`, rerun `npm run sketch:lint`, and remove only the entries it reports as no longer offending. Units B13 and T20 also remove lint entries; separate hunks. Leave `CONTRACTS.md` alone (unit C15's). Report `src/experimental/arena_chunk_socket.gd`'s `GROUP_BY_KIND` as a new lead and list the left items with the scope's reasons. " + COMMENT_RULE
        ),
        done="L14 credits a reset made through a same-file call with a fixed value, and the four node controls pass with the two empty cases failing on the old lint; the lint lists lose exactly the two entries; the new world-constants fixtures and the basis control pass and fail as described; the `src` scans find the same owners; no file under `src` changes; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the G39 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `unit_suite_test` and `test_batch_reset_test`. Also run `node --test scripts/sketch-lint.test.mjs` and `node scripts/ci/format-changed.mjs --base origin/entropy/gate`. Give each long Node run a time limit.",
    ),
    "T20": dict(
        branch="entropy/t20-source-reads-slice-2",
        findings="The rows `LEAD-224` and `LEAD-305` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T20") + "\n\n"
            "**Why.** Tests that read source by hand pass silently on an empty read, and several of these check that a file does not hold something. `SourceScan.text` fails loudly on an empty or unreadable file and returns the same string otherwise. `attack_budget_test` is a two-minute solo test that names four combat files only for five source checks; those belong in a unit case that always runs. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) The twelve tests the scope lists read through `SourceScan.text(<that test's own T instance>, X)` with X unchanged, after a `const SourceScan` preload beside `const T`; never pass `self`. Leave every sha256 pin as it is. "
            "(2) `attack_budget_test`'s five source checks move to a new `_attack_budget_sites(t)` in `tests/unit/combat_helper_owners_case.gd`, called from its `run(t)`, with all five labels and details exactly as they are (list the five in the pull request); delete `_structure()`, its call and the banner comment line just above it. Say that the test's encounters use a stand-in hive, so no behaviour coverage is lost when it stops naming `warden.gd` and `boss_posture.gd`, and state the selection effects (the test is no longer picked by those files; `enemy_drill_crew_asset_test`, already picked by `counter.gd`, moves to tier 0 for it). "
            "(3) The lint lists lose exactly the 13 L19 entries the scope names and gain nothing, by the rewrite command below; report the expected 67 to 54 files. Do not edit `pool.tsv`; the Gate updates LEAD-224's row. "
            "LEAD-305 needs no code: say in the report that it closes as left, with the scope's reason. Leave `tests/w50_ui_stage_d_test.gd` (unit K6's this round), `telegraph_timing_reactor_test` (W12's), `device_props_asset_test` (T19's), `highdraft_combat_test` and `kit_cue_level_test` (C15's), `slice1_patch_and_w1_craft_test`, the hidden readers and the save writers, each with the scope's reason in the report. " + COMMENT_RULE
        ),
        done="The twelve tests and `attack_budget_test` call `FileAccess.get_file_as_string` on no `.gd` file; the five moved checks keep their labels and details and pass in `unit_suite_test`; the lint lists lose exactly the 13 entries; no sha256 pin, label or expected value changed; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the T20 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The plain call picks `attack_budget_test` as a changed solo test (about two minutes); that is expected. The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `unit_suite_test` and each of the thirteen changed tests the plain call did not pick. Also run `node --test scripts/sketch-lint.test.mjs scripts/ci/selection-mutation.test.mjs` and `node scripts/ci/format-changed.mjs --base origin/entropy/gate`.",
    ),
}
