# Scrapkeep

3D physics-rolling roguelite in Godot 4.7.2 + Jolt (`sketches/core-loop/`). Run verification commands to completion in the foreground; get explicit user approval before paid services or deployments.

## Domain judgment

- **Movement & combat feel:** Momentum is sacred. Press slowed or stopped balls harder; never stop or hijack a rolling/turning ball, and never clamp player camera aim.
- **Player-facing UI & legibility:** Marks, shape, colour, motion, and spatial sound outrank words. Always pair colour with a colour-independent shape carrier; apply spatial hysteresis (separate show/hide thresholds) to screen-edge and proximity indicators so boundaries never flicker; keep captions `>= WordBudget.CAPTION_MIN_PX` (15 px) in plain player language (zero internal IDs or CLI flags).
- **Deep modules & data-driven scope:** Put new state and behaviour behind narrow public methods on the owning module (zero cross-module `_` reach-ins or upward layer imports). Encode stage, world, and pilot rules as data-row fields (`park_defs.gd`, `alpha_defs.gd`, `shift_board.gd`), never `if map_id ==` switches in shared systems.
- **Determinism & verification:** Read ball position via `PlayerBall.shown_position()` (place via `reset_to()`); keep save schemas backwards-compatible with legacy JSON; reset static/global state in `_reset()` for `--shuffle` runs; test clocks at `60 / 90 / 120 Hz`; sort same-tick Jolt contacts deterministically; prove new guards with planted faults.

## Verification map

- `npm run preflight` (under 10 s) — run before you start anything: base of your branch, import cache, memory and `/tmp`, queues, save folders, baked maps, private words.
- `npm run states:clear` — private game folders that failed or older runs left under `artifacts/local`; lists them, `-- --yes` removes them. A run that ends well removes its own (`--keep-state` keeps it).
- `npm run worktree:deps` — link `node_modules` in a fresh worktree (`node scripts/import-stamp.mjs import` for Godot imports).
- `npm run sketch:lint` — GDScript lint, layer, and word-budget checks.
- `npm run sketch:load -- --base ORIG_HEAD` — after a merge or a join: every script it changed, and each script using one, still compiles, and no line still uses a name that was removed (under 30 s, no import needed; the push check runs both).
- `npm run park:bake` — rebuild the baked maps of any park whose layout file or bake tools changed (`sketch:lint` fails while one is stale).
- `npm run sketch:fast -- --base main --shuffle` — diff-scoped Godot tests, lint, and docs.
- `npm run dev:console -- recipe combat-visual-check` — drawn combat, HUD, and FlashGuard visual check.
- `npm run gauntlet:eyes` — rendered visual gauntlet across play lanes.
- `npm run sketch:ui-audit` — UI/playtest finding ledger guard (`npm test` & `npm run check:docs` for Node/docs).
