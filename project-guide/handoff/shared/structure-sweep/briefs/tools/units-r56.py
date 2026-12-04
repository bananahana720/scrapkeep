"""Units of round 56, read by make-round.py. Each unit was scoped at `5cf175c1e` by a read-only scout and checked by a second read-only agent with the reusable `scope-round.js`; both are on one scope page per unit (`scope-r56-<unit>.md`). D11 swaps the last line pointers on the park stage pages for section names and widens the citation guard to any `.md` line pointer; C19 gives the game's screen key router a public name; T24 makes the Warden reach count see every reach on a line and gives two scans of `bmb_seams_case` planted controls; T25 sets the tree bot's child cap from its own time limit and makes a tree-picker change pick the tests that reach it; C20 moves the boss model loader down to `src/combat` and the intro card into its own file; C21 replaces seven string reaches and has_method probes of private names in `src/combat`."""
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
SCOPES_AT = "e19c5dcac71c7864f7c535ef00458a51d87e5b7a"
SCOPED_AT = "5cf175c1e"


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r56-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`. Your base is newer: unit K9 (`8352b061b`) since changed `src/combat/chaser.gd`, `dunk.gd`, `line_cutter.gd`, `prop_crew.gd`, `ultimate.gd`, `src/presentation/audio.gd` and `tests/unit/combat_helper_owners_case.gd`, and unit T26 (`2b755a333`) added one line to `tests/colour_cvd_test.gd`; find a line by its text, not its number. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = (
    "This round's units are in flight together, and each owns its files until it lands: "
    "D11 (the six stage pages under `sketches/core-loop/design-v3/park/stages/`, `tests/unit/code_citations_case.gd` and `tools/blender/park/caverns.py`); "
    "C19 (`src/game.gd`, `src/ui/screens.gd`, the tools and tests that call the game's `_screen_key`, the formal replay script and the four pages the scope names); "
    "T24 (`tests/unit/bmb_seams_case.gd`); "
    "T25 (`tests/tree_bot_test.gd`, `tests/seed_replay_test.gd`, `scripts/sketch-fast.mjs`, `scripts/ci/selection-mutation.test.mjs`); "
    "C20 (`src/boss/boss_model.gd`, which moves to `src/combat/`, the new `src/boss/boss_card.gd`, every file that loads the model, `tests/boss_owners_test.gd` and the pages the scope names); "
    "and C21 (`src/combat/counter.gd`, `flail.gd`, `gap_net.gd`, `kest_kit.gd`, `warden_swarm.gd`, `src/build/item_effects.gd`, `src/combat/grapple_mutations.gd`, `src/combat/consumable_runtime.gd`, `PRIVATE_PROBES_LEFT` in `tests/unit/combat_helper_owners_case.gd` and the count map in `tests/unit/world_reach_ins_case.gd`). "
    "Two units share one page: `sketches/core-loop/CONTRACTS.md`, where C19 changes only the line that names `_screen_key` and C20 only the sentence that names `boss_model.gd`; the lines are far apart, git merges them cleanly, and this sharing is allowed. No other file is shared. {own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes or renames entries as your brief says; never edit that file by hand. "
    "If another unit lands before you finish, merge the landed tip of `origin/entropy/gate` into your branch and rerun your checks before your report."
)

UNITS = {
    "D11": dict(
        branch="entropy/d11-stage-page-md-pointers",
        findings="The row `LEAD-345` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("D11") + "\n\n"
            "**Why.** The six stage pages still carry 38 line pointers into other pages (and 4 bare follow-on numbers), half of them already pointing at the wrong line and two into a page deleted on 23 November; the citation guard refuses only a `PARK.md` line pointer.\n\n"
            "**The parts, as the check settles them.** Pages first, guard second, so the guard lands green. "
            "(1) to (3): the scope's parts 1 to 3, swapping each pointer for the section, item or gem it means, with the check's correction for the 'swarm never enters the band' pointers on the pit and sinkhole pages (SOUND-STORY.md section 7, W5 audio, not weaving item 3). Delete both dead `design-v3/HANDOFF.md` pointers and keep the rest of their sentence. Keep every symbol citation on an edited line intact, touch nothing inside a JSON block, and leave the HISTORY `.gd` tokens and the bare log-line references on the sinkhole page as they are. "
            "(4) the scope's part 4: widen `LINE_CITATION`'s last alternative to any `.md` line pointer (the `-` inside the class), and add the two plant tokens and their expected entries in match order; the plant fails on the old rule. "
            "(5) you edit the one docstring line of `tools/blender/park/caverns.py`, as the scope's part 5 says (`PARK.md section 13, item 3`), since no later slice reaches that file; a `.py` docstring is outside the comment judge's file kinds, so this is not an added or reworded judged comment. "
            "Leave, with reasons in the pull request: the 15 `PARK.md` line pointers in test comments (the tests' comment slices remove them) and every `.md` line pointer in code, data and other pages. Report those as one new lead with the scope's counts. " + COMMENT_RULE
        ),
        done="`git grep -n -P '\\.md(#L\\d+|:\\d+)' -- sketches/core-loop/design-v3/park/stages` prints nothing and the bare follow-on numbers are gone; no `HANDOFF.md` pointer is left; the widened guard's plant gives its seven tokens and fails on the old rule; `found` still equals `HISTORY` and `MIN_CITATIONS` holds; no other label or expected value changed; only the six pages, the case file and `caverns.py` changed; every check passes.",
        flight=FLIGHT.format(own="You own the D11 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `park_schema_test`, `park_weather_test`, `park_park_islands_test` and `park_park_flume_test` if the plain call did not pick them. Also run `npm run check:docs` and `npm run check:project`.",
    ),
    "C19": dict(
        branch="entropy/c19-public-screen-key",
        findings="The row `LEAD-341` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C19") + "\n\n"
            "**Why.** The game's screen key router `_screen_key` in `src/game.gd` is private, yet `src/ui/screens.gd`, two tools, the formal replay script and 36 tests call it, because tests cannot reach it through `_input`. A public name says it is the entry, and nothing a player sees or hears changes.\n\n"
            "**The part.** One commit, built by a codemod you write and paste into the pull request (a short `node` or `perl` script over an explicit file list; never `sed -i` over a glob). Rename `func _screen_key` to `func screen_key` and move every caller in the same commit, with the lookbehind `(?<![A-Za-z0-9])_screen_key\\b` so `pad_screen_key` is never touched. The file list is scoped by path as the check says (`sketches/core-loop/src`, `tests` and `tools`, `sketches/core-loop/CONTRACTS.md` and `.agents/skills/scrapkeep-verify-formal`, about 45 files), and it never includes a page in `scripts/ci/dated-records.json` or `pool.tsv`. The formal model's `RunFlow.tla` and `coverage.md` take the new name in the same commit, because `node --test scripts/gate/model-receipts.test.mjs` fails otherwise; run it by hand, as neither `sketch:fast` nor the pre-push hook does. Do not add a sync history line to `coverage.md`; the Gate owns it. Rename the name in `lessons.md` too if it names the function, so only records keep the old name. Five comment lines hold the old name, and the Gate rules on each: the trailing `\\*` comment on the line of `RunFlow.tla` that cites the function is a citation `model-receipts.test.mjs` reads, so the codemod renames it in place, as an allowed exception to never rewording a comment; in `tests/camp_menu_generic_sounds_test.gd`, `tests/input_pad_menus_test.gd`, `tests/ui_ending_screen_test.gd` and `tests/ui_pause_menu_test.gd`, delete by hand, before the codemod runs, the whole comment block that holds the name (never a `# smoke:` header line), so no sentence is left cut in half; list each deleted block in the pull request. " + COMMENT_RULE
        ),
        done="`git grep -n -P 'func\\s+screen_key'` prints only `src/game.gd`; `git grep -c -P '(?<![A-Za-z0-9])_screen_key\\b'` prints only the dated record pages and `pool.tsv` the check names; `pad_screen_key` lines are unchanged; the codemod is in the pull request; `model-receipts.test.mjs` passes; no check label, expected value or behaviour changed; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the C19 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " `src/game.gd` is a hub, so the plain call defers many tests: make one plain call, then a single extra call with `--base` (the base, or the tip you merged), `--base-check` and every changed test the plain call did not run. Plant nothing. Also run `node --test scripts/gate/model-receipts.test.mjs`, `npm run check:docs`, `npm run check:project` and `npm run check:skills`.",
    ),
    "T24": dict(
        branch="entropy/t24-bmb-seams-plants",
        findings="The rows `LEAD-343` and `LEAD-334` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T24") + "\n\n"
            "**Why.** The Warden reach pattern in `tests/unit/bmb_seams_case.gd` counts one reach per line, so a second reach on an allowed line passes (6 reaches go uncounted today), and `_check_explicit_setters` and the closed reach-in scan have no planted control, so a pattern that finds nothing would pass on two empty lists.\n\n"
            "**The parts, as the check settles them.** One commit per part, all in `tests/unit/bmb_seams_case.gd`: the scope's parts 1 to 3. The Gate approves, as an exception to hard limit 1, `WARDEN_ALLOWED` and the `WARDEN_PLANT` expected list growing because the scan now reads more: before you pin, recount the reaches per line on your real base with a direct probe, and name each new reach by file and function in the pull request. Every plant a scan over `res://tests` reads splits its token with string concatenation; `CLOSED_PLANT` needs no split. Keep `_strip_comment` and the setter round-trip checks; delete only what the scope's part 2 replaces. Prove each plant: revert the reach pattern to the line-anchored form, drop `opened_items` from the setter pattern and drop `_rest` from the closed pattern, one at a time in a direct probe, and show each plant check fail; revert each before you commit. In the pull request, say that the continued match also counts a reach in a trailing comment on a code line, and that none is in the tree. " + COMMENT_RULE
        ),
        done="The reach scan counts every Warden charge reach on a line and `WARDEN_ALLOWED` pins the new reaches by file; the extended Warden plant passes on the new pattern and fails on the old; the setter check and the closed reach-in scan each have a planted control that fails when its pattern is blinded; no check was loosened; no comment added; only `tests/unit/bmb_seams_case.gd` changed; every check passes.",
        flight=FLIGHT.format(own="You own the T24 file named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + " `unit_suite_test` runs this case in every plain call; no extra call is needed unless the plain call defers it.",
    ),
    "T25": dict(
        branch="entropy/t25-tree-bot-cap-and-picks",
        findings="The rows `LEAD-342` and `LEAD-313` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T25") + "\n\n"
            "**Why.** `tests/tree_bot_test.gd` gives each child run a 110 s cap that children already take 106 to 122 s against on a 4-core runner, so a busy machine fails it on time alone; and a change to `tools/bot_tree_picks.gd` alone picks none of the four tests that reach it through `tools/bot_driver.gd`.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-342: the scope's part 1 with the check's numbers: all six children in one wave under a 240 s cap, the test's line 1 header replaced by the scope's `# smoke: solo timeout=360s (six bot children at once at a fixed 90 fps)` (never keep the old parenthetical, which becomes false), and `_parallel` deleted (search `\\b_parallel\\b` in that file only; `set_parallel(` elsewhere is unrelated); the only prose comment change allowed is the scope's cut of the comment line that ends at 'the ticks are the real game\'s.' and the deletion of the two lines after it; if the readings in (4) do not fit, use the scope's fallback (keep `_parallel`, cap 300 s divided by the waves). The cap is a hang guard; the game's own tick limit bounds a run, which the pull request says, citing the B12 landing note and LEAD-342. "
            "(1b) the check's part: `tests/seed_replay_test.gd` gains `# smoke: solo timeout=300s` as line 1 and `TIMEOUT_S` 240.0, deleting nothing else, because part 2 puts it on CI for the first time. "
            "(2) LEAD-313: the scope's part 2, one `PATH_RULES` entry in `scripts/sketch-fast.mjs` right after 'bot driver parts'. "
            "(3) the scope's part 3: one case in `scripts/ci/selection-mutation.test.mjs` that asserts the four tests are picked at tier 0, shown failing with the rule removed. "
            "(4) Evidence: Mac direct runs of both changed tests at the base and the head, three idle and two under load, with HOME set to a scratch folder, keeping each seed's and each launch's seconds; and three CI readings of this pull request (rerun the Godot job twice), accepting only if every `tree_bot_test` total is 300 s or less and every `seed_replay_test` total 200 s or less. The two line-1 changes are `# smoke:` headers tools read; the pull request says the one shortened prose line in `tree_bot_test.gd` adds no words. " + COMMENT_RULE
        ),
        done="`tree_bot_test` runs its six children under the new cap within its header's limit; `seed_replay_test` is solo under its new cap; a change to `tools/bot_tree_picks.gd` picks `late_offer_test`, `tree_bot_test`, `bot_cadence_band_test` and `seed_replay_test` at tier 0 and the new node case fails without the rule; the Mac and CI readings are in the pull request and inside the limits above; no check label or expected value changed; no comment added; only the four files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the T25 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The plain call picks both changed tests; the extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `late_offer_test` and `bot_cadence_band_test`. Also run `node --test scripts/ci/selection-mutation.test.mjs scripts/sketch-fast.test.mjs`, `npm run lint:js` and `node scripts/ci/format-changed.mjs --base origin/entropy/gate`, each Node run with a time limit.",
    ),
    "C20": dict(
        branch="entropy/c20-boss-model-to-combat",
        findings="The row `LEAD-320` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C20") + "\n\n"
            "**Why.** `src/boss/boss_model.gd` is half model loader and half boss intro card, and `src/combat/mind_hand.gd` loads it, a combat file loading a boss-layer file (one lint L20 entry). Moving the loader down to `src/combat` and the card into its own boss-layer file removes that entry; nothing a player sees or hears changes, and the card keeps its layer 40 and its 0.45 s fade.\n\n"
            "**The parts, as the check settles them.** One commit for the whole move, and this wins over the general rule of one commit per part, because a partial commit leaves preloads and card calls pointing at a missing file: the scope's parts 1 to 6 with every correction in the check (the cut lines, `git mv` before any edit with nothing added to the moved file, the unindented `BossCard` preloads in `mind_dress.gd` and `waking_dress.gd`, the `boss_card.gd.uid` made by running `HOME=$PWD/artifacts/local/mac-home node scripts/import-stamp.mjs import` again after you create the file, and committed, `colour_meanings.gd`, and the owner-path follows in `tests/boss_owners_test.gd`, which loosen no check). Keep the file name `boss_model.gd`. "
            "The Gate approves deleting, in the same commit, what the move leaves unused: the unused `BossModel` preload in `src/presentation/flourish_cues.gd` and the two unread card constants in `src/boss/mind_dress.gd`; confirm each has no reader before you delete it. Leave the comment pointer in `tests/rig_loop_seam_test.gd` as it is (the tests' comment slices remove it). In the pull request, quote both card values, give the rename's similarity, and say that lint L20 shrinks by one entry: the `mind_hand -> boss_model` entry goes, and the two presentation entries move down with the file. " + COMMENT_RULE
        ),
        done="`src/combat/boss_model.gd` is a rename of the old file with no card code; `src/boss/boss_card.gd` holds the card constants and the six card functions byte for byte, with a tracked `.uid`; no file loads `res://src/boss/boss_model.gd`; the lint baseline loses `combat/mind_hand.gd -> boss/boss_model.gd` and renames the two carried entries, and nothing else in it changes; the owner checks follow the move without loosening; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the C20 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `boss_owners_test`, `boss_bughunt_test`, `boss_clip_isolation_test`, `anim_tell_fit_test`, `colour_meanings_test`, `rig_loop_seam_test` and every other test that loads the model if the plain call did not pick them. Also run `npm run check:docs`.",
    ),
    "C21": dict(
        branch="entropy/c21-combat-private-reaches",
        findings="The rows `LEAD-307`, `LEAD-270` and `LEAD-198` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C21") + "\n\n"
            "**Why.** `src/combat` reaches into private members by string name 17 times (the guard in `tests/unit/world_reach_ins_case.gd` pins the counts) and probes eight private names with `has_method` (`PRIVATE_PROBES_LEFT` in `tests/unit/combat_helper_owners_case.gd`); the scope's slice clears seven reaches and three probes whose owner already has, or can take, a public name. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per owner, in the scope's order, with the check's corrections. For the flail's stagger probe, take the check's plan: `flail.gd` calls the public `stagger()` that `Counter` already has, and `counter.gd`'s `_stagger`, its wrapper and `swatter.gd` stay as they are, because `tests/enemy_swatter_asset_test.gd` pins swatter's source text. Before every rename, search the tests for escaped source text (`\\\\t_name`) as well as the lookbehind form, because source pins store code as escaped strings. In `combat_helper_owners_case.gd` change only `PRIVATE_PROBES_LEFT`, sorted, to the five entries the check lists; lower the counts in `world_reach_ins_case.gd` to the scope's map. Skip the scope's optional pin attempt in `tests/highdraft_roster_test.gd`. Leave `bake_warm.gd`'s `_parts` (LEAD-270 waits for its own unit), `rivet_kit.gd`'s `_on_slammed`, and `tests/unit/bmb_seams_case.gd`. Report, without fixing it, the `cancel_attack` probes in `consumable_runtime.gd` that nothing defines. " + COMMENT_RULE
        ),
        done="`git grep -n -P '(?<![A-Za-z0-9_])_(just_struck|tear|held_parts)(?![A-Za-z0-9_])' -- sketches/core-loop/src/combat sketches/core-loop/src/build` prints nothing; `git grep -n -P 'has_method\\(\"_stagger\"|\\._stagger\\(' -- sketches/core-loop/src/combat/flail.gd` prints nothing; `tree_pick.gd`'s own `_held_parts()` is untouched; the two guards pin the lowered counts and the five probes; no check was loosened; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the C21 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `enemy_swatter_asset_test`, `w47_e2_swatter_boom_tender_netcaster_jolt_layer_test` and every test the scope lists for the changed owners if the plain call did not pick them.",
    ),
}
