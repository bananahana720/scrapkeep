"""Units of round 58, read by make-round.py. Each unit was scoped at `0367db836` by a read-only scout and checked by a second read-only agent with the reusable `scope-round.js`; both are on one scope page per unit (`scope-r58-<unit>.md`). T29 and T30 strip the comments from the top-level tests starting with b and r; G47 types the source scanner's reporter; G48 tests that the lint runs its rules on a tree that offends and pins two receipts rules; D13 swaps stale line pointers in design pages for names; C24 gives the `ancient_enamel` no-glow rule a test; G49 adds lint rule L26 for one-line forwarding copies; G50 adds lint rule L27 for screen widgets built between `src/core` and `src/presentation`."""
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
SCOPES_AT = "61611629140f5ca318dabbfc8c5fb4fa13432546"
SCOPED_AT = "0367db836"


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r58-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`. Your base is newer: unit C22 (`6434abbdd`) since landed and changed 38 files (`src/combat/consumable_runtime.gd`, `flail.gd`, `enemy.gd`, `counter.gd`, `chaser.gd`, `combat.gd`, `prop_crew.gd`, the private-reach guards in `tests/unit`, `tests/flail_swing_test.gd`, `tools/power_read.gd` and the tests that called `_knocked_speed` or Combat's `_on_player_hit`), so C22 is no longer in flight and its files are free; find a line by its text, not its number. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = (
    "This round's units are in flight together, and each owns its files until it lands: "
    "T29 (the top-level tests whose names start with `b`); "
    "T30 (the top-level tests whose names start with `r`, and the `run_tier_test.gd` entry in `scripts/godot-home.test.mjs`); "
    "G47 (`tests/support/source_scan.gd`, `tests/threat_sites_test.gd`, `tests/combat_codex_test.gd`, `tests/support/pilot_blocks.gd`, `tests/unit/code_citations_case.gd`, `tests/unit/source_scan_case.gd`); "
    "G48 (`scripts/sketch-lint.mjs`'s `lintSketch` signature, `sources` and the L25 file lists, `scripts/sketch-lint.test.mjs`, `scripts/gate/model-receipts.test.mjs`); "
    "D13 (the design pages its scope names under `sketches/core-loop/design-v3`, pages only); "
    "C24 (the new `tests/unit/vertex_color_materials_case.gd` and its `.uid`); "
    "G49 (lint rule L26 in `scripts/sketch-lint.mjs`, its tests in `scripts/sketch-lint.test.mjs`, its list in `scripts/sketch-lint.baseline.json`); "
    "and G50 (lint rule L27 in the same three files, and `adr/TADR-014-source-layer-order.md`). "
    "One unit from an earlier round is also in flight: T25 owns `tests/tree_bot_test.gd`, `tests/seed_replay_test.gd`, `scripts/sketch-fast.mjs` and `scripts/ci/selection-mutation.test.mjs`; no unit of this round changes them. "
    "Three units share the lint files at different lines, and git merges them or the later writer resolves a small conflict; this sharing is allowed, and the Gate lands them in the order G48, G49, G50: G49 takes rule id L26 and G50 takes L27, each adds its own key to the `baselineFrom` deep-equal in `scripts/sketch-lint.test.mjs`, and each owns the one line in `lintSketch`'s core-loop branch that calls its rule. G48's fixture sketch is not a core-loop sketch, so the core-loop rules never run on it; G49 and G50 plant nothing there and prove their wiring with their live-tree test. "
    "T29 may share preload lines in `boss_bughunt_test.gd`, `boss_clip_isolation_test.gd`, `boss_dress_test.gd` and `brindle_reel_test.gd` with nothing this round (G50 adds a rule, it moves no file), so no conflict is expected there. "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes or renames entries as your brief says (G49 and G50 each add their one new list); never edit that file by hand. "
    "If another unit lands before you finish, merge the landed tip of `origin/entropy/gate` into your branch, resolve any conflict in a shared file by keeping both units' changes, and rerun your checks before your report."
)

STRIP_PROOFS = (
    "Prove no code changed, from a clean checkout at your head: `node scripts/token-diff.mjs --base <base>` prints identical; a second `node scripts/strip-comments.mjs --dry-run` over the same explicit paths reports 0 to delete on every path; `git diff -U0 <base>` adds only the lines the check names; and `node scripts/sketch-fast.mjs --comment-readers` drops by exactly the number the check gives, with every slice row `same` or explained. "
    "Pass the explicit paths, listed from `git ls-tree` at the base into a small script under `artifacts/local/`, never the tests folder. "
    "Before you run it, search every allowlist keyed on a slice file (the check names them) and confirm no comment line is what it pins. "
    "The pull request text records every fact whose only home was a deleted comment, with where it lives now or that it stays in git history. "
)

UNITS = {
    "T29": dict(
        branch="entropy/t29-tests-b-comments",
        findings="The row `LEAD-170` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T29") + "\n\n"
            "**Why.** LEAD-170 strips the comments that explain code from the tree in slices; T28 did the tests starting with `a`. This slice is the top-level tests whose names start with `b`, about 2030 comment lines.\n\n"
            "**The parts, as the check settles them.** One commit: run `node scripts/strip-comments.mjs` (the codemod T11, T23 and T28 ran) on the explicit `tests/b*.gd` paths, with no hand edit and no `# quirk:` tag, as the scope and check found none needed. The scope left out `brindle_rim_throw_test.gd` because C22 owned it; C22 has landed, so include it, The scope's figures move with it; the check reran the codemod at the base on all 139 paths, so expect these instead: the dry run deletes 1996 comments in 129 files (the scope's 1962 plus 34 in `brindle_rim_throw_test.gd`) and refuses none; applied, `git diff --shortstat` prints 129 files changed, 3 insertions, 2112 deletions (1993 comment lines and 116 blank lines; the 3 added lines are the same 3 code lines the scope names); `--comment-readers` goes from 18 to 15 of 1617 with `brindle_rim_throw_test` `same`; 39 comment lines remain, all `# smoke:` or `# fast-lane sources:` headers on line 1 or 2. `brindle_rim_throw_test.gd`'s comments on when `Engine.time_scale` takes effect are owned by the `# quirk:` in `src/game.gd` about the same engine behaviour, so no quirk tag is needed; the pull request names that owner, and says that the file's 'W46-FIX2' header history stays in git history. "
            + STRIP_PROOFS +
            "Also prove the runner reads every slice test the same way: a small node script under `artifacts/local/` compares `isBot`, `isSolo`, `testTimeoutMs`, `testFixedFps` and `batchable` from `scripts/lib/godot-test-runner.mjs` on the base and the head for every slice file and reports 0 differences, which shows the deleted `# smoke:` lines below line 5 were never read. "
            "Run `npm run sketch:lint` in your real checkout, not a scratch copy (it reads `design-v3/NAMES.md`). The pull request records the smoke-timeout practice ('1.5x a measured solo PASS, rounded up to 10 s'), whose only home in this slice was a comment. " + COMMENT_RULE
        ),
        done="The slice files hold no comment except the machine headers the check lists; the dry run reports 0 to delete and 0 refused; `token-diff` reports identical; the runner-reading script reports 0 differences; `--comment-readers` drops by the check's figure; no check, label or value changed; every check passes.",
        flight=FLIGHT.format(own="You own the T29 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call is `npm run sketch:fast -- --base origin/entropy/gate --base-check --test unit_suite_test --test every_script_compiles_test --test test_tool_owners_test --test boss_lead_line_brindle_test --test boss_lead_line_brindle_ram_test --test boss_lead_line_miniboss_test --test presentation_random_lint_test --test codex_coverage_test --test enemy_catch_trap_asset_test`: the first three are whole-tree scanners that read the tests' raw text, which a tests-only change does not pick, and the other six are the slice tests the plain call defers past its time budget. Do not run the bot-marked tests alone.",
    ),
    "T30": dict(
        branch="entropy/t30-tests-r-comments",
        findings="The row `LEAD-170` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T30") + "\n\n"
            "**Why.** LEAD-170 strips the comments that explain code from the tree in slices. This slice is the top-level tests whose names start with `r`, about 1200 comment lines.\n\n"
            "**The parts, as the check settles them.** (1) One commit before the codemod with the hand edits the scope and check name, the one allowed exception to the comment rule: in `restart_parity_worlds_test.gd`, replace `# Where the lane puts the barge at its time: a sync_to_physics` with `# quirk: a sync_to_physics` (the note's second line stays as it is, and the judge counts both lines as quirk), and trim `run_tier_dials_test.gd`'s header to exactly `# smoke: timeout=300s`; the two quirk lines will show in the Gate's comment list, as expected. "
            "(2) One commit: run `node scripts/strip-comments.mjs` on the explicit `tests/r*.gd` paths, and in the same commit delete the `run_tier_test.gd` entry from `scripts/godot-home.test.mjs`, since the strip removes that file's only Godot path spelling; run `token-diff --base HEAD` before that edit. Expect the check's figure (1195 deleted in 72 files, 0 refused). `rib_cache_height_test.gd`'s `# smoke:` line below line 5 is deleted, not moved into the header, because the runner never read it and moving it would change how the test runs. "
            "**token-diff in this unit.** `token-diff` reads `.mjs` files and treats a `# smoke:` line in a file's first five lines as a token, so against the base it must show exactly two differences, the `run_tier_dials_test.gd` header trim and the deleted `run_tier_test.gd` entry in `scripts/godot-home.test.mjs`, and nothing else; `token-diff --base HEAD`, run before the `godot-home.test.mjs` edit in the codemod commit, prints identical. This replaces the 'prints identical' of the proofs below for the base run. "
            + STRIP_PROOFS + "If the full `npm test` is red, run the same failing test at the base before you call it yours; the scope's scratch run saw eight Node reds at its base (five in `pre-push.test`, `orchard-renderer`, two in tooling for a missing playwright). " + COMMENT_RULE
        ),
        done="The slice files hold no comment except the machine headers and the tagged quirk lines the check lists; the dry run reports 0 to delete and 0 refused; `token-diff` against the base shows only the two named differences; `scripts/godot-home.test.mjs` no longer lists `run_tier_test.gd` and passes; `--comment-readers` drops by the check's figure; no check, label or value changed; every check passes.",
        flight=FLIGHT.format(own="You own the T30 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call is `npm run sketch:fast -- --base origin/entropy/gate --base-check --test unit_suite_test --test every_script_compiles_test --test test_tool_owners_test`. Also run `node --test scripts/godot-home.test.mjs scripts/strip-comments.test.mjs` and `node scripts/ci/format-changed.mjs --base origin/entropy/gate`, since a `.mjs` file changes.",
    ),
    "G47": dict(
        branch="entropy/g47-source-scan-reporter",
        findings="The row `LEAD-355` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G47") + "\n\n"
            "**Why.** `tests/support/source_scan.gd` takes its reporter as an untyped `t` and calls `t.check` only when a scan fails, so a test that passes an object with no `check` method passes every green run and turns a scan failure into a script error with no check name (T27's review caught `shot_bits_test` passing `self`).\n\n"
            "**The parts, as the check settles them.** Type the reporter `t: T` (the `tests/support/t.gd` script) on the seven reader functions; make `SourceScan.Recorder` extend `T`; move `threat_sites_test` and `combat_codex_test` (which reaches SourceScan through `tests/support/pilot_blocks.gd`) onto a `_t` instance, deleting their own `check` method and failure counter and keeping each verdict name equal to the file stem; switch `tests/unit/code_citations_case.gd` to `SourceScan.Recorder` and delete its `Probe`, keeping its three labels exactly. Commit order keeps the tree green between commits: first move the three callers (each move runs on the untyped readers, because `_t` is a `T` and `Recorder` already has `check` and `failed`), and type `t: T` and make `Recorder` extend `T` in the last commit. Keep the scope's guard in `tests/unit/source_scan_case.gd`, written as a positive equality, not an emptiness check (an emptiness check passes if someone types the reporter `RefCounted` or `Object`): the names that `(?m)^static func (\\w+)\\(t: T[,)]` captures in `source_scan.gd` equal `[matching, captures, sources, text, search, _compile, _walk]`. Before the first commit, rerun the check's reporter tally and say it matches (the check found t 231, _t 104, rec 17, self 5, probe 3, scan 1 at the base). "
            "Prove a planted wrong reporter now fails on a green run (a parse error `every_script_compiles_test` reports by path), and revert the plant. `threat_sites_test` stays a folder guard: keep its `SourceScan` preload and its `.sources(` call. Do not add another hard-coded 60 Hz literal to `combat_codex_test` (lint L15 allows one site), and do not rename the enemy fields named `_t` that it reads. The pull request names the tests that turn red if the change is half done. " + COMMENT_RULE
        ),
        done="Every SourceScan reader takes `t: T`, and `source_scan_case` pins exactly the seven readers by that typed form; no caller passes `self`, a probe or a double that is not a `T`; `Recorder` extends `T`; `threat_sites_test`, `combat_codex_test` and `code_citations_case` use a `T` or a `Recorder` with their labels and verdict names unchanged; a planted wrong reporter fails at compile time; no check was loosened; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the G47 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `every_script_compiles_test`, `unit_suite_test`, `threat_sites_test` and `combat_codex_test` if the plain call did not pick them.",
    ),
    "G48": dict(
        branch="entropy/g48-lint-fixture-and-receipts-asserts",
        findings="The rows `LEAD-359` and `LEAD-353` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G48") + "\n\n"
            "**Why.** No test runs `lintSketch` in `scripts/sketch-lint.mjs` on a tree that holds an offence, so dropping a call of rule L25 or L17, or emptying a file list, passes every test because the real tree is clean (LEAD-359). Two rules of `citedNames` in `scripts/gate/model-receipts.mjs` are pinned only by the pages' current content (LEAD-353).\n\n"
            "**The parts, as the check settles them.** One commit per lead. (1) LEAD-359: give `lintSketch` the repository-root parameter the scope designs, following `lintTrackedUids`'s precedent, and add one test that builds a small fixture sketch in a temporary folder (cleaned up in `finally`), runs `lintSketch` on it, and asserts each planted L25 and L17 offence is found; show it fails on each of the scope's planted mutations (a dropped call, an empty src `.json` list), reverted. Widen L25 to the src data kinds the scope lists, `.gdshaderinc` included, and add the scope's `tools` `.json` loop (both are clean at the base); plant `src/pointer.gdshaderinc` in the fixture as well, so the fixture expects 12 rows and fails when any kind is dropped; do not widen it to tests, and state the corrected reason (about 57 comment pointers in 48 test files, removed by the comment slices). "
            "(2) LEAD-353: add the two asserts the scope gives in `scripts/gate/model-receipts.test.mjs` (a name before the src path on its line is skipped; a public name under `## Sync history` is skipped), each shown failing on the matching planted mutation of `citedNames`, reverted. Keep LEAD-353 open for dotted and called names; say so in the pull request. "
            "Add no import the test file already has. The fixture test, which fails on an emptied list, meets the rule that a tool fails on an empty file list for this unit; `lintSketch`'s tolerance of a missing folder is out of scope, so add no folder guard. Write the two `citedNames` asserts as double-quoted JavaScript strings that hold literal backticks (the scope's inline code lost them). If `node --test scripts/sketch-lint.test.mjs` fails on 'only the allowed files start git by hand' naming a file under `project-guide/handoff/shared/structure-sweep/briefs/tools`, you are in the wrong checkout; that file exists only on the briefs branch. " + COMMENT_RULE
        ),
        done="A fixture-sketch test fails when any `lintL25` or `lintL17` call in `lintSketch` is dropped or a file list is emptied, and passes on the real code; L25 reads the extra src data kinds and the tools `.json` files and the tree stays clean; the two new `citedNames` asserts each fail on their planted mutation; the temporary folder is removed in `finally`; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the G48 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/sketch-lint.test.mjs scripts/gate/model-receipts.test.mjs`. Godot and `sketch:fast` are waived: no file the game loads changes. Give each long Node run a time limit; on 4 December 2026 one `npm test` hung for two hours on a test that passed alone in two seconds.",
    ),
    "D13": dict(
        branch="entropy/d13-design-page-line-pointers",
        findings="The rows `LEAD-357` and `LEAD-358` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("D13") + "\n\n"
            "**Why.** Design pages cite line numbers in the posture band tests and in `tools/blender/PILOT-RIG.md` that now point at the wrong lines; a constant's name or a section name survives a move.\n\n"
            "**The parts, as the check settles them.** Pages only, with the check's smaller slice: swap each stale band-test pointer on the warden pages (`reactor.md`, `mind.md`, `swarm.md`), the pilot pages (`tally.md`, `tarn.md`, `rivet.md`) and the other pages the check lists for the constant's name (`WARDEN_BAND_S`, `REACH_SKIPPER_S`, `SPILLWAY_SKIPPER_S`, `PILOTS`, `PICK`, the pins), including the check's retarget of `reactor.md`'s doubling claim to `tests/posture_bands_reactor_test.gd`; correct `reactor.md`'s Spillway skipper band to the code's 45 to 90 s; drop the wording that says a band test is re-pinned with a dated header (T28 cleared those headers only from the two alpha band tests, and the other band tests still hold some, but CONTRIBUTING no longer allows a new dated comment header, so the pages must not ask for one); change 'Numbers without a file:line are starting values' to 'Numbers without a code citation are starting values' on `reactor.md` and `mind.md`; convert all eight `PILOT-RIG.md` line pointers in `PILOT-CLIPS.md` and the three in `ROSTER-LOOK.md` to the section names the tip has (Import, Bone hierarchy, Reproduce, Evidence and limits). "
            "**The pilot pages.** `pilots/tally.md` and `pilots/tarn.md` call themselves historical specs, and the shared rules list `design-v3/pilots/*.md` among the dated specs never to edit. This unit is the one exception: on `tally.md`, `tarn.md`, `rivet.md`, `kest.md` and `sable.md` you may change only the pointer tokens and the dated-header wording this brief names, nothing else, even though `tarn.md` is pinned to `22b8bb6`. The pull request names `kest.md` and `tally.md` as candidates for the frozen list (LEAD-68). "
            "**Leave these alone.** `park/stages/4-park_sinkhole.md`'s history citation and its dated-header line stay whole, wording included, and `tests/unit/code_citations_case.gd` is unchanged: the Gate kept that token on purpose in D6. The still-correct `:23-40` and `:23-39` pointers on `COSMETICS-ART-BRIEFS.md`, `CUSTOMIZE.md`, `PILOTS.md`, `kest.md` and `sable.md` stay. The `ICON_SLOTS` pointers on `tally.md` stay. `SKILL-BAR.md` and `research/comps/W13-INTEGRATION-3.md` are dated and stay. The Spillway journey page (`park/journeys/world-1-spillway-works.md`) still says a skipper band of 50 to 90 s; it is not yours, and the pull request says it is left for the journeys slice. Never edit a page listed in `scripts/ci/dated-records.json`. " + COMMENT_RULE
        ),
        done=(
            "Three searches over `sketches/core-loop/design-v3` give these results. "
            "(1) `git grep -n -P '(posture_bands\\w*_test\\.gd|PILOT-RIG\\.md)(?::|#L)\\d' -- sketches/core-loop/design-v3` prints exactly 7 lines: the sinkhole history citation, `COSMETICS-ART-BRIEFS.md`, `CUSTOMIZE.md`, `PILOTS.md`, two on `kest.md` and one on `sable.md`. "
            "(2) `git grep -n -P '(seed \\d|bands) \\(`:25`\\)|`74-8\\d`|`:48(-55)?`' -- sketches/core-loop/design-v3` prints nothing. "
            "(3) `git grep -n -P 'dated (header|re-pin)' -- sketches/core-loop/design-v3` no longer matches the band-test lines on `reactor.md`, `mind.md`, `swarm.md`, `tally.md`, `tarn.md`, `rivet.md`, `1-park_dam.md` and `PARK.md` that the check lists, and still matches the lines it lists as staying (other dated-header lines on `tally.md` and `PARK.md`, `SKILL-BAR.md`, `W13-INTEGRATION-3.md` and the sinkhole page). "
            "Every rewritten pointer names a constant or section that holds the cited fact today; `reactor.md` gives the skipper band the code holds; on the pilot pages only pointer tokens and dated-header wording changed; the sinkhole page, `code_citations_case.gd` and the `ICON_SLOTS` pointers are unchanged; only design pages changed; every check passes."
        ),
        flight=FLIGHT.format(own="You own the D13 pages named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + " Pages that tests read change, so make the plain call; if `1-park_dam.md`, `4-park_sinkhole.md` or `PARK.md` changes, confirm the plain call ran `park_schema_test` and `park_weather_test`, or add an extra call with `--base`, `--base-check` and those two. Also run `npm run check:docs` and `npm run check:project`.",
    ),
    "C24": dict(
        branch="entropy/c24-enamel-no-glow-case",
        findings="The rows `LEAD-232` and `LEAD-167` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C24") + "\n\n"
            "**Why.** Rule B6 (`ancient_enamel` stays strictly non-emissive) is enforced by two lines in `src/build/consumables.gd`'s `apply_vertex_color_materials`, and no test fails if they go: the existing check in `consumables_test.gd` never fires on today's assets.\n\n"
            "**The part, as the check settles it.** One new unit case, `tests/unit/vertex_color_materials_case.gd`, with its `.uid` from a Godot import run with `HOME` set to a scratch folder, in the shape the check gives (`extends RefCounted`, `func run(t) -> void`, two emissive materials named by `resource_name`, `ancient_enamel` and `paint`, surfaces built from vertex arrays only), checking the return value, that the enamel copy has vertex colour on and emission off, that the paint copy stays emissive, and that the original material is unchanged. "
            "Bite proof: on the unchanged tree it passes; with the two B6 lines removed in your checkout only, the enamel check fails and the paint control passes; restore them and show `git diff -- sketches/core-loop/src` is empty. Change no other file: `Fabricators.tier_of` keeps its untyped run (a `RunState` preload in `src/build/fabricators.gd` closes a script loop lint L16 reports), `consumables_test.gd` is unchanged, and the pull request says which of LEAD-167's points K4 already closed and which stay, as the check lists. " + COMMENT_RULE
        ),
        done="`tests/unit/vertex_color_materials_case.gd` and its `.uid` are the only changed files; `unit_suite_test` runs the case; it passes on the tree and its enamel check fails with the two B6 lines removed while the paint control passes; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the C24 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + " `unit_suite_test` runs the new case in the plain call; expect to add an extra call with `--base`, `--base-check` and `--test consumables_test`, because the plain call will not pick `consumables_test`. This unit only adds files, so where the hand-in asks for a search showing the old form is gone, say there is no old form. Also run `node scripts/ci/format-changed.mjs --base origin/entropy/gate`.",
    ),
    "G49": dict(
        branch="entropy/g49-lint-forwarding-copies",
        findings="The row `LEAD-69` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G49") + "\n\n"
            "**Why.** A unit that moves a function tends to leave a one-line copy whose whole body only calls the same name on another script, and reviews catch it by hand (LEAD-69). 17 real copies remain in `src` and `tools`.\n\n"
            "**The parts, as the check settles them.** One commit for the whole unit: lint rule L26 (`lintL26`) in `scripts/sketch-lint.mjs`, built on the file's existing logical-line reader, run inside the `core-loop` branch of `lintSketch` after `toolFiles` is built, over `src` and `tools` `.gd`; one `BASELINE_RULES` entry; its list written only with `--write-baseline` and checked with `git diff`; a planted-text test (including a declaration with an annotation on the same line, which the declaration pattern must allow) and a live-tree test in `scripts/sketch-lint.test.mjs`; L26 reports a 'checked nothing' finding if either the `src` list or the `tools` list is empty, each on its own; and `L26: []` in the `baselineFrom` deep-equal. The new list is allowed to appear, as an exception to the shrink-only rule, because the base has no L26; the growth check comes from the unit test calling `baselineGrowth`, and the command-line `--base` run must simply pass. "
            "Delete no forwarding copy in this unit; the pull request lists the 17 real copies and the 16 stage-definition interface statics the check sorts out, and the checks that pin forwarders themselves, for a later delete unit. Name `scripts/deep-sweep.mjs` rule D1 and say why L26 differs; do not edit `deep-sweep.mjs`, its test or `scripts/sketch-fast.mjs`. Plant nothing in G48's fixture sketch: it is not a core-loop sketch, so L26 never runs there, and your live-tree test proves the wiring. Merge the `origin/entropy/gate` tip once, right before your last check, and rerun `--write-baseline`; drop any list key that no longer offends. If the baseline growth check refuses your new list, read the shrink-only rule's exception above: a list the base lacks is allowed. " + COMMENT_RULE
        ),
        done="Lint rule L26 finds every function whose whole body is one call to the same name on another script, its baseline lists exactly today's copies, a new copy fails `npm run sketch:lint`, the planted-text test fails without the rule, `L26: []` is in the deep-equal, no `.gd` file changed, no comment added, and every check passes.",
        flight=FLIGHT.format(own="You own the G49 files named above, and in the shared lint files only rule L26."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/sketch-lint.test.mjs` and `npm run sketch:lint -- --base origin/entropy/gate`. Godot and `sketch:fast` are waived: no file the game loads changes. Give each long Node run a time limit; on 4 December 2026 one `npm test` hung for two hours on a test that passed alone in two seconds.",
    ),
    "G50": dict(
        branch="entropy/g50-lint-widgets-above-core",
        findings="The rows `LEAD-163` and `LEAD-173` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G50") + "\n\n"
            "**Why.** Rule L23 keeps screen and drawing classes out of `src/core`, but nothing stops a tenth file between `src/core` and `src/presentation` from building screen widgets; nine do today.\n\n"
            "**The parts, as the check settles them.** One commit: lint rule L27 (not L26, which G49 takes) in `scripts/sketch-lint.mjs` for screen-widget classes in `src/movement`, `src/build`, `src/combat`, `src/boss` and `src/world`, with `SCREEN_CLASSES`, lint L23's messages, its finding order and every L23 test byte for byte unchanged: add a short `DRAWING_CLASSES` list and build the widget class set by filtering `SCREEN_CLASSES`, and lift the line loop into one private helper both rules call. One `BASELINE_RULES` entry; rescan at your base before you write its list, and write it only with `--write-baseline`; `L27: []` in the `baselineFrom` deep-equal; a planted-text test and a live-tree test. In `adr/TADR-014-source-layer-order.md`, add the rule's paragraph and the check's blind spot (widgets built through a ui script, such as `WorldPrompt.new()`). Move no file, retype nothing to shorten the list, leave `AGENTS.md` alone (the scope's optional rule-row clause is out), and leave `pool.tsv` and `STRUCTURE-SWEEP.md` to the Gate. The one `...lintL27(srcFiles)` call in `lintSketch`'s core-loop branch is yours. Your new L27 list in `scripts/sketch-lint.baseline.json` is the one allowed addition to that file (the base has no L27, and the growth check skips a list the base lacks). L23's behaviour, messages, finding order and tests stay the same; its body changes only where its line loop moves into the shared helper. Plant nothing in G48's fixture sketch: it is not a core-loop sketch, so L27 never runs there, and your live-tree test proves the wiring. Merge the `origin/entropy/gate` tip once, right before your last check, and rerun `--write-baseline`; if G48 or G49 is not on that tip yet, hand in anyway and say so, and the Gate resolves the order when it lands them. " + COMMENT_RULE
        ),
        done="Lint rule L27 lists exactly the 9 files today's widget-class scan finds between `src/core` and `src/presentation`, a new one fails `npm run sketch:lint`, L23 and its tests are unchanged, the planted-text test fails without the rule, `L27: []` is in the deep-equal, TADR-014 states the rule and its blind spot, no `.gd` file changed, no comment added, and every check passes.",
        flight=FLIGHT.format(own="You own the G50 files named above, and in the shared lint files only rule L27."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/sketch-lint.test.mjs` and `npm run sketch:lint -- --base origin/entropy/gate`. Godot and `sketch:fast` are waived: no file the game loads changes. Give each long Node run a time limit; on 4 December 2026 one `npm test` hung for two hours on a test that passed alone in two seconds.",
    ),
}
