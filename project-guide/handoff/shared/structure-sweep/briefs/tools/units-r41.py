"""Units of round 41, read by make-round.py. Each unit was scoped at `582b1121a` by a read-only scout and checked by a second read-only agent; the two are on one scope page per unit (`scope-r41-<unit>.md`, written by scope-to-md.py). G27 strips the third comment slice, the last five src files apart from boss.gd; T11 strips the first tests slice, over tests/support, tests/doubles and tests/unit; G29 gives every tier-0 test of the fast check a timing row and a live assertion that keeps it so; C12 makes combat's codex detector rows read the boss scripts from core/worlds.gd."""
import pathlib
import runpy

_R40 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r40.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R40["COMMON"]
POOL = _R40["POOL"]
EXTRA = _R40["EXTRA"]
KNOWN_REDS = _R40["KNOWN_REDS"]
SCOPES_AT = "8c54a271174ffc75a2c9a54eecc3e4757762369a"
SCOPED_AT = "582b1121a"


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r41-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`; `git diff --stat {SCOPED_AT} " + BASE + "` shows what moved since (units T10, G24, G25, B8 and G26 landed in between)."
    )


FLIGHT = (
    "Other units are in flight in this round, and each owns its files until it lands: "
    "the src comment slice (comment lines of `src/combat/warden.gd`, `src/movement/player_ball.gd`, `src/game.gd`, `src/core/flow.gd` and `src/build/consumables.gd` under `sketches/core-loop`); "
    "the tests comment slice (comment lines under `sketches/core-loop/tests/support`, `tests/doubles` and `tests/unit`); "
    "the timing rows (`scripts/ci/selection-mutation.test.mjs`, `scripts/sketch-fast.timings.json`); "
    "and the codex boss rows (`sketches/core-loop/src/combat/codex_entries.gd`, and two lines of `scripts/sketch-lint.baseline.json`). "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. The integration branch will move while you work. Before your last check, merge `origin/entropy/gate` into your branch (never rebase or force-push). "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand unless this brief says so, and if a merge conflicts in it, take either side and run the command."
)

COMMENT_RULE = (
    "The repository's rule is that code carries no comments apart from the few a tool or a reader needs (the judge in `scripts/lib/comment-lines.mjs` names the kinds it keeps, among them a line tagged `quirk:`, which records an outside engine, OS, driver or hardware fact; `CONTRIBUTING.md`, \"Editing conventions\"). "
    "Make every tag or trim with the file edit tool, never a shell script. Run the codemod only as this brief says. "
    "Show the code is unchanged with `node scripts/token-diff.mjs --base " + BASE + "` on your clean tree after each commit (after a merge, give the merged tip): it reports the first changed token per file, ignores `.json` and exits 1 when anything differs, so a pass is `token-diff: identical`. "
    "Run `node --test scripts/lib/comment-lines.test.mjs scripts/strip-comments.test.mjs` in your git worktree, never in an archive copy: three of its tests call `git ls-files`."
)

UNITS = {
    "G27": dict(
        branch="entropy/g27-third-comment-slice",
        findings="The row `LEAD-170` of " + POOL + ", and the rule on comments in `CONTRIBUTING.md`, \"Editing conventions\".",
        body=(
            COMMON + "\n\n" + scope("G27") + "\n\n"
            "**Why.** " + COMMENT_RULE + " This unit is the third slice of LEAD-170: it clears every src file apart from `src/boss/boss.gd`, whose comment lines a pinned hash covers.\n\n"
            "**The parts, as the check settles them.** "
            "Part 1, one commit: insert `quirk: ` after the `# ` on exactly seven lines, giving each line's old and new text in your report: `src/core/flow.gd:181`; `src/game.gd:444`, `689` and `1174`; `src/movement/player_ball.gd:1512`; `src/build/consumables.gd:535` and `537` (536 stays as 535's continuation). Then shorten `consumables.gd:538` to exactly `# warning).`, which drops its design clause and adds no word. "
            "The rule against adding or editing a comment is lifted for exactly these eight lines; the coordinator checks every comment line your diff adds or changes against that list. "
            "Part 2, one commit: `node scripts/strip-comments.mjs sketches/core-loop/src/combat/warden.gd sketches/core-loop/src/movement/player_ball.gd sketches/core-loop/src/game.gd sketches/core-loop/src/core/flow.gd sketches/core-loop/src/build/consumables.gd`. Name the five files; never strip all of src (if you do by mistake, `git checkout -- sketches/core-loop/src/boss/boss.gd`). It deletes `warden.gd:70` and `player_ball.gd:214` and `215`, and keeps the blank line at `player_ball.gd:213`. No test, tool or script pins a changed line, so nothing is re-pinned and no test file changes. "
            "Add no guard, and run no formal model: no code token changes, `flow.gd` and `game.gd` keep their line counts, and the 15 formal citations cite only those two files. The formal coverage pages already drift for these files; say so in the pull request text, and edit no sync line. "
            "List as drift and leave alone: the `src/presentation/sound_twins.gd:51` string that cites `warden.gd:746` (it becomes 745) and `:776` (already stale); the `warden.gd:71` labels in `tests/anim_tell_fit_test.gd`; the `tests/consumed_light_test.gd:37` comment; and the dated survey citations.\n\n"
            "Change only the five src files. Nothing a player sees or hears may change, and no code token may change."
        ),
        done="At your head, `node scripts/strip-comments.mjs --dry-run sketches/core-loop/src` prints no `refused` line and lists only `src/boss/boss.gd` (4); `--candidates` over the five files prints 0; the judge leaves exactly 10 comment lines in the five files (`game.gd:125`'s `# lint:` line and nine quirk lines); `node scripts/token-diff.mjs` prints identical after each commit; the diff adds or changes only the eight part-1 lines and deletes only the three named lines; no test file changes; `node --test scripts/gate/model-receipts.test.mjs scripts/lib/comment-lines.test.mjs scripts/strip-comments.test.mjs` passes; and `npm run sketch:lint` passes with no list changed. Give the real dry-run figures at the base, after part 1 and at the end (the scope expects 16 in 6, then 7 in 3, then 4 in 1).",
        flight=FLIGHT.format(own="You own the src comment slice named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " `game.gd` is named by more than 900 tests, so the plain call fills its 900-second budget; expect 15 to 25 minutes and wait for it. Then run `highdraft_combat_test`, `highdraft_scenery_test` and `attack_budget_test` (source readers the plan defers) and any test of the scope page's focused list the plain call did not pick in the one extra call.",
    ),
    "T11": dict(
        branch="entropy/t11-first-tests-comment-slice",
        findings="The row `LEAD-170` of " + POOL + ", and the rule on comments in `CONTRIBUTING.md`, \"Editing conventions\".",
        body=(
            COMMON + "\n\n" + scope("T11") + "\n\n"
            "**Why.** " + COMMENT_RULE + " This unit is the first tests slice of LEAD-170, over `sketches/core-loop/tests/support`, `tests/doubles` and `tests/unit`; the test picker and the batch runner already read code through the judge (unit G22), so a stripped comment cannot change which tests run.\n\n"
            "**The parts, as the check settles them.** "
            "Part 1, one commit: keep exactly three notes, each one sentence on one line starting `# quirk: ` and ending in `.`, so the judge's chain rule keeps nothing below it. Rewrite a multi-line block as that one line; never only prefix its first line. "
            "(a) `tests/unit/content_registry_case.gd:102` becomes `# quirk: Godot's JSON parser reads every number as a float.` "
            "(b) `tests/support/teardown_noise.gd` lines 3 to 5 become `# quirk: the macOS headless engine prints dummy-renderer RID leaks and resources still in use at exit on runs that end clean on Linux.` "
            "(c) `tests/support/pilot_clip_trigger.gd` lines 125 to 127 become `# quirk: Godot's glTF import turns \".\" in a node name into \"_\".` "
            "The rule against adding or editing a comment is lifted for exactly these three lines. Tag nothing else: `tests/support/platform_pin.gd`'s note names a cause `project-guide/handoff/DEVICES.md` says is not established, so the strip takes it, and the strip also takes `boot_broken_child.gd:10` and `camp_fake_hub.gd:64`. Do not edit `DEVICES.md`. "
            "Part 2, one commit: `node scripts/strip-comments.mjs sketches/core-loop/tests/support sketches/core-loop/tests/doubles sketches/core-loop/tests/unit`. The scope counts 381 deletions in 49 files at its base, less the lines part 1 rewrote. Nothing is re-pinned: no test hashes or reads the text of a changed file. "
            "Leave the three `.py` files under `tests/support` (the judge has no Python kind) and say so in the pull request text. Add no guard; LEAD-170's last slice owns the lint rule.\n\n"
            "Change only files under those three folders. No test is edited apart from its comments, and no expected value changes."
        ),
        done="`node scripts/strip-comments.mjs --dry-run` and `--candidates` on each of the three folders print 0; only the three tagged lines remain as comments in the three folders' `.gd` files, apart from lines the judge keeps as machine-read; `node scripts/token-diff.mjs` prints identical after each commit; `node scripts/sketch-fast.mjs --comment-readers` prints the same count on your head as on your base, with no row under the three folders (it exits 1 on both whenever any test reads differently, which is expected); a second codemod run changes nothing; `node --test scripts/lib/comment-lines.test.mjs scripts/strip-comments.test.mjs scripts/sketch-lint.test.mjs scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs` passes; and `npm run sketch:lint` passes with no list changed.",
        flight=FLIGHT.format(own="You own the tests comment slice named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " `tests/support/t.gd` is named by more than 1,000 tests, so the plain call fills its 900-second budget; expect 15 to 25 minutes and wait for it. If it did not pick them, run `unit_suite_test`, `every_script_compiles_test`, `test_tool_owners_test`, `boot_card_test`, `menu_reach_test`, `menu_size_test`, `test_batch_reset_test`, `pilot_clips_policy_test` and `pilot_reactions_test` in the one extra call.",
    ),
    "G29": dict(
        branch="entropy/g29-tier-zero-timing-rows",
        findings="The row `LEAD-225` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G29") + "\n\n"
            "**Why.** `plan` in `scripts/sketch-fast.mjs` always keeps a tier-0 pick but charges its cost to the budget, and a test with no timing row is priced at 180 seconds. Since unit G25 moved folder guards and source-reading namers to tier 0, a tier-0 test with no row can use up CI's 120-second budget alone, so every tier-1 pick is deferred with only a log line to say so. The coordinator already folded six of the scope's eight missing rows while landing G25, so two remain.\n\n"
            "**The parts, as the check settles them.** "
            "Part 1, one commit: at the end of `scripts/ci/selection-mutation.test.mjs` add one test that builds `buildIndex(sketchDir)`, calls `selectTests(index, [...index.files.keys()].filter((file) => !file.startsWith(\"tests/\")))` once, asserts it found at least one tier-0 pick (so the case cannot pass on an empty read), keeps the picks at tier 0 with no row in `realTimings`, sorts them and asserts that list is empty. Its message names the cost and the fix: each such test is charged 180 seconds against the budget and defers the other picks; add its row to `scripts/sketch-fast.timings.json` by hand, or fold a passing receipt that ran it with `node scripts/sketch-fast.mjs --fold-timings <receipt>`. It needs no new import or export. Run it on your base before part 2 and give its failing list in your report: it must list exactly `tests/experimental_worlds23_and_bridge_test.gd` and `tests/w47_h2_heroes_test.gd`. If it lists any other test, stop and report it. "
            "Part 2, one commit: insert two rows by hand in sorted key order, `\"tests/experimental_worlds23_and_bridge_test.gd\": 6347` and `\"tests/w47_h2_heroes_test.gd\": 7994` (Mac Studio readings from receipt `fast-f5707f5545d1-2026-11-29T06-20-31-033Z.json`, head `f5707f554`; name it in the commit message). Leave the `source` line alone and do not run `--fold-timings`. "
            "Change nothing in `scripts/sketch-fast.mjs`: not `plan`, not `DEFAULT_ESTIMATE_MS` and no pinned expected value. Charging tier 0 nothing was tried and breaks two pinned cases in `scripts/sketch-fast.test.mjs`. "
            "In the pull request text, say that from now on a pull request that adds a folder guard, an `ALWAYS` pin or a source-reading test also adds its timing row, and that only the fast check's `plan` prices a missing row at 180 seconds (`scripts/ci/shard-plan.mjs` uses 10 seconds and `scripts/gate/shard.mjs` 0).\n\n"
            "Change only `scripts/ci/selection-mutation.test.mjs` and `scripts/sketch-fast.timings.json`."
        ),
        done="The new case fails on the base with exactly the two named tests (failing lines given) and passes on your head; every other case in `scripts/ci/selection-mutation.test.mjs` passes unchanged; `node --test scripts/ci/selection-mutation.test.mjs scripts/sketch-fast.test.mjs scripts/ci/shard-plan.test.mjs` passes; `scripts/sketch-fast.mjs` is unchanged; and only the two named files change.",
        flight=FLIGHT.format(own="You own the timing row files named above, for this round."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + " Also run `node --test scripts/ci/selection-mutation.test.mjs scripts/sketch-fast.test.mjs scripts/ci/shard-plan.test.mjs`.",
    ),
    "C12": dict(
        branch="entropy/c12-codex-rows-read-worlds",
        findings="The row `COMBAT-15` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C12") + "\n\n"
            "**Why.** Combat should not name boss scripts (`adr/TADR-014-source-layer-order.md`). Three detector rows in `src/combat/codex_entries.gd` hold the Waking's and the Mind's script paths, a fact that already lives once in `src/core/worlds.gd` `BOSSES[...][\"script\"]`. Reading it from there removes combat's copy and two upward pairs from the lint's L20 list. The other seven combat-to-boss pairs carry the Cannon's behaviour and are left for a later unit.\n\n"
            "**The parts, as the check settles them.** "
            "One commit. Take the check's version, not the scout's: in `sketches/core-loop/src/combat/codex_entries.gd` add one line `const Worlds := preload(\"res://src/core/worlds.gd\")`, and set the `script` value of the `plate_drop` row to `Worlds.BOSSES[\"waking\"][\"script\"]` and of the `cannon_old_tune` and `mind_quiet_gun` rows to `Worlds.BOSSES[\"mind\"][\"script\"]`. The rows keep the `script` key, so `tests/codex_coverage_test.gd` and `tests/rivet_set_piece_test.gd` work unchanged; edit no test. "
            "In the same commit delete the two L20 keys for `codex_entries.gd` to `boss/mind.gd` and to `boss/waking.gd` from `scripts/sketch-lint.baseline.json`, by `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, and show with `git diff` that only those two lines go (the lint fails on the stale keys otherwise). "
            "In the pull request text, say that the three paths still live once, in `core/worlds.gd`, whose own three L20 pairs stay listed: this unit removes combat's copy, and it is not an inversion of a real load. Leave the snapshot counts in `adr/TADR-014-source-layer-order.md` and the survey lines for the coordinator's records. Add or edit no comment.\n\n"
            "Change only `codex_entries.gd` and the two baseline lines. In your report, list the other seven combat-to-boss pairs as left, with the reason. Nothing a player sees or hears may change: the codex screen shows the same entries in the same order."
        ),
        done="`git grep -n -P 'res://src/boss/' HEAD -- sketches/core-loop/src/combat` prints 9 lines in 5 files (cannon_kit, combat, mind_hand, relic_swaps, ultimate); `npm run sketch:lint` passes with the L20 list two shorter and the L16 list unchanged; `codex_coverage_test`, `combat_codex_test`, `rivet_set_piece_test`, `mind_quiet_gun_test`, `boss_weak_crew_test`, `every_script_compiles_test` and the content registry tests pass; and only the two named files change.",
        flight=FLIGHT.format(own="You own the codex boss row files named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA,
    ),
}
