"""Units of round 32, read by make-round.py. N4 finishes the comment pass on what the structure sweep itself added: Comment Sicko's deletions are taken as they are, its two reshape flags are settled, and the three kept quirk notes are tagged."""
SICKO = "14817bc9fffcf954efebda5b044521a004816656"
FLIGHT = (
    "Other units are in flight: one works in `src/core/flow.gd`; one replaces raw group and layer strings on single lines of about twenty scripts under `src/`; one turns around the loads of four styling scripts under `src/ui`; "
    "one changes rules L14 and L21 in `scripts/sketch-lint.mjs` and the reset in `src/core/model_file.gd`; and one builds a judge of comments and a codemod under `scripts/`. "
    "The integration branch will move while you work. Before your last check, merge `origin/entropy/gate` into your branch (never rebase or force-push). "
    "`scripts/sketch-lint.baseline.json` holds the lint lists. After every merge, and before your last check, rewrite the lists with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, then confirm with `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` that against the integration branch your branch only removes entries; never edit that file by hand."
)
COMMON = (
    "Gemini 4 Neon's quota is out, so a fresh Claude Opus 5.5 session at high reviews this unit in its place (ruling em in `project-guide/handoff/DECISIONS.md`); nothing changes for you. "
    "Make every edit with your file tools, not with a script typed into the shell. Run your checks on this Mac only; start nothing on the Linux PC. "
    "**Search the whole sketch before you rename anything.** A caller can sit under `sketches/core-loop/src`, `tools`, `tests` (with `tests/support` and `tests/unit`), in a scene or resource file, or in a string passed to `call`, `has_method`, `get` or `set`. On this Mac `git grep -E` does not honour a word boundary; use `git grep -P` or `-w`. Give the search you ran and what it printed. "
)
UNITS = {
    "N4": dict(
        branch="entropy/n4-no-comments-the-sweep-added",
        findings="Comment Sicko's commit `" + SICKO + "` on `origin/entropy/n4-no-comments-sweep-diff` (read it with `git show " + SICKO + "`); `CONTRIBUTING.md` under \"Editing conventions\" (comments survive only for unchangeable outside Godot, OS, driver or hardware quirks and machine-read headers); and the two symbols named below.",
        body=(
            COMMON + "\n\n"
            "**Why.** The structure sweep adds comments against `main` that the project's rule forbids. Comment Sicko, an agent that hunts comments, judged every comment the sweep's diff adds and deleted 24 lines in 8 files in one commit, `" + SICKO + "`, which changes nothing but comment lines and two blank lines. The coordinator accepted every deletion. This unit takes that commit as it is, settles the two places where the deleted comment explained our own code (a comment like that is a sign the code should say it), tags the three comments that rightly stay, and runs the tests.\n\n"
            "**First step, right after you create your branch:** `git merge --no-edit " + SICKO + "`. It touches only comment lines, so it merges cleanly onto the base. Do not change or undo any of its deletions.\n\n"
            "**Part 1: `shove_planar` in `src/movement/player_ball.gd`.** The deleted comment said the function keeps `Engine.time_scale` changes from skewing knockback: it changes the ball's velocity at once instead of dividing by the frame's delta during hit-stop, which would scale a shove by one over the hit-stop factor. Make that fact hold without prose. Search the tests for one that applies a shove while `Engine.time_scale` is below 1 and checks the velocity change equals the one at normal time. If none does, add that check to the test file nearest the function, and show it failing when you make the function divide by the frame's delta by hand (then put the function back). Rename the function only if its name misleads a reader about what it does; if you rename it, move every caller in the same commit.\n\n"
            "**Part 2: `MouseGame` in `tests/hold_play_test.gd`.** The deleted comment said a headless run cannot capture a mouse, so this stand-in for the game keeps the capture flag `src/game.gd` asks for. Rename the class so its name says that, for example `CaptureFlagGame`, and move its uses in that file; or, if its members already say it plainly, leave it and say why.\n\n"
            "**Part 3: tag the three comments that stay.** Each is a real quirk outside our code, checked against the live code by Comment Sicko: the note on Godot's `FRAGCOORD` under the `canvas_items` stretch mode in `src/presentation/impact_frame.gd`, the note on GDScript's lazy operator cache not being thread-safe in `src/presentation/music_prebake.gd`, and the note that unwaited `WorkerThreadPool` tasks abort Godot on exit in `src/presentation/palette_materials.gd`. Start each with `quirk: ` after the `#` (so `# quirk: Godot FRAGCOORD varies ...`), the tag the project's comment judge accepts; change nothing else in the line.\n\n"
            "**Out of scope:** the older comments that the sweep only partly rewrote (Comment Sicko left them whole) and every other comment in the tree. A later unit removes them with a codemod.\n\n"
            "One commit for each part."
        ),
        done="Comment Sicko's commit is on the branch unchanged; a test pins that a shove during hit-stop changes velocity by the same amount as at normal time and fails when the function divides by the frame's delta; the stand-in game's name says what it fakes, or the report says why it already does; the three kept quirk notes start with `quirk:`; and no other comment line changed.",
        flight=FLIGHT,
        checks=GODOT_CHECKS.format(base=BASE) + " The tests nearest this unit are `hold_play_test`, the tests that call `shove_planar` (search for them), `boss_lead_line_brindle_test`, `palette_materials_pin_test`, `sound_render_pin_test`, `anim_tell_fit_test`, `ui_objective_detour_hold_test` and `warden_guard_posture_test`.",
    ),
}
