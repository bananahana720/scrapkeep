"""Units of round 46, read by make-round.py. Both were scoped at `76d7704ab` with round 45 (scope pages `scope-r45-c15.md` and `scope-r45-s10.md`) and waited for unit V6, which owned files they change. C15 moves the Mind's attack deck from `src/boss` down to `src/combat`, so combat stops loading it from the boss layer; S10 moves the audio lookups left after S9 onto `ctx.audio()` and `game.audio()` and pins the allowed lookups by line text."""
import pathlib
import runpy

_R45 = runpy.run_path(str(pathlib.Path(__file__).with_name("units-r45.py")), init_globals=dict(BASE=BASE, DELETE=DELETE, NODE_CHECKS=NODE_CHECKS, GODOT_CHECKS=GODOT_CHECKS))
COMMON = _R45["COMMON"]
POOL = _R45["POOL"]
EXTRA = _R45["EXTRA"]
SCOPES_AT = _R45["SCOPES_AT"]
SCOPED_AT = _R45["SCOPED_AT"]

KNOWN_REDS = (
    " `project-guide/handoff/KNOWN-FAILING.tsv` at your base lists the tests that are red on `main`, each with the checks that fail: a red whose failing checks are exactly the ones its row names is not yours (`matchup_lab_test` has such a row). "
    "Any other red you see, run alone on your branch and on the base before you call it yours or old."
)

GUARD = r'''"(?m)^[^\\n]*(?:presentation\\.audio\\b|get\\(\"audio\"\\)|\"presentation\", \"audio\"|get_node_or_null\\(\"Presentation\"\\)|has_method\\(\"audio\"\\)|call\\(\"audio\"\\))[^\\n]*"'''


def scope(unit):
    return (
        f"**Your scope page.** A read-only scout scoped this unit at `{SCOPED_AT}`, and a second read-only agent tried to break the scope. Read both in full: "
        f"`git show {SCOPES_AT}:project-guide/handoff/shared/structure-sweep/briefs/scope-r45-{unit.lower()}.md` (it is long; read it in parts if your tool cuts it off). "
        "It names the lines, the callers, the pins and the expected figures. Where the check corrects the scope, the check wins, and the check's list of what the brief must add binds you as if it were written here; where this brief differs from either, this brief wins. "
        f"Its line numbers are at `{SCOPED_AT}`; your base also holds units V6 (public calls instead of private names in `src/presentation` and `src/ui`) and T14 (test gaps), so `git diff --stat {SCOPED_AT} " + BASE + "` shows what moved since. Treat every caller list in the scope as a floor: after each change, rerun the search and move every hit."
    )


FLIGHT = (
    "Other units are in flight, and each owns its files until it lands: "
    "unit G33 (`scripts/sketch-fast.mjs`, `scripts/ci/selection-mutation.test.mjs`, `scripts/hooks/pre-push.mjs`, `scripts/hooks/pre-push.test.mjs`, `scripts/sketch-lint.mjs` and `scripts/sketch-lint.test.mjs`); "
    "unit B10 (`tools/bot_driver.gd`, the new `tools/bot_gate_props.gd` and `scripts/challenge/gates-lib.test.mjs`); "
    "unit W9 (`src/world/stage_map.gd`, `src/world/map_gorge.gd`, `src/world/map_dig.gd`, `src/world/events/event_ground.gd`, `src/world/world.gd` and `tests/doubles/map_probe_floors.gd`); "
    "unit C15 (`src/boss/mind_attacks.gd` and its move to `src/combat`, `src/combat/boss_attacks.gd`, `src/boss/boss_rules.gd`, the `CONTACT_KINDS` reads in `src/boss/boss.gd`, `src/boss/mind.gd` and `src/boss/waking.gd`, every file that names the deck's path, and `scorecard.py` under `project-guide/handoff/shared/alpha-status/intent-check/`); "
    "and unit S10 (`src/world/stake_devices.gd`, `src/presentation/highdraft_scenery.gd`, line 129 of `src/presentation/world_fx/world_fx.gd`, `tests/world_fx_test.gd`, the twelve tools that read `presentation.audio` and `tests/unit/sound_boundaries_case.gd`). "
    "{own} If you find you must change a file another unit owns, stop and say so in your report instead. The integration branch will move while you work. Before your last check, merge `origin/entropy/gate` into your branch (never rebase or force-push). "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand. Your checks name the base commit; once you have merged a newer tip of `origin/entropy/gate`, give that tip as `--base` instead, in every check you rerun."
)

UNITS = {
    "C15": dict(
        branch="entropy/c15-mind-deck-in-combat",
        findings="The rows `COMBAT-15` and `LEAD-228` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("C15") + "\n\n"
            "**Why.** `src/combat` sits below `src/boss` in the layer order (TADR-014), but four combat files (`cannon_kit.gd`, `combat.gd`, `relic_swaps.gd`, `ultimate.gd`) load `src/boss/mind_attacks.gd`, because the Remembered Cannon fires the Mind's own attack deck. The deck is a fact both layers share, so it belongs in the lower one, beside `hazard.gd` and `boss_attacks.gd`, which unit C13 moved the same way. Four entries of lint list L20 go. Nothing a player sees or hears changes.\n\n"
            "**The parts, as the check settles them.** Part 1 is one commit: the scope's part 1 exactly, with the check's additions. `git mv` the file and its `.uid` (keep the uid, the file name and the const name `MindAttacks`); delete its `Arena` and `Rules` preloads; make `radius: float` required in all eight signatures, after rerunning the check's caller search (19 calls at the scope's tip; only five test calls omit it, and each passes `Arena.FLOOR_R` explicitly so no test input changes); put `const CONTACT_KINDS := [\"stomp\", \"ram\", \"slam\"]` with the other consts at the top of `src/combat/boss_attacks.gd` in that order, delete it from `src/boss/boss_rules.gd`, set `const VERBS := BossAttacks.CONTACT_KINDS` in the deck, and switch every reader; rewrite every path to the deck; give `tests/boss_owners_test.gd` and `tests/threat_sites_test.gd` the new path in every list so no guard looks for a path no file holds; give `scorecard.py` the new path; add the combat row to `ARCHITECTURE.md`, the `CONTRACTS.md` line and one Files row in `src/combat/README.md`. "
            "In `tests/mind_plate_reach_test.gd`, replace the `Rules` preload with the `BossAttacks` one (its only use moves) and add an `Arena` preload; `tests/challenge_dials_test.gd` also needs an `Arena` preload for its one call. Delete the comment block in `tests/mind_attack_families_test.gd` that names the old path (through its bare `#` line) and keep the evidence-limit paragraph. "
            "Part 2, `mind_hand.gd` loading `boss/boss_model.gd`: leave it and say why in the pull request, as the scope gives it. "
            "Do not edit `design-v3/pilots/cannon.md` (a dated spec), frozen pages, the survey pages or the pool. In the pull request, name each formally covered file you touch (`boss.gd` and `boss_rules.gd` under BrindleReel, `combat.gd` under DeferredEffects, `cannon_kit.gd` under WeaponCadence) and say that only where a constant is defined changes, and no modelled state; and say that the attack sheet's source labels in its `artifacts/local` output now read `combat/mind_attacks.gd:...`."
        ),
        done="`git grep -n -F 'boss/mind_attacks' -- sketches/core-loop project-guide/handoff/shared/alpha-status ':(exclude)sketches/core-loop/design-v3/pilots/cannon.md'` prints nothing (`cannon.md` is a dated spec that keeps the old path); `git grep -n -P 'res://src/boss/' -- sketches/core-loop/src/combat` prints only `mind_hand.gd`; `git grep -n -w CONTACT_KINDS -- sketches/core-loop/src/boss` prints only `BossAttacks.CONTACT_KINDS` reads in `boss.gd`, `mind.gd` and `waking.gd`; against the integration branch the baseline loses exactly the four L20 lines (`cannon_kit`, `combat`, `relic_swaps`, `ultimate` to the deck) and gains none; no test expectation changed; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the C15 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The scope's focused list is the list for that extra call, and it carries `--base-check`. Also run `node scripts/ci/format-changed.mjs --base " + BASE + "` and `npm run check:project`.",
    ),
    "S10": dict(
        branch="entropy/s10-audio-lookups-in-tools",
        findings="The rows `SOUND-06` and `LEAD-254` of " + POOL + ".",
        body=(
            COMMON + "\n\n" + scope("S10") + "\n\n"
            "**Why.** Unit S9 gave the game one audio lookup (`ctx.audio()` for code that holds a ctx, `game.audio()` for code that holds the game) and moved every caller under `src` but three. Twelve tools still read `presentation.audio` (24 lines), and three `src` files repeat the body of `Context.audio()` because their test fakes were Dictionaries. S9's guard pins whole files, so a second old lookup inside an allowed file passes. Nothing a player hears changes.\n\n"
            "**The parts, as the check settles them.** One commit per part. "
            "(1) The scope's part 1: `stake_devices.gd`, `highdraft_scenery.gd` and line 129 of `world_fx.gd` call `ctx.audio()`; `stake_devices.gd`'s `_audio()` is deleted; `tests/world_fx_test.gd` hands WorldFx a real `Context` with a real `GameEvents`, and `FakeEvents` is deleted. This test change is the one named exception to the rules page's hard limit 1, as S9's two doubles were: no expected value changes. If a typed Context field refuses a fake at runtime, use the scope's fallback, an inner `FakeCtx` with `func audio(): return null`. "
            "(2) The scope's part 2: the 24 lines in twelve tools call `_game.audio()` (or `game.audio()`), and `press_latency_capture.gd`'s `_audio()` keeps its null guard and shrinks to one line. "
            "(3) The guard: in `tests/unit/sound_boundaries_case.gd`, replace only the whole-file audio lookup check with one that collects every line under `res://src` and `res://tools` that matches this pattern, written in GDScript exactly as `" + GUARD + "` (it compiles to the scope's pattern with `|call\\(\"audio\"\\)` added), and compares the sorted list of `\"<path>: <stripped line>\"` rows with exactly the nine rows the scope's part 3 lists (duplicates included). Prefer scanning the source text the case already holds for `src` and `tools` with `SourceScan.search` per file; read again through `SourceScan.captures` only if it does not hold both. After merging the integration tip, check that the nine row texts still match the files byte for byte (V6 edited `hud.gd`; its audio line must still read `var audio = game.audio() if game.has_method(\"audio\") else null`). Show it failing on four plants you do not commit: a second `get_parent().get(\"audio\")` line in `title_stage.gd`, one `_game.presentation.audio` line in a tool, `stake_devices.gd`'s old `_audio()` body, and a bare `x.call(\"audio\")` line. "
            "Leave what the scope leaves (`destructibles.gd`'s `call(\"audio\")`, the `has_method(\"audio\")` guards in `hud.gd` and `camp_hub.gd`, the per-file `_audio()` wrappers that call the owner, `presentation.gd`'s own references, the `gates-lib` fixtures, `bot_options.apply_audio`) and the roughly 130 `presentation.audio` reads under `tests/`, which the guard does not scan. If a run shows `highdraft_scenery_test` reaching `_beat_offset`, report it rather than patching that test. The pool rows are the coordinator's to edit."
        ),
        done="`git grep -n -P 'presentation\\.audio\\b' -- sketches/core-loop/tools` prints nothing; `git grep -n -P 'has_method\\(\"audio\"\\)' -- sketches/core-loop/src` prints only `context.gd`, `destructibles.gd`, `hud.gd` and `camp_hub.gd`; `stake_devices.gd` has no `_audio` function; the new guard finds exactly the nine pinned rows and failed on each of the four plants; `world_fx_test` builds a real Context and `FakeEvents` is gone; no other test changed and no expected value changed; no comment added; the plain `sketch:fast` call and the extra named call pass.",
        flight=FLIGHT.format(own="You own the S10 files named above."),
        checks=GODOT_CHECKS.format(base=BASE) + KNOWN_REDS + EXTRA + " The plain call will be long: `tools/bot_run.gd` alone is named by more than 25 tests, so the call treats it as a hub, sends `# smoke: bots` tests to the bot lane and defers some tier-1 picks past its budget; read its deferred and bot lists. The extra call, with `--base-check`, names exactly the check's corrected focused list: `unit_suite_test`, `world_fx_test`, `world_fx_dressing_test`, `world_fx_sound_test`, `world_fx_grain_test`, `spillway_fx_test`, `highdraft_scenery_test`, `highdraft_fx_test`, `stake_devices_test`, `stake_mend_refusal_test`, `interact_prompt_binding_test`, `every_script_compiles_test`, `bot_frame_split_test` and `seed_isolation_test`. In the pull request, say which tools rest only on compile cover (`ace_bounce`, `first_timer`, `interp_audit`, `perf_bench`, `power_read`, `press_latency_capture`, `priority_proof` and `sysaudit/first_15_probe`) and why that is enough: `game.audio()` returns `presentation.get(\"audio\")`, the same node as `presentation.audio` whenever presentation is set.",
    ),
}
