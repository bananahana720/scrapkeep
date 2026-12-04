"""Units of round 43, read by make-round.py. Each unit was scoped at `42582d118` by a read-only scout and checked by a second read-only agent; the two are on one scope page per unit (`scope-r43-<unit>.md`, written by scope-to-md.py). S9 gives code that holds a ctx one way to reach the audio node; C14 moves the dig drain and the lantern and mast view out of src/core/beacon.gd; B9 moves the bot driver's cadence fire hand into its own file; G31 closes four gaps in the Node checks."""
import pathlib
import runpy

_R41 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r41.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R41["COMMON"]
POOL = _R41["POOL"]
EXTRA = _R41["EXTRA"]
SCOPES_AT = "5fd5e9d8d130e8bc090284aa7753c851e7a9069f"
SCOPED_AT = "42582d118"

KNOWN_REDS = (
    " `project-guide/handoff/KNOWN-FAILING.tsv` at your base lists the tests that are red on `main`, each with the checks that fail: a red whose failing checks are exactly the ones its row names is not yours. "
    "Any other red you see, run alone on your branch and on the base before you call it yours or old."
)


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r43-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must add binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`; `git diff --stat {SCOPED_AT} " + BASE + "` shows what moved since."
    )


ONE_FAST = (
    " with one exception: this unit changes a script the fast check itself runs, so make exactly one plain call of `npm run sketch:fast -- --base " + BASE + "` after your last commit, with `GODOT_BIN` set to `$HOME/Applications/Godot_4.7.2.app/Contents/MacOS/Godot` (expanded before you change `HOME`), `HOME` set to a scratch folder under `artifacts/local/` and no `--test`"
)

FLIGHT = (
    "Other units are in flight in this round, and each owns its files until it lands: "
    "the audio lookup (`src/core/context.gd`, the audio lookup lines of `src/boss/waking.gd`, `src/combat/cannon_kit.gd`, `src/combat/ultimate.gd`, `src/combat/hero_hooks.gd`, `src/combat/kest_kit.gd`, `src/presentation/quiet_gun.gd`, `src/world/activities.gd`, `src/world/destructibles.gd`, `src/world/world.gd`, `src/ui/ability_bar.gd`, `src/ui/moss_bubble.gd` and `src/ui/workshop.gd`, the two audio lookups in `src/combat/combat.gd` (`_pike_cue` and `_bit_tell`), `tests/unit/sound_boundaries_case.gd`, `tests/destructibles_look_test.gd`, `tests/audio_cue_resolution_test.gd`, and the Context rows of `ARCHITECTURE.md` and `CONTRACTS.md`); "
    "the beacon split (`src/core/beacon.gd`, the new `src/presentation/beacon_look.gd` and its `.uid`, the dig drain added to `src/combat/combat.gd` (its preload block, `_on_stage_entered` and a new `_process`), the beacon preloads and setup line of `src/game.gd`, `src/presentation/hero_assets.gd`'s beacon lines, `tests/dig_combat_test.gd`, `tests/recipe_props_test.gd`, `tests/lantern_beacon_clearance_test.gd`, `tests/beacon_colour_test.gd`, `tests/hero_warden_assets_test.gd`, `tests/unit/mesh_primitive_owners_case.gd`, the L14 and L23 lists of `scripts/sketch-lint.baseline.json` and the L23 case of `scripts/sketch-lint.test.mjs`); "
    "the bot cadence cut (`tools/bot_driver.gd`, the new `tools/bot_cadence.gd` and its `.uid`, `tests/bot_cadence_band_test.gd`, `tests/bot_skill_bar_test.gd`, `tests/weapon_driver_test.gd`, `scripts/challenge/gates.mjs`, `scripts/challenge/gates-lib.test.mjs` and `scripts/challenge/README.md`); "
    "and the Node check gaps (`scripts/ci/selection-mutation.test.mjs`, `scripts/sketch-fast.mjs`, `scripts/sketch-fast.test.mjs`, `scripts/known-failing.test.mjs`, `scripts/lib/git.mjs`, `scripts/lib/git.test.mjs`, `scripts/hooks/pre-push.mjs` and `scripts/hooks/pre-push.test.mjs`). "
    "Two files are shared on purpose, in separate places: `src/combat/combat.gd` (the audio lookup unit changes only its two audio lookups; the beacon split adds the drain) and `src/game.gd` (the beacon split changes only its beacon preloads and setup line; the audio lookup unit leaves it alone). The coordinator lands the audio lookup before the beacon split. "
    "{own} If you find you must change a file another unit owns, or a part of a shared file the other unit owns, stop and say so in your report instead. The integration branch will move while you work. Before your last check, merge `origin/entropy/gate` into your branch (never rebase or force-push). "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "S9": dict(
        branch="entropy/s9-one-audio-lookup",
        findings="The row `SOUND-06` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("S9") + "\n\n"
            "**Why.** Code under `src` reaches the audio node seven ways, each with its own null guard, and two private helpers (`cannon_audio()` in `cannon_kit.gd`, `_h1_audio()` in `hero_hooks.gd`) exist only to wrap a lookup. `Game.audio()` is already the owner call. This unit gives code that holds a ctx one small call to it and moves every other lookup in `src` to `ctx.audio()` or `game.audio()`. Nothing a player sees or hears changes. This is slice 1, `src` only; the 24 reads in `tools` are a later unit, and tests are left alone.\n\n"
            "**The parts, as the check settles them.** Take the scout's parts 1 to 8 with the check's changes: "
            "(1) `src/core/context.gd` gains `func audio():` returning `root.audio() if root != null and root.has_method(\"audio\") else null`, after `build_module()`. `src/game.gd` is not touched. "
            "(2) to (5) Move the callers as the scope lists them, deleting each `var presentation = ...` line that served only the lookup, and deleting `cannon_audio()` and `_h1_audio()` with every caller moved in the same commit. "
            "Leave `src/presentation/world_fx/world_fx.gd` untouched (the check's trim 1). In `destructibles.gd`'s `_sfx_of`, read the root, as the check's trim 2 gives it, so a caller that passes a Dictionary with `root` and no `ctx` keeps its sound. "
            "Keep the two text pins the check names byte-identical (`cableway_hanger_test` reads `world.gd`'s text; `interact_prompt_binding_test` and `bmb_seams_case` read `activities.gd` and `waking.gd`). "
            "(6) Only the two test stand-ins the scope names gain `func audio(): return presentation.audio`, each in the same commit as the caller it serves (`destructibles_look_test`'s `FakeRoot` with the world part, `audio_cue_resolution_test`'s `FakeGame` with the UI part), so no commit leaves a test red; no expected value changes, and the label at `destructibles_look_test` line 346 may be reworded but its condition may not. This is the exception this brief makes to hard limit 1 of the rules page; it lifts nothing else. "
            "(7) The guard in `tests/unit/sound_boundaries_case.gd`: one check that the sorted files `SourceScan.matching` finds for the old spellings equal exactly the four allowed files (`res://src/game.gd`, `res://src/presentation/companion_body.gd`, `res://src/presentation/spillway_story.gd` and `res://src/presentation/title_stage.gd`), so a pattern that matches nothing fails too. Show it failing with one old line put back, then restore it. "
            "(8) The Context rows of `ARCHITECTURE.md` and `CONTRACTS.md`, and the one `presentation.audio.play(...)` example in `CONTRACTS.md`. "
            "In the pull request text, record for LEAD-37 that the files the formal models cover changed only their audio lookup lines and that no modelled state changed, and record the error-case change the scope names (a presentation with a null audio node used to raise a script error in four places and now stays silent; no live path builds one)."
        ),
        done="Under `src`, `git grep -n -P 'presentation\\.audio\\b|get\\(\"audio\"\\)|\"presentation\", \"audio\"|get_node_or_null\\(\"Presentation\"\\)' HEAD -- sketches/core-loop/src` prints only `game.gd`'s owner line and the three allowed Presentation children; `cannon_audio` and `_h1_audio` match nothing; `world_fx.gd` is unchanged; the new guard passes and was shown failing; in tests, only the two named stand-ins and the new guard in `tests/unit/sound_boundaries_case.gd` changed; the Context rows name `audio()`; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the audio lookup files named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The scope's focused list for that extra call: `world_fx_test`, `world_fx_dressing_test`, `destructibles_look_test`, `audio_cue_resolution_test`, `arena_stands_camp_test`, `call_in_test`, `cannon_ultimate_test`, `park_place_test`, `bay_map_limit_test`, `park_events_ancient_test`, `ultimate_knobs_test`, `highdraft_scenery_test`, `stake_mend_refusal_test`, `cableway_hanger_test`, `mind_quiet_gun_test`, `kest_set_piece_test`, `ui_caller_bubble_test`, `ui_ability_slots_test`, `w45_perf_hud_unit3_test`, `shot_bits_live_test`, `waking_fight_test` and `works_surge_test`, less any the plain call already ran. Expect the plain call to take 20 minutes or more. Also run `npm run check:project`.",
    ),
    "C14": dict(
        branch="entropy/c14-beacon-keeps-its-rules",
        findings="The row `CORE-05` of " + POOL + ", and `adr/TADR-014-source-layer-order.md` (where `src/core`, `src/combat` and `src/presentation` sit in the layer order).",
        body=(
            COMMON + "\n\n" + scope("C14") + "\n\n"
            "**Why.** `src/core/beacon.gd` holds the beacon's rules and state, and also a combat job (draining the dig roster's warm-up after a stage starts) and a presentation job (building the lantern and mast meshes, with six static mesh and material caches). Core should keep only the rules. The drain moves to `src/combat/combat.gd`, which spawns the dig roster and already handles `stage_entered`; the view moves to a new `src/presentation/beacon_look.gd`. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** Pin first: in `tests/dig_combat_test.gd`, add the drain check the check gives (reset the drain, enter stage 3, wait up to about 30 frames, check the roster drained), and see it pass on the unchanged code. "
            "Then take the scout's parts 1 to 5 in two commits, so no commit leaves the lint or a test red: the first moves the drain (part 1), deletes the `begin_dig_drain()` call in `place()`, and moves `tests/dig_combat_test.gd`'s direct drain call to `_game.combat.drain_dig_burst(8000)`, keeping `setup`'s signature for now; the second makes parts 2 to 5 together (the view move, the `beacon.gd` strip, every caller, the regenerated lint lists and the `sketch-lint.test.mjs` edit). This overrides the standing \"one commit for each part\". Take them with the check's three cuts: callers write `beacon.look = BeaconLook.new(beacon)` and `beacon.setup` is deleted; `BeaconLook` keeps no host after `_init`; and `hero_assets.gd` preloads `BeaconLook` and reads `BeaconLook.MAST_HEIGHT`. "
            "`BeaconLook` is `extends RefCounted` with no `class_name`, adds every child directly to the Beacon node in today's order and with today's names, and keeps the function name `_torus_mesh`, so the census pins in `tools/prim_census_pin.tsv` hold and `tests/unit/mesh_primitive_owners_case.gd` only changes its key. "
            "In `beacon.gd`, `look` stays untyped and `beacon_look.gd` is never loaded there (that would be an upward load the L20 rule refuses). Drop the six static caches (one beacon per game; the resource loader already caches each `load`). "
            "Regenerate the lint lists: L14 loses exactly the six `beacon.gd` lines and L23 loses `beacon.gd`. In `scripts/sketch-lint.test.mjs`, the L23 case's expected list becomes the one core script left, in the same commit, and its title says one script; this tightens a pin as its list shrinks and is the exception this brief makes to hard limit 1, lifting nothing else. "
            "Move every caller the check lists, in the same commit. Leave the `PROVENANCE.txt` and registry loader text alone. "
            "In the pull request text, name every deleted item the check lists, and record for the formal models that `combat.gd`'s `_on_stage_entered` gains one flag line and no deferred state, and that `in_ring` and `advance` stay in `beacon.gd`."
        ),
        done="`src/core/beacon.gd` loads only `event_kinds.gd` and holds no `_process`, drain, mesh, material, model path, clamp seat or static var; the drain lives in `combat.gd` and starts on `stage_entered`; `src/presentation/beacon_look.gd` (with its `.uid`) adds the same children under the Beacon node; every caller the check lists is moved; the new drain check passes before and after; the lint lists lose exactly six L14 lines and one L23 entry and gain nothing; the plain `sketch:fast` call and the Node checks pass; no pinned number, census row, colour check, clearance check, signal or save changes.",
        flight=FLIGHT.format(own="You own the beacon split files named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " Because this unit changes files under `scripts/`, also run `node --test scripts/sketch-lint.test.mjs`, `node scripts/ci/format-changed.mjs --base " + BASE + "`, `npm run lint:js` and `npm run check:project`.",
    ),
    "B9": dict(
        branch="entropy/b9-bot-cadence-hand",
        findings="The rows `TT-14`, `LEAD-208` and `LEAD-226` of " + POOL + ", and `project-guide/handoff/GATE.md` (what a change to `bot_driver.gd` must run).",
        body=(
            COMMON + "\n\n" + scope("B9") + "\n\n"
            "**Why.** `tools/bot_driver.gd` is about 4,380 lines. Units B6 and B8 cut the Brindle ring classes and the climb route planner out of it. The cadence fire hand (about 220 lines, with nine fields and two preloads only it uses) is the next whole subsystem, and the deaf-bot and audio guards that units B6 and B8 left reading only the driver should read the split files too.\n\n"
            "**The parts, as the check settles them.** (1) Before any change, run the scout's 12 `bot_run.gd` rows on the base, plus the check's completionist `pylon_engineer` pair and a pair for the pilot whose weapon uses `TRIGGER_LOB_SNAP` (find it in the code, and show from the rows that each trigger path you claim fired cadence windows), into `artifacts/local/b9-before/`; this is evidence, not a commit. "
            "(2) Add `tools/bot_cadence.gd` (`extends RefCounted`) with `fire(band)`, `roll_window(band)`, `aim_lob(reach_m)` and `reset()`, holding the cadence fields moved word for word and sharing the driver's `_totals` dictionary by reference, and commit its `.uid`. "
            "(3) The driver builds it in `_init` after `seed_value`, keeps `_cadence_fire_hand()` as its own guard plus one call, and drops the preloads only the hand used. "
            "(4) `tests/bot_cadence_band_test.gd`'s one direct call moves to the new owner (either form the check names; name the other in the pull request). No expected value changes. "
            "(5) Widen the deaf-bot, audio and reach-in guards to read `bot_driver.gd` plus every `res://tools/*.gd` the driver preloads, never every `tools/bot_*.gd` (two of those read audio and the clock on purpose): `scripts/challenge/gates.mjs`, `scripts/challenge/gates-lib.test.mjs`, `tests/bot_cadence_band_test.gd`, `tests/bot_skill_bar_test.gd` and `tests/weapon_driver_test.gd`. Add checks; rename none. In the three Godot tests, read each file with `SourceScan.text` (or keep the test's existing file read), and take the file list from the driver's `preload(\"res://tools/...\")` lines; never use `SourceScan.matching`, `captures` or `sources` there, which take folders and would make the fast check count these slow bot tests as folder guards. Each widened scan fails on an empty read and on an empty preload list. Update the gate 4 line of `scripts/challenge/README.md` to name the widened scan. This closes `LEAD-208` and `LEAD-226`; say so. If a test's own file read moves onto `SourceScan`, remove its L19 key with `--write-baseline` in the same commit. "
            "(6) Rerun the bot rows on your head into `artifacts/local/b9-after/` and compare them, ignoring only `wall_seconds`, `run_id` and `comic_page`; every row must match. "
            "In the pull request text, record the lead the check names: a later change to `tools/bot_cadence.gd` alone will not pick `skill_band_test` or `matchup_lab_driver_test`, because the driver is a hub file the fast check does not follow."
        ),
        done="`tools/bot_cadence.gd` (with its `.uid`) owns the cadence state and its four calls; `tools/bot_driver.gd` has no `_cadence_` field, no `_roll_cadence_window` and no preload only the hand used, and its `_cadence_fire_hand()` is the guard plus one call; the guards read the driver and every tools file it preloads; every bot row matches before and after; no test expectation changed; the plain `sketch:fast` call and the Node checks pass, and each test in the extra named bot call passes or fails only its `KNOWN-FAILING.tsv` row's checks.",
        flight=FLIGHT.format(own="You own the bot cadence files named above, for this round."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " First run `npm run sketch:fast -- --base " + BASE + " --dry-run` and put its selection in the pull request. The plain call skips tests marked as bot runs, so after it make one extra named call: `npm run sketch:fast -- --test bot_skill_bar_test --test skill_band_test --test posture_bands_test --test posture_bands_reactor_test` (about 25 minutes; `project-guide/handoff/GATE.md` asks for the two posture tests on any driver change). Also run `node scripts/ci/format-changed.mjs --base " + BASE + "`, `npm run lint:js` and `npm run check:project`. Tell the coordinator in your report that the bot shards and bands rerun at landing.",
    ),
    "G31": dict(
        branch="entropy/g31-node-check-gaps",
        findings="The rows `LEAD-235`, `LEAD-236`, `LEAD-240` and `LEAD-246` of " + POOL + ". The row `LEAD-235` names `tests/world_one_mass_route_test.gd`; the stand-in is `tests/doubles/world_one_mass_route.gd`.",
        body=(
            COMMON + "\n\n" + scope("G31") + "\n\n"
            "**Why.** Four small gaps in the Node checks: a live case that passes only because two real stand-ins lack a method; a diff reader that breaks on two git settings; a ledger name check that accepts a typo; and a git helper that throws the wrong error, beside a hook warning that leaves out one step.\n\n"
            "**This unit changes how developer tools behave, on purpose.** The rules page's hard limit 1 and its work order step 3 are written for moves that change nothing observable. Each part here fixes a tool no player meets, and each planted case is meant to fail on the base and pass on your head. Run each planted case once on the base and give its failing line in your report.\n\n"
            "**The parts, as the check settles them.** One commit per lead. "
            "(1) `LEAD-240`: in `scripts/known-failing.test.mjs`, the first rule of `printable()` requires every non-empty piece of the named check to appear in the source, and at least one piece of six or more characters; the format-string rule is unchanged. Plant \"camper sede 2 reported its arrivals\" among the bad names. The live ledger must still pass. "
            "(2) `LEAD-236`: `baseTexts` in `scripts/sketch-fast.mjs` passes `-c diff.suppressBlankEmpty=false -c core.quotePath=false` to git and strips git's trailing tab from a `+++ b/` path. Do not make the parser accept an empty line inside a hunk: the test that pins that it throws stays. The two assertions in `scripts/sketch-fast.test.mjs` that match the old git command text become the stricter forms the check gives; that edit is allowed. The new temp-repo case names its non-ASCII file with an NFC literal and removes its folder in a `finally` block. "
            "(3) `LEAD-235`: the C11 case in `scripts/ci/selection-mutation.test.mjs` plants its own stand-in that lacks `is_charging`, built in memory from the real index, and asserts the pick names it; keep the existing assertions. "
            "(4) `LEAD-246`: `git()` in `scripts/lib/git.mjs` builds its failure message with `String(ran.stderr || ran.stdout || \"\").trim()`, with the planted byte-buffer case; and `executeHookPlan` in `scripts/hooks/pre-push.mjs` gains one injected option for the dated-records step, run after the known-failing step and before the drift check, so the drift warning names it. "
            "Leave, and list in your report, the two items the check names for later (paths git still quotes, and `scripts/deep-sweep.mjs`'s diff reader)."
        ),
        done="Four commits, one per lead; each planted case fails on the base and passes on your head; `node --test scripts/known-failing.test.mjs scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs scripts/lib/git.test.mjs scripts/hooks/pre-push.test.mjs scripts/dated-records.test.mjs` passes (never `node --test` on `scripts/sketch-fast.mjs` or `scripts/hooks/pre-push.mjs`, which run their main when started); the live ledger passes the tightened `printable()`; the hook's drift warning names the dated-records step; `npm test`, `node scripts/ci/node-tests.mjs --shuffle`, the format and lint checks and the one plain `sketch:fast` call pass, and the push passes the pre-push hook.",
        flight=FLIGHT.format(own="You own the Node check files named above, for this round."),
        checks=NODE_CHECKS.format(node_exception=ONE_FAST, base=BASE) + " Give the tier rows its log prints for your changed files.",
    ),
}
