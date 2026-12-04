"""Units of round 45, read by make-round.py. Each unit was scoped at `76d7704ab` by a read-only scout and checked by a second read-only agent; the two are on one scope page per unit (`scope-r45-<unit>.md`, written by scope-to-md.py). G33 closes gaps in what the fast check picks and in the pre-push hook; B10 moves the bot driver's gate-leg prop avoidance into its own file; W9 gives `apply_swap` one home. Two more units were scoped in the same run and wait for unit V6, which owns files they change: C15 (combat stops loading the Mind's attack deck from `src/boss`) and S10 (the audio lookups left after S9). They go out as round 46 from scope pages `scope-r45-c15.md` and `scope-r45-s10.md`."""
import pathlib
import runpy

_R41 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r41.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R41["COMMON"]
POOL = _R41["POOL"]
EXTRA = _R41["EXTRA"]
SCOPES_AT = "9bfd88578159e7b7f557851bc54282fa15d62fa5"
SCOPED_AT = "76d7704ab"

KNOWN_REDS = (
    " `project-guide/handoff/KNOWN-FAILING.tsv` at your base lists the tests that are red on `main`, each with the checks that fail: a red whose failing checks are exactly the ones its row names is not yours. "
    "Any other red you see, run alone on your branch and on the base before you call it yours or old. `tests/prim_census_test.gd` is red on `main` and on your base (67 surfaces against a floor of 68) and `tests/matchup_lab_test.gd` is red on `main`; unit T14 fixes or names both, so neither is yours."
)


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r45-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must add binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`; if your base is newer, `git diff --stat {SCOPED_AT} " + BASE + "` shows what moved since. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit."
    )


FLIGHT = (
    "Other units are in flight, and each owns its files until it lands: "
    "unit V6 (the private reaches in `src/presentation` and `src/ui`, plus `src/build/consumables.gd`, `src/boss/stub_boss.gd`, `src/boss/waking.gd`, `src/boss/boss.gd`, `src/core/cosmetics.gd`, `tests/unit/world_reach_ins_case.gd`, `tests/unit/bmb_seams_case.gd` and the tests that follow its renames); "
    "unit T14 (`tests/matchup_lab_test.gd`, `tests/priority_proof_test.gd`, `tests/pilot_reactions_test.gd`, `tests/hero_warden_assets_test.gd`, `tests/warden_reactor_asset_test.gd`, `src/combat/lamp_swarm.gd`, `tools/test_batch_driver.gd`, the L14 list of `scripts/sketch-lint.baseline.json`, `tests/unit/display_owner_case.gd`, `tests/dig_combat_test.gd`, `tests/prim_census_test.gd` and `scripts/gate/stand-ins-receipt.mjs`); "
    "unit G33 (`scripts/sketch-fast.mjs`, `scripts/ci/selection-mutation.test.mjs`, `scripts/hooks/pre-push.mjs`, `scripts/hooks/pre-push.test.mjs`, `scripts/sketch-lint.mjs` and `scripts/sketch-lint.test.mjs`); "
    "unit B10 (`tools/bot_driver.gd`, the new `tools/bot_gate_props.gd` and `scripts/challenge/gates-lib.test.mjs`); "
    "and unit W9 (`src/world/stage_map.gd`, `src/world/map_gorge.gd`, `src/world/map_dig.gd`, `src/world/events/event_ground.gd`, `src/world/world.gd` and `tests/doubles/map_probe_floors.gd`). "
    "Two units go out after V6 lands and will own these: `src/boss/mind_attacks.gd`, `src/combat/boss_attacks.gd` and the combat files that load the Mind's attack deck; `tools/bot_run.gd`, `tools/bot_options.gd`, the eleven other tools that read `presentation.audio`, and `tests/unit/sound_boundaries_case.gd`. "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. The integration branch will move while you work. Before your last check, merge `origin/entropy/gate` into your branch (never rebase or force-push). "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "G33": dict(
        branch="entropy/g33-fast-check-picks-and-hook-lines",
        findings="The rows `LEAD-178`, `LEAD-255`, `LEAD-262`, `LEAD-263` and `LEAD-264` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G33") + "\n\n"
            "**Why.** The fast check misses tests that a change can break, and the pre-push hook has two soft spots. A change to a park data file never picks `tests/park_schema_test.gd`, which reads every park file; a change to a bot driver part (`tools/bot_cadence.gd`, `tools/bot_climb.gd` and the rest) picks neither `skill_band_test` nor `matchup_lab_driver_test`; the hook's comparison with `main` skips without a word when it cannot find the merge base; and `movedBySplit` in `scripts/sketch-lint.mjs` treats every root-level entry as moved, so one hook test passes only through that quirk.\n\n"
            "**This unit changes how developer tools behave, on purpose.** The rules page's hard limit 1 and its work order step 3 are written for moves that change nothing observable. Each part here fixes a tool no player meets. Each code part gets a planted case that fails on the base and passes on your head; run each once on the base and give its failing line in your report.\n\n"
            "**The parts, as the check settles them.** One commit per part, in this order. "
            "(1) `LEAD-264`: add `tests/park_schema_test.gd` to the tests of the `park data` entry of `PATH_RULES` in `scripts/sketch-fast.mjs` (only that entry, not `map standard`), and the scope's selection-mutation case over every `src/world/park/park_*.json` in the index and one `design-v3/park/stages` page. "
            "(2) `LEAD-255`: one `PATH_RULES` entry `{ name: \"bot driver parts\", match: /^tools\\/bot_[a-z0-9_]+\\.gd$/, tests: [\"tests/skill_band_test.gd\", \"tests/matchup_lab_driver_test.gd\"] }`, and a selection-mutation case that reads every `preload(\"res://tools/...gd\")` of `tools/bot_driver.gd` from the index, fails when it finds fewer than six, and asserts that a change to each picks both tests. `skill_band_test` is a `# smoke: bots` test: after this rule a bot-part change lists it under the bot shards to run, not in the local or CI run. Say that in the pull request, and give the measured cost per pick as the check corrects it. Leave `GODOT_HUB_PATTERN` in `scripts/ci/affected.mjs` unchanged and run `node --test scripts/ci/affected.test.mjs` as a guard. "
            "(3) `LEAD-263`, two commits: commit A rewrites only the hook test at about line 704 of `scripts/hooks/pre-push.test.mjs` so the fix push passes through a real `git mv` (write a non-empty `moved/a.gd` and `g(\"add\", \"moved/a.gd\")` before the move commit; `g(\"mv\", \"moved/a.gd\", \"a.gd\")` before the entry goes back), and passes on the base; commit B changes `movedBySplit` to `path.posix.dirname(movedTo.get(was[at]) ?? was[at])` and adds the check's `baselineGrowth` assertion beside the split test in `scripts/sketch-lint.test.mjs`. Show that commit B without commit A fails the hook test. "
            "(4) `LEAD-262`: `mainBase` in `scripts/hooks/pre-push.mjs` takes `errLog = console.error` and, when it finds no single merge base, prints one line naming the pushed commit and the reason (no default branch, with the `git remote set-head origin --auto` hint, or no single merge base), and still returns null so the push passes. The comparison over the pushed range still runs either way; refusing a push because a clone has no default head would block every push from that clone, so print and pass is the coordinator's call (one-line assumption Andrew can overturn). Add a test for each of the two reasons that captures `errLog`. "
            "(5) `LEAD-178`'s remainder gets no code: put the scope's reasons in the pull request text, citing `fbad0af74` and the test in `scripts/registry-refs.test.mjs` that pins a constant only at the top of the file. "
            "Leave `LEAD-253` (the hook's `dated` option), the hook running `registry-refs`, provenance paths and a general fix for test paths built with a format string. Change no `.gd` file, no timings file, no baseline and no dated record. A later unit that splits the bot driver must name a new part `tools/bot_<x>.gd`, or part 2's test fails, as intended."
        ),
        done="Six commits (five parts, part 3 in two), not counting the merge of the integration branch; each code part's planted case fails on the base and passes on your head, and you give each failing line; a change to every script `tools/bot_driver.gd` preloads picks `skill_band_test` and `matchup_lab_driver_test`; every `src/world/park/park_*.json` picks `park_schema_test`; the hook test passes through a real rename and fails on commit B alone; a landing push with no default branch or no single merge base prints one line and passes; `node --test scripts/ci/selection-mutation.test.mjs scripts/sketch-fast.test.mjs scripts/hooks/pre-push.test.mjs scripts/sketch-lint.test.mjs scripts/ci/affected.test.mjs` passes (never `node --test` on `scripts/sketch-fast.mjs` or `scripts/hooks/pre-push.mjs`, which run on import).",
        flight=FLIGHT.format(own="You own the G33 files named above."),
        checks=NODE_CHECKS.format(node_exception="", base=BASE) + KNOWN_REDS,
    ),
    "B10": dict(
        branch="entropy/b10-bot-gate-props",
        findings="The row `TT-14` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("B10") + "\n\n"
            "**Why.** `tools/bot_driver.gd` is over 4,100 lines. Units B6, B8 and B9 moved three whole parts out of it. The next whole part is the gate leg's prop avoidance: `_gate_round_props`, `_gate_probe`, `_body_shapes`, `_prop_footprint`, the detour state `_gate_detour` and `_gate_detour_left`, and the constants `GATE_PROBE`, `GATE_TURN`, `GATE_MARGIN` and `GATE_DETOUR_SECONDS`. It moves word for word into `tools/bot_gate_props.gd`. No bot row may change.\n\n"
            "**The parts, as the check settles them.** "
            "(1) Before any change, on the base, run the proof rows the check gives: `tools/bot_run.gd` with `--policy=skipper --seeds=1 --table=park --gate=1 --until=1` and no `--ticks`, for the six pilots by `expert` and `novice`, plus B9's completionist `pylon_engineer` pair and the `TRIGGER_LOB_SNAP` pilot's pair, each into its own folder under `artifacts/local/b10-before/`. At least one row must have `stages[0].gate_detours > 0`; if none does, add seeds until one does, and name them. Park maps never back out (`gate_backouts` needs island gates, which only the highdraft maps have), so do not wait for one. "
            "(2) In one commit: the new `tools/bot_gate_props.gd` (`extends RefCounted`, untyped `var game`, `var _count: Callable`, the two detour fields, the four constants word for word, `_init(game_ref, count: Callable)` that only stores, `round_props(ball, target, delta, island_gates) -> Vector3`, `cancel_detour()`, and `_gate_probe`, `_body_shapes` and `_prop_footprint` private and word for word, with a private static `_flat` whose body is exactly `Vector2(a.x - b.x, a.z - b.z).length()`, and no static var), its `.uid` made by a Godot import; in the driver, `const BotGateProps := preload(\"res://tools/bot_gate_props.gd\")` right after the `BotCadence` preload, `var _gate_props` built in `_init` with `Callable(self, \"_count\")` so the three test subclasses that override `_count` keep their override, the one `round_props` call and the three `cancel_detour()` calls, and every moved line deleted with no forwarder (search the constants with `-w`: `GATE_PROBE_NEAR` stays); and `\"tools/bot_gate_props.gd\"` appended as the last entry of the exact list in `scripts/challenge/gates-lib.test.mjs`. Leave the Godot bot guards and `scripts/challenge/gates-lib.mjs` unchanged; they read the new preload by themselves. "
            "(3) Rerun the same rows on your head into `artifacts/local/b10-after/` on the same tip as the before rows (if you merge a newer gate tip, rerun both sides on it), and compare them with a small node script file under `artifacts/local/`: drop the top-level keys `wall_seconds`, `run_id` and `comic_page`, keep `band`, and every row must match. Put the row count and the `gate_detours` and `exit_s` figures in the pull request. "
            "Leave the tree picks, the notes, `_graph_path` and the rest of the gate group, and `LEAD-257`, for the scope's reasons. In the pull request, say that a later change to `tools/bot_gate_props.gd` alone picks no test until unit G33 lands."
        ),
        done="`tools/bot_gate_props.gd` and its `.uid` hold the moved code word for word apart from the Callable count and the `island_gates` parameter; `git grep -c -w -P '_gate_round_props|_gate_probe|_body_shapes|_prop_footprint|_gate_detour|_gate_detour_left|GATE_PROBE|GATE_TURN|GATE_MARGIN|GATE_DETOUR_SECONDS' -- sketches/core-loop/tools/bot_driver.gd` prints 0; every before and after row matches apart from the three dropped keys, and at least one shows a gate detour; `gates-lib.test.mjs` lists the new file; no test expectation changed; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the B10 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " For this unit the extra call always runs, with `--base-check`, and names `bot_flume_gate0_test`, `bot_flume_exit_test`, `bot_gate_leg_limit_test`, `bot_skill_bar_test`, `skill_band_test`, `posture_bands_test` and `posture_bands_reactor_test` (the plain call sends `# smoke: bots` tests to the bot lane and defers some tier-1 tests past its budget); check that the plain call's receipt lists `bot_cadence_band_test` and `weapon_driver_test`.",
    ),
    "W9": dict(
        branch="entropy/w9-one-apply-swap",
        findings="The row `LEAD-187` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("W9") + "\n\n"
            "**Why.** The eight-line body of `apply_swap` is copied in `src/world/map_gorge.gd`, `src/world/map_dig.gd` and `tests/doubles/map_probe_floors.gd`, and `world.gd` guards its call with `if \"swaps\" in m:` because a plain map has neither. The body and the `swaps` field move to `src/world/stage_map.gd`, which every map extends. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit. "
            "In `stage_map.gd`: `const GroundProfiles := preload(\"res://src/world/ground_profiles.gd\")`, `var swaps := {}` and `func apply_swap(id: String, changed: bool) -> void` with exactly that signature (OverlayMap overrides it), its body moved word for word from `map_gorge.gd`. "
            "Delete all three declarations (`const GroundProfiles`, `var swaps := {}`, `func apply_swap`) from each of `map_gorge.gd`, `map_dig.gd` and `tests/doubles/map_probe_floors.gd`, and `var swaps := {}` from class `OverlayMap` in `src/world/events/event_ground.gd`; a child that redeclares a parent's member does not parse. Keep `OverlayMap.apply_swap` (a real override) and the outer `const GroundProfiles` of `event_ground.gd`. "
            "In `world.gd`, delete the `if \"swaps\" in m:` guard and dedent its loop. "
            "Leave the three `\"swaps\" in` guards in `tests/park_events_ancient_test.gd`, `tests/park_park_flume_test.gd` and `tests/restart_parity_worlds_test.gd`, and the comments in `tests/probe_dig_floor_drop_test.gd`, `tests/park_natural_projection_test.gd` and `tools/blender/park/isle_ride_pieces.py`, unchanged: rewording a comment counts as adding one. In the pull request, say that the three test guards are now always true and their results do not change; that `world._swap` on a park map that is not an OverlayMap changes from a script error into a quiet no-op, which no test or play path reaches; and that `prepare_overlay` now also copies an empty `swaps` from a plain ParkMap. "
            "Leave the L16 half of the row (`event_ground.gd` on the loop list through `OverlayMap extends ParkMap`): cutting it is a redesign of the overlay map, not a dedupe."
        ),
        done="Under `sketches/core-loop`, `git grep -n -P 'func apply_swap'` gives exactly two hits (`stage_map.gd` and `event_ground.gd`), `git grep -n -P '^\\s*var swaps\\b'` gives one (`stage_map.gd`), and `git grep -n -P '\"swaps\" in m:' -- sketches/core-loop/src` gives none; `scripts/sketch-lint.baseline.json` is unchanged; no test expectation changed; no comment added or reworded; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the W9 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The scope's focused list with the check's additions (`breach_attack_test`, `bot_dig_breach_test`, `dig_fx_test`, `dig_scenery_test`, `highdraft_zone_test`, `park_over_greybox_test` and `stage_entry_budget_test`) is the list for that extra call, and it carries `--base-check`.",
    ),
}
