"""Units of round 39, read by make-round.py. Each unit was scoped at `3080ace8a` by a read-only scout and checked by a second read-only agent; the two are on one scope page per unit (`scope-r39-<unit>.md`, written by scope-to-md.py). G23 strips the first slice of src comments; C11 closes three private reaches and deletes two uncalled Warden calls; T8 makes two Linux-flaky checks read the same on a busy machine; T9 moves source scans out of slow tests; F5 gives RunState one writer."""
import pathlib
import runpy

_R38 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r38.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R38["COMMON"]
POOL = _R38["POOL"]
SCOPES_AT = "ebee2a4aa4c5b14ca8a4fe419bd966c5c1bdc020"


def scope(unit):
    return (
        "**Your scope page.** A read-only scout scoped this unit at `3080ace8a`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r39-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins; where this brief differs from either, this brief wins. "
        "Its line numbers are at `3080ace8a`; `git diff --stat 3080ace8a " + BASE + " -- sketches/core-loop` shows what moved since."
    )


KNOWN_REDS = (
    " Besides the two Mac reds named above, `project-guide/handoff/KNOWN-FAILING.tsv` at your base lists `machine_fx_test` and `posture_bands_mind_test` as red on `main` on Linux: the pull request's CI may show them red, and that is not yours. "
    "Any other red you see, run alone on your branch and on the base before you call it yours or old."
)

EXTRA = (
    " That plain call carries no `--test`. If it does not pick a test on your focused list, run those tests afterwards in one separate extra call, with one `--test` per test, and name them in your report; the extra call never stands in for the plain one."
)

NOT_A_PIN = "This is the exception this brief makes to hard limit 1 of the rules page (\"A test may change only to call the new owner in place of the old copy\"); it lifts nothing else."

FLIGHT = (
    "Other units are in flight, and each owns its files until it lands: the bot driver's public calls (`tools/bot_driver.gd`, `tools/bot_run.gd`, `tools/traversal_line.gd`, the other `tools/bot_*`, band and posture tools, the `tests/bot_*` and posture tests, `tests/skill_band_test.gd`, `tests/kest_kit_test.gd`, `tests/traversal_measure_test.gd`, `tests/unit/bmb_seams_case.gd`). "
    "And five in this round: the first comment slice (comment lines across `src/`, apart from `boss/boss.gd`, `combat/warden.gd`, `movement/player_ball.gd`, `game.gd`, `core/flow.gd` and `build/consumables.gd`, and the pinned hashes in the asset and palette pin tests); "
    "the private reaches (`presentation/windup_rows.gd`, `movement/player_ball.gd`, `combat/ultimate.gd`, `combat/warden.gd`, `tests/w45_perf_cpu_unit2_test.gd`, `tests/warden_anchor_test.gd`); "
    "the two flaky checks (`tests/machine_fx_test.gd`, `tests/char_movement_test.gd`); "
    "the moved source scans (`tests/active_flashes_test.gd`, `tests/flash_comfort_test.gd`, `tests/table_invariants_test.gd`, `tests/wav_io_test.gd`, `tests/experimental_worlds23_and_bridge_test.gd`, `tests/sound_twins_test.gd`, the slot-material check of `tests/device_props_asset_test.gd`, `tests/unit/world_constants_case.gd`, `tests/unit/sound_boundaries_case.gd`, `tests/unit/experimental_dev_seams_case.gd`, `scripts/ci/selection-mutation.test.mjs`); "
    "and RunState's one writer (`core/run_state.gd` and the files that write it: `build/consumables.gd`, `combat/consumable_runtime.gd`, `world/stake_devices.gd`, `world/trade_pockets.gd`, `build/called_shot.gd`, `game.gd`, `build/build.gd`, `core/flow.gd`, `presentation/companion_body.gd`, `ui/companion_panel.gd`, `ui/workshop.gd`, `world/activities.gd`, `build/shop.gd`, `world/world.gd`, `combat/combat.gd`, `build/relic_sync.gd`, the run-state rows of `CONTRACTS.md`). "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. The integration branch will move while you work. Before your last check, merge `origin/entropy/gate` into your branch (never rebase or force-push). "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand, and if a merge conflicts in it, take either side and run the command."
)

UNITS = {
    "G23": dict(
        branch="entropy/g23-first-comment-slice",
        findings="The row `LEAD-170` of " + POOL + ", and the rule on comments in `CONTRIBUTING.md`, \"Editing conventions\".",
        body=(
            COMMON + "\n\n" + scope("G23") + "\n\n"
            "**Why.** The repository's rule is that code carries no comments apart from the few a tool or a reader needs (the judge in `scripts/lib/comment-lines.mjs` names the kinds it keeps, among them a line tagged `quirk:`). At `3080ace8a`, `node scripts/strip-comments.mjs --dry-run sketches/core-loop/src` would delete 427 comment spans in 84 files. This unit is the first slice of LEAD-170: it tags the comments that record a true engine or platform quirk, strips the rest with the repository's own codemod, and re-pins the tests that hash source text, so that only comment lines leave each pinned scope.\n\n"
            "**This brief's changes to the scope page.** (1) Leave six files exactly as they are: `src/boss/boss.gd` (the page's reason: `boss_pickup_asset_test`'s `BASE_LOGIC_SHA` scope covers four of its comment lines) and five files that other units of this round change, `src/combat/warden.gd`, `src/movement/player_ball.gd`, `src/game.gd`, `src/core/flow.gd` and `src/build/consumables.gd`. In part 1 skip the quirk lines in those files; after each strip run `git checkout -- <those six files>`. A later slice takes them. "
            "(2) The page's expected figures include those files. With them left out, the dry run over `src` should read about 427 spans in 84 files at the base, 335 in 32 after commit 1, 253 in 24 after commit 2, and 16 in 6 (the six files alone) at the end, and part 1 tags 94 lines, not the page's 101, since seven of its lines are in the six files. Give the real figures at each step; where they differ, say why. "
            "(3) Follow the check's parts exactly: commit 1 tags quirks and touches no `.gdshader` or `.gdshaderinc` file; commit 2 strips the shaders and re-pins the palette shape digests the test names (no pixel digest may move); commit 3 strips the GDScript and re-pins the source-text pins, each value proved first by a scratch script that prints every old pin on the unchanged tree. Add no dated or explaining comment beside a new pin; the reason goes in the commit message and the pull request text. "
            "(4) Hard limit 1 of the rules page (do not edit a test's expected value) is lifted for exactly the pinned values the scope page names in `device_props_asset_test.gd`, the `enemy_*_asset_test.gd` files, `scrap_pickup_asset_test.gd`, `enemy_gyro_jammer_asset_test.gd`'s `BASE_GAMEPLAY` string and `palette_materials_pin_test.gd`'s shape digests, and only where what left the pinned scope is comment lines and the blank lines the codemod drops with them; the one widening it also covers is `enemy_reactor_asset_test`'s `_configure` scope, which the page says takes in `var _vent_mesh`, `var _vent_material` and `class VentAssembly` once its stopping comment goes (say so in the commit message). "
            "Take each new value from one source: a source-text hash from your scratch script (which must first print every old value on the unchanged tree), a palette shape digest from `palette_materials_pin_test`'s own `got X, want Y` output, and the `BASE_GAMEPLAY` string by deleting the one line the page names. Editing only a pin's value does not bring that test under mistake 1 below; leave its reads as they are. "
            "Show the code is unchanged with `node scripts/token-diff.mjs --base " + BASE + "` on your clean tree after each commit (after a merge of the integration branch, give the merged tip as `--base`): a pass lists only the re-pinned tests' string values and no file under `src/`. "
            "(5) `tests/device_props_asset_test.gd` is shared with another unit this round, which deletes its slot-material check; change only the pin values in it. "
            "(6) Add no guard in this unit (the page's part 4). No formal model check is needed, since no code token changes; say so in the pull request text and name the token-diff result. "
            "(7) The rule against adding or editing a comment is lifted for exactly these edits and no others: the `quirk:` tags on the lines the page names, the trim of `boot.gd`'s line the page names, and the four quirk lines the page inserts (two in `boot.gd` under `extends Node`, one in `site_markers.gdshader` and one in `time_sky.gdshader`). The coordinator checks every comment line your diff adds or changes against that list.\n\n"
            "Nothing a player sees or hears may change, and no code token may change outside the quirk tags. One commit for each part."
        ),
        done="`node scripts/strip-comments.mjs --dry-run sketches/core-loop/src` at your head prints no `refused` line and would delete spans only in the six files this brief leaves, with the figures reconciled against the scope page; `node scripts/token-diff.mjs` shows no code token change in any file you stripped; the re-pinned tests and every test in the scope page's focused list pass, with each new pin value taken from the source this brief names for its kind; `palette_materials_pin_test` moves no pixel digest; `node --test scripts/gate/model-receipts.test.mjs` passes; and `npm run sketch:lint` passes with no list grown.",
        flight=FLIGHT.format(own="You own the first comment slice named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " Also run `node --test scripts/gate/model-receipts.test.mjs`.",
    ),
    "C11": dict(
        branch="entropy/c11-reaches-go-through-calls",
        findings="The rows `LEAD-192`, `LEAD-195` and `LEAD-196` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C11") + "\n\n"
            "**Why.** Three callers still reach past an owner's calls, and the Warden keeps two calls nothing calls. `presentation/windup_rows.gd` reads `enemy.get(\"_charging\")` where the Warden answers `is_charging()`; `combat/ultimate.gd` calls the ball's private `_tag_faces`, which the ball's own code also calls; and `combat/warden.gd` still declares `shrug_flare` and `flaring_hardpoint`, which no game code calls since the hardpoint unit landed, while `tests/warden_anchor_test.gd` reads them.\n\n"
            "**The parts, as the check settles them.** Part 1: `windup_rows.gd` calls `enemy.is_charging()`, and the `FakeWarden` in `tests/w45_perf_cpu_unit2_test.gd` gains `is_charging()` returning its own `_charging`; no check, label or expected value changes. Part 2: `_tag_faces` becomes `tag_faces` in `movement/player_ball.gd`, and every caller moves, `ultimate.gd` among them. Part 3: delete `func shrug_flare` and `func flaring_hardpoint` from `warden.gd`; this is the brief's delete, approved under the ruling the rules page cites. Keep `_flaring`, `_shrug_left`, `_flare_picked` and `charge_fraction()`. `warden_anchor_test` reads `_warden._flaring` in their place and keeps every check label and truth value; say for each changed read why it tests the same thing. " + NOT_A_PIN + " Drop the local `lit` or rewrite it as `_warden._flaring >= 0`, and change the detail strings' arguments to match; no label changes.Drop the scope's part 1b: no guard in this unit. In your report, name the follow-up for after the bot unit lands: the quoted `\"_charging\"` form joins `bmb_seams_case`'s forbidden list, and `combat/warden_reactor.gd`'s reads move to `is_charging()` and `pulse_clock()`.\n\n"
            "Nothing a player sees or hears may change. One commit for each part."
        ),
        done="`git grep -n 'get(\"_charging\")' -- sketches/core-loop/src`, `git grep -n -w _tag_faces -- sketches/core-loop` and `git grep -n -P 'shrug_flare|flaring_hardpoint' -- sketches/core-loop` print nothing; `ultimate.gd` calls `tag_faces`; the fake Warden answers `is_charging()`; `warden_anchor_test` keeps every label; and `windup_rows_test`, `w45_perf_cpu_unit2_test`, `w45_perf_audit_unit4_test`, `unit_suite_test`, `sable_set_piece_test`, `destructibles_hooks_test` and `warden_anchor_test` pass.",
        flight=FLIGHT.format(own="You own the private-reach files named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + " Add no `--test` to that call. If it does not select a test in the done list, run that test alone afterwards and say which.",
    ),
    "T8": dict(
        branch="entropy/t8-flaky-checks-read-the-drawn-frame",
        findings="The row `LEAD-176` of " + POOL + ", and the `machine_fx_test` row of `project-guide/handoff/KNOWN-FAILING.tsv` (read it; do not edit it).",
        body=(
            COMMON + "\n\n" + scope("T8") + "\n\n"
            "**Why.** Two checks read a value at a moment that depends on how many physics ticks a frame packs, so they pass on an idle Mac and fail on a loaded Linux runner. `tests/machine_fx_test.gd`'s check `a long pop beside the camera is held to the view` reads a word's fit after the camera has moved since the word was drawn (CI read 0.78 to 0.845 against a floor of 0.85; the Mac reads 0.90). `tests/char_movement_test.gd`'s shove-through-hit-stop check counts steps while a between-frames call is still queued, so a stall makes it read NAN.\n\n"
            "**The parts, as the check settles them.** Part 1: one line, `await physics_frame`, right after the settle loop of `machine_fx_test`, before the widths are read. Do not call the private `fx._draw_word`, which would blind the test to `MachineFx._process` redrawing the words, and do not use `create_timer` (lint L1). Part 2: the two-line guard at the top of `char_movement_test`'s `_physics_process`: while `_between_frames` holds a queued call, return `false` and count no tick. No threshold, label or other line changes in either test, and no comment. "
            "List the checks after the reading in `machine_fx_test` that now resume inside a physics frame and confirm each still passes. These two test edits are not calls of a new owner. " + NOT_A_PIN + "\n\n"
            "**Proof.** Plants are temporary and never committed. Part 1: (a) a temporary node whose `_physics_process` adds 1.0 to the camera's `position.z`, added to the root before the settle loop and run with `--fixed-fps 90`: the old test reads red near 0.80 and the new one green near 0.900; "
            "(b) a temporary edit of `src/presentation/machine_fx.gd` so that `_process` redraws a word only while `t < WORD_SLAM`: both versions read red, which shows the test still sees `_process` redrawing the words; "
            "(c) no plant, both versions with `--fixed-fps 15`: report only the target line of each. "
            "Part 2: first the unchanged test with `--fixed-fps 15` (or 10); if it stays green, add `OS.delay_msec(80)` in its `_process` when `_index == 13 and _ticks >= 3`. Give the NAN line before the fix and the numbers after. "
            "Put each direct Godot run in a small script file under `artifacts/local/` that names the Godot binary and a scratch `HOME` folder by literal absolute path, and run it by name. Revert every plant, and show that `git diff` against the base (or against the merged tip, once you have merged the integration branch) is the three added lines in two files, before `npm run sketch:lint` and the plain `sketch:fast` call (lint L1 flags `OS.delay_msec` in a test). "
            "This unit removes no old form, so your report needs no `git grep` of one. "
            "If your pull request text gives a cause, measure it (ticks per frame at the reading, by a temporary print); do not explain the Mac's 0.900 by frame rate alone. The Linux evidence is your pull request's CI Godot job: give its lines for both tests. If it is red on either check, say so plainly; the coordinator will rerun it.\n\n"
            "Leave `project-guide/handoff/KNOWN-FAILING.tsv` alone; the coordinator owns its rows. One commit for each part."
        ),
        done="`tests/machine_fx_test.gd` gains `await physics_frame` after its settle loop and `tests/char_movement_test.gd` gains the two-line guard, with no other change; both pass on the Mac unplanted; each plant gives the reading this brief names for it, with the readings given; every plant is reverted; and the pull request's CI lines for both tests are in the report.",
        flight=FLIGHT.format(own="You own `tests/machine_fx_test.gd` and `tests/char_movement_test.gd`, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + " Add no `--test` to that call; it picks both changed tests.",
    ),
    "T9": dict(
        branch="entropy/t9-source-scans-leave-slow-tests",
        findings="The rows `LEAD-188` and `LEAD-129` of " + POOL + ", and item 12 of \"Mistakes earlier units made\" below.",
        body=(
            COMMON + "\n\n" + scope("T9") + "\n\n"
            "**Why.** Several tests that boot a game also scan source across whole folders, so each runs on every change to those folders and pays its boot for a check that needs none. The lint's L19 list names the tests that read source by hand. This unit moves each scan into a case under `tests/unit/`, which `unit_suite_test` runs on every change, and names two park files by full path so the change selector can see them.\n\n"
            "**The parts, with this brief's changes to the scope page.** Take the page's parts A to G. Part C goes into the existing `tests/unit/experimental_dev_seams_case.gd` (it already holds `SourceScan` and the experimental folder), not a new file. Part F puts the RIFF guard in `tests/unit/sound_boundaries_case.gd` after its existing source read, with no new read. "
            "In place of the page's done item 5, add assertions to `scripts/ci/selection-mutation.test.mjs`: a change to `src/combat/effects.gd` does not pick `tests/active_flashes_test.gd` but does pick a test it must still pick (`tests/unit_suite_test.gd`, say; confirm it does), so the negative assertion cannot pass on an empty pick; and a change to `src/combat/actives/cutting_torch.gd` picks `tests/active_flashes_test.gd` at tier 2. Update that file's exact folder-guard list. "
            "**Overruled:** the page says to edit the L19 list by hand and never run `--write-baseline`. Use the command, as the paragraph on `scripts/sketch-lint.baseline.json` below says (it writes the same canonical text the lint test reads); then confirm the diff against the base removes exactly `experimental_worlds23_and_bridge_test`, `flash_comfort_test`, `table_invariants_test` and `wav_io_test` from L19 and nothing else. "
            "**Moved code and mistakes 1 and 2.** Code you move keeps the `RegEx` objects it holds today, word for word, together with the four `regex compiles` checks of the experimental test and the patterns as they are, as this brief's exception to mistakes 1 and 2 below for this move only; each moved check is still shown red on a planted offence. Where `experimental_worlds23_and_bridge_test` keeps `pair_re` after part C, read it through `SourceScan.search`, so a bad pattern fails, with the label unchanged. "
            "Every moved check keeps its label, pattern and expected value. Give `unit_suite_test`'s run time before and after the move.The plain `sketch:fast` call will log each moved label as removed from its old test: in the pull request text, name each one with its new case file, and for the three hand checks of the experimental test that `SourceScan` now performs, say so. Name each new case `tests/unit/<name>_case.gd`, run the import (`node scripts/import-stamp.mjs import` with a scratch `HOME`) and commit its `.gd.uid`. A case must not preload `res://src/game.gd`. "
            "Delete whole comment lines only; never rewrap one, and carry no comment into a new case (the page names the lines). Show each moved check green on the clean tree and red on a planted offence that you then revert. Report as new leads, not fixes, the two the page names (`sound_own_recipes_test` is still not picked by a park JSON change; the joined-path pin in `device_props_asset_test`).\n\n"
            "`tests/device_props_asset_test.gd` is shared with another unit this round, which changes its pin values; change only the slot-material check and its call. Nothing a player sees or hears may change. One commit for each part."
        ),
        done="`tests/active_flashes_test.gd` holds no `SourceScan`; the L19 list loses exactly the four tests named above; `unit_suite_test` passes and prints `case active_flashes` and `case flash_comfort`, with every moved label in its new case; `scripts/ci/selection-mutation.test.mjs` passes with the new folder-guard list and the two new assertions; each moved check was shown red on a planted offence; and `unit_suite_test`, `active_flashes_test`, `device_props_asset_test`, `experimental_worlds23_and_bridge_test`, `flash_comfort_test`, `table_invariants_test`, `wav_io_test`, `sound_twins_test` and `sound_own_recipes_test` pass.",
        flight=FLIGHT.format(own="You own the moved-scan files named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " Also run `npx oxfmt -c scripts/ci/oxfmt.json --check scripts/ci/selection-mutation.test.mjs`.",
    ),
    "F5": dict(
        branch="entropy/f5-run-state-has-one-writer",
        findings="The row `CORE-11` of " + POOL + ", and the \"Run state\" table of `sketches/core-loop/CONTRACTS.md`.",
        body=(
            COMMON + "\n\n" + scope("F5") + "\n\n"
            "**Why.** `src/core/run_state.gd` holds the run's saved state, but at `3080ace8a` 84 lines in 24 other files write its fields directly, so the rules for paying hull, spending cores, counting a brew or tagging a kill live wherever the caller is. This unit pins those writes in a guard, then moves the writes that carry a rule behind RunState calls, so each rule has one home.\n\n"
            "**The parts, as this brief settles them.** Take the check's plan: commit 1 (the guard pinned at the rows the page counts, 59 at `3080ace8a`), commit 2 (`pay_hull`, `spend_cores`, `lose_core` deleted, the `game.gd` heal), and from commit 4 the kill tags through `record_kill`, `adopt_relic_parts`, `mark_pick_opened`, and `brews` with `add_brew` (the coordinator's call: RunState owns the meaning of its saved brew fields). Also add `add_companion_piece`, so the copies of `Companion.with_piece(companion, id)` in `world/activities.gd` and flow's `_keep_found_pieces` become one call. "
            "Leave `set_companion` and `reward_class_rise`, as the check advises; keep their rows in named groups of the guard (`COMPANION_DOCS`, `MARKS`). Every quirk the check names for `pay_hull`, `record_kill` and `adopt_relic_parts` stays exactly. The guard follows the check's rules: rows are `<path under src/> <field>`, `[ \\t]*` before the operator, both sides sorted `Array[String]`, `run_state.gd` skipped through a one-entry owner const, each group a named const, no comments; it fails on a new outside write and on a listed row that disappears. With this brief's choices it should end at 41 rows (`HAND_INS` 17, `BAGS` 10, `AHEAD_PLAN` 3, `LIFECYCLE` 5, `COMPANION_DOCS` 5, `MARKS` 1); give the real count. In commit 1, the rows a later commit removes sit in groups named for that move (for example `PAY_HULL`), and each such group goes with its last row. "
            "Do not touch `src/world/bet_crate.gd`, `device.gd`, `interactables.gd`, `interact.gd`, `cracked_cache.gd` or `ambush_altar.gd` (their source is hashed). Report, do not delete, the two delete candidates the page names. "
            "In each commit that adds a call, add its row to CONTRACTS.md's \"Run state\" table, and update the `record_kill` row for `source` and `tags` (and the line of `src/combat/README.md` that describes the call); put no capitalised `Retry` in a table cell, and keep the three rules `spine_event_kinds_test` reads. "
            "Run the formal checks the page names: take each coverage page's sync commit, run `git diff --stat` on the covered files, and say by function name that your diff changes no modelled step (the page names the handlers to check).\n\n"
            "Nothing a player sees or hears may change, and saves written before your change must load the same. One commit for each part."
        ),
        done="The guard case passes with the rows left after your moves, each in a named group, and fails on a planted outside write and on a removed row (show both, then revert); `git grep -n -w lose_core -- sketches/core-loop` prints nothing; every call you add has its CONTRACTS.md row; the formal statement names each modelled handler; and every test on the scope page's focused list, with the check's additions, passes, `tests/boss_posture_test.gd` among them (run it; it belongs to the bot unit, so do not edit it).",
        flight=FLIGHT.format(own="You own RunState and the files that write it, named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " Also run `npm run check:project` and `node --test scripts/gate/model-receipts.test.mjs`.",
    ),
}
