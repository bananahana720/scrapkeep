"""Units of round 49, read by make-round.py. Each unit was scoped at `b248c795d` by a read-only scout and checked by a second read-only agent; both are on one scope page per unit (`scope-r49-<unit>.md`). G35 quiets the pre-push hook's test output, gives the right reason when origin/HEAD names a missing branch, and makes the hook's dated-records step required; T17 gives two test stand-ins an audio() answer, makes SpillwayScenery's reset whole, and deletes two dispatcher caches nothing reads; V9 deletes two dead fallbacks in the consumable dressing and widens the string-reach guard to all of src. Two more candidates were scoped and left: E5 (the run state's entrance codec) and W11 (WORLD-10 rechecked after G33)."""
import pathlib
import runpy

_R45 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r45.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
_R48 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r48.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R45["COMMON"]
POOL = _R45["POOL"]
EXTRA = _R45["EXTRA"]
KNOWN_REDS = _R48["KNOWN_REDS"]
BUGFIX_PIN = _R48["BUGFIX_PIN"]
COMMENT_RULE = _R48["COMMENT_RULE"]
SCOPES_AT = "d3311fb670f82843a7b3ac4495ee80aebbb6323d"
SCOPED_AT = "b248c795d"


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r49-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`; your base also holds unit B11 and a records commit, so `git diff --stat {SCOPED_AT} " + BASE + "` shows what moved since. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them."
    )


FLIGHT = (
    "Other units are in flight, and each owns its files until it lands: "
    "unit C15 (`src/boss/mind_attacks.gd` and its move to `src/combat`, `src/combat/boss_attacks.gd`, `src/combat/combat.gd`, `src/boss/boss_rules.gd`, the `CONTACT_KINDS` reads in `src/boss/boss.gd`, `src/boss/mind.gd` and `src/boss/waking.gd`, every file that names the deck's path, among them line 12 of `tests/highdraft_combat_test.gd`); "
    "unit V8 (`src/presentation/craft/craft_lookdev.gd`, `src/presentation/craft_prop_meshes.gd`, `src/presentation/craft/enemy_boss_craft.gd`, `src/presentation/craft/camp_craft_meshes.gd`, `src/presentation/craft/craft_showcase_assembly.gd`, `src/presentation/arena_bowl_yard.gd`, `tests/palette_materials_pin_test.gd`, the new `tests/support/resource_digest.gd` and `tests/craft_materials_pin_test.gd`); "
    "unit K3, in review as pull request 1452 (`src/presentation/grapple_rig.gd`, `src/core/groups.gd`, `src/combat/enemy.gd`, `src/combat/ally_husk.gd`, `src/combat/grapple_mutations.gd`, `src/build/element_field.gd`, `src/combat/drill_crew.gd`, `src/core/pilot_story.gd`, `tests/support/pilot_story_check.gd`, `tests/grapple_muts_test.gd`, `tests/tally_ghost_shift_test.gd`, `tests/unit/world_constants_case.gd`, `tests/dig_combat_test.gd`, lines 338-339 of `tests/highdraft_combat_test.gd`, `tests/lore_tone_satire_test.gd`); "
    "unit D7 (the stage pages under `design-v3/park/stages/`, two comment lines of `tests/park_weather_test.gd`, the new `tests/unit/code_citations_case.gd`); "
    "unit T16 (`tests/probe_dig_floor_drop_test.gd`, `tests/park_events_ancient_test.gd`, `tests/park_park_flume_test.gd`, `tests/restart_parity_worlds_test.gd`, `tests/park_schema_test.gd`, `tests/unit/bmb_seams_case.gd`, `src/combat/warden_reactor.gd`, `tests/dam_gates_test.gd`, `tests/warden_ratchet_test.gd`); "
    "and this round's units G35 (`scripts/hooks/pre-push.mjs` and `scripts/hooks/pre-push.test.mjs`), T17 (`tests/highdraft_scenery_test.gd`, `tests/world_fx_dressing_test.gd`, `src/presentation/spillway_scenery.gd`, `src/combat/dispatcher.gd`, `tests/test_batch_reset_test.gd`) and V9 (`src/presentation/w50_asset_hooks.gd`, `tests/unit/world_reach_ins_case.gd`). "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "G35": dict(
        branch="entropy/g35-hook-stderr-and-dated",
        findings="The rows `LEAD-281` and `LEAD-253` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G35") + "\n\n"
            "**Why.** The pre-push hook guards every push. Its tests print four stray `did not compare` lines to stderr because `pushedChanges` does not pass `errLog` on to `mainBase`; its \"the remote names no default branch\" reason also shows, with the wrong fix, when `origin/HEAD` names a branch whose tracking ref is gone; and `executeHookPlan` quietly skips the dated-records step when a caller leaves `dated` out, with no test that the hook's own `main` passes it. Nothing a player sees or hears changes.\n\n"
            "**This unit changes tool behaviour on purpose.** A caller of `executeHookPlan` that leaves `dated` out now fails instead of skipping the step, and the hook names a missing tracking ref as such. Say each change in the pull request.\n\n"
            "**The parts, as the check settles them.** One commit per part. Only `scripts/hooks/pre-push.mjs` and `scripts/hooks/pre-push.test.mjs` change. "
            "(1) `pushedChanges` takes `errLog` (default `console.error`) in its existing options object and passes it to `mainBase`; `main` still calls `pushedChanges(ranges)`. In `gatePushPasses`, pass a collecting `errLog` and assert exactly the one line it gets; give the two `mainBase` calls of the \"the default-branch base of a landing push fails\" test a collecting `errLog` with an assertion on the line. "
            "(2) In `mainBase`, only when no default line was found, tell the two causes apart with one `git symbolic-ref -q refs/remotes/origin/HEAD` call: exit 1 with empty stderr keeps today's reason word for word; exit 0 names the ref this clone lacks and says to fetch (for example `origin/HEAD names refs/remotes/origin/main, which this clone does not have (git fetch origin)`); any other failure is thrown, the way `soleMergeBase` handles its errors. Do not use `gitOptional` from `scripts/lib/git.mjs`: it swallows every failure. Add the exact-line test the scope gives (`set-head origin main`, then delete `refs/remotes/origin/main`). "
            "(3) `executeHookPlan` takes a bare `dated,` with no default (the check's preferred form; the explicit throw is also acceptable). Put the stand-in `dated: () => ({ ok: true, ranLabels: [] })` in `runPushed`'s defaults, not in each `runPushed` call, so the call that relies on the default (`assert.deepEqual(runPushed(work, [pushed]), { ok: true, ranLabels: [] })`) keeps working unchanged; add it to each direct `executeHookPlan` call the check lists; calls that already pass `dated` stay. If you keep the explicit throw instead, the stand-in hook script near the end of the test also needs the `dated` line, or the SIGTERM test fails. "
            + BUGFIX_PIN +
            "Prove each pin in the pull request with an uncommitted change: removing `dated:` from `main` fails exactly the two spawned-hook tests (\"a hook stopped by SIGTERM\" and \"a stale copy that cannot be removed\"), and reverting the `errLog` pass-through fails the two `gatePushPasses` tests. Leave `executeHookPlan`'s `drift` default and other remotes than `origin`, with the scope's reasons. " + COMMENT_RULE
        ),
        done="`node --test scripts/hooks/pre-push.test.mjs 2>err.txt` passes every test and `err.txt` is empty (`grep -c 'did not compare' err.txt` prints 0); the old \"no default branch\" reason shows only when origin has no HEAD, and a test asserts the new reason's exact line; `pushedChanges` passes `errLog` on; `executeHookPlan` has no `dated` default; the two sabotage results are in the pull request; no assertion or expected value was loosened; no comment added; only the two files changed; every Node check passes.",
        flight=FLIGHT.format(own="You own the G35 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/ci/affected.test.mjs` (it imports the hook's `planHookChecks`) and `node scripts/ci/node-tests.mjs --shuffle`, and run the formatter over your changed files (`node scripts/ci/format-changed.mjs --base origin/entropy/gate`). Give each long Node run a time limit; on 4 December 2026 one `npm test` hung for two hours on a test that passed alone in two seconds. Your own push runs the hook from your branch, not a landing push, so the new `mainBase` path does not run on it; the coordinator reads the hook's output on the landing push.",
    ),
    "T17": dict(
        branch="entropy/t17-stand-ins-and-scenery-reset",
        findings="The rows `LEAD-280`, `LEAD-279` and `LEAD-283` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T17") + "\n\n"
            "**Why.** Two test stand-ins cannot answer `audio()`, so a test that reaches `ctx.audio()` would hit a script error; `SpillwayScenery`'s test reset restores its shader path but keeps three caches keyed by it, one of which a test counts; and `dispatcher.gd` builds two materials into static fields nothing reads. Nothing a player sees or hears changes.\n\n"
            "**A named delete.** Hard limit 4's exception for a brief that names what to delete applies to this deletion, and only this one: `dispatcher.gd`'s `static var _mast_charcoal` and `static var _mast_rust` and the two `if ... == null:` blocks in `_get_mast_meshes` that assign them. Nothing reads either field. Run a fresh caller search first (`git grep -n -P '_mast_charcoal|_mast_rust' -- sketches scripts`; at the base it prints the two declarations, the four assignment lines and the two lint baseline lines) and give it in the pull request. Say whether `PaletteMaterials.solid` caches what it builds, and so whether the delete moves the first build of the charcoal and rust materials to a later call; that is not a visible change. Leave `_pod_mat` and `_get_pod_mat`: deleting them moves the warm-up of `PaletteMaterials`' shared grain texture, so they are a delete candidate to report, not to delete.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) `FakeCtx` in `tests/highdraft_scenery_test.gd` gains `func audio():` returning `null`, in the form `tests/w45_perf_audit_unit4_test.gd` uses. Do not replace it with a real `Context` (the scope and check say why). "
            "(2) `tests/world_fx_dressing_test.gd`'s `_one_store()` hands `WorldFx.hook` a real `Context` instead of the Dictionary, copying the pattern in `tests/world_fx_test.gd` (`Context.new()`, set `root` and `events`, then `WorldFx.hook(ctx)`); the check and the frees keep their order, and `ctx` stays a local. If Godot errors there, keep the Dictionary and report why. "
            "(3) `SpillwayScenery.reset_for_tests()` also clears `_prop_shaders`, `_prop_warnings` and `_prop_materials`. In `tests/test_batch_reset_test.gd`, plant all three caches next to the existing missing-shader plant with a \"held before reset\" check in the form unit T15 used, and add a new check (do not edit the existing \"prop_shader_path resets to constant\" check or its label) that all three are empty after the reset. The new check fails on the unchanged code by design: "
            + BUGFIX_PIN +
            "Call the `_prop_warnings` leak latent in the pull request: no other file sets the paths `dress_wog_fallback_test` counts. "
            "(4) The named delete above. "
            "After parts 3 and 4, rewrite the lint lists: exactly five L14 lines leave (`spillway_scenery.gd`'s `_prop_materials`, `_prop_shaders` and `_prop_warnings`, and `dispatcher.gd`'s `_mast_charcoal` and `_mast_rust`), and no other list changes. `spillway_scenery.gd:flow_scale` stays on the list (the scope says why; report it as a gap in how the lint reads a reset). "
            "For each other cache LEAD-283 names (`dispatcher.gd`'s `_pod_mat`, `activity_view.gd`'s `_shared`, `bake_look.gd`'s `_twins`, `activities.gd`'s `_parts`, `_find_wet` and `_interior_block`), give the scope's reason it is left in the pull request. List the L14 entries no one traced (the other dispatcher statics, `activities.gd`'s `_shared_graphs` and `_wall`, and the rest of the list) as untraced: LEAD-279 closes only for the caches named here. Do not touch `activities.gd` or the frozen survey page `structure-sweep/visuals-meshes.md`, whose `spillway_scenery.gd` line citations shift. " + COMMENT_RULE
        ),
        done="`FakeCtx` answers `audio()` with `null`; `world_fx_dressing_test` hands `WorldFx.hook` a real `Context` (or the pull request says why it cannot); `SpillwayScenery.reset_for_tests()` clears the three prop caches and `test_batch_reset_test` plants and checks them, the new check failing on the base; `git grep -n -P '_mast_charcoal|_mast_rust' -- sketches scripts` prints nothing; the lint lists lose exactly the five L14 lines named above and nothing else; no expectation edited; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the T17 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `test_batch_reset_test`, `dress_wog_test`, `dress_wog_fallback_test`, `highdraft_scenery_test`, `world_fx_dressing_test`, `world_fx_test`, `unit_suite_test` and every test that names `dispatcher.gd` or `Dispatcher` (list them with `git grep -l -P 'dispatcher\\.gd|\\bDispatcher\\b' -- sketches/core-loop/tests`).",
    ),
    "V9": dict(
        branch="entropy/v9-dead-fallbacks-and-string-reach",
        findings="The rows `LEAD-278` and `LEAD-273` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("V9") + "\n\n"
            "**Why.** `dress_consumable_drop` in `src/presentation/w50_asset_hooks.gd` keeps two fallbacks only a node that is not a `Cradle` could reach, and none does. The guard against reading another module's private member by string name reads only `src/presentation` and `src/ui` and misses four forms. Nothing a player sees or hears changes.\n\n"
            "**A named delete.** Hard limit 4's exception for a brief that names what to delete applies to this deletion, and only this one: in `dress_consumable_drop`, the three lines that compute `cid` (the `drop.get(\"consumable_id\")` ternary, `if cid == \"\":` and the `trim_prefix(\"ConsumableDrop_\")` fallback); the model path then reads `consumable_model_path(drop.consumable_id)`. The parameter stays `Node3D`. Rerun the producer search in the pull request: `git grep -n -P 'ConsumableDrop' -- sketches/core-loop` prints four code lines at the base (one in `consumables.gd`, three in `w50_asset_hooks.gd`). `tests/w50_3d_assets_test.gd` pins the `Cradle` path and passes unchanged.\n\n"
            "**This unit makes a guard stricter on purpose.** You may change the string-reach check's roots, its expected value and its label in `tests/unit/world_reach_ins_case.gd`: the change widens it from two folders to all of `res://src`, which is not a loosening. Say so in the pull request; no tool, page or test pins the old label.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) The named delete above. "
            "(2) Widen `STRING_REACH` to the scope's four-branch pattern: one-argument `get` and `get_indexed`; `set`, `set_indexed`, `call`, `callv`, `call_deferred`, `set_deferred` and `has_method`; `Callable` on a target other than `self`; and `\"_y\" in obj` and `not in obj`, each with single or double quotes and an optional `&` or `^`. Escape it into a GDScript string (every backslash doubled, every double quote written `\\\"`); the existing compile check catches a bad escape. "
            "(3) Scan all of `res://src` and pin hit counts per file with `SourceScan.captures` turned into path to count, against the check's 13-entry Dictionary (18 hits at the base: `combat.gd` 1, `consumable_runtime.gd` 1, `counter.gd` 1, `dispatcher.gd` 2, `flail.gd` 4, `foreman.gd` 1, `grapple_mutations.gd` 1, `kest_kit.gd` 2, `prop_crew.gd` 1, `rivet_kit.gd` 1, `roster_dig.gd` 1, `warden_swarm.gd` 1, `src/presentation/bake_warm.gd` 1), so a second reach in a listed file also fails. `kest_kit.gd`'s two are Dictionary gets; name them as false positives in the pull request. Leave `tools/` and `tests/` out of the scan, and the `obj[\"_x\"]` form out of the pattern, with the check's reasons. "
            "(4) Extend the planted control through `SourceScan.search`: keep its four lines and their output, and add the scope's seven positives and three negatives with their expected matches; rename the control to say which forms it plants. The empty-input and bad-pattern controls already live in `tests/unit/source_scan_case.gd`; name them in the pull request and add none. "
            "Units K3, T16 and C15 change files near the listed ones; after you merge a newer tip, rerun `unit_suite_test` and, if a landed unit added or removed a quoted private reach in `src`, change the counts to match and give the search in the pull request. "
            "Report as new leads the 15 real string reaches in `src/combat` (a combat unit makes each method public and shrinks the counts) and that LEAD-270 (`bake_warm.gd`'s `call(\"_parts\")`) is still open. " + COMMENT_RULE
        ),
        done="`dress_consumable_drop` reads `drop.consumable_id` with no fallback; `w50_3d_assets_test` passes unchanged; `STRING_REACH` catches the four new forms; the check scans all of `res://src` and pins the per-file counts (18 hits in 13 files at the base, or the counts at the tip you merged, with the search in the pull request); the planted control holds every new form and the three negatives, with its old four lines' output unchanged; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the V9 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `unit_suite_test` (it runs `world_reach_ins_case` and `source_scan_case`) and `w50_3d_assets_test`.",
    ),
}
