"""Units of round 57, read by make-round.py. Each unit was scoped at `80ed26881` by a read-only scout and checked by a second read-only agent with the reusable `scope-round.js`; both are on one scope page per unit (`scope-r57-<unit>.md`). C22 deletes the dead `cancel_attack` probes and gives the enemy a public way to drop its attack; C23 makes the kits' static `_parts()` public; G45 widens the model-receipts name check to public names; G46 closes three guard misses and pins the boss card's numbers; T27 gives every top-level test one printed check shape; D12 swaps the `.md` line pointers in code and data for section names and adds a lint rule; T28 strips the comments from the top-level tests whose names start with "a"."""
import pathlib
import runpy

_R54 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r54.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R54["COMMON"]
POOL = _R54["POOL"]
EXTRA = _R54["EXTRA"]
KNOWN_REDS = _R54["KNOWN_REDS"]
COMMENT_RULE = _R54["COMMENT_RULE"]
ZSH = _R54["ZSH"]
SLOTS = _R54["SLOTS"]
SCOPES_AT = "ff4ece674c4f20b70d1f61370fa99454b2396ffc"
SCOPED_AT = "80ed26881"


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r57-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`, which is your base; if you merge a newer tip, find a line by its text, not its number. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = (
    "This round's units are in flight together, and each owns its files until it lands: "
    "C22 (`src/combat/consumable_runtime.gd`, `flail.gd`, `enemy.gd`, `counter.gd`, `chaser.gd`, `combat.gd`, `swarm_remnant.gd`, `tools/power_read.gd`, `tools/attack_sheet_core.gd`, `tools/matchup_lab.md`, `tests/unit/warden_reach_ins_case.gd`, `tests/flail_swing_test.gd` and the tests that call `_knocked_speed` or Combat's `_on_player_hit`); "
    "C23 (the 35 kit scripts that define `static func _parts()`, `src/combat/crew_fitter.gd`, `roster_dig.gd`, `src/presentation/bake_warm.gd`, the 16 `assets/registry.d` rows, `assets/registry.json` and the 11 tests that call `_parts()`); "
    "G45 (`scripts/gate/model-receipts.mjs`, `scripts/gate/model-receipts.test.mjs`, `.agents/skills/scrapkeep-verify-formal/SKILL.md`); "
    "G46 (`tests/unit/bmb_seams_case.gd`, `tests/boss_owners_test.gd`); "
    "T27 (the 81 top-level tests its scope lists and `verify.py`); "
    "D12 (`src/presentation/clips/kest.json`, `rivet.json`, `tally.json`, `src/combat/telegraph_record.gd`, `tools/budget_audit.mjs`, the eight tool `.py` files its scope names, `scripts/sketch-lint.mjs`, `scripts/sketch-lint.test.mjs`, and the message strings of `tests/pack_stagger_test.gd`, `tests/pack_telegraph_record_test.gd` and `tests/threat_grammar_test.gd`); "
    "and T28 (the top-level tests whose names start with `a`). "
    "Some files are shared, each unit changing different lines, and git merges them; this sharing is allowed: "
    "`tests/unit/combat_helper_owners_case.gd` (G46 changes `CONTACT_LITERAL`, `CONTACT_GET` and `SPECIAL_EMIT` and their checks; C22 and C23 change only `PRIVATE_PROBES_LEFT`); "
    "`tests/unit/world_reach_ins_case.gd` (C22 and C23 each change only their entries of the count map); "
    "the definers `dispatcher.gd`, `foreman.gd`, `prop_crew.gd`, `ballast_heavy.gd`, `chaser.gd` and `swarm_remnant.gd` (C22 renames `_knocked_speed` and `_on_player_hit` lines; C23 renames `_parts` lines); "
    "a few test files where C22, C23 or D12 change one line and T27 changes a print line; "
    "`tests/pack_stagger_test.gd` (C22 changes its `_knocked_speed` lines, D12 its message string); "
    "and three tests T27 and T28 both change (`asset_registry_test.gd`, `audio_board_test.gd`, `audio_music_layers_test.gd`: T27 changes print lines, T28 deletes comment lines). "
    "The order the Gate lands them in: G46, then C22, then C23; T27, then T28; T28 before D12. C23 owns `roster_dig.gd`'s `has_method(\"_parts\")` probe and `bake_warm.gd`'s `call(\"_parts\")`; C22 leaves both. D12 leaves every `tests/a*.gd` file. "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes or renames entries as your brief says; never edit that file by hand. "
    "If another unit lands before you finish, merge the landed tip of `origin/entropy/gate` into your branch, resolve any conflict in a shared file by keeping both units' changes (a list that both units shrink keeps only what neither removed), and rerun your checks before your report."
)

UNITS = {
    "C22": dict(
        branch="entropy/c22-drop-attack-and-dead-probes",
        findings="The rows `LEAD-348` and `LEAD-307` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C22") + "\n\n"
            "**Why.** `src/combat/consumable_runtime.gd` probes `cancel_attack` four times, and nothing in the tree or its history ever defined it, so those probes and one whole branch never run. The flail's grab reaches into enemies' private `_end_attack` and `_clear_telegraph` by name, Combat's `_knocked_speed` and `_on_player_hit` are private names other files call, and the reach guards pin those reaches. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per part, in the scope's order. "
            "(1) LEAD-348: the Gate approves deleting the four `has_method(\"cancel_attack\")` pairs and the whole `elif kind == \"netcaster\":` branch whose condition ends in that probe; behaviour is unchanged because nothing ever defined the method (`git log -S 'func cancel_attack'` over the whole repository prints nothing), and the pull request says so. "
            "(2) The flail grab: pin first, in `tests/flail_swing_test.gd` with a real Game and `spawn_enemy`, driving each case through `_combat.flail._take(enemy)` so the pin is unchanged across the refactor, with the check's cases (Counter in WARN and in LIVE staggers; Counter in ROAM only loses its telegraph; Chaser in WINDUP, LUNGE and CALL goes back to CHASE with its rest set and its budget released; Chaser in CHASE and RECOVER keeps its state; a phase-1 miniboss or rogue only loses its telegraph; a bare Node3D is left alone). See them pass on the old code, then give `EnemyBase` a public `drop_attack()`, with the Counter and Chaser overrides the check gives, and make the flail call it; delete flail's `_cancel_attack` and its two string probes. `EnemyBase` is not a global class name (each file preloads `enemy.gd` under that alias), so the flail calls `drop_attack()` behind a `has_method(\"drop_attack\")` check or preloads the alias itself. Read every pinned value right after `_take`, before any frame passes: `_take` releases the attack budget itself and the next frame's `_let_go` raises `_rest` on every chaser, so a later read cannot tell the old code from the new; the budget check is therefore not a pin of `drop_attack`, and the pull request says so. "
            "(3) Rename `_knocked_speed` to `knocked_speed` with every caller in one commit, keeping the `has_method` duck typing that the `_pin_step` check pins. The Gate approves re-pinning `BASE_LOGIC_SHA` in `tests/enemy_swarm_remnant_asset_test.gd` from `b266145686845d5d9e2f2c7e0e5b99b3be24615371a6b48c6c6c5cfcc27ec3d9` to `15f97acedacfe8993933040da1a1abc7db4d88bab20d8b7a5f4851c5737e8449`, as an exception to hard limit 1, because the hashed text holds exactly one `_knocked_speed`; recompute it yourself and give both hashes and the method in the pull request. No other hash constant may change; any other pin that goes red is your bug. "
            "(4) Rename Combat's `_on_player_hit` to `hurt_player` with every caller, and make `prop_crew.gd` bind it directly. The other `_on_player_hit` handlers (audio, juice and the rest) are not Combat's and stay. Change the text pointers in `tools/attack_sheet_core.gd` and `tools/matchup_lab.md`. Leave the comment in `tests/kite_dive_stack_test.gd` that names the old handler exactly as it is; a later comment slice removes it. Leave the planted fixture string `Callable(fleet.combat, \"_on_player_hit\")` in `world_reach_ins_case.gd`; it is a pattern control. "
            "Guards end exactly as the check says: in `world_reach_ins_case.gd` the `combat.gd` and `prop_crew.gd` keys go and `flail.gd` drops to 1; `PRIVATE_PROBES_LEFT` keeps `rivet_kit.gd:_on_slammed` and `roster_dig.gd:_parts`; `warden_reach_ins_case.gd`'s left list keeps only `tarn_claw.gd`'s `_knock`. Leave the four `_rest` reaches, `rivet_kit.gd`'s `_on_slammed`, `_clear_telegraph`'s own name and everything C23 owns, and leave `tests/unit/bmb_seams_case.gd`. Never edit a page listed in `scripts/ci/dated-records.json`. " + COMMENT_RULE
        ),
        done="`git grep -w cancel_attack -- sketches/core-loop` and `git grep -w _knocked_speed -- sketches/core-loop` print nothing; `flail.gd` holds no `_cancel_attack`, `_end_attack` or `_clear_telegraph`; `EnemyBase`, `Counter` and `Chaser` define `drop_attack()` and the new flail checks pass before and after the refactor; Combat's handler is `hurt_player`; the swarm-remnant pin is the new hash and no other hash changed; the guards read as the check says; no check was loosened; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the C22 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names every test in the scope's focused list that the plain call did not pick, `flail_swing_test`, `enemy_swarm_remnant_asset_test`, `enemy_drill_crew_asset_test` and `enemy_miniboss_asset_test` among them. Also run `npm run check:project`, because `tools/matchup_lab.md` changes.",
    ),
    "C23": dict(
        branch="entropy/c23-public-kit-parts",
        findings="The row `LEAD-270` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C23") + "\n\n"
            "**Why.** 35 kit scripts define a private `static func _parts()` that other files call, including `bake_warm.gd` by string and `roster_dig.gd` through a `has_method` probe, and 16 registry rows name the private loader. A public name says it is the entry. Nothing a player sees or hears changes: every mesh comes from the same body.\n\n"
            "**The part.** One commit, built by a codemod you write under `artifacts/local/`, do not commit, and paste into the pull request (a short `node` script over an explicit file list: the 35 definers, `crew_fitter.gd`, `roster_dig.gd`, `bake_warm.gd`, the 11 caller tests and the 16 `registry.d` rows; never a repo-wide replace, which would rename the unrelated `_parts` members the check lists). In the same commit: `roster_dig.gd` calls `script_res.parts()` with no `has_method` probe and keeps its `ResourceLoader.exists` guard; `bake_warm.gd` calls `item.parts()`; `enemy_ramp_flipper_asset_test.gd`'s source-text string becomes `static func parts(`; `assets/registry.json` is regenerated with `python3 sketches/core-loop/tools/fold_registry.py`, then `--check`, never edited by hand; `roster_dig.gd:_parts` leaves `PRIVATE_PROBES_LEFT` and the `roster_dig.gd` and `bake_warm.gd` entries leave `world_reach_ins_case.gd`'s count map. If a list or map is then empty, check it with the same exact equality against `[]` or `{}` and delete the empty `PRIVATE_PROBES_LEFT` constant; never drop the check. "
            "No source-hash constant may change: the check names the asset tests whose pins must pass unchanged, and a pin that goes red is a codemod bug. Prove it: the codemod rerun prints `files changed 0`, the check's three `git grep`s print nothing, the `\\b_parts\\b` count lists only the unrelated files, and every line the codemod changed still contains `parts` (the exceptions are the `roster_dig.gd` `if` line, the `PRIVATE_PROBES_LEFT` line and the two deleted count-map entries). Delete the two-line comment in `tests/enemy_swatter_asset_test.gd` that names `_parts` and keep the codemod off it, so the rerun stays at zero; this is a whole-comment deletion. The words no hash constant changed mean no change made by your own commits; C22's re-pin of the swarm-remnant hash arrives through the merge. Run `node scripts/registry-refs.mjs` and `node --test scripts/registry-refs.test.mjs`. Never edit a page listed in `scripts/ci/dated-records.json`. C22 lands before you: when it does, merge the tip, rerun the codemod and keep both units' guard changes. " + COMMENT_RULE
        ),
        done="No `static func _parts()` is left in `src`; all 35 kits expose `static func parts()` with unchanged bodies; `bake_warm.gd`, `roster_dig.gd` (with no probe), `crew_fitter.gd`, `rescue_site.gd` and every test call `parts()`; the 16 rows and the folded registry name `:parts`; the guards lose the two reaches and the probe, still checked by exact equality; no hash constant changed; the codemod rerun prints `files changed 0`; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the C23 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " 38 src scripts change, so the plain call picks widely; the extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names every test in the scope's focused list that the plain call did not pick, `dig_combat_test`, `bake_warm_test` and `mesh_census_test` among them. Also run `python3 sketches/core-loop/tools/fold_registry.py --check` and `node --test scripts/registry-refs.test.mjs`.",
    ),
    "G45": dict(
        branch="entropy/g45-receipts-public-names",
        findings="The rows `LEAD-351` and `LEAD-184` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G45") + "\n\n"
            "**Why.** `citedNames` in `scripts/gate/model-receipts.mjs` checks only underscore-led names, so a coverage page that cites a public function (such as `screen_key`) keeps passing after the function is renamed or deleted.\n\n"
            "**The parts, as the check settles them.** One commit, and this wins over the general rule of one commit per part. Skip the rules page's Godot import stamp in Set up: this unit runs no Godot. Change only `citedNames` (keep its signature; `SRC` is already a module constant) to the scope's tested body; reword the two test strings the scope names (the `/cite no/` assert must still match); add the scope's three asserts after the line that defines `home`, and show them fail on the base script (28 pass, 1 fail) before they pass on yours; change rule 3 of `.agents/skills/scrapkeep-verify-formal/SKILL.md` to describe the wider check and warn that a backticked lower-case word after a backticked covered path, above `## Sync history`, must now exist in a covered file. Let the formatter wrap long lines (`npx oxfmt -c scripts/ci/oxfmt.json <file>`), never by hand. Prove it with the scope's scratch plant (rename `screen_key` in `game.gd` and `screens.gd`, expect a failure naming `run-always-ends screen_key`), and revert it. In the report, say that LEAD-351 and LEAD-184's public-name point are closed, that LEAD-184's other points stay open, and that about 30 added names match only as strings or uses (presence anywhere is the check's limit). Leave `pool.tsv` to the Gate. " + COMMENT_RULE
        ),
        done="`citedNames` returns the underscore names plus the backticked snake_case names that follow a backticked `sketches/core-loop/src` path on the same line, above `## Sync history`; the new asserts fail on the base and pass on the head; `node --test scripts/gate/model-receipts.test.mjs` passes on the tree with no page newly failing; the scratch plant fails as expected and is reverted; SKILL.md rule 3 says what the check does; only the three files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the G45 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/gate/model-receipts.test.mjs`. Godot and `sketch:fast` are waived: no file the game loads changes. Give each long Node run a time limit; on 4 December 2026 one `npm test` hung for two hours on a test that passed alone in two seconds.",
    ),
    "G46": dict(
        branch="entropy/g46-guard-misses-and-card-pins",
        findings="The rows `LEAD-347`, `LEAD-349` and `LEAD-352` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G46") + "\n\n"
            "**Why.** Three guards miss forms they are meant to refuse: the contact-kind literal and name-read scans and the special-tell emit scan in `tests/unit/combat_helper_owners_case.gd` (LEAD-347), and the explicit setter scan in `tests/unit/bmb_seams_case.gd`, which also misses aliases of `Synergies` (LEAD-349). `tests/boss_owners_test.gd` checks the boss card against its own constants, so a changed layer or fade passes (LEAD-352).\n\n"
            "**The parts, as the check settles them.** One commit per lead, test files only, no `src`, `tools` or `scripts` change: the scope's parts for LEAD-347a, 347b, 347c, 349 and 352, with every correction in the check. Write every plant as a double-quoted GDScript string with escaped quotes and the token split by concatenation, so no scan catches its own plants; rewrite the three existing name-read plants on the `ctx.spawner.` plus `CONTACT_KINDS` line the same way, or the new name pattern catches them and the tree check fails. Show red before for each lead with a plant the old pattern misses (for LEAD-347b not `get('CONTACT_KINDS')`, which the old pattern already catches) and the card mutations (`CARD_LAYER` 41, `CARD_FADE_S` 0.5) by hand, each reverted and not committed. The `bmb_seams_case` tree label says the scan reads any receiver of `.seams` and `.opened_items`. Leave the per-line loop in `_check_closed_reach_ins` (the scope's reason), `PRIVATE_PROBES_LEFT`, `CLOSED_REACH`, `CLOSED_PLANT`, the `allowed` `._rest` list and LEAD-71's checks. The pull request lists what the contact-literal chain arm still misses (two-of-three chains, `match` arms, mixed `in [..] or ==` forms, continued lines). Confirm the check's expected tree results in your first run with a direct probe. " + COMMENT_RULE
        ),
        done="The widened patterns catch every new plant, and each plant fails on the old pattern; the tree checks hold at the check's values (one literal in each of four files, no name reads, the two listed emits, no setter writes, no `Synergies` aliases); the boss card test pins layer 40 and the 0.45 s fade as numbers and fails on either mutation; no check was loosened; no comment added; only the three test files changed; every check passes.",
        flight=FLIGHT.format(own="You own the G46 files named above, and in `combat_helper_owners_case.gd` only the lines this brief names."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + " `unit_suite_test` runs both case files in every plain call; add an extra call with `--base` (the base, or the tip you merged), `--base-check` and `--test boss_owners_test` only if the plain call did not pick it.",
    ),
    "T27": dict(
        branch="entropy/t27-one-check-print-shape",
        findings="The row `LEAD-260` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T27") + "\n\n"
            "**Why.** 81 top-level tests print a check as `FAIL label`, `PASS label` or only on failure, not in the `[label] detail -> PASS|FAIL` shape the label and failure parsers read, so a red names an unlabelled line instead of its check.\n\n"
            "**The parts, as the check settles them.** Two commits, Part 2 first, as the check says. "
            "(Part 2, first commit) The one-line print fix in the 56 tests the scope lists, with the edit to `verify.py`'s two expected substrings; this alone closes LEAD-260. "
            "(Part 1, second commit) Move the 25 label-first tests onto `tests/support/t.gd` (`var _t`, because two files already have a local `t`), deleting each local helper, its counter and its hand-written verdict, keeping every cleanup before `quit` (the check names the seven files whose frees must stay), and turning each report-count guard into one `_t.eq` check that keeps its constant and any comment on that constant. Prove the rename: in the 25 files, the scope's regex `(?<![\\w.])(_check|_report|check)\\(` finds 378 matches at the base and 0 after Part 1, and `git grep -c -P '\\b_t\\.check\\('` over them totals exactly 353. Leave `dress_gpw_test.gd`'s early `quit(0)` record mode as it is; say in the pull request that `build_charge_layers` now prints a FAIL verdict too. If the session runs short, hand in Part 2 alone and report Part 1 as not done. "
            "Every label must survive: `sketch:fast`'s removed-check report must list no dropped label. Prove the parsers now name the checks with the scope's scratch proof (one negated check each in `relay_charge`, `enemy_chaser_asset` and `run_store`, fed to `failedChecks`), not committed. Leave the leave-list rows (MAPCHECK, PLANTED, HANDOVER, nav rows, the `arena_mind_dress` verdict, `tree_bot_test`). Leave `pool.tsv` to the Gate. " + COMMENT_RULE
        ),
        done="A `git grep` over the top-level tests finds no check line in the old shapes except the leave list; the 25 moved tests hold no local helper or failure counter and end on `quit(_t.verdict())` after their cleanup, or on `var code := _t.verdict()`, the cleanup, then `quit(code)`; every count guard is a `_t.eq` check; `verify.py` expects the bracket form; the scratch proof shows `failedChecks` naming each label; no label dropped; no check weakened; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the T27 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + " The plain call picks every changed test (about 430 s of test time). Also run `node --test scripts/known-failing.test.mjs scripts/gate/gate.test.mjs`.",
    ),
    "D12": dict(
        branch="entropy/d12-md-line-pointers-in-code",
        findings="The row `LEAD-350` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("D12") + "\n\n"
            "**Why.** 84 lines in `src` and `tools` point at a `.md` page by line number, and many already point at the wrong line, because the pages moved. A section name survives a move; a line number does not.\n\n"
            "**The parts, as the check settles them.** One commit per part, the scope's parts 1 to 6 with the check's corrections: the clip tables' `source` values name the section (only `\"source\":` lines change, and the pose rows' `source` objects stay); `HOLD_REASON` names the BIBLE section with no unescaped double quotes; the `budget_audit.mjs` reference sources name the table; the tool docstrings and the one cite string name their sections, with `anchor_gap.py` naming the section of the deleted page at the commit before its deletion; the three test failure messages name their sections, and no check, label or value changes. Lint rule L25 (no `.md` line pointer in `src` or `tools`, raw lines, comments included) has no baseline and is not in `BASELINE_RULES`, does not scan tests, and gets one test in `scripts/sketch-lint.test.mjs` on planted text only (a pointer it must flag, a section name it must pass), which fails on the base because `lintL25` does not exist; add no whole-tree `lintSketch` call and do not add L25 to an existing one, because `npm run sketch:lint` already shows the tree clean. Like L17, L25 is a per-text finder, so the empty-read rule is met by one planted case that its empty text gives no finding. Run `node --check sketches/core-loop/tools/budget_audit.mjs`, which no format or lint check reads. Leave `tests/a*.gd`, test comments, `PILOT-CLIPS.md` and every other page; report the stale `PILOT-RIG.md` pointers in `PILOT-CLIPS.md` as one new lead. Run `python3 -m py_compile` on each changed `.py` file. " + COMMENT_RULE
        ),
        done="`git grep -n -P '\\.md(?::|#L)\\d' -- sketches/core-loop/src sketches/core-loop/tools` prints nothing; each new pointer names the section that held the cited line when the pointer was written; L25 is wired, has no baseline and its test fails on the base and passes on the head; only string values, one constant string, report text, docstrings and three test messages change; no check, label or value changed; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the D12 files named above, and in the three tests only their message strings."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `pilot_clips_kest_test`, `pilot_clips_rivet_test`, `pilot_clips_tally_test`, `kest_clacker_test`, `telegraph_timing_pack_test`, `pack_telegraph_record_test`, `pack_stagger_test` and `threat_grammar_test` if the plain call did not pick them. Also run `node --test scripts/sketch-lint.test.mjs scripts/budget-audit.test.mjs` and `node scripts/ci/format-changed.mjs --base origin/entropy/gate`.",
    ),
    "T28": dict(
        branch="entropy/t28-tests-a-comments",
        findings="The row `LEAD-170` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T28") + "\n\n"
            "**Why.** LEAD-170 strips the comments that explain code from the tree in slices; this slice is the 93 top-level tests whose names start with `a`, which hold about 1170 such lines.\n\n"
            "**The parts, as the check settles them.** "
            "(1) One commit before the codemod, the one allowed exception to the comment rule (both lines will show in the Gate's comment list, as expected): prefix `ambient_assets_test.gd`'s Godot winding note with `quirk: `, and make `arena_waking_dress_test.gd`'s headless-server note one sentence, `# quirk: The headless server returns identity for instance reads.`, by deleting its trailing ' Check the setter inputs'; its next line goes with the codemod. "
            "(2) One commit: run `node scripts/strip-comments.mjs` (the codemod T11 and T23 ran) on the 93 explicit paths, listed from `git ls-tree` at the base into a small script under `artifacts/local/`, never on the tests folder. Expect 1171 deleted across 90 files and 0 refused (it prints one total per path; sum them). "
            "(3) Prove no code changed, with the check's proofs: `token-diff` against the base prints identical from a clean checkout at your head; a second `--dry-run` reports 0 to delete on every path; `git diff -U0 <base>` shows exactly the six added non-blank lines the check names; `--comment-readers` still reports 18 of 1617 with every `a` test `same`. "
            "(4) The pull request records the check's four notes (the Light3D note's owner, the ffmpeg recipe for the `ace_stub` tone verbatim, where the band history lives, and that `asset_registry_test.gd`'s `SCRAPKEEP_AB_MEASURE` note is still in `DESIGN-NOTES.md`). Lands after T27: on a conflict in a file T27 also changed, take T27's lines and rerun the codemod. " + COMMENT_RULE
        ),
        done="The 93 slice files hold no comment except the 12 machine headers (one in the unchanged `attack_budget_test.gd`) and the 2 `# quirk:` lines; the dry run reports 0 to delete and 0 refused; `token-diff` reports identical; `--comment-readers` reports 18 of 1617 with every `a` test `same`; only the six named lines are added; no check, label or value changed; every check passes.",
        flight=FLIGHT.format(own="You own the T28 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call is `npm run sketch:fast -- --base origin/entropy/gate --base-check --test unit_suite_test --test every_script_compiles_test --test test_tool_owners_test`, because these whole-tree scanners read the tests' raw text and a tests-only change does not pick them. Do not run the four bot-marked tests alone.",
    ),
}
