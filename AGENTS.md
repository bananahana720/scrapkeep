# Scrapkeep

3D physics-rolling roguelite in Godot 4.7.2 + Jolt (`sketches/core-loop/`). Paid services and deployments need the owner's yes.

Every model call re-reads the conversation: put independent reads and checks into one. Run checks in the foreground (600000 ms limit); queued jobs go to the background (7200000 ms), then end the turn until they report.

## Read before you change

- `docs/DESIGN.md`: before anything a player sees, hears or feels, and before you call it checked by eye.
- `docs/PRODUCT.md`: before you add, cut or rebalance something, or when two good things collide.
- `.claude/skills/pick-game-skill/`: which outside skill fits.
- `docs/SECURITY.md`: before saves, CI, dependencies, text from strangers, deleting anything you did not make, or your first push. The repository is public.

## Domain judgment

- **Momentum is sacred:** never stop or hijack a rolling ball or the player's aim.
- **Deep modules & data-driven scope:** Put new state and behaviour behind narrow public methods on the owning module (no cross-module `_`, no upward imports). Encode stage, world, and pilot rules as data-row fields (`park_defs.gd`, `alpha_defs.gd`, `shift_board.gd`), never `if map_id ==` switches in shared systems.
- **Determinism & verification:** Read ball position via `PlayerBall.shown_position()` (place via `reset_to()`); keep save schemas backwards-compatible with legacy JSON; reset static/global state in `_reset()` for `--shuffle` runs; test at 60, 90, 120 Hz; sort same-tick Jolt contacts deterministically; prove new guards with planted faults.
- **Honest results:** A PASS with a `SCRIPT ERROR` line is not a pass. Call a red "known" only after comparing its log with the trunk's. Never weaken a check to get a pass; name every changed check in the pull request. Without `--table=park` a test may play an old map.
- **The player's saves:** never open, list or change the player's real `app_userdata/core-loop` folder. Every engine start gets its own absolute save folder under `artifacts/local/` (`XDG_DATA_HOME`, on a Mac `HOME`).

## Every change proves its check

A second small agent writes the quickest check (type or lint rule before test, 60 s at most) and shows it red without the change. Commit line `Check: <test>` if one exists, `No-check: <why>` if nothing can turn red. `npm run prove:check` proves it.

A draft skips affected Godot tests: push finished pieces, mark it ready, join on a green `CI gate` (early reds: `npm run ci:state <n>`).

## Verification map

- `npm run preflight` (10 s) — run first.
- `npm run states:clear` — lists old run folders; `-- --yes` removes.
- `npm run worktree:deps` — `node_modules` in a new worktree; new clone: `npm ci` (`node scripts/import-stamp.mjs import` for Godot imports).
- `npm run sketch:ready` — **required before you call work on the game done**, also in the cloud: scripts and warnings, scene files. It plays nothing: after a change to what happens in play, run `-- --full` too. The stop hook and a cloud push ask for a pass for exactly your files; trunk and pull request need `-- --full`. Not finished? `-- --unfinished "<why>"`. Exit 3: the check is broken, not the game.
- `npm run sketch:lint` — GDScript, layer and word-budget lint.
- `npm run sketch:load -- --base ORIG_HEAD` — after a merge: changed scripts and their users compile, no line uses a removed name (30 s, no import).
- `npm run park:bake` — after a layout or bake tool change (`sketch:lint` fails while a map is stale).
- `npm run sketch:fast -- --base origin/t3/trunk --shuffle` — diff-scoped tests, lint, docs. A test its code does not lead to says `# guards: <file> <function>`.
- `npm run dev:console -- recipe combat-visual-check` — combat, HUD, FlashGuard.
- PC: `~/.local/bin/cpuq` gives every job its turn at the graphics card. Frame times count only alone: `npm run sketch:frametime`, or `cpuq --cores 4 --kind timing --limit <minutes> --name <name> -- <command>`.
- `npm run gauntlet:eyes` — drawn gauntlet.
- `npm run sketch:ui-audit` — UI finding ledger guard (`npm test` & `npm run check:docs` for Node/docs).
