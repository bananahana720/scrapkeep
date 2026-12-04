"""Units of round 53, read by make-round.py. Each unit was scoped at `d769d034f` by a read-only scout and checked by a second read-only agent; both are on one scope page per unit (`scope-r53-<unit>.md`). D9 brings five stale stage-page lines back in line with the code and makes the citation guard check every name after a file and match a file by its path; V10 tightens the string-reach pattern and gives ParkSites one public keepouts field; G40 drops a lint pragma the comment judge no longer keeps and names the file when the judge refuses one; T21 makes the gitAsync kill test wait on its stand-in instead of a fixed time and pins display-run's water stills entry; C17 moves the challenge stakes from run meta into the run's stash, so a new run clears them, and tests the core and hull spends directly."""
import pathlib
import runpy

_R45 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r45.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
_R48 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r48.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R45["COMMON"]
POOL = _R45["POOL"]
EXTRA = _R45["EXTRA"]
KNOWN_REDS = _R48["KNOWN_REDS"]
COMMENT_RULE = _R48["COMMENT_RULE"]
SCOPES_AT = "eb5f829b9caff1a01f3ec93f0234ec3b66a16067"
SCOPED_AT = "d769d034f"
ZSH = " In zsh, write `${T}:path` with braces in every `git show` and `git grep`; `$T:s...` is read as a zsh modifier and silently shows the wrong file."


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r53-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`; your base also holds unit T19, so `git diff --stat {SCOPED_AT} " + BASE + "` shows what moved since. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = (
    "Other units are in flight, and each owns its files until it lands: "
    "unit C15 (`src/boss/mind_attacks.gd` and its move to `src/combat`, `src/combat/boss_attacks.gd`, `src/combat/combat.gd`, `src/combat/cannon_kit.gd`, `relic_swaps.gd`, `ultimate.gd`, `src/boss/boss.gd`, `boss_rules.gd`, `mind.gd`, `waking.gd`, `src/presentation/harmony.gd`, `quiet_gun.gd`, `tools/attack_sheet_core.gd`, `CONTRACTS.md`, `ARCHITECTURE.md`, `src/combat/README.md` and the tests that name the deck's path, among them `tests/threat_sites_test.gd`, `tests/highdraft_combat_test.gd` and `tests/kit_cue_level_test.gd`); "
    "unit B12, in review (`tools/bot_driver.gd`, the new `tools/bot_tree_picks.gd`, `tools/bot_run.gd`, `tools/self_play.gd`, `tools/alpha_capture.gd`, `tests/trees/tree_bot_run.gd`, `tests/tree_bot_test.gd`, `tests/late_offer_test.gd`, `tests/bot_cadence_band_test.gd`, `scripts/challenge/gates-lib.test.mjs`); "
    "unit W12 (`src/combat/warden.gd`, the `_anchor_fight` lines of `tools/bot_driver.gd`, `tools/perf_bench.gd`, `tools/stress_capture.gd`, `tools/warden_states_capture.gd`, `tests/unit/bmb_seams_case.gd`, `tests/player_fx_test.gd` and the Warden tests, among them every `telegraph_timing_*` test); "
    "unit K6 (`src/core/secrets.gd`, `src/build/fabricators.gd`, `src/build/shop.gd`, `src/ui/shop_counter.gd`, `tests/w50_ui_stage_d_test.gd`, `tests/w50_systems_opt_regression_test.gd`, `tests/first_win_secrets_test.gd`, `tests/spillway_finds_test.gd`, `tests/w50_pockets_w2w3_test.gd`); "
    "unit B13 (`src/combat/dispatcher.gd`, `tests/unit/mesh_primitive_owners_case.gd`); "
    "unit G39 (`scripts/sketch-lint.mjs`, `scripts/sketch-lint.test.mjs`, `tests/unit/world_constants_case.gd`, `tests/unit/basis_from_direction_case.gd`); "
    "unit T20 (`tests/ambient_view_test.gd`, the five `tests/enemy_*_asset_test.gd` files of its slice, `tests/fub_enemy_materials_test.gd`, `tests/line_view_test.gd`, `tests/set_piece_lines_test.gd`, `tests/ultimate_knobs_test.gd`, `tests/work_machines_test.gd`, `tests/world_fx_dressing_test.gd`, `tests/attack_budget_test.gd`, `tests/unit/combat_helper_owners_case.gd`); "
    "and this round's units D9 (`design-v3/park/stages/1-park_dam.md`, `2-park_flume.md`, `3-park_pit.md`, `5-park_islands.md`, `6-park_crown.md`, `tests/unit/code_citations_case.gd`), "
    "V10 (`tests/unit/world_reach_ins_case.gd`, `src/presentation/park_sites.gd`, `src/presentation/park_props.gd`, `tests/park_props_test.gd`), "
    "G40 (`scripts/token-diff.mjs`, `scripts/token-diff.test.mjs`, `scripts/strip-comments.test.mjs`, `scripts/lib/godot-test-runner.mjs`, the `batchable` calls in `scripts/sketch-fast.mjs` and `scripts/sketch-smoke.mjs`, `scripts/sketch-fast.test.mjs`, one row of `CONTRIBUTING.md`), "
    "T21 (`scripts/lib/git.test.mjs`, `scripts/gate/display-run.test.mjs`) "
    "and C17 (three lines of `src/world/stake_devices.gd`, `tests/unit/run_state_writers_case.gd`, `tests/w50_isaac_economy_test.gd`, `tests/invariant_guards_test.gd`). "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "D9": dict(
        branch="entropy/d9-stage-facts-and-citation-lists",
        findings="The rows `LEAD-310` and `LEAD-311` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("D9") + "\n\n"
            "**Why.** Five stage-page lines state facts the code has since changed (a lore quote that left the game, the old stage 3 Warden, a plan written before KF0, a stage 1 plating figure); and the citation guard checks only the first name after a file, and accepts a cited file name that more than one source shares. Nothing a player sees or hears changes.\n\n"
            "**Edit in place.** No line may be added to or removed from a stage page: other pages cite them by line. Every page edit is a one-for-one line swap; check with `git diff --numstat` that each page's added and deleted counts are equal. Add no ``` fence and no blank line (park tests split the pages on fences). Leave headings and table rows' shape alone.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-310, the pages follow the code. Gate rulings: the crown line quotes no lore line (the quote is what went stale) and keeps its `ROWS` citation; the pit At-a-glance row and the islands row at the scope's `today choir` line point at the stage row of `DEFS` without naming today's family; the pit band-timings line keeps its dated measurement, gains the KF0 measurement and drops the scout's own arithmetic sentence; the flume plan lines change to the past tense with today's name and map in brackets; the dam's stage 1 plating becomes 105. Flume's knock-on line was fixed by unit D8 and stays. In every line you rewrite, replace each `PARK.md:NNN` pointer with the line that holds the fact at your base, never a stale number: on flume's plan line `PARK.md:438, 544` become `PARK.md:496, 602`, on its re-measure line `PARK.md:444` becomes `PARK.md:502`, on the islands row `PARK.md:441` becomes `PARK.md:499`, and on the dam plating line `PARK.md:524, 528, 573` become `PARK.md:428, 586, 631` (the stage 1 row, the KD7 switch and the new map ids); check each against your base before you write it. Do not edit `design-v3/wardens/swarm.md`; report its stale lines as a lead. "
            "(2) LEAD-311, in `tests/unit/code_citations_case.gd`: `SHAPES[2]` reads every name of its list, with the `(?! in `)` lookahead the scope gives; the tail plant gives 1 citation and no missing name on the old rule and 3 citations with exactly the one planted missing name on the new. "
            "(3) LEAD-311: `_missing` matches a cited file by its path and reports a base name that more than one source holds; the twin plant gives `[]` on the old rule and the one ambiguous entry on the new. In the same commit change the flume's `ENTRIES` in `codex_entries.gd` citation, in place, to name `src/combat/codex_entries.gd`. "
            "Show each control failing on the old rule (an uncommitted revert) in the pull request. Expected figures from Godot: 246 citations after part 1 (the islands row loses its `choir` citation on purpose) and 250 citations, 0 missing, after parts 2 and 3. `MIN_CITATIONS` stays 230. Report as new leads the stage pages' other `PARK.md:NNN` pointers (about 50, unguarded) and `design-v3/wardens/swarm.md`'s stale lines. " + COMMENT_RULE
        ),
        done="Every changed page keeps its line count and the place of every line; the five LEAD-310 facts follow the code and no rewritten line keeps a stale `PARK.md:NNN` pointer; the guard reads every name after a file and refuses an ambiguous base name, finds 250 citations and 0 missing, and each new control fails on the old rule; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the D9 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + " The plain call picks `unit_suite_test` and the park page tests (`park_schema_test`, `park_weather_test`, the `park_park_*` tests); give it `--base-check` too. Also run `npm run check:docs`, `npm run check:project` and `node scripts/ci/format-changed.mjs --base origin/entropy/gate`.",
    ),
    "V10": dict(
        branch="entropy/v10-reach-pattern-and-park-keepouts",
        findings="The rows `LEAD-308` and `LEAD-190` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("V10") + "\n\n"
            "**Why.** The string-reach pattern flags two spellings that are not reaches and has no planted line for its `NodePath(` form; and `park_props.gd` and its test reach `ParkSites._keepouts`, a private field, by name. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-308, `tests/unit/world_reach_ins_case.gd` only: in `STRING_REACH`, the Callable branch takes its whitespace inside the lookahead (`Callable\\\\((?!\\\\s*self\\\\s*,)\\\\s*[^,()]+`), and the `in` branch excludes a bare `self` with `(?!self(?![\\\\w.]))`, not `(?!self\\\\b)`, so `\"_y\" in self.combat` is still caught. Plant: `Callable( self, \"_h\")` and `\"_x\" in self` must not match; the two `NodePath(` forms and `\"_y\" in self.combat` must match. Give the expected list in source order. Record the three planted failures the check names. Before committing, recount the per-file dictionary at your base (units C15 and B13 may land first) and keep every count. "
            "(2) LEAD-190: `ParkSites._keepouts` becomes the public `keepouts`; every caller in `park_props.gd` and `tests/park_props_test.gd` moves in the same commit; the `no sites._cells reach-ins in src/` row is replaced by the wider `sites\\\\._[a-z]` reach over `src`, labelled `no sites._ reach-ins in src/`; the planted lines for part 1 and for the new reach go into two new control checks, and the existing STRING_REACH control stays as it is. Say in the pull request that the new reach is name-based and wider than ParkSites (it would also match a `map.sites` object). Leave `HighdraftScenery._keepouts` and its test reach alone. Do not edit `visuals-meshes.md` (frozen). " + COMMENT_RULE
        ),
        done="`Callable( self, ...)` and a bare `\"_x\" in self` no longer match and `\"_y\" in self.combat` and both `NodePath(` forms do; every per-file count holds; `git grep -n -P '\\._keepouts\\b' -- sketches/core-loop/src sketches/core-loop/tests sketches/core-loop/tools` prints only `tests/highdraft_scenery_test.gd`'s one line; the new reach and both new controls each have a failing plant; no check label or expected value changed except the one renamed row label and the two new control checks; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the V10 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The park data rule pulls in slow park tests; that is expected. The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `unit_suite_test` and `park_props_test` if the plain call did not pick them.",
    ),
    "G40": dict(
        branch="entropy/g40-pragma-and-judge-refusal",
        findings="The rows `LEAD-199` and `LEAD-200` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G40") + "\n\n"
            "**Why.** `lexJsLike` in `scripts/token-diff.mjs` keeps `// lint:` as a pragma the comment judge no longer keeps, so the strip codemod refuses a file holding one; and `batchable()` refuses a file it cannot judge without naming it, so one unreadable test stops the fast lane with no pointer. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) Drop the `// lint:` branch from `lexJsLike` (the body slice, the match and the PRAGMA push); keep the shebang code, `prevCodeToken`'s PRAGMA skip and `normalizePragma` exactly. Flip the two tests that pin the old pragma, give the strip-comments refusal case an input that still refuses (the scope's trailing `# smoke:` input; say in the pull request why that is not a weaker test), and drop `// lint:` from the `check:token-diff` row of `CONTRIBUTING.md`. "
            "(2) `batchable(source, test)` passes the path to `codeOf`; pass it at the three callers the check names and change the one test that pins the message to expect the file name. "
            "**Hard limit 1, narrowed.** This unit changes tool behaviour on purpose: the strip codemod now deletes a `// lint:` comment, and `batchable`'s refusal names the file. Hard limit 1's rule against editing an expected value is waived for exactly the three assertions the scope names (`token-diff.test.mjs`'s `changed` for the pragma, `strip-comments.test.mjs`'s pragma refusal case and `sketch-fast.test.mjs`'s refusal message) and the new cases the check lists; every other pinned value stays. LEAD-200 needs no code: the Gate records the scope's measurement (18 of 1617 tests) against LEAD-170. Report the `lexGd` trailing `# smoke:` drift as a new lead. Run the comment-lines test only in your worktree (it needs git). " + COMMENT_RULE
        ),
        done="`git grep -n -F -e '/^\\s*lint:(.*)$/' -e 'normalizePragma(\"lint\"' -- scripts/token-diff.mjs` prints nothing (it prints two lines on the base); removing a `// lint:` comment counts as a comment change, not a code change; the refusal case still refuses; `batchable`'s refusal names the file; the shebang handling is unchanged; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the G40 files named above."),
        checks=NODE_CHECKS.format(node_exception=", except one plain call of `npm run sketch:fast -- --base " + BASE + "` after your last commit, because `scripts/sketch-fast.mjs` and `scripts/lib/godot-test-runner.mjs` change", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/token-diff.test.mjs scripts/strip-comments.test.mjs scripts/sketch-fast.test.mjs scripts/sketch-smoke.test.mjs scripts/lib/comment-lines.test.mjs`. Give each long Node run a time limit.",
    ),
    "T21": dict(
        branch="entropy/t21-kill-test-and-water-pin",
        findings="The rows `LEAD-309` and `LEAD-227` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T21") + "\n\n"
            "**Why.** The gitAsync kill test can see SIGTERM where it wants SIGKILL when the machine is loaded, because its 300 ms limit can fire before the stand-in shell has set its trap; and no test guards the `water_flow_stills.gd` entry of `watchedTools`, so a wrong re-pin passes every check. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-309, `scripts/lib/git.test.mjs` only: each stand-in writes a ready marker after its setup and before its exec, and only a run whose stand-in wrote the marker is asserted; keep the grace and early values the scope gives. In the pull request, explain case 1's bound change and that `error.signal` still proves the property, quote your load harness's counts before and after (parallel copies under `taskpolicy -c utility` with CPU and fork load, on a scratch copy; kill every load process at the end), and keep the three mutation checks, each failing the fixed test. "
            "(2) LEAD-227, `scripts/gate/display-run.test.mjs` only: point the existing Mac library test at the real `water-flow-stills.mjs` producer as the scope says, so a wrong water pin, a renamed water key or an edited `water_flow_stills.gd` each fails exactly one test. Do not touch the sampler line that reads `process.argv[1]` (a cli test pins it). "
            "Skip the rules page's Godot import step: this unit loads no game file. Claim that a mutation fails exactly one test only for the three display-run mutations named here. Change no other file. Report as a new lead that the water entry does not hash the three `src` files its tool preloads. " + COMMENT_RULE
        ),
        done="The kill test passes under the load harness where it failed before, and fails under each of the three mutations; each of the three display-run mutations fails exactly one test; only the two test files changed; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the T21 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/lib/git.test.mjs scripts/gate/display-run.test.mjs scripts/sketch-lint.test.mjs scripts/lib/cli.test.mjs` (the lint test imports the git test). Give each long Node run a time limit.",
    ),
    "C17": dict(
        branch="entropy/c17-stakes-in-stash-and-spend-pins",
        findings="The rows `LEAD-277` and `LEAD-218` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C17") + "\n\n"
            "**Why.** The challenge stakes live on `run.set_meta`, which `RunState.begin()` does not clear, so they could carry from one run to the next; and no test calls `RunState.spend_cores` or `pay_hull` directly. No player can meet the first today: the challenge stake device is never placed, its stake rolls are always 0 and its random stream is never drawn. So moving the stakes changes nothing a player sees, hears, pays or saves.\n\n"
            "**Gate ruling.** LEAD-277 was parked as waiting on Andrew because clearing the stakes at a new run was thought to change play. The scope shows it cannot: the device is never placed. The Gate lifts the park and records that as an assumption Andrew can overturn. Hard limit 1 still binds you: if you find any path by which a player meets the stakes, stop and report BLOCKED.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) The pin in `tests/w50_isaac_economy_test.gd` that a new `begin()` clears the stakes. Work order 3 (see the new test pass on the unchanged code) does not apply to this pin: it is new, changes no existing pin, and fails on the base by design because that is the defect. Show it failing with one `npm run sketch:fast -- --test w50_isaac_economy_test` call at the part 1 commit, before part 2, and quote the failing line in the pull request. "
            "(2) LEAD-277: `src/world/stake_devices.gd` keeps the stakes in `run.stash` under the same `CHALLENGE_META` key, changing only the three lines the scope names and mirroring `Companion`'s salvage state, and `tests/unit/run_state_writers_case.gd` gains its one `BAGS` row. "
            "(3) LEAD-218: `_core_and_hull_spends()` in `tests/invariant_guards_test.gd`: refusal when short or negative with nothing spent, exact amounts, and the hull clamp at its floor from above only. "
            "Keep `CHALLENGE_META`, both test-only resets, every `CHALLENGE_*` constant and every device branch. Do not edit `CONTRACTS.md` (unit C15's). In the report, list the unwired challenge stake device and what reads nothing, as the check names, for a later delete unit. " + COMMENT_RULE
        ),
        done="`git grep -n -P '(set|get|has|remove)_meta\\(CHALLENGE_META' -- sketches/core-loop` and `git grep -n -P 'run\\.(set|get|has|remove)_meta' -- sketches/core-loop/src/world` print nothing; the new pin fails on the base and passes after; the spend pins pass; no existing check label or expected value changed; no comment added; only the files named above changed (and the lint lists, if the rewrite tool only removes entries after a merge); every check passes.",
        flight=FLIGHT.format(own="You own the C17 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " Name in the report every test the plain call picks for `stake_devices.gd`. The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `w50_isaac_economy_test`, `invariant_guards_test`, `unit_suite_test` and `w50_systems_opt_regression_test`.",
    ),
}
