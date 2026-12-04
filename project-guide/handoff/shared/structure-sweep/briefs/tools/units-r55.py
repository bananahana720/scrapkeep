"""Units of round 55, read by make-round.py. Each unit was scoped at `b377713bb` by a read-only scout and checked by a second read-only agent with the reusable `scope-round.js`; both are on one scope page per unit (`scope-r55-<unit>.md`). K9 points the six inline contact-kind lists at `BossAttacks` and widens K7's guards; G44 fixes three edges of the reset lint, a flaky temporary-folder count and the citation list shape; T23 strips the comments of two tests with the sweep's codemod and makes a missing model fail by name; D10 swaps the stage pages' `PARK.md` line pointers for section names and makes the citation guard refuse them; C18 names the six socket groups as constants the group check sees."""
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
SCOPES_AT = "194c30c2d38eb8b299565277b3bcac5e9aee3963"
SCOPED_AT = "b377713bb"


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r55-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`, which is your base. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = (
    "Other units are in flight, and each owns its files until it lands: "
    "unit B12, with its writer (`tools/bot_driver.gd`, the new `tools/bot_tree_picks.gd`, `tools/bot_run.gd`, `tools/self_play.gd`, `tools/alpha_capture.gd`, `tests/trees/tree_bot_run.gd`, `tests/tree_bot_test.gd`, `tests/late_offer_test.gd`, `tests/bot_cadence_band_test.gd`, `scripts/challenge/gates-lib.test.mjs`); "
    "unit K8, with its writer (`src/combat/warden.gd`, `src/combat/warden_reactor.gd`, `tests/warden_ratchet_test.gd`, and the Warden reach block of `tests/unit/bmb_seams_case.gd`); "
    "and this round's units K9 (`src/combat/chaser.gd`, `dunk.gd`, `line_cutter.gd`, `prop_crew.gd`, `ultimate.gd`, `src/presentation/audio.gd`, `tests/unit/combat_helper_owners_case.gd`), "
    "G44 (`scripts/sketch-lint.mjs`, `scripts/sketch-lint.test.mjs`, `scripts/alpha-rc.test.mjs`, and the `SHAPES` list and one new plant of `tests/unit/code_citations_case.gd`), "
    "T23 (`tests/anim_tell_fit_test.gd`, `tests/attack_budget_test.gd`, `tests/fub_enemy_materials_test.gd`), "
    "D10 (the six stage pages under `sketches/core-loop/design-v3/park/stages/`, and `LINE_CITATION` and the `lines` plant of `tests/unit/code_citations_case.gd`) "
    "and C18 (`src/experimental/arena_chunk_socket.gd`). "
    "G44 and D10 both edit `tests/unit/code_citations_case.gd`, at nearby lines of `_check_plants`; whichever lands second merges the first's landed tip of `origin/entropy/gate` and reruns its checks before its review. "
    "T23 plants a change in `src/combat/chaser.gd`, which K9 owns; the plant is never committed. "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "K9": dict(
        branch="entropy/k9-contact-kind-lists-and-guards",
        findings="The rows `LEAD-338` and `LEAD-340` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("K9") + "\n\n"
            "**Why.** Six files still write the three contact kinds out inline, each the same membership fact as `BossAttacks.CONTACT_KINDS`, and the three guards unit K7 added miss a `var` declaration, a read by name and an `emit_signal` of the tell. Nothing a player sees or hears changes: every use is an `in` test, so order does not matter.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-340, `tests/unit/combat_helper_owners_case.gd` only: the scope's part 1, widening the declaration pattern to `var` and `static var`, adding the read-by-name check, and widening the emit pattern to `emit_signal(\"special_tell\", ...)`. The Gate approves the emit guard's expected list growing from `[\"combat/linker.gd:cut\"]` to `[\"combat/linker.gd:cut\", \"combat/special_cues.gd:TELL\"]`: it is the guard's allowance for the one owner, not an expected value under hard limit 1. Each widening gets a plant that fails on the old pattern. Every plant string keeps the name split so the case's own source never matches. You may widen the read-by-name and `emit_signal` patterns to accept a StringName (`&?\"`) as `STRING_REACH` in `tests/unit/world_reach_ins_case.gd` does, with one more plant. "
            "(2) LEAD-338: in `chaser.gd`, `dunk.gd`, `line_cutter.gd`, `prop_crew.gd`, `ultimate.gd` and `src/presentation/audio.gd`, add `const BossAttacks := preload(\"res://src/combat/boss_attacks.gd\")` among the file's preloads (in `dunk.gd`, after `extends RefCounted` and one blank line) and replace the inline list with `BossAttacks.CONTACT_KINDS`. In the same commit add the scope's literal guard: the src files that still write the three kinds out are exactly `src/build/hotwire_rules.gd`, `src/combat/boss_attacks.gd`, `src/combat/redline.gd` and `src/core/companion.gd`, in sorted path order, with a plant that fails. "
            "Leave, with the scope's reasons in the pull request: `ELIGIBLE` in `hotwire_rules.gd` and the list in `companion.gd`'s `assist_charge` (a lower layer may not load `BossAttacks`, and moving the home lower rewrites about 22 reads to serve one list), `SPEND_KINDS` in `redline.gd` (its order is pinned by `destructibles_combat_test`, and `BossAttacks`' order is the random-draw order of `mind_attacks.gd`), and the label LEAD-339 names (the dispatcher still builds one merged cached mast, so the label is true; the Gate closes that lead). "
            "Touch no `_parts` line and leave `PRIVATE_PROBES_LEFT` as it is. " + COMMENT_RULE
        ),
        done="`git grep -n -P '\\[\\s*\"(ram|stomp|slam)\"\\s*,\\s*\"(ram|stomp|slam)\"\\s*,\\s*\"(ram|stomp|slam)\"\\s*\\]' -- sketches/core-loop/src` prints only `hotwire_rules.gd`, `boss_attacks.gd`, `redline.gd` and `companion.gd`; each widened or new guard fails on its plant and passes on the tree; the emit guard's list is the two named entries; no other check label or expected value changed; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the K9 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " `unit_suite_test` and `test_tool_owners_test` always run in the plain call. The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `burst_pin_test`, `highdraft_combat_test`, `w45_verb_items_test`, `boss_owners_test`, `enemy_prop_crew_test`, `prop_crew_clearance_test`, `ultimate_meter_test`, `ultimate_set_piece_test`, `enemy_line_cutter_asset_test` and `sound_twin_sites_test` if the plain call did not pick them. Also run `node scripts/ci/format-changed.mjs --base origin/entropy/gate`. In your report, name how each new check fails on a scan that reads nothing (a root that will not open, an empty folder, a pattern that does not compile).",
    ),
    "G44": dict(
        branch="entropy/g44-reset-lint-params-and-citation-shape",
        findings="The rows `LEAD-333`, `LEAD-327`, `LEAD-331` and `LEAD-335` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G44") + "\n\n"
            "**Why.** The reset lint credits a callee's own parameter when it shares a static's name, shortens a chain of literal ternaries only once, and stopped crediting a `self.`-prefixed argument; the cold-launch case in `scripts/alpha-rc.test.mjs` counts folders in the shared temporary folder, which other test processes change; and the citation guard's list shape can give back its `()` and read a name into the earlier file.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-333 A, D and E in `strictResets` of `scripts/sketch-lint.mjs`: one `paramsOf(name)` closure that both passes read, so no copy is left; the unbound pass skips a parameter of its own function; the ternary shortening loops; the remapped argument loses a leading `self.`. Because LEAD-333 C stays, `paramsOf` keeps the `[^)]*` parameter pattern, so a shadowing parameter after a default that holds parentheses is still credited; say so in the pull request. Add the check's planted controls inside the test 'L14 credits a reset made through a same-file call with a fixed argument' in `scripts/sketch-lint.test.mjs`. The raw L14 and L21 findings on the tree stay byte-identical and the lint baseline does not change. "
            "(2) LEAD-327: the scope's part 2. The test points `TMPDIR` at its own folder (call `tmp()` first, restore the variable, or delete it when it was unset, in `t.after` or a `finally`, as `scripts/lib/git.test.mjs` restores `GIT_DIR`), then asserts the profile was made there and that none is left. LEAD-327 authorises replacing the before-and-after folder count with these two assertions; they are stronger, and the pull request shows a leaked profile failing them and a stray folder in the real temporary folder no longer failing the case. Do not change `scripts/godot-home.test.mjs`, which also calls `freshProfile()` and is a likely source of the flake. "
            "(3) LEAD-331 (a) only: in `tests/unit/code_citations_case.gd`, `SHAPES[2]`'s trailing `(?:\\\\(\\\\))?` before `(?! in `)` becomes possessive (`?+`), with the scope's `own_call` plant. Before the commit, show with one direct `-s` SceneTree probe (HOME set to a scratch folder under `artifacts/local/`) that Godot compiles the pattern and that the plant fails on the base. "
            "Leave, with the scope's reasons: LEAD-333 B and C, LEAD-331 (b) and (c), and LEAD-335, which the existing case 'a changed test picks a test two steps away, and a loop of references ends' in `scripts/sketch-fast.test.mjs` already covers; say so in the pull request. " + COMMENT_RULE
        ),
        done="Each planted control flips as the scope and check say; the raw lint findings on the tree are unchanged and `scripts/sketch-lint.baseline.json` is unchanged; the cold-launch case passes with a stray `scrapkeep-rc-home-` folder in the real temporary folder and fails on a leaked profile in its own; the list shape's plant fails on the base; no other expected value changed; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the G44 files named above."),
        checks=NODE_CHECKS.format(node_exception=", except one plain call of `SMOKE_SLOTS=3 npm run sketch:fast -- --base " + BASE + "` after your last commit, because `tests/unit/code_citations_case.gd` changes (`unit_suite_test` runs it in every plain call), and the one direct probe part 3 describes", base=BASE) + SLOTS + KNOWN_REDS + " Also run `node --test scripts/sketch-lint.test.mjs scripts/alpha-rc.test.mjs`, `npm run lint:js` and `node scripts/ci/format-changed.mjs --base origin/entropy/gate`. Give each long Node run a time limit.",
    ),
    "T23": dict(
        branch="entropy/t23-strip-two-tests-and-model-load",
        findings="The rows `LEAD-336`, `LEAD-337` and `LEAD-201` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T23") + "\n\n"
            "**Why.** `tests/anim_tell_fit_test.gd` holds 12 comment lines that cite source lines, every one wrong, and `tests/attack_budget_test.gd` holds a comment that describes the wrong function; `tests/fub_enemy_materials_test.gd` stops with a script error when an enemy's model does not load; and LEAD-201 says a camp test reads the game's private `_screen_key`.\n\n"
            "**The parts, as the check settles them.** The check's plan replaces the scout's parts 1 and 2. One commit per part. "
            "(1) LEAD-336, under LEAD-170's standing order to strip test comments in slices: run `node scripts/strip-comments.mjs sketches/core-loop/tests/anim_tell_fit_test.gd sketches/core-loop/tests/attack_budget_test.gd` once and commit its output alone. Expect 49 lines gone from `anim_tell_fit_test.gd` and 34 from `attack_budget_test.gd` (32 comments and 2 blank lines), keeping its line 1 `# smoke:` header. `--candidates` lists two lines of `anim_tell_fit_test.gd`; neither is a quirk, so tag nothing. Paste `node scripts/token-diff.mjs --base " + BASE + "` exiting 0 after this commit, and the two files' rows of `node scripts/sketch-fast.mjs --comment-readers`, each reading `same` (the command exits 1 at the base because 18 other tests read differently; judge by the two rows). In the pull request, list where the removed reasons now live (the `KNOWN` value string, the labels and details, `TELL_FLOOR`, and the pull request itself, which gives the 0.6 s floor's source as `design-v3/research/comps/difficulty/isaac.md`, not `DECISIONS.md`, and the base-constants caveat). "
            "(2) LEAD-337, an approved exception to hard limit 1 (a new check, with no existing label or expected value changed): after the `load(path) as PackedScene` line, `if not t.check(enemy + \" model loads\", original != null, path):` then `continue`. Plant (never committed) the chaser's `.glb` path in `src/combat/chaser.gd` as a missing file; run the unchanged test from a script file under `artifacts/local/` with HOME set to a scratch folder and `timeout 120`, and record whether it errors or hangs; then show the fixed test exiting 1 with only `chaser model loads` failing while the other 19 enemies run. Revert the plant. "
            "(3) LEAD-201: no code change. The jukebox page answers every key on purpose and the check pins it; plant `return key != KEY_Q` at the end of `press()` in `src/ui/jukebox_page.gd`, show the check 'a key the page does not know: the page used the key' failing in `camp_station_keys_test`, revert, and give the scope's reason in the pull request. Report as a new lead making the game's `_screen_key` public and moving its callers. " + COMMENT_RULE
        ),
        done="`git grep -n -P '^\\s*#' -- sketches/core-loop/tests/anim_tell_fit_test.gd` prints nothing and the same search over `attack_budget_test.gd` prints only its line 1 `# smoke:` header; the token diff exits 0 over the codemod commit; the fub plant fails by name with the other enemies still checked; the jukebox plant fails the named check; no check label or expected value changed; no comment added; only the three test files changed; every check passes.",
        flight=FLIGHT.format(own="You own the T23 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `attack_budget_test`, `fub_enemy_materials_test` and `anim_tell_fit_test` if the plain call did not pick them. Run `camp_station_keys_test` directly, only with the plant in place.",
    ),
    "D10": dict(
        branch="entropy/d10-stage-page-park-pointers",
        findings="The rows `LEAD-329` and `LEAD-330` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("D10") + "\n\n"
            "**Why.** The six stage pages carry 49 lines with `PARK.md:NNN` pointers, many pointing at moved lines, and no guard refuses them. The pages already name PARK.md's sections elsewhere, and those numbers do not move.\n\n"
            "**The parts, as the check settles them.** Pages first, guard second, so the guard lands green. "
            "(1) LEAD-329: swap each pointer for the section it means, in the plain form the pages already use (`PARK.md section N`, `section N` where the sentence already says PARK.md, `PARK.md sections A and B` for a list), checking each against the fact its sentence states. Use the check's corrections (for example the flume's 'each stage has three' is section 2.8, not 2.12). Every swap is one line for one line: add or remove no line, fence or blank line, and touch nothing inside the flume's documentation-check block, because other pages cite these pages by line. `git diff --numstat` per page must be equal counts (dam 13/13, flume 9/9, pit 1/1, sinkhole 7/7, islands 10/10, crown 9/9). "
            "(2) In `tests/unit/code_citations_case.gd`, widen `LINE_CITATION` by one alternation for `PARK\\\\.md(?::|#L)\\\\d+`, and put the text `PARK.md:73` into the `lines` plant string (for example after `x.gd#L5`) and `\"plant PARK.md:73\"` into its expected list in match order; the plant fails on the old rule. `HISTORY`, `CITING`, `SHAPES`, `MIN_CITATIONS` and every label stay. "
            "Leave, with reasons in the pull request: the optional section-heading check (PARK.md's section numbers have not moved); `wardens/swarm.md` (LEAD-330), whose banner marks it a historical built spec of 10 October 2026, so the Gate closes that lead; the 15 `PARK.md` line pointers in test comments and the one in `tools/blender/park/caverns.py` (16 in all); and the 38 other `.md` line pointers on the stage pages. Report those last two as one new lead. " + COMMENT_RULE
        ),
        done="`git grep -n -P 'PARK\\.md(?::|#L)\\d' -- sketches/core-loop/design-v3/park/stages` prints nothing; each page's numstat is equal counts as listed; the guard's plant fails on the old rule and the guard passes on the tree; no other label or expected value changed; only the six pages and the case file changed; every check passes.",
        flight=FLIGHT.format(own="You own the D10 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `park_schema_test`, `park_weather_test`, `park_park_islands_test` and `park_park_flume_test` if the plain call did not pick them. Also run `npm run check:docs` and `npm run check:project`.",
    ),
    "C18": dict(
        branch="entropy/c18-socket-group-constants",
        findings="The row `LEAD-326` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C18") + "\n\n"
            "**Why.** `GROUP_BY_KIND` in `src/experimental/arena_chunk_socket.gd` holds six raw socket group names, so the check that no two `*GROUP` constants hold the same group name never sees them. Nothing a player sees or hears changes.\n\n"
            "**The part, as the check settles it.** One commit. Declare six top-level constants, one line each (`const TRAVERSAL_RAIL_GROUP := &\"socket_traversal_rail\"`, and likewise `JUMP_PAD_GROUP`, `HARPOON_ANCHOR_GROUP`, `SETPIECE_TRIGGER_GROUP`, `COVER_SLOT_GROUP`, `SIGHTLINE_LANDMARK_GROUP`), and map each kind of `GROUP_BY_KIND` to its constant, keeping the StringName type and the dictionary order. No test reaches the group branch of `_resolve_socket_kind`, so prove the values equal mechanically before the commit: run the probe on the base before you edit, then on your branch; one direct `-s` probe (HOME set to a scratch folder) that prints `GROUP_BY_KIND` on the base and on your branch, the two outputs identical. Show the guard now sees the names: locally set one constant to `\"enemy\"` or `\"harpoon_anchor\"`, watch `unit_suite_test` fail 'no two *GROUP constants hold the same group name', and revert. Touch no scene's group list and no page. "
            "List as delete candidates in your report, without deleting them: the group fallback of `_resolve_socket_kind` with `GROUP_BY_KIND` (every tracked socket marker resolves through its metadata first) and the unread `arena_socket` scene group. LEAD-270 and LEAD-59 stay open: say so in the pull request. " + COMMENT_RULE
        ),
        done="`arena_chunk_socket.gd` declares the six constants and `GROUP_BY_KIND` maps to them; the probe prints the same dictionary on the base and the branch; the local guard plant fails `unit_suite_test`; no other file changed; every check passes.",
        flight=FLIGHT.format(own="You own the C18 file named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " Confirm with `npm run sketch:fast -- --dry-run --base " + BASE + "` that the plain pick holds `experimental_live_game_test`, `experimental_worlds23_and_bridge_test`, `experimental_monte_carlo_physics_test` and `slice3_highdraft_mind_perf_test`; after the baseline rewrite, `git diff` on `scripts/sketch-lint.baseline.json` must be empty; the extra call carries `--base` and `--base-check` and names them and `experimental_cross_pillar_test`, `experimental_vertical_setpieces_test` and `step5_smelter_setpiece_craft_test` if the plain call did not pick them.",
    ),
}
