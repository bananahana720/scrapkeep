"""Units of round 60, read by make-round.py. Each unit was scoped at `bf1dd2847` by a read-only scout and checked by a second read-only agent with the reusable `scope-round.js`; both are on one scope page per unit (`scope-r60-<unit>.md`). G52 makes CI and sketch-fast skip a changed test whose code did not change; T34 splits the tree bot test so it fits CI and makes the timings file true for the child-process tests; G53 makes the safety hook refuse `gh api` and `gh repo` instead of asking; G54 pins the two filters on the lint's scripts scan; D15 makes ROSTER-LOOK's paint claim and line cites match the code."""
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
SCOPES_AT = "c65a747caf842501b5e2ee846383b36870af43aa"
SCOPED_AT = "bf1dd2847"


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r60-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must carry binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`, which is close to your base; find a line by its text, not its number. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit. "
        "The scope names scratch folders under a temporary directory; they are the scouts' own and may be gone, so rebuild what you need instead of reading them." + ZSH
    )


FLIGHT = (
    "This round's units are in flight together, and each owns its files until it lands: "
    "G52 (`selectTests`, a new private helper and the report lines in `scripts/sketch-fast.mjs`, new cases in `scripts/sketch-fast.test.mjs` and `scripts/ci/selection-mutation.test.mjs`, one clause of `CONTRIBUTING.md`); "
    "T34 (`tests/tree_bot_test.gd`, a new `tests/tree_bot_later_seeds_test.gd` and its `.uid`, the `bot tree picks` entry of `PATH_RULES` in `scripts/sketch-fast.mjs`, its case in `scripts/ci/selection-mutation.test.mjs`, three rows of `scripts/sketch-fast.timings.json`, and the tree contract's Tests sentence in `sketches/core-loop/CONTRACTS.md`); "
    "G53 (`.agents/hooks/safety-gate.mjs`, `.claude/settings.json`, `tests/antigravity-hooks.test.js`, one clause of `project-guide/handoff/STRUCTURE-SWEEP.md` about `gh`); "
    "G54 (the fixture test in `scripts/sketch-lint.test.mjs`); "
    "and D15 (`sketches/core-loop/design-v3/ROSTER-LOOK.md` and two detail strings in `tests/hero_assets_test.gd`). "
    "Units from earlier rounds also in flight: T32 owns the top-level tests whose names start with `p` except `park_` and one sentence of `DEVICES.md`; C25 owns the forwarding copies it deletes and their callers, `src/ui/odds_readout.gd`, `tests/unit/ui_owners_case.gd`, `src/build/SEAMS.md`, `tools/park_graph.gd`, the `tool_sha256` pins and the L26 list; C27 owns `src/combat/warden.gd`, `warden_reactor.gd`, `warden_swarm.gd`, `tests/unit/warden_reach_ins_case.gd`, `tests/warden_ratchet_test.gd`, `tests/park_reactor_phase_quarters_test.gd` and one Warden sentence of `CONTRACTS.md`. "
    "G52 and T34 share `scripts/sketch-fast.mjs` and `scripts/ci/selection-mutation.test.mjs` at different places, and T34 and C27 share `CONTRACTS.md` at different sentences; git merges them, or the later writer resolves a small conflict by keeping both changes. "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that your branch adds no entry; never edit that file by hand. "
    "If another unit lands before you finish, merge the landed tip of `origin/entropy/gate` into your branch once, right before your last check, resolve any conflict in a shared file by keeping both units' changes, and rerun your checks before your report."
)

NODE_ONLY = " Give each long Node run a time limit."

UNITS = {
    "G52": dict(
        branch="entropy/g52-skip-same-code-tests",
        findings="The row `LEAD-368` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G52") + "\n\n"
            "**Why.** A comment strip makes CI and `npm run sketch:fast` run every changed test, although a test whose code tokens and runner reads are unchanged cannot run differently. T29's 129 changed tests ran one CI job past the 900 s affected-test budget, and every later comment slice will do the same (LEAD-368).\n\n"
            "**The parts, as the check settles them.** One commit: in `scripts/sketch-fast.mjs`, import `diffTokenStreams` and `lexGd` from `./token-diff.mjs`, add one private helper beside `calledNames` that is true when both comment-blanked texts give the same token stream and the same `isBot`, `isSolo`, `testTimeoutMs`, `testFixedFps` and `batchableText`, and at the top of `selectTests`'s loop over changed files skip the self-pick of a changed top-level test that runs the same, while still adding every test that reaches it at tier 1. "
            "`main` reads the base text of changed top-level tests as well as scanned scripts, applies `same.filter((t) => !picked.has(t) && !shards.has(t))` after the canary loop and reports that list under the receipt key `code_unchanged` and in one log line. The named-mode branch of `main`, which builds `selection = { picked, hubs: [], unmapped: [], shards: new Map() }`, also sets the list to `[]`; that is the one other line of `main` you may change. Leave changed `src` and `tools` scripts as they are: 74 tests read those files as text. "
            "Keep the `# smoke:` PRAGMA token in the compare, so a trimmed or changed `# smoke:` line still runs its test (the lead asks this); `lexGd` ignores `# fast-lane sources:` lines on purpose. Leave `scripts/gate/carry.mjs` `testsToRerun`, the Gate's own carry list, unchanged and name it in the pull request. "
            "Pin first: the new cases beside the existing selection proofs (a comment-only change skipped, a `# smoke:` change kept, an `extends  SceneTree` spacing change on the first code line kept, a real-tree case on `tests/posture_bands_test.gd` with its blank line after line 5 and the file left unedited) fail on the base, then pass; each kept case asserts both that the test is picked and that the `code_unchanged` list is empty, which is why it fails on the base. "
            "Dry-run proof: cherry-pick your commit onto `b40d8f358` in a scratch worktree under `artifacts/local/` and run `node scripts/sketch-fast.mjs --base b40d8f358^1 --dry-run` in the foreground; paste the printed counts (about 17 picked plus canaries, against 140 today) instead of matching a number. One clause of `CONTRIBUTING.md`'s `sketch:fast` row says it; leave `STRUCTURE-SWEEP.md` to the Gate. " + COMMENT_RULE
        ),
        done="A changed top-level test whose code tokens and five runner reads equal the base is not picked for itself and is named in the receipt and log; a changed `# smoke:` line or a changed runner read still picks it; every test that reaches it is still picked; each new case fails on the base; the T29 dry run shows the drop; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the G52 lines named above."),
        checks=NODE_CHECKS.format(node_exception=", except one plain `npm run sketch:fast -- --base origin/entropy/gate` after your last commit, which this unit needs because it changes how that command picks tests (the rules page asks for it too)", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs scripts/token-diff.test.mjs`." + NODE_ONLY,
    ),
    "T34": dict(
        branch="entropy/t34-tree-bot-split",
        findings="The rows `LEAD-342` and `LEAD-366` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T34") + "\n\n"
            "**Why.** `tests/tree_bot_test.gd` runs six bot children under a 360 s header, the runner's ceiling; boot and the World 1 pairs check take about 60 s on CI, so six children can need the other 300 s and the test went red once in three CI runs after T25 (LEAD-342). The timings file records it at 30.5 s and `seed_replay_test` at 23.5 s, Mac readings of child-process tests that read 5 to 8 times slower on a 4 vCPU runner (LEAD-366).\n\n"
            "**The parts, as the check settles them.** Split the six seeds into two solo tests of three: `tree_bot_test.gd` keeps seeds 0 to 2 and the World 1 pairs check, and a new `tests/tree_bot_later_seeds_test.gd` extends it for seeds 3 to 5 and overrides `func _check_world_one_pairs() -> int: return 0`; no copy of the child-run code, every check label kept, and `git grep -n -w SEEDS -- sketches/core-loop/tests/tree_bot_test.gd` prints nothing. "
            "`CHILDREN_BUDGET_S` going from 300.0 to 240.0 is accepted, and the verdict line prints the file's own name through `get_script().resource_path.get_file().get_basename()`. In the same commit as the new file joins the `bot tree picks` entry of `PATH_RULES` and its selection case, add its row to `scripts/sketch-fast.timings.json` (the guard that every tier-0 pick has a timing row fails on any commit in between), starting the two tree rows from your own Mac `sketch:fast` reading. After your pull request's CI, one more commit sets the three rows (`tree_bot_test`, the new test, `seed_replay_test`) to CI medians by hand, keeping sorted key order and `source` unchanged; that commit changes only those rows, so it needs only `node --test scripts/ci/selection-mutation.test.mjs scripts/sketch-fast.test.mjs` and the pre-push hook, with no new `sketch:fast` and no new merge. Never run `--fold-timings` with a Mac receipt. "
            "For the header comment, delete the whole explanatory block, from 'Every class's bot' through 'Nothing here measures feel.', so line 1 is exactly `# smoke: solo timeout=360s`, and add no comment. Leave line 6 of `tests/trees/tree_bot_run.gd`, which goes stale, and list it in your report. Update the tree contract's Tests sentence in `CONTRACTS.md` to name both files. "
            "The pull request states that the three rows take CI medians on purpose, that a later fold from Mac or PC shards would overwrite them, that the affected job's 120 s budget will now defer these tests at tier 1 or higher (they run per-PR only at tier 0 and in the merge-queue full suite), that the `_check_world_one_pairs` override also skips its `SimClock.ticks = true` line, which is harmless, and shows line for line that every label and reading of the old run equals the two new runs together, the verdict line being the one expected difference. "
            "Read CI with `gh run view <run> --log` or the T3 `ci_logs` tool, and rerun a job with `gh run rerun <run> --job <job>` or `ci_rerun`. " + COMMENT_RULE
        ),
        done="The two tree tests together print every check of the old one, each under its own solo header with room to spare on CI; the pairs check runs once; no child-run code is copied; the selection rule and its case name both files and pass; the three timing rows hold CI medians in sorted order; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the T34 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + EXTRA + " The extra call is `npm run sketch:fast -- --base origin/entropy/gate --base-check --test tree_bot_test --test tree_bot_later_seeds_test --test seed_replay_test --test unit_suite_test` if the plain call did not run them. Also run `node --test scripts/ci/selection-mutation.test.mjs scripts/sketch-fast.test.mjs`, and after your pull request's CI, report each tree test's CI time from the Godot job log.",
    ),
    "G53": dict(
        branch="entropy/g53-refuse-gh-api",
        findings="The row `LEAD-369` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G53") + "\n\n"
            "**Why.** A writer with nobody to answer waited two hours on a permission prompt because it ran a `gh` API command, although the rules page forbids it; the project's settings and the Antigravity safety hook ask instead of refusing (LEAD-369). A refusal with the reason lets the writer carry on.\n\n"
            "**This unit changes behaviour on purpose.** It is a deliberate exception to the rules page's hard limit 1 and to step 3's 'see it pass': the hook's ask becomes a refusal, the settings entries move from ask to deny, and the moved test expectations change; here this brief wins.\n\n"
            "**The parts, as the check settles them.** Pin first: move the two ask cases in `tests/antigravity-hooks.test.js` into the deny test, add the `--version` probe and a chained command where an earlier ask comes first, run `node --test tests/antigravity-hooks.test.js` on the unchanged hook and record that they fail; that pin run stays uncommitted, and the test edits go into the same commit as the hook and settings change. "
            "Then one commit: in `.agents/hooks/safety-gate.mjs`, refuse a command line matching the existing `gh`-repo-or-API pattern early in `evaluateHook`'s `run_command` branch, before `splitShellSegments` and the segment loop, in place of the repo-delete check, deleting the now-covered constant and the trailing ask; in `.claude/settings.json`, move the two `gh` repo and API patterns from `ask` to `deny` and delete the repo-delete entry the new deny covers; keep the repo-delete case pinned in the deny test; update the one clause of `STRUCTURE-SWEEP.md`'s never-wait paragraph. "
            "Keep the literal words of those commands out of every command line you run: write the commit message with `git commit -F <file under artifacts/local/>` and the pull request text with `--body-file`, and search with a pattern such as `git grep -n -P 'gh (api|repo)'`. That search also hits dated records, so show the old form is gone by searching the removed constant's name, the hook's old ask text and the ask lines in `.claude/settings.json`. `scripts/ci/format-changed.mjs` does not check `.agents/hooks/safety-gate.mjs`, so run the oxfmt check on it by name. "
            "The pull request says the Antigravity refusal also fires on quoted mentions because the pattern reads the whole line (an accepted cost), that `.github/workflows/ci.yml` still uses the API in CI and is untouched, and, as a one-line assumption Andrew can overturn, that a project deny means no chat in this repo can approve these commands while his own terminal still can. Leave `check-agents.mjs`, the landed R2 row and the frozen pages alone. " + COMMENT_RULE
        ),
        done="The Antigravity hook refuses the `gh` repo and API commands with a reason, and the Claude settings deny them (Claude Code shows its own refusal), instead of asking, including the version probe and a chained command after an ask; repo delete stays refused; the new cases fail on the base; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the G53 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " Also run `node --test tests/antigravity-hooks.test.js` and `npm run check:agents`." + NODE_ONLY,
    ),
    "G54": dict(
        branch="entropy/g54-lint-fixture-scripts-filters",
        findings="The row `LEAD-365` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G54") + "\n\n"
            "**Why.** The lint fixture plants only `scripts/launch.mjs` under `scripts/`, which passes both filters on the scripts scan, so removing the `lintSelf` filter or the `launchesGame` filter leaves the test green (LEAD-365).\n\n"
            "**The parts, as the check settles them.** One commit in `scripts/sketch-lint.test.mjs` only: replace the single `launch.mjs` plant with the check's loop over three plants (`launch.mjs`, `sketch-lint.mjs` and `other.mjs`, each holding ` --bogus=1`, the first two also `--flags`), formatted by oxfmt; the 23 expected rows, the title and every other plant stay as they are. "
            "Show by hand that the two mutants the check gives on `scripts/sketch-lint.mjs` (dropping `!lintSelf.has(file.path)`, and dropping `launchesGame.test(file.text)`) each fail the test naming the row the check names, then prove both are reverted with `git diff --exit-code scripts/sketch-lint.mjs`. Run the whole test file in your worktree, not in an archive copy. Record the check's two follow-up notes in your report, not in code, and say there that the fixture's exact 23-row compare already fails on an empty read, so no new test is needed for it. Show the old plant is gone by searching the literal `path.join(tmp, \"scripts\", \"launch.mjs\")`, which has one hit on the base and none after. " + COMMENT_RULE
        ),
        done="Removing either filter on the scripts scan fails the fixture test, which passes on the real code; only the fixture test changed; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the G54 test lines named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS + " Also run `node --test scripts/sketch-lint.test.mjs`." + NODE_ONLY,
    ),
    "D15": dict(
        branch="entropy/d15-roster-look-cites",
        findings="The row `LEAD-367` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("D15") + "\n\n"
            "**Why.** `ROSTER-LOOK.md` says the hero test fails any paint but petrol, oxide and bone and that a re-pin will add the two enamels, but the test's `paint_set` already holds them, and its failure text says the same old thing; the page also cites code by line numbers that now hold other code (LEAD-367).\n\n"
            "**The parts, as the check settles them.** Replace every listed `ROSTER-LOOK.md` line in place so the page stays at exactly 567 lines (other pages cite it by line), naming constants, functions or check labels instead of line numbers, with the check's wording for the grip cite (`shell_base.CONTROLS`, `Grip.L` and `Grip.R`, and no claim about `spherical()`'s hands) and the glass alpha cite folded in. "
            "In `tests/hero_assets_test.gd`, change only the two detail strings the check names to `paint vertex colours are section 6 enamels (%d off)`, leaving labels, `paint_set`, `_near_any` and the header comment alone. Before using the check's sphere wording, confirm from a direct run that `[sable sphere]`, `[rivet sphere]` and `[kest sphere]` print, and compare the test's PASS and FAIL count before and after (BACKLOG W46-16 says it has been red alone; rerun alone before calling it red). "
            "Line 251 already says 'Core stays inside 0.985.' before the stale sentence, so merge the two rather than repeat it. The scope's done search misses `hero_assets.gd:188` and bare continuations such as `(:172, :205)`, and the bare `:11`, `:36`, `:19-20` and `:194-196` strings also match lines outside this unit, so check your cites by eye and restrict your search evidence to the lines you changed. Name your commit split in the pull request. Do not edit any page that cites ROSTER-LOOK by line, `DESIGN-NOTES.md` or `GROUNDING.md`. The pull request lists each replaced cite with the name it now gives, and says 'section 6' means ROSTER-LOOK section 6. " + COMMENT_RULE
        ),
        done="`ROSTER-LOOK.md` is still 567 lines, its paint claim matches `paint_set`, and each listed cite names a symbol that exists; the hero test's two detail strings match its paint set and no label changed; no other file changed; no comment added; every check passes.",
        flight=FLIGHT.format(own="You own the D15 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + SLOTS + KNOWN_REDS + " Confirm the plain call ran `hero_assets_test`, or add an extra call with `--base`, `--base-check` and `--test hero_assets_test`. Also run `npm run check:docs` and `npm run check:project`.",
    ),
}
