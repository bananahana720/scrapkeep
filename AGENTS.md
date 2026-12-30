# Scrapkeep

3D physics-rolling roguelite in Godot 4.7.2 + Jolt (`sketches/core-loop/`). Get explicit user approval before paid services or deployments.

Every model call re-reads the whole conversation: put independent reads, searches and checks into one. Run checks in the foreground (600000 ms limit); queued jobs go to the background (7200000 ms), then end the turn until they report.

## Domain judgment

- **Movement & combat feel:** Momentum is sacred. Press slowed or stopped balls harder; never stop or hijack a rolling/turning ball, and never clamp player camera aim.
- **Player-facing UI & legibility:** Marks, shape, colour, motion, and spatial sound outrank words. Always pair colour with a colour-independent shape carrier; apply spatial hysteresis (separate show/hide thresholds) to screen-edge and proximity indicators so boundaries never flicker; keep captions `>= WordBudget.CAPTION_MIN_PX` (15 px) in plain player language (zero internal IDs or CLI flags).
- **Deep modules & data-driven scope:** Put new state and behaviour behind narrow public methods on the owning module (zero cross-module `_` reach-ins or upward layer imports). Encode stage, world, and pilot rules as data-row fields (`park_defs.gd`, `alpha_defs.gd`, `shift_board.gd`), never `if map_id ==` switches in shared systems.
- **Determinism & verification:** Read ball position via `PlayerBall.shown_position()` (place via `reset_to()`); keep save schemas backwards-compatible with legacy JSON; reset static/global state in `_reset()` for `--shuffle` runs; test clocks at `60 / 90 / 120 Hz`; sort same-tick Jolt contacts deterministically; prove new guards with planted faults.

## Every change proves its check

Mistakes are prevented by the process, not by memory. Give each change a second small agent that writes the quickest check that would have caught the mistake, and shows that it fails without the change. A type or a lint rule beats a test. Is it covered already, add none: write `Check: <that test>` in a commit message. Can nothing turn red, write `No-check: <why>`. A new test has 60 s. `npm run prove:check` takes the change out, runs the check and puts the change back; the pull request does the same.

## Verification map

- `npm run preflight` (10 s) — run first: branch base, imports, memory, queues, saves, baked maps, private words.
- `npm run states:clear` — lists private game folders left by failed or old runs; `-- --yes` removes them.
- `npm run worktree:deps` — link `node_modules` in a fresh worktree (`node scripts/import-stamp.mjs import` for Godot imports).
- `npm run sketch:ready` — **required before you call work on the game done**, also in the cloud: scripts and warnings, scene files. It plays nothing: after a change to what happens in play, run `-- --full` too (ten seconds of fight, all parks, screens, tests). The stop hook, a cloud push and the pull request ask for a pass for exactly your files; the trunk and the pull request need `-- --full`. Not finished? `-- --unfinished "<why>"`. Exit 3: the check is broken, not the game.
- `npm run sketch:lint` — GDScript lint, layer, and word-budget checks.
- `npm run sketch:load -- --base ORIG_HEAD` — after a merge: changed scripts and their users compile, no line uses a removed name (30 s, no import).
- `npm run park:bake` — after a layout or bake tool change (`sketch:lint` fails while a map is stale).
- `npm run sketch:fast -- --base origin/t3/trunk --shuffle` — diff-scoped tests, lint, docs. A test the changed code does not lead to says what it guards: `# guards: src/a.gd func_name`.
- `npm run dev:console -- recipe combat-visual-check` — drawn combat, HUD, and FlashGuard visual check.
- `npm run gauntlet:eyes` — rendered visual gauntlet across play lanes.
- `npm run sketch:ui-audit` — UI/playtest finding ledger guard (`npm test` & `npm run check:docs` for Node/docs).
