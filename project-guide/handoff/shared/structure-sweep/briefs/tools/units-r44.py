"""Units of round 44, read by make-round.py. Each unit was scoped at `554102e28` by a read-only scout and checked by a second read-only agent; the two are on one scope page per unit (`scope-r44-<unit>.md`, written by scope-to-md.py). V6 replaces presentation's and the UI's string-name reaches into other modules' private members with public calls; G32 closes four gaps in the fast check and the pre-push hook; T14 fixes five test gaps; D6 replaces line-number citations in live data and pages with the names they mean. The fifth candidate, P3 (LEAD-143), was scoped and dropped: no fix leaves less code (scope-r44-p3.md)."""
import pathlib
import runpy

_R41 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r41.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R41["COMMON"]
POOL = _R41["POOL"]
EXTRA = _R41["EXTRA"]
SCOPES_AT = "ce6206063734dee50ce59d50c994fe8357c47689"
SCOPED_AT = "554102e28"

KNOWN_REDS = (
    " `project-guide/handoff/KNOWN-FAILING.tsv` at your base lists the tests that are red on `main`, each with the checks that fail: a red whose failing checks are exactly the ones its row names is not yours. "
    "Any other red you see, run alone on your branch and on the base before you call it yours or old. `tests/prim_census_test.gd` is red on `main` and on your base (67 surfaces against a floor of 68) and has no row yet; unit T14 fixes it, so it is not yours."
)


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r44-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must add binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`; your base also holds units S9 (one audio lookup), C14 (the beacon split) and B9 (the bot cadence hand), so `git diff --stat {SCOPED_AT} " + BASE + "` shows what moved since. Treat every caller list in the scope as a floor: after each rename, rerun the search and move every hit."
    )


ONE_FAST = (
    " with one exception: this unit changes files the fast check reads and six Godot test headers, so make exactly one plain call of `npm run sketch:fast -- --base " + BASE + "` after your last commit, with `GODOT_BIN` set to `$HOME/Applications/Godot_4.7.2.app/Contents/MacOS/Godot` (expanded before you change `HOME`), `HOME` set to a scratch folder under `artifacts/local/` and no `--test`"
)

FLIGHT = (
    "Other units are in flight in this round, and each owns its files until it lands: "
    "the private reaches (`src/presentation/w50_asset_hooks.gd`, `src/build/consumables.gd`, `src/presentation/arena_waking_dress.gd`, `src/boss/stub_boss.gd`, `src/boss/waking.gd`, `src/boss/boss.gd`, `src/presentation/cosmetic_presentation.gd`, `src/presentation/companion_body.gd`, `src/core/cosmetics.gd`, `src/ui/hud.gd`, `src/ui/key_glyphs.gd`, `src/ui/class_preview.gd`, `src/ui/class_card.gd`, `src/presentation/title_intro_player.gd`, `src/presentation/title_stage.gd`, `src/presentation/graphics_preset.gd` and the seven dressing hosts, `tests/unit/world_reach_ins_case.gd` and the tests that follow the renames); "
    "the fast check and hook gaps (`scripts/hooks/pre-push.mjs`, `scripts/hooks/pre-push.test.mjs`, `scripts/ci/selection-mutation.test.mjs`, `scripts/sketch-fast.timings.json`, `scripts/sketch-fast.mjs`, `scripts/dev-console.mjs`, `scripts/lib/godot-test-runner.test.mjs`, `adr/TADR-014-source-layer-order.md`, and line 2 of `tests/settings_rows_test.gd`, `tests/ui_settings_paged_test.gd`, `tests/menu_structure_test.gd`, `tests/ui_pause_menu_test.gd`, `tests/presentation_comfort_test.gd` and `tests/active_flashes_test.gd`); "
    "the test gaps (`tests/matchup_lab_test.gd`, `tests/priority_proof_test.gd`, `tests/pilot_reactions_test.gd`, `tests/hero_warden_assets_test.gd`, `tests/warden_reactor_asset_test.gd`, `src/combat/lamp_swarm.gd`, `tools/test_batch_driver.gd`, the L14 list of `scripts/sketch-lint.baseline.json`, `tests/unit/display_owner_case.gd`, `tests/dig_combat_test.gd`, `tests/prim_census_test.gd` and `scripts/gate/stand-ins-receipt.mjs`); "
    "and the citations (the four `src/world/park/park_*.json` files and their `assets/park/<id>/bake.json` and `graph.json`, the four stage pages under `design-v3/park/stages/`, `tests/fixtures/park_events_fleet_rows.json`, `design-v3/LEGIBILITY.md`, `design-v3/research/attack-reads/ATTACK-READS.md`, `src/combat/README.md`, `assets/registry.d/lantern_beacon.json`, `assets/registry.d/lantern_beacon_detail.json`, `assets/registry.json` and `tests/park_schema_test.gd`). "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. The integration branch will move while you work. Before your last check, merge `origin/entropy/gate` into your branch (never rebase or force-push). "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "V6": dict(
        branch="entropy/v6-public-calls-not-private-names",
        findings="The rows `VM-03`, `LEAD-116` and `LEAD-62` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("V6") + "\n\n"
            "**Why.** Code under `src/presentation` and `src/ui` reads other modules' private members by string name (`get(\"_x\")`, `set(\"_x\")`, `has_method(\"_x\")`) or directly (`host._x`). A string reach fails silently: when the owner renames its field, `get` returns null and a picture stops drawing with no error. Each reach becomes a call on the owner, named for what the caller wants. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** Take the scout's parts 1 to 7 with the check's changes, one commit per part, each moving every caller in the same commit. "
            "The new public calls are exactly these: `Consumables.Cradle.hold_cartridge(node)`, `StubBoss.weak_parts()`, `Waking.floor_bodies()`, `CompanionBody.body_model()`, `Cosmetics.warn`, `Boss.fight_phases()`, and the renames `TitleStage.warn`, `freeze_visual`, `frame` and `environment` and `sync_dressing` on the seven dressing hosts. Each replaced private name is deleted, never kept as a wrapper. "
            "Part 2: `arena_waking_dress.gd` calls `module.weak_parts()` and `module.floor_bodies()` directly, and `attach`'s `owner_module._center` becomes `owner_module.arena_center()`, with no `has_method` guard and no `is Dictionary` check (the module is always a Waking); keep the `is_instance_valid(module)` check, and change no line count above line 340 of that file. "
            "Part 4, `class_preview.gd`: take the check's version. Pin first: add a test in which a `ClassCard` bound through `bind_profile` to a profile wearing a shell variant shows that variant on `preview.variant`, and see it pass on the unchanged code. Then delete `ClassPreview._sync_variant`, its call and the two preloads only it used, and have `ClassCard._show_paint` set `preview.variant` from its own profile after it sets `paint_id`. "
            "When part 2 lands, delete the now-unused allowance for `arena_waking_dress.gd` reaching `._center` in `tests/unit/bmb_seams_case.gd` (you own those lines for this round); that tightens a guard and is allowed. Part 5: the test followers include `tests/pilot_antics_test.gd`'s `display._frame()` calls, which the scout missed. "
            "Do not touch the audio lookup lines of `companion_body.gd` and `title_stage.gd`: unit S9's guard in `tests/unit/sound_boundaries_case.gd` pins those two files by name. "
            "Part 7, the guard: rows in `tests/unit/world_reach_ins_case.gd` (it runs inside `tests/unit_suite_test.gd`, which every fast check runs) that the string-reach search over `res://src/presentation` and `res://src/ui` finds exactly `res://src/presentation/bake_warm.gd`, with a fixture row that finds a planted line through `SourceScan.search`; add no lint rule. "
            "`src/boss/boss.gd` is a file the formal model BrindleReel covers: say in the pull request text that the getter changes no modelled state, and do not touch `_spawn_pickup`. Leave everything the scope leaves (the `bake_warm.gd` `_parts` call, the highdraft and park direct reaches, `progress._earn` and `flow._persist_companion`, `game._screen_key`, and tests that read private members)."
        ),
        done="The string-reach search over `src/presentation` and `src/ui` finds only `bake_warm.gd`; `git grep -n -P 'host\\._|\\._sync_dressing\\b|_cartridge_node\"|\"_part_nodes\"|\"_model\"|\"_phases\"|\"_frozen\"|\"_profile\"' -- sketches/core-loop/src` prints nothing; `resolver._warn` and `owner_module._center` are gone; the replaced private names are deleted; the new pin test passed before the change and after it; the guard rows pass and the fixture row finds its planted line; no test's expected value changed; no comment added; the plain `sketch:fast` call and any extra named call pass.",
        flight=FLIGHT.format(own="You own the private-reach files named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The scope's focused list, with the check's additions, is the list for that extra call.",
    ),
    "G32": dict(
        branch="entropy/g32-fast-check-and-hook-gaps",
        findings="The rows `LEAD-239`, `LEAD-245`, `LEAD-234` and `LEAD-233` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("G32") + "\n\n"
            "**Why.** Four gaps in the developer checks: the pre-push hook compares a shrink-only lint list only over the pushed range, so a list entry that moved folders can land in one push and refuse a later, longer push (this refused the promotion push on 4 December); six display tests stopped being picked when `src/presentation/display.gd` changes; one test has no timing row and is priced at 180 seconds; and the teardown-noise pattern lives in two Node copies and one GDScript copy with nothing keeping them in step.\n\n"
            "**This unit changes how developer tools behave, on purpose.** The rules page's hard limit 1 and its work order step 3 are written for moves that change nothing observable. Each part here fixes a tool no player meets. Parts 1 and 2 each get a planted case that fails on the base and passes on your head (part 1: the refused gate push; part 2: a selection-mutation case that the six tests are picked for a change to `display.gd`); run each once on the base and give its failing line in your report. Part 3 adds no check. Part 4's new test passes on the base too, since the two patterns match today; its proof is a one-character change to `PATTERN` in `tests/support/teardown_noise.gd` that turns it red on your head, which you then revert.\n\n"
            "**The parts, as the check settles them.** One commit per lead. "
            "(1) `LEAD-239`: the hook also compares each shrink-only list with the merge base of `main` on every push to a landing line (`entropy/gate` or `stage/*`), as the scope plans; keep `planHookChecks` unchanged, let a plan without `mainBase` mean no main comparison, and add the check's planted cases (the refused gate push, the fix that puts the entry back, and the feature-branch push that does no main comparison; that last one calls `pushedChanges` and `runPushed` directly, never `pushBaseline`, which asserts the baseline label on every call). Add the scope's sentence to point 5 of `adr/TADR-014-source-layer-order.md` in the same commit. "
            "(2) `LEAD-245`: put `# fast-lane sources: res://src/presentation/display.gd` as line 2 of the six tests, replacing their blank line 2, and give in the pull request the picks before and after (34 and 40 on a scratch copy) and the headroom under the hub limit; the same commit adds the scope's selection-mutation case. "
            "(3) `LEAD-234`: add `\"tests/w50_player_systems_test.gd\": 1436` right after the `tests/w47_h2_heroes_test.gd` row; do not run `--fold-timings` and do not touch the source line; the commit message names the receipt the check names. "
            "(4) `LEAD-233`: `scripts/dev-console.mjs` uses `withoutTeardownNoise` from `./lib/godot-test-runner.mjs` and its own copy is deleted; `scripts/lib/godot-test-runner.test.mjs` gains one test that the GDScript pattern in `tests/support/teardown_noise.gd` and the Node pattern match on the same sample lines; add the scope's `NODE_PATH_RULES` entry in `scripts/sketch-fast.mjs` so an edit to `teardown_noise.gd` alone runs that test."
        ),
        done="Four commits, one per lead, not counting the merge of the integration branch; the planted cases of parts 1 and 2 fail on the base and pass on your head, and part 4's test was shown red on a one-character plant; `node --test scripts/hooks/pre-push.test.mjs scripts/ci/selection-mutation.test.mjs scripts/lib/godot-test-runner.test.mjs scripts/dev-console.test.mjs scripts/sketch-fast.test.mjs` passes (never `node --test` on `scripts/sketch-fast.mjs` or `scripts/hooks/pre-push.mjs`, which run on import); `TEARDOWN_NOISE` is gone from `scripts/dev-console.mjs`; the six tests carry the header; the timings row is in; the one plain `sketch:fast` call passes.",
        flight=FLIGHT.format(own="You own the fast check and hook files named above, for this round."),
        checks=NODE_CHECKS.format(node_exception=ONE_FAST, base=BASE) + KNOWN_REDS + " Give the tier rows its log prints for your changed files.",
    ),
    "T14": dict(
        branch="entropy/t14-test-gaps",
        findings="The rows `LEAD-237`, `LEAD-241` and `LEAD-244` of " + POOL + ". Two more gaps come from this week's work: the drain check C14 added to `tests/dig_combat_test.gd` cannot tell a stage-3 start from a flag left set by stage 1, and `tests/prim_census_test.gd` is red on `main` with no row.",
        body=(
            COMMON + "\n\n" + scope("T14") + "\n\n"
            "**Why.** Five tests or test helpers report less than they should: five check helpers print results in a form the known-failing ledger cannot name; a static in `src/combat/lamp_swarm.gd` survives between warm-batched tests; the display owner guard misses setter and `set(\"...\")` writes; the dig drain check passes even if only the first stage starts the drain; and the primitive census pins a surface that exists only when two debris nodes overlap.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) `LEAD-237`: all five bracket helpers the check names (`matchup_lab_test.gd`, `priority_proof_test.gd`, `pilot_reactions_test.gd`, `hero_warden_assets_test.gd`, `warden_reactor_asset_test.gd`) print `[label] -> PASS` or `[label] -> FAIL`. `matchup_lab_test` is red on the base, so after this change the fast check will report its two red checks as new: follow the check's steps (a) to (d), and report it as a red already on the base that the format change makes nameable, never as yours. Add no row to `KNOWN-FAILING.tsv`; the coordinator writes it. "
            "(2) `LEAD-241`: `LampSwarm.reset_for_tests()` sets `_painted = null`, the batch driver calls it beside `RampFlipper.reset_for_tests()`, and the L14 list loses its `lamp_swarm.gd` entry; since this adds a static reset, your one plain call carries `--shuffle` (see the checks). "
            "(3) `LEAD-244`: widen `tests/unit/display_owner_case.gd`'s write pattern and its sample lists as the scope gives them; the `set()` form is exactly `\\bset(?:_deferred)?\\s*\\(\\s*&?[\"'](?:physics_interpolation|content_scale_aspect|physics_jitter_fix)[\"']`. "
            "(4) The drain check waits for the first stage's drain to finish after `choose_class` (a new check), then resets the drain and enters stage 3 and keeps C14's stage-3 check. Prove both with plants you do not commit: deleting the `_dig_drain_pending = ...` line in `combat.gd`'s `_on_stage_entered` must fail the new stage-1 check, and changing it to `_dig_drain_pending = not _dispatcher_warmed` must fail the stage-3 check (stage 1 still drains under that plant, so only stage 3 catches it). "
            "(5) `prim_census`: this brief overrides the rules page's hard limit 1 for these two numbers only. Lower the floor from 68 to 67 in `tests/prim_census_test.gd` and `scripts/gate/stand-ins-receipt.mjs` in one commit whose message names the key that went (`enemy_motion.gd|CylinderMesh|Node3D/Node3D/MeshInstance3D`); keep pin row 44. In the pull request text, say plainly that the case rests on that key being a duplicate made by Godot's rename of overlapping nodes, not on a comparison between machines, and name the pool rows `LEAD-58` and `LEAD-38`, which track the same red. "
            "Leave everything the scope leaves (the 39 tests that print an unbracketed `FAIL label`, changing the census key rule, bisecting the tick shift, `Window.mode` writes, building LampSwarm's material per call)."
        ),
        done="Five commits, one per part; the five helpers print the standard form and `failedChecks()` in `scripts/known-failing.mjs` names a planted red check from each changed helper's log; `lamp_swarm.gd` resets its static and the L14 list lost its entry; the display guard's new samples pass and a planted setter write fails it; the new drain check fails on the scope's plant and passes on the real code; the census floor is 67 in both places; no other test expectation changed; the evidence of the check's steps (a) to (d) for `matchup_lab_test` is in the pull request, with the step (b) call green.",
        flight=FLIGHT.format(own="You own the test-gap files named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " For this unit, the one plain call is `npm run sketch:fast -- --base " + BASE + " --shuffle`. It will stop at `matchup_lab_test`, which the format change makes report as a new red; the check's steps (a) to (d) are then the evidence, and the step (b) call, naming every picked test except `matchup_lab_test`, also carries `--shuffle` and must be green. Because this unit changes files under `scripts/`, also run `node --test scripts/known-failing.test.mjs`, `node scripts/ci/format-changed.mjs --base " + BASE + "` and `npm run check:project`.",
    ),
    "D6": dict(
        branch="entropy/d6-names-not-line-numbers",
        findings="The rows `LEAD-230`, `LEAD-242` and `LEAD-243` of " + POOL + ". Two more come from this week's reviews: the lantern beacon's registry loader text names `beacon.gd _lantern`, which unit C14 moved to `src/presentation/beacon_look.gd`, and `design-v3/park/stages/4-park_sinkhole.md` cites code by line number.",
        body=(
            COMMON + "\n\n" + scope("D6") + "\n\n"
            "**Why.** Live data and pages cite code as `file.gd:123`. Almost every such citation the scout checked points at the wrong line now, which sends a reader to the wrong code. Each one becomes the constant or function it means, which survives an edit. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** Take the check's six parts, one commit each. "
            "(1) The park home rows: replace the citations in the four park JSONs, in the stage-page drafts 1 to 4 and in `tests/fixtures/park_events_fleet_rows.json`, each where it stands (the drafts are not copies of the park files), and refresh each park's hashes by `shasum -a 256` as the check gives it: one line in `bake.json` and two in `graph.json` per park, and no `.bin` change; if anything else changes, report `BLOCKED`. "
            "(2) `LEGIBILITY.md` line 68 and `ATTACK-READS.md` line 15, with the check's corrected names. "
            "(3) `src/combat/README.md`: delete both false sentences the check names. "
            "(4) The lantern beacon loaders in `assets/registry.d/lantern_beacon_detail.json` (and optionally the frame and lens rows of `lantern_beacon.json`), folded into `assets/registry.json` with `tools/fold_registry.py` in the same commit. "
            "(5) `design-v3/park/stages/4-park_sinkhole.md`'s prose citations, in place, except the two in sections the page marks as history (`### Historical round-2 and round-3 qualification` and the superseded historical win proof of 12 October): those are records of past work and stay as written; name them in the pull request. "
            "(6) The guard in `tests/park_schema_test.gd`, reading the four park files explicitly through the test's existing data path (it reads park data, not source, so the rules page's `SourceScan` rule does not apply), shown red once on a planted `.gd:12` that you do not commit. The stage-page drafts are left without a guard. "
            "Never add or remove a line in an edited page or data file. `design-v3/SKILL-BAR.md` is out of scope: its line 3 pins every citation to the commit it was written at, and they resolve there. Leave `lantern_beacon.PROVENANCE.txt`, `CONTRACTS.md` and `ARCHITECTURE.md` alone. In the pull request, list every claim on an edited page that you found false at the tip and left unchanged."
        ),
        done="No home row of the four park files and no citation you edited names a line number; each park's hash lines are refreshed and no `.bin` changed; the two `src/combat/README.md` sentences are gone; the lantern loaders name `src/presentation/beacon_look.gd` and `node scripts/registry-refs.mjs` and `python3 sketches/core-loop/tools/fold_registry.py --check` pass; the new park guard passes and was shown red; no line was added to or removed from an edited page; the plain `sketch:fast` call passes.",
        flight=FLIGHT.format(own="You own the citation files named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " Also run `node scripts/registry-refs.mjs`, `node --test scripts/registry-refs.test.mjs scripts/fold-registry.test.mjs`, `python3 sketches/core-loop/tools/fold_registry.py --check` and `npm run check:project`.",
    ),
}
