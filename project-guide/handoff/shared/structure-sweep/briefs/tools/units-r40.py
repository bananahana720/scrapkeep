"""Units of round 40, read by make-round.py. Each unit was scoped at `57138f3fb` by a read-only scout and checked by a second read-only agent; the two are on one scope page per unit (`scope-r40-<unit>.md`, written by scope-to-md.py). G24 makes the machine slot lock serve waiting callers in order; G25 keeps source guards inside the fast check's budget and maps registry changes to the registry check; T10 gives the release-gate producers test a fixed day; B8 moves the climb route planner out of the bot driver; G26 strips the second comment slice, over tools."""
import pathlib
import runpy

_R39 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r39.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R39["COMMON"]
POOL = _R39["POOL"]
EXTRA = _R39["EXTRA"]
NOT_A_PIN = _R39["NOT_A_PIN"]
SCOPES_AT = "0091251839484a5ea1b0f64281b1e6235451edc1"


def scope(unit):
    return (
        "**Your scope page.** A read-only scout scoped this unit at `57138f3fb`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r40-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins; where this brief differs from either, this brief wins. "
        "Its line numbers are at `57138f3fb`; `git diff --stat 57138f3fb " + BASE + "` shows what moved since."
    )


KNOWN_REDS = (
    " Besides the two Mac reds named above, `project-guide/handoff/KNOWN-FAILING.tsv` at your base lists `machine_fx_test` and `posture_bands_mind_test` as red on `main` on Linux, and `park_reactor_boundary_test` as a flake on `main`: the pull request's CI may show them red, and that is not yours. "
    "Any other red you see, run alone on your branch and on the base before you call it yours or old."
)

ONE_FAST = (
    " with one exception: this unit changes a script the fast check itself runs, so make exactly one plain call of `npm run sketch:fast -- --base " + BASE + "` after your last commit, with `GODOT_BIN` set to `$HOME/Applications/Godot_4.7.2.app/Contents/MacOS/Godot` (expanded before you change `HOME`), `HOME` set to a scratch folder under `artifacts/local/` and no `--test`"
)

FLIGHT = (
    "Other units are in flight, and each owns its files until it lands. The first comment slice (comment lines across `sketches/core-loop/src`, and the pinned hashes in `tests/device_props_asset_test.gd`, the `tests/enemy_*_asset_test.gd` files, `tests/palette_materials_pin_test.gd` and `tests/scrap_pickup_asset_test.gd`) is under review and may land while you work. "
    "And five in this round: the slot lock (`scripts/lib/machine-lock.mjs`, `scripts/sketch-smoke.test.mjs`); "
    "the fast check's picks (`scripts/sketch-fast.mjs`, `scripts/sketch-fast.test.mjs`, `scripts/ci/selection-mutation.test.mjs`, `scripts/registry-refs.mjs`, `scripts/registry-refs.test.mjs`, the `sketch:fast` row of `CONTRIBUTING.md`, `sketches/core-loop/assets/registry.d/README.md`); "
    "the release-gate day (`scripts/gate/tally.mjs`, `scripts/gate/release-gate-receipt.mjs`, `scripts/gate/sitting-producers.test.mjs`); "
    "the climb planner (`tools/bot_driver.gd`, the new `tools/bot_climb.gd`, `tests/bot_basin_exit_test.gd`, `tests/bot_flume_exit_test.gd`); "
    "and the tools comment slice (comment lines under `sketches/core-loop/tools` apart from `tools/bot_driver.gd` and `tools/bot_climb.gd`, the four `watchedTools` hash strings of `scripts/gate/display-run.mjs`, and the hash lines of `assets/park/*/bake.json` and `graph.json`). "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. The integration branch will move while you work. Before your last check, merge `origin/entropy/gate` into your branch (never rebase or force-push). "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand, and if a merge conflicts in it, take either side and run the command."
)

TOOL_CHANGE = (
    "**This unit changes how a tool behaves, on purpose.** The rules page's hard limit 1 and its work order step 3 (add the test, see it pass on the unchanged code, then refactor) are written for moves that change nothing observable. This unit's purpose is a change in a developer tool's behaviour, which no player meets: the new tests this brief names as failing on the base are meant to fail there and pass on your head. Run each of them once on the base (a `git worktree add` of the base under `artifacts/local/`, or the old file copied into a scratch folder) and give its failing line in your report. In the pull request text, describe the new behaviour in place of the rules page's \"why nothing observable changed\". Nothing a player sees or hears may change, and no existing test may be weakened."
)

UNITS = {
    "G24": dict(
        branch="entropy/g24-slot-lock-keeps-a-queue",
        findings="The row `LEAD-215` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G24") + "\n\n"
            "**Why.** The machine slot lock in `scripts/lib/machine-lock.mjs` lets every waiter poll on its own, so a freed slot goes to whichever waiter polls next, not to the one that has waited longest; one writer's `sketch:fast` call waited 1,910 of its 1,947 seconds while later calls ran. A first-come order bounds the wait.\n\n"
            + TOOL_CHANGE + "\n\n"
            "**The parts, as the check settles them.** Take the check's count-aware plan, all inside `machine-lock.mjs`, with no new export, file or dependency and no change to any caller or command line. "
            "(1) The waiter's claim name becomes a ticket: `claim-${Date.now()}-${slots}-${process.pid}-` before the `mkdtemp` suffix, so names sort by arrival. "
            "(2) The one loop over `claim-*` folders (today `sweepStaleWaiters`) keeps its stale release exactly and returns the largest slot count among older live waiters; rename it for what it does. It never throws: it ignores `ENOENT` and an empty or invalid pid file, counts a waiter only when `processLive` is true, and treats any name not of the new shape (`claim-<digits>-<digits>-<digits>-<suffix>`, with a positive slot count) as blocking the whole walk: an old-format `claim-<pid>-<suffix>` name from a worktree on an older base, or a test fixture name, must not be read as a slot count even when its suffix is all digits. "
            "(3) The slot walk starts at that number, so with no older waiter it is exactly today's walk. "
            "Keep the log line `sketch:smoke waiting for a machine slot (${slots} occupied)` (two tests pin it), `pollMs`, `HEARTBEAT_MS`, `STALE_CLAIM_MS`, `machineSlotCount`, `SMOKE_SLOTS`, `SCRAPKEEP_LOCK_DIR`, `SCRAPKEEP_QUIET_DIR`, `holdQuietSync` and `quietHolder` as they are. "
            "(4) In `scripts/sketch-smoke.test.mjs` add the scout's order test (fails on the base), the scout's recovery test (passes on the base and the head: recovery is today's behaviour), the check's mixed-count test (an older 2-slot waiter leaves slot-2 to a newer 3-slot caller; it passes on the base too and guards against a strict queue that would idle that slot), and one count-aware case that fails on the base: hold slot-0, slot-1 and slot-2 with three in-process leases (slots 3), park an older 2-slot waiter, spin past the millisecond, release slot-1, then let a newer 3-slot waiter poll first; it must park again with slot-1 left empty (on the base it takes slot-1). All deterministic as the check says: one process, a parked sleep hook per waiter, a spin past one millisecond between tickets, `{ timeout: 5_000 }`, a temp folder made with `mkdtempSync` and removed in a `finally` block. Every existing lock test passes unchanged, the ones the check names among them. "
            "In the pull request text, state the rollout limit the check names (a worktree on an older base keeps the old lock and can still jump the queue; nothing deadlocks).\n\n"
            "Change only `scripts/lib/machine-lock.mjs` and `scripts/sketch-smoke.test.mjs` (and `scripts/sketch-lint.baseline.json` only if the lint command below shrinks it). Two commits, the lock and then the tests; this overrides the rules page's one commit for each part."
        ),
        done="Each waiter's claim is named `claim-<time>-<slots>-<pid>-…`; a waiter walks only the slots above the largest count of an older live waiter; the order test and the count-aware case fail on the base (failing lines given) and pass on the head, and the recovery and mixed-count tests pass on both; every existing test in `scripts/sketch-smoke.test.mjs`, `scripts/sketch-nightly.test.mjs` and `scripts/gate/display-run.test.mjs` passes unchanged; `node scripts/ci/node-tests.mjs --shuffle` passes; and only the two named files change.",
        flight=FLIGHT.format(own="You own the slot lock files named above, for this round."),
        checks=NODE_CHECKS.format(node_exception=ONE_FAST, base=BASE) + " That call itself waits in the lock you changed, so it also shows the new lock works. Also run `node --test scripts/sketch-smoke.test.mjs scripts/sketch-nightly.test.mjs scripts/gate/display-run.test.mjs`.",
    ),
    "G25": dict(
        branch="entropy/g25-fast-check-keeps-source-guards",
        findings="The rows `LEAD-180` and `LEAD-178` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G25") + "\n\n"
            "**Why.** `sketch:fast` picks every test that names a changed file and defers the slowest picks past its 900-second budget, source-text guards included, so a writer's run can skip the guard that would have caught a broken rule. And no local check runs the registry check: a change under `assets/registry.d/` or to a loader the registry names learns of a broken reference only from CI.\n\n"
            + TOOL_CHANGE + "\n\n"
            "**The parts, as the check settles them.** "
            "Part 1 (LEAD-180): folder guards are planned at tier 0 (the one tier change the scope names), and a direct namer is planned at tier 0 when its own code reads source, with the check's one line `add(test, index.files.get(test).includes(SOURCE_READER) ? 0 : 1, ...)`; add no new detection or state. "
            "In `scripts/ci/selection-mutation.test.mjs` add the check's live assertion for a change to `src/build/consumables.gd` with a one-millisecond budget and width 1: `tests/movement_owners_test.gd` is picked at tier 0, every test of `folderGuards(index)` is kept, no deferred row is tier 0, and both `deferred` and `folderGuards(index)` are non-empty, so the check cannot pass on an empty read. Also add the scope's fixture tests for this part in `scripts/sketch-fast.test.mjs`. Do not assert that no source reader is deferred (two are rightly deferred at tier 2), and do not hard-code the folder-guard list. "
            "Part 2 (LEAD-178, first part): a `NODE_PATH_RULES` row maps changes under `assets/registry.d/`, to `assets/registry.json`, to `tools/fold_registry.py` and to a `.gd` file under `src/boss`, `src/build`, `src/combat`, `src/presentation` or `src/world` to `scripts/registry-refs.test.mjs`, with a live assertion, at the end of `scripts/ci/selection-mutation.test.mjs` and importing from `../registry-refs.mjs`, that every file the registry names with a function or constant falls inside the rule (and that there is at least one). In `scripts/sketch-fast.test.mjs` the one expectation for `assets/registry.json` moves out of the budget-audit-only loop into its own exact assertion (`scripts/budget-audit.test.mjs` and `scripts/registry-refs.test.mjs`): " + NOT_A_PIN + " `scripts/ci/node-tests.test.mjs`'s pin for a registry change under `--ci-godot-only` stays green unchanged. "
            "Part 3: the one-line `const` fix in `scripts/registry-refs.mjs` (an indented local `const` no longer counts as a declaration), with its test in `scripts/registry-refs.test.mjs` (temp folders removed in `finally`). Leave LEAD-178's other parts, as the scope says. Do not add the registry check to the pre-push hook (it takes about 3.5 s). "
            "Part 4: the `sketch:fast` row of `CONTRIBUTING.md` and the line of `sketches/core-loop/assets/registry.d/README.md` that says where its test runs read true. "
            "In the pull request text, name the gaps left on purpose: tests that read source through `tests/support/pilot_blocks.gd` are not lifted; file-only registry references stay CI-only; five guards with no timing row keep their 180-second estimate until the Gate folds timings. Leave `ORCHESTRATOR.md` alone; if its line on what always runs reads false after your change, name the line in your report for the Gate.\n\n"
            "Change no file under `sketches/core-loop`, apart from that README line. One commit for each part."
        ),
        done="For a change to `src/build/consumables.gd` under a one-millisecond budget, `movement_owners_test` and every folder guard are kept at tier 0 and no deferred row is tier 0; a change under `assets/registry.d/`, to `assets/registry.json`, to `tools/fold_registry.py` or to a loader `.gd` the rule names picks `scripts/registry-refs.test.mjs`, and the live assertion holds every loader the registry names inside the rule; an indented local `const` is no longer a declaration; the new assertions fail on the base (failing lines given); `node --test scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs scripts/registry-refs.test.mjs scripts/ci/node-tests.test.mjs` passes; and the two doc lines read true.",
        flight=FLIGHT.format(own="You own the fast check's pick files named above, for this round."),
        checks=NODE_CHECKS.format(node_exception=ONE_FAST, base=BASE) + " Give the tier rows its log prints for your changed files.",
    ),
    "T10": dict(
        branch="entropy/t10-release-gate-test-has-a-fixed-day",
        findings="The row `LEAD-183` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T10") + "\n\n"
            "**Why.** `scripts/gate/sitting-producers.test.mjs` runs the real `scripts/gate/tally.mjs`, which judges the live `project-guide/handoff/KNOWN-FAILING.tsv` against today's date, so every branch's `npm test` turned red at midnight when ledger rows passed their review date, with no file changed. The test should check the release gate, not the calendar.\n\n"
            "**The parts, as the check settles them.** "
            "Part 1: `tally.mjs` takes `--today YYYY-MM-DD`. In `main`, a given day passes `today: new Date(day)` to `checkTally` and `today: day` to `checkLedger`; with no flag, `day` is `new Date().toISOString().slice(0, 10)`, so behaviour is byte for byte as before. Validate it inside the existing `try` with a round-trip check (a date that does not round-trip, such as `2026-02-30`, or one that throws, such as `2026-13-01`, exits 2 with a plain message). Print no extra note line. "
            "Part 2: `scripts/gate/release-gate-receipt.mjs` forwards the flag: `\"--today\": { key: \"today\" }` in its value flags, `today: null` in its defaults, the flag appended to the tally call only when set, and `{ cwd, today }` passed to both `run()` calls. Without the flag it behaves exactly as before. "
            "Part 3: in the test, `GATE_DAY = \"2026-11-28\"` becomes the default day of `makeFullReleasePlan`; the three real-tally `releaseGateProduce` calls pass `today: GATE_DAY`, and the `okCli` and `missCli` argument lists gain `--today` and `GATE_DAY`. Add two guards: a malformed `--today 2026-13-01` on `tally.mjs` exits 2, and `today: \"2026-11-27\"` against the `GATE_DAY` plan gives `pass` false, which proves the day reaches the tally. Remove or loosen no assertion. "
            "Prove the flag is honoured by one hand run of `node scripts/gate/tally.mjs --plan <plan> --today 2026-12-20` that prints ledger problem lines (do not commit it, and do not call it proof of the default path; the default path is shown by reading the code and by `scripts/gate/pc.mjs` never passing the flag). "
            "In the pull request text, name the five places that still judge the live review dates and when each runs, as the check lists them (the tally run by `pc.mjs` at every wave and release gate; `node scripts/known-failing.mjs --promotion`; `sketch:fast`'s main-red ledger on every pull request; the sitting band row `ledger-reviewed`; and, as information only, `scripts/check-docs.mjs`'s ledger stage and `node scripts/dev-console.mjs ledger-audit --strict`).\n\n"
            "Do not touch `scripts/gate/pc.mjs`, `scripts/known-failing.mjs`, `scripts/world1-bands.mjs`, `KNOWN-FAILING.tsv`, `WEEKLY.tsv` or `GATE.md`. One commit for each part."
        ),
        done="`node --test scripts/gate/sitting-producers.test.mjs` passes whatever today's date is; `tally.mjs` with no `--today` behaves as before and refuses a malformed day with exit 2; `release-gate-receipt.mjs` forwards the flag and is unchanged without it; the two new guards pass; no assertion is removed or loosened; and `node --test scripts/gate/gate.test.mjs scripts/gate/pc.test.mjs scripts/known-failing.test.mjs` passes.",
        flight=FLIGHT.format(own="You own the release-gate day files named above, for this round."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + " Also run `node --test scripts/gate/sitting-producers.test.mjs scripts/gate/gate.test.mjs scripts/gate/pc.test.mjs scripts/known-failing.test.mjs`.",
    ),
    "B8": dict(
        branch="entropy/b8-climb-planner-leaves-the-driver",
        findings="The row `TT-14` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("B8") + "\n\n"
            "**Why.** `tools/bot_driver.gd` is about 4,550 lines. Unit B6 moved its Brindle ring classes out; the climb route planner (its eight constants, `_climb_route`, `_climb_route_any`, `_cable_mouths`, `_kickers_within` and `_kicker_height`) is the next part that touches few driver members and that nothing reads by text, so it can stand in its own file with one small call from the driver.\n\n"
            "**The parts, as the check settles them.** "
            "Part 1: a new `tools/bot_climb.gd` (`extends RefCounted`) holds the eight constants, `var game`, `var route_lips: Array[Vector3] = []`, `var _ground: Callable`, `_init(game_ref, ground_point: Callable)`, `route`, `route_any`, `_cable_mouths`, `_kickers_within` and the static `_kicker_height`, moved word for word apart from the eight edited lines the check lists (the route signature, the deleted `var legacy := _mind_slope()`, `route_lips.clear()`, `route_lips.append(out.back())`, `_ground.call(at.x, at.y)`, the `route_any` signature and its two inner `route(...)` calls). Name the lip list `route_lips`, never `lips`: `route()` has a local `var lips := {}` that would shadow it. "
            "Part 2: the driver keeps `const BotClimb := preload(...)`, `var _climber` built in `_init` on the line straight after `game = game_ref` as `BotClimb.new(game, Callable(self, \"_ground_point\"))` (two test doubles override `_ground_point`, so no lambda), and a one-line `_climb_route_any` that returns `_climber.route_any(from, to, _mind_slope())`. Its `_route_lips` reads become `_climber.route_lips` and its two constant reads `BotClimb.CLIMB_STEP` and `BotClimb.CLIMB_LEVEL`; the old functions, constants and `_route_lips` go. "
            "Part 3: `tests/bot_basin_exit_test.gd` and `tests/bot_flume_exit_test.gd` call the new owner on the lines the scope names, with no expected value changed. Leave the comments in those two tests that name `_climb_route` as they are and list them in your report as stale wording; this part overrides the general rule to delete a comment a rename reaches, for those lines only. "
            "Run the import (`node scripts/import-stamp.mjs import` with a scratch `HOME`) and commit `tools/bot_climb.gd.uid`, as unit B6 did. Leave `sketches/core-loop/design-v3/park/stages/2-park_flume.md`'s line that names the driver's climb route as it is, and list it in your report as a stale page line. "
            "In the pull request text, give the word-for-word proof (the moved span against the new file, with only the eight lines differing) and say that no test runs the planner's legacy branch directly and why the change keeps it (the flag is passed through unchanged). "
            "Leave the cadence fire hand, `_graph_path`, the tree picks, the notes and the gate group, as the scope says.\n\n"
            "Nothing a player sees or hears may change, and the planner draws no random numbers, so no draw order changes. One commit for each part."
        ),
        done="`tools/bot_climb.gd` and its `.uid` exist and differ from the old driver span only in the eight listed lines; `git grep -n -P '_climb_route\\(|_kickers_within|_kicker_height|_cable_mouths|_route_lips' -- sketches/core-loop/tools/bot_driver.gd` prints nothing; the driver has `_climber` and a one-line `_climb_route_any`; the two tests call the new owner with no expected value changed; and `bot_basin_exit_test`, `bot_flume_exit_test`, `crown_warden_bot_test`, `every_script_compiles_test` and the bot tests the scope names pass.",
        flight=FLIGHT.format(own="You own the climb planner files named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " `crown_warden_bot_test` (about 109 s) is likely deferred by the plain call; run it in the extra call if so.",
    ),
    "G26": dict(
        branch="entropy/g26-second-comment-slice",
        findings="The row `LEAD-170` of " + POOL + ", and the rule on comments in `CONTRIBUTING.md`, \"Editing conventions\".",
        body=(
            COMMON + "\n\n" + scope("G26") + "\n\n"
            "**Why.** The repository's rule is that code carries no comments apart from the few a tool or a reader needs (the judge in `scripts/lib/comment-lines.mjs` names the kinds it keeps, among them a line tagged `quirk:`). This unit is the second slice of LEAD-170, after the `src` slice: it tags the comments under `sketches/core-loop/tools` that record a true engine or platform quirk, strips the rest with the repository's own codemod, and moves the pins that hash those files.\n\n"
            "**The parts, as the check settles them.** "
            "Part 1: tag the quirks the scope names, with the check's change: in `tools/offscreen_window.gd` tag line 4 (the startup-flash quirk) and delete line 3, which describes the project's own launcher. `scripts/gate/display-run.mjs` holds `offscreen_window.gd`'s hash twice (under `water_flow_stills.gd` and under the probe chain): re-pin both to the same new value, and show `node --test scripts/gate/display-run.test.mjs` red after the tag and before the re-pin, then green. "
            "Part 2: run `node scripts/strip-comments.mjs` over `sketches/core-loop/tools`, then `git checkout -- sketches/core-loop/tools/blender/dig_stone/target_bed4.gdshaderinc` (a vendored verbatim copy that `stone_material.py` embeds; it stays). Move the pins that hash the stripped files by editing the values by hand with the file edit tool: the two other `watchedTools` strings that change (`water_flow_stills.gd` and `offscreen_probe.gd`; `dam_look_capture.gd`'s stays), and the 21 hash lines (`tool_sha256` in each of the seven `assets/park/*/bake.json`, and `bake_sha256` and `tool_sha256` in each of the seven `graph.json`). Do not rerun `park_bake.gd` or `park_graph.gd`, and write no `.bin` and no graph body. A graph's `tool_sha256` hashes three files and five constants, so take it only from the freshness message (`the tool is <sha>`, printed by a red `park_graph_test` or freshness test); a bake's `tool_sha256` is the hash of `tools/park_bake.gd` and `src/world/park/park_stamps.gd` joined, and a graph's `bake_sha256` is `shasum -a 256` of its edited `bake.json`. Check every value against the ones the check computed. Show `shasum -a 256 sketches/core-loop/tools/water_flow_stills.gd` equal to its new string, since no test covers that entry. If a merge of the integration branch changes `tools/park_bake.gd`, `tools/park_graph.gd` or the park source files the check names, recompute all 21. "
            "Hard limit 1 of the rules page is lifted for exactly those four `watchedTools` strings (two for `offscreen_window.gd`, one each for the other two) and 21 hash lines, and only where what changed in the hashed file is comment lines. The rule against adding or editing a comment is lifted for exactly the part-1 tag lines the scope names (7 changed lines with this brief's deletion of `offscreen_window.gd`'s line 3; `qa/collision_sweep.gd`'s continuation line stays as it is); the coordinator checks every comment line your diff adds or changes against that list. "
            "The coordinator's call on the picture-proof rule (`.agents/skills/scrapkeep-verify/references/picture-proof.md`): a comment-only change, shown clean by `node scripts/token-diff.mjs`, keeps a watched tool's qualification, so you need not rerun the offscreen captures; say so in the pull request text. "
            "Show the code is unchanged with `node scripts/token-diff.mjs --base " + BASE + "` on your clean tree after each commit (after a merge, give the merged tip): it reports only the first changed token per file, ignores `.json` and exits 1 when anything differs, so a pass is exit 1 with one line for `scripts/gate/display-run.mjs` showing a hash string and no line for any tools file. Eight quirk lines survive at the end (the scope's nine, less `offscreen_window.gd`'s line 3). The focused tests are the scope page's list and the ten the check adds. If the climb planner unit lands `tools/bot_climb.gd` with comments before your last merge, report its line in the final dry run; do not strip it. "
            "Give the real dry-run figures at the base, after part 1 and at the end (the scope expects 282 in 17 files, then about 272 in 11, then 10 in 1, only `target_bed4.gdshaderinc`), with the file count at your merged tip.\n\n"
            "Leave `tools/bot_driver.gd` and `tools/bot_climb.gd` alone (another unit changes them; the driver holds no comment). Nothing a player sees or hears may change, and no code token may change. One commit for each part."
        ),
        done="`node scripts/strip-comments.mjs --dry-run sketches/core-loop/tools` at your head prints no `refused` line and would delete spans only in `target_bed4.gdshaderinc`; `node scripts/token-diff.mjs` shows no code token change in a tools file; the four `watchedTools` strings and the 21 park hash lines equal the hashes of the files they pin; `node --test scripts/gate/display-run.test.mjs scripts/sketch-lint.test.mjs scripts/strip-comments.test.mjs scripts/gate/model-receipts.test.mjs` passes; the park freshness tests and every test in the scope page's focused list pass; and `npm run sketch:lint` passes with no list grown.",
        flight=FLIGHT.format(own="You own the tools comment slice named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " Also run `npm run format:check` and `node --test scripts/gate/display-run.test.mjs scripts/strip-comments.test.mjs scripts/gate/model-receipts.test.mjs`.",
    ),
}
