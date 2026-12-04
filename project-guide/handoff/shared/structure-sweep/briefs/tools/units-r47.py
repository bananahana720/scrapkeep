"""Units of round 47, read by make-round.py. Each unit was scoped at `6fe1e4a59` by a read-only scout and checked by a second read-only agent; the two are on one scope page per unit (`scope-r47-<unit>.md`). T15 resets the statics the batch driver misses and fixes two test-guard gaps; V7 renames StubBoss's private spec list and drops one string guard; B11 makes the bot guards read every script the bot driver pulls in and makes one bot check deterministic; E4 moves three per-run state dicts from `run.set_meta` into one unsaved field and deletes a dead meta write. The fifth candidate, W10 (WORLD-10), was scoped and left: every split of `activities.gd` that passes lint adds more code than it removes (`scope-r47-w10.md`)."""
import pathlib
import runpy

_R45 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r45.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R45["COMMON"]
POOL = _R45["POOL"]
EXTRA = _R45["EXTRA"]
SCOPES_AT = "b0e74043e03c4cb1dbfc519cc9ade1845d9aa23e"
SCOPED_AT = "6fe1e4a59"

KNOWN_REDS = (
    " `project-guide/handoff/KNOWN-FAILING.tsv` at your base lists the tests that are red on `main`, each with the checks that fail: a red whose failing checks are exactly the ones its row names is not yours. "
    "Any other red you see, run alone on your branch and on the base before you call it yours or old."
)

BUGFIX_PIN = (
    " This part fixes a gap, so its new check fails on the base by design: the rules page's \"pin the behaviour first and see it pass on the unchanged code\" does not apply to it. Show the new check failing on the base and passing on your head, and quote the failing line in the pull request."
)


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r47-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must add binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit."
    )


FLIGHT = (
    "Other units are in flight, and each owns its files until it lands: "
    "unit G33 (`scripts/sketch-fast.mjs`, `scripts/ci/selection-mutation.test.mjs`, `scripts/hooks/pre-push.mjs`, `scripts/hooks/pre-push.test.mjs`, `scripts/sketch-lint.mjs` and `scripts/sketch-lint.test.mjs`); "
    "unit C15 (`src/boss/mind_attacks.gd` and its move to `src/combat`, `src/combat/boss_attacks.gd`, `src/boss/boss_rules.gd`, the `CONTACT_KINDS` reads and the new `BossAttacks` preload in `src/boss/boss.gd`, `src/boss/mind.gd` and `src/boss/waking.gd`, every file that names the deck's path, and the boss scripts row of `CONTRACTS.md`); "
    "unit S10 (`src/world/stake_devices.gd`, `src/presentation/highdraft_scenery.gd`, line 129 of `src/presentation/world_fx/world_fx.gd`, `tests/world_fx_test.gd`, the twelve tools that read `presentation.audio` and `tests/unit/sound_boundaries_case.gd`); "
    "unit T15 (`src/presentation/ambient_life.gd`, `src/presentation/work_machines.gd`, `src/combat/projectile.gd`, `src/presentation/voice_synth.gd`, `tools/test_batch_driver.gd`, `tests/test_batch_reset_test.gd` and `tests/unit/model_loads_case.gd`); "
    "unit V7 (the private `_weak_parts` lines of `src/boss/stub_boss.gd`, `src/boss/waking.gd` and `src/boss/mind.gd`, and `src/presentation/w50_asset_hooks.gd`); "
    "unit B11 (`tests/bot_skill_bar_test.gd`, `tests/weapon_driver_test.gd`, `tests/bot_cadence_band_test.gd`, the new `tests/unit/bot_driver_sources_case.gd`, `scripts/challenge/gates-lib.mjs` and `scripts/challenge/gates-lib.test.mjs`); "
    "and unit E4 (`src/core/run_state.gd`, `src/build/consumables.gd`, `src/build/companion.gd`, `src/world/trade_pockets.gd`, `src/build/build.gd`, `tests/w50_systems_opt_regression_test.gd`, `tests/build_clock_test.gd` and the RunState rows of `CONTRACTS.md`). "
    "{own} If you find you must change a file another unit owns beyond what this brief allows, stop and say so in your report instead. "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "T15": dict(
        branch="entropy/t15-statics-the-driver-misses",
        findings="The rows `LEAD-274` and `LEAD-182` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("T15") + "\n\n"
            "**Why.** Warm-batched tests share one engine process, and `tools/test_batch_driver.gd` resets each module's static state between test files. Three static caches have no reset (`ambient_life.gd`'s `_painted`, `work_machines.gd`'s `_rows` and `_painted`), and `Projectile.reset_for_tests()` clears one of its four statics. `VoiceSynth.reset_for_tests()` clears its samples before it waits for a bake in flight, so a late sample can survive the reset. The model-read guard takes a load's type from an unquoted variable. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per code part. "
            "(1) `LEAD-274`, widened to `Projectile`: a `reset_for_tests()` in `ambient_life.gd` and `work_machines.gd` (every static in each), three more nulls in `Projectile.reset_for_tests()`, the two calls in the batch driver right after `LampSwarm.reset_for_tests()`, and the baseline rewritten so it loses exactly six L14 lines and nothing else; the plant in `tests/test_batch_reset_test.gd` sets each static before a driver reset and checks it is cleared after, using the typed resources the check names and leaving the existing `_held_rim` check unchanged. "
            "(2) `LEAD-182`, first gap: `VoiceSynth.reset_for_tests()` takes `_lock` before `_cache_lock` and releases it last, in the order `samples()` takes them; the plant is the scope's two-thread race, with the reset thread started from a lambda, both threads joined before the next driver reset, and a new check that `_samples` is empty. "
            "(3) `LEAD-182`, second gap: `tests/unit/model_loads_case.gd` takes a type only from a quoted second argument, with the scope's `good/g.gd` plant added to the cleanup list. "
            "(4) `LEAD-182`, third gap (a static `Semaphore` skipped by lint rule L14): no code, because no static Semaphore exists and the fix rewrites tests in `scripts/sketch-lint.test.mjs`, which G33 owns; give the reasons in the pull request. "
            + BUGFIX_PIN +
            " Run `ambient_view_test` and `ambient_hook_test` together in one warm batch under `--shuffle` and read the log for null-material errors; if any appear, report `BLOCKED` for the `ambient_life.gd` part only and land the rest. "
            "Leave the other resource caches in the L14 list; name the ones a test could see leaking (the check lists them) in the pull request as a proposed lead."
        ),
        done="Three code commits (parts 1 to 3; part 4 is pull request text only); against the integration branch the baseline loses exactly the six L14 lines `ambient_life.gd:_painted`, `work_machines.gd:_painted`, `work_machines.gd:_rows`, `projectile.gd:_rim_quad`, `projectile.gd:_shell_material` and `projectile.gd:_shell_mesh` and gains none; each new check fails on the base and passes on your head; no existing expectation changed; no production path changed outside the reset functions and the driver; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the T15 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base-check --shuffle` and names `test_batch_reset_test`, `unit_suite_test` (it runs `tests/unit/model_loads_case.gd`), `work_machines_test`, `ambient_view_test`, `ambient_hook_test`, `buff_ledger_test` and `dev_boundaries_owners_test`. Also run `node --test scripts/sketch-lint.test.mjs`.",
    ),
    "V7": dict(
        branch="entropy/v7-weak-specs-and-cartridge-call",
        findings="The rows `LEAD-270`, `LEAD-271` and `LEAD-272` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("V7") + "\n\n"
            "**Why.** Unit V6 gave `StubBoss` a public `weak_parts()` that returns a Dictionary of live part nodes, beside a private `_weak_parts()` that returns an Array of part specs; the two names invite a mix-up. V6 also left the new public `hold_cartridge` behind a `has_method` string guard that would skip quietly after a rename. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per code part. "
            "(1) `LEAD-271`: rename the private `_weak_parts` to `_weak_specs` at exactly six sites: its definition and two callers in `stub_boss.gd`, the override and one caller in `waking.gd`, and the override in `mind.gd`. Keep the public `weak_parts()` and `arena_waking_dress.gd`'s `_dress_weak_parts` and `module.weak_parts()`. Unit C15 edits other lines of `waking.gd` and `mind.gd` (a preload and the `CONTACT_KINDS` reads); you may edit these six lines of its files, and nothing else in them. "
            "(2) `LEAD-272`, the cartridge half: in `w50_asset_hooks.gd`'s `dress_consumable_drop`, the two guard lines become the plain `drop.hold_cartridge(model)`. Add no preload and do not retype the parameter (either adds a lint edge). Name the two fallbacks that only a non-Cradle node reaches (`drop.get(\"consumable_id\") != null` and the `trim_prefix(\"ConsumableDrop_\")` name fallback) in the report as delete candidates, and leave them. "
            "(3) `LEAD-272`, the hud half, and (4) `LEAD-270`: no code. Give the scope's reasons and counts in the pull request (the hud guard is needed while `ctx.boss` can be a Waking or Mind with no `fight_phases`; making `_parts` public touches about 35 definitions and the asset registry). Do not edit `hud.gd`, `bake_warm.gd` or `tests/unit/world_reach_ins_case.gd`."
        ),
        done="`git grep -n -P '\\b_weak_parts\\b' -- sketches/core-loop` prints nothing; `git grep -n -P '_weak_specs' -- sketches/core-loop` prints exactly six lines (three in `stub_boss.gd`, two in `waking.gd`, one in `mind.gd`); `git grep -n -P 'has_method\\(\"hold_cartridge\"\\)' -- sketches/core-loop` prints nothing; `hud.gd`, `bake_warm.gd` and `world_reach_ins_case.gd` are unchanged; no test expectation changed; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the V7 lines and file named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base-check` and names `w50_3d_assets_test`, `boss_weak_points_test`, `boss_weak_parts_test`, `boss_weak_crew_test`, `boss_weak_crew_record_test`, `boss_weak_visuals_test`, `waking_fight_test`, `mind_fight_test`, `mind_plate_reach_test`, `stub_boss_phase_test`, `stub_boss_read_test`, `stub_boss_seat_test` and `hud_phase_read_test`. `src/boss/boss.gd` is not touched; `stub_boss.gd`, `waking.gd` and `mind.gd` are covered by no formal model page except as the BrindleReel pages list them, so say in the pull request that a private rename changes no modelled state.",
    ),
    "B11": dict(
        branch="entropy/b11-bot-guards-read-every-preload",
        findings="The rows `LEAD-257` and `LEAD-256` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("B11") + "\n\n"
            "**Why.** Three Godot guards check the bot driver's source rules (no key writes, no reach into `weapon_driver`'s private members, no beat reads), each with its own one-level reader of the driver's preloads, so `tools/skill_band.gd`, which only `tools/bot_cadence.gd` preloads, is never read; gate 4 in `scripts/challenge/gates-lib.mjs` reads one level too. Check c5 of `tests/bot_skill_bar_test.gd` failed once under load, because a live line on the ball can erase the card hand's fire. Nothing a player sees or hears changes.\n\n"
            "**This unit changes test and tool behaviour on purpose.** Each guard now reads more files, and c5 gets one setup line. No check's condition or label changes.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) `LEAD-256`: in c5, add `_game.player.cut_line(\"test\")` between the weapon swap and `var card = _fresh(\"completionist\")`, and add the trigger, `kit.hooked` and `kit.line_state` to c5's detail string; keep its condition and label byte for byte; add no weapon_driver pin and no restore after c5. Run `--hand-only` on the base and on your head, and confirm checks 12 and 13 still pass. Say in the pull request that the one red run could not be reproduced and the line erase is the only state-dependent input found by reading. "
            "(2) `LEAD-257`: the new `tests/unit/bot_driver_sources_case.gd` walks `tools/bot_driver.gd`'s preloads breadth first at any depth under `tools/` (pattern `preload\\(\"([^\"]+\\.gd)\"\\)`, a seen set for cycles), reads every file through `SourceScan.text` and matches through `SourceScan.search` (never `sources`, `matching` or `captures`, and never naming them), fails when the start preloads nothing under its folder, and checks that it reached both `bot_cadence.gd` and `skill_band.gd`. It holds the three rules with their labels; the deaf-bot rule runs on comment-stripped text with the moved `_strip_gd_comment`. Its scratch cases are only a start with no preload under its folder and a cycle that ends, as `.gd` files under `OS.get_temp_dir()` that it removes. In the same commit, delete the three old guards, their calls, their now-unused `SourceScan` consts and `_strip_gd_comment`'s old copy. "
            "(3) gate 4: `driverAuditReads` follows preloads with a queue and a seen set, with the same comment stripping, pattern and throws; the pinned list of real files in `scripts/challenge/gates-lib.test.mjs` gains `\"tools/skill_band.gd\"` as its ninth entry (this one expected-value edit is authorized), and a new test covers depth two, a cycle and an empty read at depth two; the existing fixture test's assertions stay. "
            "The header bullet of `bot_skill_bar_test.gd` that names \"a scan of its text\": delete the whole bullet if every word of it describes the moved scan, since a deleted line adds no comment; otherwise leave it unchanged and say so in the pull request. In the pull request, name the selection change the check describes (a change to `tools/bot_cadence.gd` stops picking `weapon_driver_test` and `bot_skill_bar_test`; two tests drop from tier 0 to tier 1) and do not edit `scripts/sketch-fast.mjs`, which G33 owns."
        ),
        done="`git grep -n -P 'tools/\\[a-z0-9_\\]\\+|RegEx\\.new' -- sketches/core-loop/tests/bot_skill_bar_test.gd sketches/core-loop/tests/weapon_driver_test.gd sketches/core-loop/tests/bot_cadence_band_test.gd` prints nothing; the new case and its `.uid` read all nine files and fail on a planted break of each rule (uncommitted) and on a start with no preload; `driverAuditReads` returns nine files with `skill_band.gd` last and the new depth-two test fails on the base; c5 keeps its condition and label and passes with checks 12 and 13; no other expectation changed; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the B11 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The extra call carries `--base-check` and names `bot_skill_bar_test` (it is bot-marked, so the plain call only lists it; it runs 32 child bot runs, roughly 4 to 19 minutes). Also run `node --test scripts/challenge/gates-lib.test.mjs` and `node scripts/ci/format-changed.mjs --base " + BASE + "`.",
    ),
    "E4": dict(
        branch="entropy/e4-run-stash",
        findings="The row `CORE-18` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("E4") + "\n\n"
            "**Why.** Game modules keep per-run state on the run object with `set_meta`, which no type, no reader list and no reset owns: `RunState.begin()` erases three keys by name, and the meta never reaches a save. The three keys that `begin()` already clears (`Consumables`' w50 state, `Companion`'s salvage state, `TradePockets`' contracts) move into one unsaved field `stash`, cleared by `begin()`. A fourth meta write (`run_tags` in `build.gd`) has no reader. Nothing a player sees or hears changes, and nothing saved changes.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) Pin first, in `tests/w50_systems_opt_regression_test.gd`'s `_test_run_state_ingots_and_overrides`, exactly as the check's plan gives it: a real Context with `ctx.run = run`, `Consumables.fire_w50` for the duplicator and the overload fuse, `TradePockets.sign_overtime_contract(run)`, a seated cog_scoop pair built the way `w50_isaac_economy_test.gd` builds one, `run.stage == 1` asserted before the second `begin()`, and the salvage streak read from `on_salvage_kill`'s return (2 before, 1 after). See it pass on the unchanged code and commit it alone. "
            "(2) `var stash := {}` beside `var extra`, `stash = {}` in `begin()` in place of the three-line meta loop, the six call sites in `consumables.gd`, `companion.gd` and `trade_pockets.gd` on `run.stash`, and the test line that asks whether the contract key is set now asks `run.stash` (change that check's message from \"run meta\" to name the new owner; its strength is unchanged). Do not add `stash` to `snapshot()`, `restore()`, `ENTRANCE_KEYS` or the entrance doc functions. Add `stash` to the RunState field list in `CONTRACTS.md`: unsaved, cleared by `begin()`, absent from the snapshot and the entrance doc. "
            "(3) Delete the dead `run_tags` meta write in `build.gd`. This delete is named and approved (ruling `es`). Dropping the `and run.get_meta(\"run_tags\", []) == [\"scrapless\"]` half of the check in `tests/build_clock_test.gd` is part of that delete, not a weakened test, since `_build.run_tags()` still pins the same tags. Drop the two `run_tags` mentions in `CONTRACTS.md`. Leave `DESIGN-NOTES.md`, a dated record. "
            "Unit C15 edits the boss scripts row of `CONTRACTS.md`; you may edit the RunState rows of that page, and nothing else in it. "
            "`run_state.gd` is covered by the Rewards, EarnedSave and Destructibles model pages under `.agents/skills/scrapkeep-verify-formal/references/`: say in the pull request that `begin()`'s modelled transitions are unchanged, that no name the pages cite is renamed, and that their cited line numbers move by a line or two. Leave `w50_challenge_stakes` on `set_meta` and report its carry-over between two stage-1 runs as a lead; report that `Companion.reset_salvage_stage` and `StakeDevices.reset_challenge_stakes` have callers only in tests. Leave the six run-log feeds, the `run_state.gd` split and any lint guard."
        ),
        done="`git grep -n -P 'w50_consumable_state|w50_trade_contracts|w50_companion_salvage' -- sketches/core-loop/src/core/run_state.gd` prints nothing; `git grep -n -P 'run\\.(get_meta|set_meta|has_meta)\\((W50_STATE_META|SALVAGE_META|CONTRACT_META)' -- sketches/core-loop` prints nothing; `git grep -n -F 'run_tags\"' -- sketches/core-loop/src sketches/core-loop/tests sketches/core-loop/CONTRACTS.md` prints nothing; `stash` is in no snapshot, restore or entrance function; the pin passed before the change and passes after; no other expectation changed; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the E4 files and rows named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " `src/core/run_state.gd` is a hub file, so the plain call picks widely and may defer tier-1 tests past its budget; read its deferred list. The extra call carries `--base-check` and names `w50_systems_opt_regression_test`, `w50_isaac_economy_test`, `w50_ui_stage_d_test`, `risk_reward_distribution_test`, `start_pick_test`, `build_clock_test` and `invariant_guards_test`. Also run `npm run check:project` (CONTRACTS.md changed).",
    ),
}
