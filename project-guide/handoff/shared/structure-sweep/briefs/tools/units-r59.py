"""Units of round 59, read by make-round.py. Each unit was scoped at `9971417d3` by a read-only scout and checked by a second read-only agent with the reusable `scope-round.js`; both are on one scope page per unit (`scope-r59-<unit>.md`). T31 and T32 strip the comments from the top-level tests starting with c and the non-park tests starting with p; C25 deletes the forwarding copies lint rule L26 lists; C26 gives rule B6 one owner; D14 fixes design-page pointers left outside D13; G51 makes the lint fixture sketch cover every tools file kind; T33 makes the two check-label readers read a label that holds brackets; C27 gives the Warden's two mount drivers public calls instead of private reaches."""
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

SCOPES_AT = "653de00376c1506fbbc4c59c4724e51815b4d1c8"
SCOPED_AT = "9971417d3"


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r59-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`, which is your base or close to it; if you merge a newer tip, find a line by its text, not its number. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = (
    "This round's units are in flight together, and each owns its files until it lands: "
    "T31 (the top-level tests whose names start with `c`, and the design-page cites its scope's check lists in `docs/art/reference/MOTION-SPEC.md`, `design-v3/pilots/rivet.md`, `cannon.md` and `kest.md`); "
    "T32 (the top-level tests whose names start with `p` but not `park_`, and one sentence of `project-guide/handoff/DEVICES.md`); "
    "C25 (the 16 forwarding copies it deletes and their callers, `src/presentation/warden_ring.gd` `crack_backing`, `src/ui/odds_readout.gd`, `tests/unit/ui_owners_case.gd`, `src/build/SEAMS.md`, `tools/park_graph.gd` and the seven `assets/park/*/graph.json` `tool_sha256` pins, and the L26 list in `scripts/sketch-lint.baseline.json`); "
    "C26 (`src/presentation/w50_asset_hooks.gd`, `src/build/consumables.gd`'s `apply_vertex_color_materials`, `tests/unit/vertex_color_materials_case.gd`); "
    "D14 (`design-v3/park/journeys/world-1-spillway-works.md`, `design-v3/ROSTER-LOOK.md`, `design-v3/wardens/reactor.md`, `design-v3/wardens/mind.md`, `tools/blender/outfits/README.md`); "
    "G51 (the fixture sketch test in `scripts/sketch-lint.test.mjs` and the tools data list in `scripts/sketch-lint.mjs`); "
    "T33 (`scripts/known-failing.mjs`, `scripts/known-failing.test.mjs`, `scripts/gate/gate.test.mjs`, the label reader and its import in `scripts/sketch-fast.mjs`, `scripts/sketch-fast.test.mjs`); "
    "and C27 (`src/combat/warden.gd`, `warden_reactor.gd`, `warden_swarm.gd`, `tests/unit/warden_reach_ins_case.gd`, the stand-ins in `tests/warden_ratchet_test.gd` and `tests/park_reactor_phase_quarters_test.gd`, and its one sentence of `sketches/core-loop/CONTRACTS.md`). "
    "Units from earlier rounds also in flight: T29 owns the top-level tests whose names start with `b` (about to land), and T25 owns `tests/tree_bot_test.gd`, `tests/seed_replay_test.gd`, `scripts/sketch-fast.mjs` and `scripts/ci/selection-mutation.test.mjs`. "
    "Some files are shared at different lines, and git merges them or the later writer resolves a small conflict; this sharing is allowed: "
    "C25 changes the named lines of `tests/camp_scrapbook_test.gd` and `tests/camp_sandbox_test.gd` (T31's slice) and of `tests/pocket_draw_test.gd` (T32's slice); "
    "T33 changes only the label reader and one import line of `scripts/sketch-fast.mjs` (T25's file); "
    "G51 and C25 both write `scripts/sketch-lint.*` files at different places. "
    "When a comment-strip unit (T31 or T32) merges a tip that changed one of its slice files, it reruns `node scripts/strip-comments.mjs` on that merged file and rechecks `token-diff`; when another unit merges a tip where a comment strip landed, it keeps the stripped lines and its own one-line change. "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes or renames entries as your brief says; never edit that file by hand. "
    "If another unit lands before you finish, merge the landed tip of `origin/entropy/gate` into your branch once, right before your last check, resolve any conflict in a shared file by keeping both units' changes, and rerun your checks before your report."
)

STRIP_PROOFS = (
    "Prove no code changed, from a clean checkout at your head: `node scripts/token-diff.mjs --base <base>` shows only the differences the check names; a second `node scripts/strip-comments.mjs --dry-run` over the same explicit paths reports 0 to delete on every path; `git diff -U0 <base>` adds only the lines the check names; and `node scripts/sketch-fast.mjs --comment-readers` drops as the check says, with every slice row `same`. "
    "The runner-reading proof: a small node script under `artifacts/local/` compares `isBot`, `isSolo`, `testTimeoutMs`, `testFixedFps` and `batchable` from `scripts/lib/godot-test-runner.mjs` on the base and the head for every slice file and reports 0 differences. "
    "Pass the explicit paths, listed from `git ls-tree` at the base into a small script under `artifacts/local/`, never the tests folder; `strip-comments.mjs` prints one total per path, so sum them with that script. "
    "A `# smoke:` header that runs over two or more lines is made one line before the strip, keeping only what the runner reads (T29 left one header ending mid-sentence; do not repeat that). A `# smoke:` line below line 5 is deleted, never moved up, because the runner never read it and moving it would change how the test runs. "
    "The pull request records every fact whose only home was a deleted comment, with where it lives now or that it stays in git history. "
    "**CI time.** A comment strip makes CI run every changed test; T29's 129 files ran past the 20-minute job limit once. If a CI job is cancelled at the limit with no test failing, say so in your report with the job link and the count of passed tests; the Gate reruns it. "
)

UNITS = {
    "T31": dict(
        branch="entropy/t31-tests-c-comments",
        findings="The row `LEAD-170` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T31") + "\n\n"
            "**Why.** LEAD-170 strips the comments that explain code from the tree in slices; T28, T29 and T30 did the tests starting with `a`, `b` and `r`. This slice is the 131 top-level tests whose names start with `c`, about 1780 comment lines.\n\n"
            "**The parts, as the check settles them.** (1) One commit before the codemod, the one allowed exception to the comment rule: `crown_warden_bot_test.gd`'s header becomes the one line `# smoke: solo timeout=330s`, and the three engine notes the check names become one-sentence `# quirk:` lines ending in a full stop (in `cage_contract_test.gd`, `camp_living_test.gd`, and `camera_tight_test.gd` naming Jolt), with the indentation the check gives. "
            "(2) One commit: run `node scripts/strip-comments.mjs` on the 131 explicit `tests/c*.gd` paths, and in the same commit fix every design-page cite into a `c` test that the strip breaks, naming the constant, function or check label instead of line numbers, on exactly the lines the check lists in `MOTION-SPEC.md`, `rivet.md`, `cannon.md` and `kest.md`. These pilot-page cite lines are the one exception to the rule against editing dated design specs: edit exactly the listed lines in `rivet.md`, `cannon.md` and `kest.md` (none is in `scripts/ci/dated-records.json`, and D13 edited them before), and nothing else on those pages. `rivet.md` also cites `enemy_rivet_test.gd`, which a later `e` slice will move; note it in the pull request. Leave `CUSTOMIZE.md` (it mixes `p`-test cites) and the frozen sweep pages in `scripts/ci/dated-records.json`. "
            "Expect the check's figures: 1778 deleted in 120 of 131 files after the tag commit, 0 refused; `git diff --shortstat` for the strip 120 files, 29 insertions, 1915 deletions; 9 comment lines left (6 line-1 `# smoke:` headers and 3 quirks); `token-diff` shows only the `crown_warden_bot_test.gd` header. "
            + STRIP_PROOFS + COMMENT_RULE
        ),
        done="The slice files hold no comment except the 6 machine headers and the 3 tagged quirks; `crown_warden_bot_test.gd`'s header is one line; the dry run reports 0 to delete and 0 refused; `token-diff` shows only the named difference; the runner-reading script reports 0 differences; every listed page cite names a constant, function or label; no check, label or value changed; every check passes.",
        flight=FLIGHT.format(own="You own the T31 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call is `npm run sketch:fast -- --base origin/entropy/gate --base-check --test unit_suite_test --test every_script_compiles_test --test test_tool_owners_test` plus every test the plain call's `--dry-run` says it defers past its budget. Also run `npm run check:docs` and `npm run check:project` for the page edits. Do not run the bot-marked tests alone.",
    ),
    "T32": dict(
        branch="entropy/t32-tests-p-comments",
        findings="The row `LEAD-170` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T32") + "\n\n"
            "**Why.** LEAD-170 strips the comments that explain code from the tree in slices. The scope covers all 245 tests starting with `p`, but 222 changed files would run past CI's job time limit, so **this unit takes only the 118 top-level tests whose names start with `p` and not with `park_`**; the 127 `park_*` tests are a later unit. This slice holds the last sinf and cosf comments and the comments that point at `tests/support/platform_pin.gd` for a note T11 removed.\n\n"
            "**The parts, as the check settles them.** (1) One commit before the codemod, the one allowed exception to the comment rule: retag as `# quirk:` the true engine notes the scope lists that sit in this slice (`pilot_cannon_asset_test.gd` and `presentation_themes_test.gd`; the `park_*` tags wait for the park unit). "
            "(2) One commit: run `node scripts/strip-comments.mjs` on the explicit paths of the 118 non-park `tests/p*.gd` files, and in the same commit reword the one sentence in `project-guide/handoff/DEVICES.md` 'Pins' exactly as the check gives (replace 'the test comments name the platform's `sinf` and `cosf` rounding, which does differ, but' with 'the platform's `sinf` and `cosf` rounding does differ, but'). "
            "The scope's figures are for all 245 files. The check measured this slice at the base: the dry run over the 118 paths deletes 1964 in 102 files with none refused, and 1962 once the two tags are applied; confirm these and compute the rest of this slice's own figures (dry-run total, files changed, insertions, deletions, comments left) at your base, before and after, and report them. The four `# smoke:` lines below line 5 that the check names in the `panels_*` tests are deleted, not moved. "
            "For this slice, `git diff -U0 <base>` may add only the code lines that lose a trailing comment, the two `# quirk:` retag lines and the reworded `DEVICES.md` line; report the count. `--comment-readers` still exits 1 after the strip, because rows outside the slice still differ; that is expected, and every slice row must read `same`. List the stale `p`-test line cites on live pages in your report for a later pages unit, and edit none of them. " + STRIP_PROOFS + COMMENT_RULE
        ),
        done="The 118 slice files hold no comment except their machine headers and the tagged quirks; no `park_*` file changed; the dry run reports 0 to delete and 0 refused; `token-diff` prints identical; the runner-reading script reports 0 differences; `DEVICES.md` no longer says the test comments name the rounding; no check, label or value changed; every check passes.",
        flight=FLIGHT.format(own="You own the T32 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call is `npm run sketch:fast -- --base origin/entropy/gate --base-check --test unit_suite_test --test every_script_compiles_test --test test_tool_owners_test --test arena_posture_record_test` plus every test the plain call's `--dry-run` says it defers past its budget. Hand the bot-marked picks to the Gate by name; do not run them alone. Also run `npm run check:docs`, `npm run check:project` and `node scripts/ci/format-changed.mjs --base origin/entropy/gate`.",
    ),
    "C25": dict(
        branch="entropy/c25-delete-forwarding-copies",
        findings="The rows `LEAD-69` and `LEAD-28` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C25") + "\n\n"
            "**Why.** Lint rule L26 (unit G49) lists 17 one-line copies in `src` and `tools` outside `stage_defs.gd` that only call the same name on the owner script. Sixteen of them are dead weight, since each caller can call the owner directly (LEAD-69). Two kinds stay: the 16 `src/core/stage_defs.gd` statics are a stage table (LEAD-28), and `src/combat/actives/active_rack.gd` `_row` is a seam that `tests/active_offers_test.gd` and `tests/active_rockets_test.gd` override, so it stays with its L26 key and the pull request adds it to LEAD-28's kept list.\n\n"
            "**The parts, as the check settles them.** One commit per copy or small group, as the scope orders them: move every caller to the owner, then delete the copy, and in the same commit drop its key from the L26 list with `--write-baseline`. Include the public instance copy `src/presentation/warden_ring.gd` `crack_backing` (L26 does not see it) and `OddsReadout.text` with `odds_for`, as `STRUCTURE-SWEEP.md`'s waiting list already recommends: `src/ui/odds_readout.gd` keeps only `results_text` and loses its ItemGen and Parts preloads. "
            "The caller lines in the shared test files are: `tests/camp_sandbox_test.gd` lines 47, 50 and 51 (`Sandbox.name_of` becomes `Roster.name_of`, already preloaded), and `tests/pocket_draw_test.gd` line 204 (`Rules._pay` becomes `Placement.pay`, with a new `const Placement := preload(\"res://src/world/park/park_placement.gd\")`). The scope's done searches are printed with doubled backslashes; type them with single ones. This is a delete unit: the test checks that pin only a copy against its owner go, and the brief names them so you do not stop on them: lines 38 to 41 of `tests/unit/ui_owners_case.gd` whole (the `odds_for` and `text` checks and their `cid` and `odds` variables, with its OddsReadout and Parts preloads; it keeps ItemGen), and the trailing `and CampLines.is_won(only_won)` part of one check in `tests/camp_scrapbook_test.gd` (its other three calls become `Store.is_won`). "
            "In the commit that deletes `Build.resolve`, change the line of `src/build/SEAMS.md` that names it to name `Elements.resolve(element_id, material_id)` in `src/build/elements.gd`, keeping the rest of the sentence. "
            "The `tools/park_graph.gd` part is its own last commit: compute the new `tool_sha256` with the check's Python recipe (sha256 over the bytes of `tools/park_graph.gd`, `src/world/park/park_graph.gd`, `src/world/park/park_placement.gd`, then the UTF-8 text the check gives, which is `var_to_str` of the WardenSwarm constants; if a merged tip changed those constants, recompute it), first showing the recipe reproduces the committed value at the base, and change only `tool_sha256` in the seven `assets/park/*/graph.json` files. "
            "The pull request names the formal models whose covered files change (`combat.gd`, `grapple_mutations.gd`, `build/build.gd` under both the run-flow and destructibles coverage, `build/parts.gd`) and says no modelled state changes. " + COMMENT_RULE
        ),
        done="None of the 16 deleted copies, `crack_backing`, `odds_for` or `text` exists; every former caller calls the owner; the L26 list holds exactly the 16 `stage_defs.gd` keys and `active_rack.gd` `_row`; `SEAMS.md` names `Elements.resolve`; the seven `tool_sha256` pins equal the recipe's value and the park graph tests pass; only the checks this brief names were deleted; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the C25 files named above, and in the shared test files only the lines this brief names."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base`, `--base-check` and names `unit_suite_test`, `camp_scrapbook_test`, `camp_sandbox_test`, `pocket_draw_test`, `park_graph_test` and every park test whose 'graph is fresh' check reads the pins, if the plain call did not pick them. Also run `npm run sketch:lint`, `node --test scripts/sketch-lint.test.mjs` and `npm run check:docs`.",
    ),
    "C26": dict(
        branch="entropy/c26-one-owner-for-b6",
        findings="The row `LEAD-361` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C26") + "\n\n"
            "**Why.** Rule B6 (`ancient_enamel` never glows) has two copies: `Consumables.apply_vertex_color_materials` in `src/build/consumables.gd`, which unit C24's case pins, and the private `_apply_vertex_color_materials` in `src/presentation/w50_asset_hooks.gd`, which nothing pins. Presentation may load build, so one copy can go.\n\n"
            "**The parts, as the check settles them.** (1) First add the route check to `tests/unit/vertex_color_materials_case.gd` and show it passes on the base, then show it fails when `instantiate_prop` calls nothing (change the working-tree file for a moment and revert it, or run a copy of the case by absolute path that loads a scratch copy of the hooks); keep the material-identity comparison against a raw `ModelFile.kept(path).instantiate()`, which is the only part that fails when the route is dropped, and free both instances. New labels hold no `]`. "
            "(2) `w50_asset_hooks.gd` preloads the owner and calls `apply_vertex_color_materials` from `instantiate_prop`, deleting `VERTEX_COLOR_SLOTS`, `_apply_vertex_color_materials` and the copied quirk line. "
            "(3) In the owner, replace the `surface_get_arrays` and `has_colors` lines with `(mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) != 0`, so the merge adds no GPU readback per prop; C24's case still passes. "
            "Prove the props look the same: a before-and-after Godot dump over the 21 glb files `w50_3d_assets_test` lists, where the 15 game-path files match exactly per surface and the only differences are the ones the check names on `pilot_patch_anim.glb` and `shell_patch.glb`, listed in the pull request, which also says that `InkOutline._twin` now sets its meta on the shared import-cached materials instead of per-instance copies. Leave `PATCH_ASSETS`, `bake_look`'s `VERTEX_BAKED` and the hero enamel table alone. " + COMMENT_RULE
        ),
        done="`git grep -n -P 'ancient_enamel|VERTEX_COLOR_SLOTS|_apply_vertex_color|emission_enabled = false' -- sketches/core-loop/src/presentation/w50_asset_hooks.gd` prints nothing; `instantiate_prop` calls the owner; the route check fails when the call is dropped; the owner reads the colour format without a readback; the 15 game-path props dump identical; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the C26 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + " Focused tests: `unit_suite_test`, `w50_3d_assets_test`, `consumables_test` and `mesh_census_test`; add an extra call with `--base`, `--base-check` and any of them the plain call did not pick.",
    ),
    "D14": dict(
        branch="entropy/d14-design-pointers-left",
        findings="The row `LEAD-363` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("D14") + "\n\n"
            "**Why.** Unit D13 left pointers and claims outside its slice that no longer match the code (LEAD-363).\n\n"
            "**The parts, as the check settles them.** Pages only, with the check's slimmer plan: (1) the Spillway journey page, at both places it gives the skipper band, says 45 to 90 s and cites '`SPILLWAY_SKIPPER_S` in `tests/alpha_posture_bands_test.gd`' (the check's done search counts two of these), optionally adding the 'Warden band timing' paragraph of `1-park_dam.md`, instead of a line number; the pull request says the old 50 to 90 s was right on 10 October and SQ2 (`723cfab8d`) moved the floor. "
            "(2) `ROSTER-LOOK.md`: the lines the check lists name `PAINT_SET` and the hero test's paint list instead of line numbers, and drop the dated-header wording for tests outside the posture bands. "
            "(3) `wardens/reactor.md` and `wardens/mind.md` say '`EXPECT_SMALL_S`, or `EXPECT_SMALL_S_MAC` on the Mac' (never 'on Linux'), and `mind.md` says the test checks each stage's median against the band, not every fight. "
            "(4) `tools/blender/outfits/README.md`: drop only the line numbers from its four cites, keeping the 'is live' wording under the existing banner. "
            "Leave `COSMETICS-ART-BRIEFS.md` whole: it was right at its stated commit `b96c2fa`. Never edit a page listed in `scripts/ci/dated-records.json`. Use the check's done searches, limited to the pages it names; the dated-records check is `node scripts/dated-records.mjs --base origin/entropy/gate`. List in your report the other stale `hero_assets_test.gd` line cites left on `ROSTER-LOOK.md`. " + COMMENT_RULE
        ),
        done="The check's done searches give the output it states; the journey page says 45 to 90 s; the Warden pages name both pins and the per-stage median; the README cites files without line numbers; `COSMETICS-ART-BRIEFS.md` and every dated record are unchanged; only these pages changed; every check passes.",
        flight=FLIGHT.format(own="You own the D14 pages named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + " Pages that tests read may change, so make the plain call; no park stage page changes, so no park test needs naming. Also run `npm run check:docs` and `npm run check:project`.",
    ),
    "G51": dict(
        branch="entropy/g51-lint-fixture-tools-kinds",
        findings="The row `LEAD-362` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G51") + "\n\n"
            "**Why.** The lint fixture sketch test (unit G48) plants only `tools/home.py` under tools, so dropping a tools file kind or the repository root from two reads would not fail it, and L25 does not read tools `.gdshaderinc` files (LEAD-362).\n\n"
            "**The parts, as the check settles them.** One commit: plant the missing kinds the scope lists (tools `.sh`, `.gd`, `.mjs`, `.js` and `.gdshaderinc`, a `scripts/launch.mjs` written with `mkdirSync` and `writeFileSync` whose text holds `--flags`, and one `git add` of `sketches/fixture/src/pointer.gd`), plus the check's optional ` --bogus=1` plants in `tools/home.sh` and `tests/home_test.gd`, and widen the test's rule filter and expected rows to the check's 23 sorted rows. Add `.gdshaderinc` to the tools data set in `scripts/sketch-lint.mjs` (one token). Leave tools `.md` pages out of L25. "
            "The rules page's Set up step that runs `node scripts/import-stamp.mjs import` is skipped for this unit with Godot. Show each mutant the check names fails the test, reverted, and that `lintSketch('core-loop')` still gives the same findings with 0 L25 on the real tree. Formatting is oxfmt through `node scripts/ci/format-changed.mjs`. " + COMMENT_RULE
        ),
        done="Dropping any tools file kind, the repository root from `lintTrackedUids` or the `scripts/` scan, or `toolFiles` or `testFiles` from L3's list fails the fixture test, which passes on the real code; L25 reads tools `.gdshaderinc` and the real tree stays clean; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the G51 lines named above in the two lint files."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/sketch-lint.test.mjs`. Godot and `sketch:fast` are waived: no file the game loads changes. Give each long Node run a time limit.",
    ),
    "T33": dict(
        branch="entropy/t33-bracket-labels",
        findings="The row `LEAD-356` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T33") + "\n\n"
            "**Why.** A check line is `[label] detail -> PASS|FAIL`. `failedChecks` in `scripts/known-failing.mjs` stops a label at the first `] ` and `failingChecks` in `scripts/sketch-fast.mjs` stops it at any `]`, so a label that holds brackets (about 40 literal sites and about 80 built from arrays at run time) is read short (LEAD-356).\n\n"
            "**The parts, as the check settles them.** One commit: add one `printedLabel` reader beside `failedChecks` in `scripts/known-failing.mjs` (a balanced walk that needs `] `, falling back to the old lazy match), use it in both readers, import it on the existing import line of `scripts/sketch-fast.mjs`, and delete the two old regexes. Rename no label. "
            "This unit changes what two tools report, which is the tooling fix hard limit 1 allows; it changes no gameplay or pinned number. Work-order step 3 is reversed: the existing reader cases are the pin and pass unchanged before and after. The new cases go in `scripts/gate/gate.test.mjs` and `scripts/sketch-fast.test.mjs` (none in `known-failing.test.mjs`). CK-5 and the Rect2 label (both files) and `[relic x cooldown in (0, 1]] 0.0 -> FAIL` (sketch-fast test only) fail on the base first, and that red goes in the pull request; `[pin within 2 s] got [1, 2] want [3] -> FAIL` (both files) and the relic line in the gate test already read whole on the base and are guards that pass before and after. The fallback rule is exact: when the bracket that brings the depth back to zero is not followed by a space (the `]]` in `(0, 1]]`), the reader returns `line.match(/^\\[(.+?)\\] /)?.[1] ?? null` and stops walking. "
            "The pull request names the indirect readers that change with it (`scripts/gate/shard.mjs`'s ledger match and `sketch-fast.mjs`'s run failure), that `KNOWN-FAILING.tsv` holds no check with a bracket, the `[a]-> FAIL` shape change, and the note that labels now carry more of their measured values. If your own `sketch:fast` run calls a base-red bracket-label test pr-red because of the stored base run, rerun before calling it red, and never edit that cache by hand. " + COMMENT_RULE
        ),
        done="Both readers return the whole label for every bracket shape the brief names and the same label as before for every existing case; the two old regexes are gone; no label was renamed; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the T33 files named above, and in `scripts/sketch-fast.mjs` only the label reader and its import."),
        checks=NODE_CHECKS.format(node_exception=", except the one plain `sketch:fast` call named at the end of this paragraph, which this unit needs because it changes how `sketch-fast.mjs` reads a failing label (the rules page asks for it too)", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/gate/gate.test.mjs scripts/sketch-fast.test.mjs scripts/known-failing.test.mjs` and one plain `npm run sketch:fast -- --base origin/entropy/gate`. Give each long Node run a time limit.",
    ),
    "C27": dict(
        branch="entropy/c27-warden-mount-reaches",
        findings="The row `LEAD-32` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C27") + "\n\n"
            "**Why.** The Warden's two mount drivers, `src/combat/warden_reactor.gd` and `src/combat/warden_swarm.gd`, read Warden and Enemy private members (`_posture`, `_in_play`, `_flat_to_ball`), and the Warden reach-in guard exempts them. The spawner half of LEAD-32 is already done, and LEAD-59 (the capture tool) is left out by the check.\n\n"
            "**The parts, as the check settles them.** One commit per part: give `Warden` the public calls the scope designs (`posture_rules()`, and `in_fight()` evaluating `fleet != null and fleet.ctx.flow.engaged() and _in_play() and hp > 0.0` in that order, or another name you pick if `fight()` makes it confusing); move both drivers onto them, keeping `_line_on(warden)` after `warden.in_fight() and` in the flume branch; give the two stand-ins in `tests/warden_ratchet_test.gd` and `tests/park_reactor_phase_quarters_test.gd` the calls they need; the stand-in calls go in the same commit as the driver move, so no commit in between leaves those tests calling a missing method; narrow the guard in `tests/unit/warden_reach_ins_case.gd` to exempt only `warden.gd`, `warden_kit.gd` and `warden_look.gd` (the existing `OWNERS` list minus `enemy.gd`, which stays checked), and add the scope's fixture control (checked: `warden_reactor`, `warden_swarm`, `warden_mind`, `enemy`; exempt: `warden`, `warden_kit`, `warden_look`), and rename its main label to name the exempt files. "
            "Show the narrowed guard, run on the base drivers, lists exactly reactor `[_in_play, _posture]` and swarm `[_flat_to_ball, _posture]`, and passes on your head. Update the one sentence of `CONTRACTS.md` the scope names. " + COMMENT_RULE
        ),
        done="Neither mount driver reads a Warden or Enemy private member; the guard exempts only the owner files and fails on the base drivers with exactly the four named reaches; the stand-ins provide the new calls; no check was loosened; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the C27 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + " The extra call carries `--base`, `--base-check` and names `unit_suite_test`, `warden_ratchet_test`, `park_reactor_phase_quarters_test`, `dam_gates_test` and `test_tool_owners_test` if the plain call did not pick them. Also run `npm run check:docs` and `npm run check:project` for the `CONTRACTS.md` sentence.",
    ),
}
