"""Units of round 54, read by make-round.py. Each unit was scoped at `42dcc1af3` by a read-only scout and checked by a second read-only agent; both are on one scope page per unit (`scope-r54-<unit>.md`). K7 gives the contact kinds one home and deletes special-cue fallbacks that can never run; K8 moves the dam's charge catch-up into the Warden and widens the Warden reach guard; G41 makes the fast check follow tests that load a test naming the changed file and deletes five hand-written headers; G42 fixes three edges of the reset lint's call binding, the smoke marker's column in the token diff and an empty-list pass in a reach-in check; T22 fixes four small test defects."""
import pathlib
import runpy

_R45 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r45.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
_R48 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r48.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R45["COMMON"]
POOL = _R45["POOL"]
EXTRA = _R45["EXTRA"]
KNOWN_REDS = _R48["KNOWN_REDS"]
COMMENT_RULE = _R48["COMMENT_RULE"]
SCOPES_AT = "c768b9c46c527d6584403575d5d3d34aa2c404f5"
SCOPED_AT = "42dcc1af3"
ZSH = " In zsh, write `${T}:path` with braces in every `git show` and `git grep`; `$T:s...` is read as a zsh modifier and silently shows the wrong file."
SLOTS = (
    " Put `SMOKE_SLOTS=3` in front of every `npm run sketch:fast` call (`SMOKE_SLOTS=3 npm run sketch:fast -- ...`). On 4 December 2026 the Gate raised this Mac's shared machine slots from 2 to 3, because writers waited about an hour for a slot; each run's test width already shrinks with the machine's load. "
)


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r54-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`; your base also holds units K6, D9, V10 and C17 and records 89, so `git diff --stat {SCOPED_AT} " + BASE + "` shows what moved since. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = (
    "Other units are in flight, and each owns its files until it lands: "
    "unit B12, back with its writer (`tools/bot_driver.gd`, the new `tools/bot_tree_picks.gd`, `tools/bot_run.gd`, `tools/self_play.gd`, `tools/alpha_capture.gd`, `tests/trees/tree_bot_run.gd`, `tests/tree_bot_test.gd`, `tests/late_offer_test.gd`, `tests/bot_cadence_band_test.gd`, `scripts/challenge/gates-lib.test.mjs`); "
    "unit G43, in review (`scripts/structure-sweep.mjs`, `scripts/structure-sweep.test.mjs`); "
    "and this round's units K7 (`src/combat/combat.gd`, `grapple_mutations.gd`, `dispatcher.gd`, `foreman.gd`, `linker.gd`, `splitter.gd`, `src/combat/README.md`, `src/presentation/juice.gd`, `player_fx.gd`, `src/ui/first_steps.gd`, `tests/doubles/boss_spawner_double.gd`, `tests/test_tool_owners_test.gd`, `tests/unit/impact_table_case.gd`, `tests/unit/combat_helper_owners_case.gd`, `tests/dig_combat_test.gd`), "
    "K8 (`src/combat/warden.gd`, `src/combat/warden_reactor.gd`, `tests/warden_ratchet_test.gd`, and the Warden reach block of `tests/unit/bmb_seams_case.gd`), "
    "G41 (`scripts/sketch-fast.mjs`, `scripts/sketch-fast.test.mjs`, `scripts/ci/selection-mutation.test.mjs`, and the header lines of `tests/sound_own_recipes_test.gd`, `tests/boss_lead_line_brindle_test.gd`, `tests/boss_lead_line_brindle_ram_test.gd`, `tests/boss_lead_line_miniboss_test.gd`, `tests/boss_weak_crew_record_test.gd`), "
    "G42 (`scripts/sketch-lint.mjs`, `scripts/sketch-lint.test.mjs`, `scripts/token-diff.mjs`, `scripts/token-diff.test.mjs`, `scripts/strip-comments.test.mjs`, the one `check:token-diff` row of `CONTRIBUTING.md`, and the one line after the `candidates` line of `_check_closed_reach_ins` in `tests/unit/bmb_seams_case.gd`) "
    "and T22 (`tests/attack_budget_test.gd`, `tests/fub_enemy_materials_test.gd`, `tests/anim_tell_fit_test.gd`, `scripts/lib/git.test.mjs`). "
    "K8 and G42 both edit `tests/unit/bmb_seams_case.gd`, at lines far apart; whichever lands second merges the first cleanly. "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "K7": dict(
        branch="entropy/k7-contact-kinds-and-cue-fallbacks",
        findings="The rows `LEAD-319`, `LEAD-323` and `LEAD-315` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("K7") + "\n\n"
            "**Why.** The list of contact kinds (stomp, ram, slam) has four copies, in `combat.gd`, `boss_attacks.gd`, `juice.gd` and `player_fx.gd`, and two callers read it off an object (`combat.CONTACT_KINDS`, `spawner.CONTACT_KINDS`); five special-cue fallbacks emit `special_tell(\"tell\")` on a branch that can never run, against the rule in `CONTRACTS.md`'s \"Special cues\"; and one README phrase is wrong. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per part; the check's commit grouping binds. "
            "(1) LEAD-319: `BossAttacks.CONTACT_KINDS` in `src/combat/boss_attacks.gd` is the one home. Delete the copies in `combat.gd`, `juice.gd`, `player_fx.gd` and `tests/doubles/boss_spawner_double.gd`; every reader, including `combat.gd`'s own inline `[\"stomp\", \"ram\", \"slam\"]` literal, `grapple_mutations.gd`'s two reads and `first_steps.gd`'s read off the spawner, reads `BossAttacks.CONTACT_KINDS` through a `const BossAttacks := preload(...)`. In `combat.gd` put that preload where `const CONTACT_KINDS` stood, so no later line moves. Delete `test_tool_owners_test.gd`'s equality check of the two copies in the same commit as the double's copy. `impact_table_case.gd` reads `BossAttacks` and drops its `Juice` preload if nothing else uses it. Keep `warden.gd`'s two-kind list and `player_fx.gd`'s `LAUNCH_KINDS` (different facts). "
            "(2) The guard, as the check's better plan gives it: one name-based check in `tests/unit/combat_helper_owners_case.gd` that `const CONTACT_KINDS` is declared only in `src/combat/boss_attacks.gd` and `src/combat/warden.gd` over `res://src`, `res://tests` and `res://tools`, and one check that no `<object>.CONTACT_KINDS` read remains. Do not add the value-pattern ratchet. Plant each and show it fail. The guard scans `res://tests`, so it reads its own file: every committed plant string must keep the name split (`\"combat.\" + \"CONTACT_KINDS\"`, `\"const \" + \"CONTACT_KINDS\"`), as unit K8 does for its plants, so neither the guard nor the done searches below find a line in `combat_helper_owners_case.gd`. "
            "(3) LEAD-323: the four cue path constants (`dispatcher.gd`'s and `foreman.gd`'s `SPECIAL_CUES`, `linker.gd`'s and `splitter.gd`'s `CUES`) are replaced in place by `const SpecialCues := preload(\"res://src/combat/special_cues.gd\")`, so `foreman.gd`'s `HORN_LEAD`, `dispatcher.gd`'s `WARN` and `splitter.gd`'s `POP_DELAY` keep their lines (unit T22 cites them). Each fallback becomes a plain `SpecialCues.tell(self)`; `Dispatcher`'s two caching statics and their getter go; `Dispatcher.warm_shared()` stays, losing only its cue line. Keep every `signal special_tell` declaration and add no `@warning_ignore`. Add the scope's guard that no `special_tell.emit(\"tell\")` remains in `src`. "
            "(4) `tests/dig_combat_test.gd`: delete the stale comment about the merged mast cache whole; leave the label's text unchanged, since a label may not change, and report its stale wording as a lead. "
            "(5) LEAD-315: `src/combat/README.md` says \"with the synergies' counts\", and its `boss_attacks.gd` row also names the contact kinds. "
            "In the pull request, say that `combat.gd` and `grapple_mutations.gd` are files the formal models cover and that no model changes, since combat's queues are untouched. Report as a new lead the six inline contact-kind literals in other files and the three lists the check says need their own same-fact decision, and whether the home belongs in `src/movement/contact.gd`. " + COMMENT_RULE
        ),
        done="`git grep -n -P 'const\\s+CONTACT_KINDS' -- sketches/core-loop` prints only `boss_attacks.gd` and `warden.gd`; `git grep -n -P '\\w\\.CONTACT_KINDS' -- sketches/core-loop/src sketches/core-loop/tools sketches/core-loop/tests` prints only `BossAttacks.CONTACT_KINDS` reads; `git grep -n -F 'special_tell.emit(\"tell\")' -- sketches/core-loop/src` prints nothing; none of these searches prints a line of `combat_helper_owners_case.gd`; each new guard fails on a plant; the lint lists only lose `Dispatcher`'s two statics; no comment added; only the files named above and `scripts/sketch-lint.baseline.json` (rewritten by the tool) changed; every check passes.",
        flight=FLIGHT.format(own="You own the K7 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " `unit_suite_test` and `test_tool_owners_test` always run in the plain call. The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `dig_combat_test`, `enemy_dispatcher_test`, `enemy_foreman_test`, `enemy_splitter_test`, `enemy_linker_test`, `grapple_muts_test`, `player_fx_test` and `special_audio_test` if the plain call did not pick them. Because `src/combat/README.md` changes, also run `npm run check:project`.",
    ),
    "K8": dict(
        branch="entropy/k8-warden-charge-catch-up",
        findings="The row `LEAD-314` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("K8") + "\n\n"
            "**Why.** `warden_reactor.gd` works out the dam Warden's charge catch-up from the Warden's private `_charge_time`, `_charge_len` and pulse clock, so the Warden's charge state is written from outside its file; and W12's Warden reach guard covers `_charging` but not `_charge_time` or `_charge_len`. Nothing a player sees or hears changes: the result is bit-identical.\n\n"
            "**Gate ruling.** The scope's plan stands: no charge object, no test-only setters, and `player_fx_test`'s reach into `WeaponDriver` and `bot_driver.gd`'s `sheet._face_heading` stay out of this unit (they stay in LEAD-314 as left items). Do the scope's parts 1 and 2 only.\n\n"
            "**The parts, as the check settles them.** One commit per part, in this order. "
            "(Pin first) Settle work order 3 as the check says: on a scratch copy delete the catch-up line in `warden_reactor.gd` and run the five tests the check names; if one goes red, name it in the pull request as the pin, and if all stay green, add the check's small pin to `tests/warden_ratchet_test.gd` before part 1; inside `Held`, set `_charge_len = pulse_telegraph(stage)` (unprefixed) next to `_charging = true`, so the pin reads the same charge length before and after part 1. "
            "(2, committed first) Widen W12's Warden reach guard in `tests/unit/bmb_seams_case.gd` to all three charge fields, with the per-file allowance the check measured (including `warden_reactor.gd: [\"charge_time\"]` for now) and plant lines that keep the field names split (`\"_\" + \"charge_time\"`). "
            "(1) One public Warden call, named for what the reactor wants (the check gives `carry_clock_into_charge()`), placed after `set_pulse_clock()`, with the body the check gives; `warden_reactor.gd` calls it in place of its arithmetic and drops the `warden_reactor.gd` entry from the allowance in the same commit. In `tests/warden_ratchet_test.gd`, the `Mount` stand-in loses `var _charge_time`, `pulse_clock()` and `cycle_now()` (confirm nothing else calls them) and gains a no-op `carry_clock_into_charge()`. "
            "Say in the pull request how each scan check fails on an empty read or a pattern that does not compile, and list the stand-in audit the check gives. Rename the unused `seconds` parameter as the check says. Do not change the label of `bmb_seams_case`'s `Warden exposes ...` check. " + COMMENT_RULE
        ),
        done="`git grep -n -P '_charge_(time|len)' -- sketches/core-loop/src/combat/warden_reactor.gd` prints nothing; the widened guard's allowance holds and its plant fails without the fix; the dam's charge timings are unchanged (the pin or the named existing test shows it); no check label or expected value changed except the guard's allowance, its plant lines and the plant control's expected list (from the two names to the four in plant order); no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the K8 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `warden_ratchet_test`, `warden_reactor_test`, `park_reactor_rhythm_test`, `park_reactor_sheet_test`, `telegraph_timing_reactor_test`, `dam_gates_test` and `warden_hook_test` if the plain call did not pick them. Also run `node scripts/ci/format-changed.mjs --base origin/entropy/gate`.",
    ),
    "G41": dict(
        branch="entropy/g41-test-reader-picks",
        findings="The rows `LEAD-312`, `LEAD-229` and `LEAD-318` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G41") + "\n\n"
            "**Why.** The fast check does not pick a test that reaches a changed file only by loading another test that names it, so five tests carry hand-written header lines to be picked; and the timing-row proof covers only top-level tests. Nothing a player sees or hears changes.\n\n"
            "**Gate ruling.** Take the check's option C: ship the scope's variant as written, delete the five headers, and accept the loss the check measured (32 tier-2 picks, each the child of a parent test that is still picked, and four tests that stop naming `src/game.gd` directly, with the four chosen canaries unchanged). Do not add the option D reader walk. LEAD-318 needs no code change, as the scope says; say why in the pull request.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-312: one private walk in `scripts/sketch-fast.mjs` that follows top-level tests loading a test that names the changed file, with the scope's tests in `scripts/sketch-fast.test.mjs` and `scripts/ci/selection-mutation.test.mjs`. A new unit case whose changed file is under `src/` needs the folder guard in its `files({...})` (as the existing guard cases do), which also picks `tests/folder_guard_test.gd` at tier 0, so its \"unrelated test is not picked\" assertion names some other test. "
            "(2) Delete the five hand-written headers the walk replaces, and in the same commit delete whole the old comment in `tests/boss_weak_crew_record_test.gd` that explains its header and repeats its paths (lines 7 to 10 at the base), since it is false once the header goes; `node scripts/sketch-fast.mjs --comment-readers` must still report 18 of 1617 afterwards. Do this in the same commit as a real-tree assertion (or the pull request's evidence) that over every single-file change no pick at tier 0 or tier 1 is lost and no tier-0 pick is gained. Report the before-and-after comparison: picks lost by tier, picks gained by tier, tier-0 gains (must be 0), and `canaries(buildIndex(...), timings)` before and after. "
            "(3) LEAD-229: the timing-row proof covers every change that is not a top-level test, as scoped. "
            "Say in the pull request that this unit does not close B12's lead (a change to `tools/bot_tree_picks.gd` reaches its tests only through `tools/bot_driver.gd`, a middle that is not a test). The lint lists have no entry for the five tests and must not change. " + COMMENT_RULE
        ),
        done="A change to `tests/support/source_scan.gd` picks `sound_own_recipes_test`; the five header lines are gone; the comparison shows no tier-0 or tier-1 pick lost and no tier-0 pick gained; the timing-row proof covers every non-top-level change; no existing test's expected value changed except where the scope names it; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the G41 files named above."),
        checks=NODE_CHECKS.format(node_exception=", except one plain call of `SMOKE_SLOTS=3 npm run sketch:fast -- --base " + BASE + "` after your last commit, because the five tests' header lines change: it runs those tests at tier 0, among them three 300-second smoke tests and the solo `boss_weak_crew_record_test`, so make exactly one call", base=BASE) + SLOTS + KNOWN_REDS + " Also run `node --test scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs scripts/gate/gate.test.mjs` (the gate test covers the carry walk; there is no `carry.test.mjs`). Give each long Node run a time limit.",
    ),
    "G42": dict(
        branch="entropy/g42-reset-lint-edges-and-smoke-column",
        findings="The rows `LEAD-325`, `LEAD-316` and `LEAD-322` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G42") + "\n\n"
            "**Why.** The reset lint's call binding credits a callee that reassigns its own parameter, can match an inner class's function of the same name, and shortens `if false else` inside a nested ternary; the token diff keeps a `# smoke:` marker at any column of a file's first five lines while the comment judge keeps it only at column 0; and the `src` reach-in check in `bmb_seams_case.gd` passes on an empty candidate list. Nothing a player sees or hears changes.\n\n"
            "**Hard limit 1, narrowed.** LEAD-316 changes the token diff's behaviour on purpose: a `# smoke:` marker off column 0 is no longer a pragma. So `scripts/strip-comments.test.mjs`'s refusal case gets the check's new input (`t.mjs` with `export const x = a-/* c */-b;`) and its three new expected lines; the test keeps its purpose, a refused strip. Hard limit 1's rule against editing an expected value is waived for exactly that case, the `token-diff.test.mjs` title the scope retitles, and the right-hand inner-class case, which goes from a finding on the base to none after the fix.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-325, in `strictResets` of `scripts/sketch-lint.mjs`: the scope's trial fix (bind only the value, skip a parameter target unless `.clear()`, remap the target to its argument, match the outermost ternary only, and anchor the parameter regex at `^${declMods}func`), with the scope's planted controls in `scripts/sketch-lint.test.mjs`. The raw lint findings on the tree must stay byte-identical. "
            "(2) LEAD-316: the one-condition change in `lexGd` (`line <= 5 && (i === 0 || text[i - 1] === \"\\n\")`), its control, and the refusal case above; update `CONTRIBUTING.md`'s `check:token-diff` row to say column 0 of lines 1 to 5. "
            "(3) LEAD-322: insert `t.eq(candidates, allowed['._rest'])` (in the file's own syntax) directly after the `candidates` line of `_check_closed_reach_ins` in `tests/unit/bmb_seams_case.gd`; say in the pull request that it pins the list to exactly `dispatcher.gd`, `flail.gd` and `foreman.gd`, so a unit that removes a `._rest` writer must shrink it. Write it with the scope's label: `t.eq(\"the src reach-in scan finds exactly the allowed ._rest writers\", candidates, allowed[\"._rest\"])`. Show the empty-pattern control by hand and record it in the pull request; do not commit it: append `XYZ` after the pattern's closing group (not as a new alternative, which would still match the three files), so nothing in `src` matches, and run `tests/unit/bmb_seams_case.gd` once before and once after adding the assertion through a direct `-s` SceneTree probe with `HOME` set to a scratch folder under `artifacts/local/`; then revert the plant. That probe is the one Godot run this unit allows besides the plain call below. "
            "Report as new leads, not fixes: the reset lint credits a parameter that shadows a static of the same name through its unbound first pass; `_check_explicit_setters` in `bmb_seams_case.gd` has no planted control for its pattern; and the loose `assigned` match and the parameter regex's `[^)]*`. " + COMMENT_RULE
        ),
        done="Each planted control flips as the scope and check say; the raw lint findings on the tree are unchanged and `scripts/sketch-lint.baseline.json` is unchanged; a `# smoke:` off column 0 counts as a comment and one at column 0 of lines 1 to 5 stays a pragma; the reach-in check fails on an empty candidate list; no expected value changed beyond the three named above; no comment added; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the G42 files named above."),
        checks=NODE_CHECKS.format(node_exception=", except one plain call of `SMOKE_SLOTS=3 npm run sketch:fast -- --base " + BASE + "` after your last commit, because `tests/unit/bmb_seams_case.gd` changes (`unit_suite_test` runs it in every plain call), and the two direct probes of the empty-pattern control that part 3 describes", base=BASE) + SLOTS + KNOWN_REDS + " Also run `node --test scripts/sketch-lint.test.mjs scripts/token-diff.test.mjs scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs`. Give each long Node run a time limit.",
    ),
    "T22": dict(
        branch="entropy/t22-test-header-and-bounds-fixes",
        findings="The rows `LEAD-324`, `LEAD-321` and `LEAD-317` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T22") + "\n\n"
            "**Why.** Two comment lines in `tests/attack_budget_test.gd` describe checks that moved; `tests/fub_enemy_materials_test.gd` stops with a script error on an empty read instead of failing by name; label strings in `tests/anim_tell_fit_test.gd` cite source line numbers that are already wrong; and the kill test in `scripts/lib/git.test.mjs` has a SIGTERM bound that overlaps its SIGKILL case and no upper bound on the kill time. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) LEAD-324: delete the two stale comment lines in `attack_budget_test.gd` whole. "
            "(2) LEAD-324: `fub_enemy_materials_test.gd` reads through `SourceScan.search` (keep `var found := ...` so it stays typed) and fails by name with one new check when a body names no model; plant `no_such_enemy` and run the unchanged test under `timeout 120`, recording whether it errored or hung, then show the fixed test exiting 1 with the two named failures; revert the plant. That plant run is the evidence for this case, and no new committed test is expected for it. Put the hand run in a small script file under `artifacts/local/` (set `HOME`, `GODOT_BIN` and the `timeout 120` there), since a variable set and used in one shell line is not allowed. "
            "(3) LEAD-321: drop every `:NN` line suffix from the source strings in `anim_tell_fit_test.gd`'s labels and data, keeping the file names and constant names; the `KNOWN` key `enemy_dispatcher tell covers` and its value stay byte-identical, and check ids never include the source string. Leave the comment cites and the out-of-place line the check names; report them as leads. "
            "(4) LEAD-317: the check's exact block in `git.test.mjs` (the SIGTERM bound `ms < limit + grace - early`, and an upper bound `ms < limit + 2 * grace` on the kill), shown failing against the mutant the check names. Format with `node scripts/ci/format-changed.mjs --write scripts/lib/git.test.mjs`, never prettier. " + COMMENT_RULE
        ),
        done="`git grep -c -P '\"[^\"#]*\\.(gd|py):\\d' -- sketches/core-loop/tests/anim_tell_fit_test.gd` prints nothing; the fub plant fails by name; the git test's bounds are disjoint and bounded and fail on the mutant; the two stale comment lines are gone; no check label changed except by losing a `:NN` suffix; no comment added or changed; only the files named above changed; every check passes.",
        flight=FLIGHT.format(own="You own the T22 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call carries `--base` (the base, or the tip you merged) and `--base-check` and names `attack_budget_test`, `fub_enemy_materials_test` and `anim_tell_fit_test` if the plain call did not pick them. Also run `node --test scripts/lib/git.test.mjs scripts/sketch-lint.test.mjs` (the lint test imports the git test) and `node scripts/ci/format-changed.mjs --base origin/entropy/gate`.",
    ),
}
