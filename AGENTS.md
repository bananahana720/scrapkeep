# Scrapkeep

3D roguelite in Godot 4.7.2 + Jolt (`sketches/core-loop/`). Paid services and deployments need the owner's yes.

Every model call re-reads the conversation: batch independent reads and checks. Run checks in the foreground (600000 ms limit), queued jobs in the background (7200000 ms); then end the turn.

## Read before you change

- `docs/DESIGN.md`: before anything a player sees, hears or feels, and before you call it checked by eye.
- `docs/PRODUCT.md`: before you add, cut or rebalance something, or when two good things collide.
- `.claude/skills/pick-game-skill/`: which outside skill fits.
- `docs/SECURITY.md`: before saves, CI, dependencies, text from strangers, deleting anything you did not make, or your first push. The repository is public.

## Domain judgment

- **Momentum is sacred:** never stop or hijack a rolling ball or the player's aim.
- **Deep modules:** Put new state and behaviour behind narrow public methods on the owning module (no cross-module `_`, no upward imports). Encode stage, world, and pilot rules as data-row fields (`park_defs.gd`, `alpha_defs.gd`), never `if map_id ==` switches in shared systems.
- **Determinism:** Read ball position via `PlayerBall.shown_position()` (place via `reset_to()`); keep old JSON saves loading; reset static state in `_reset()` for `--shuffle`; test at 60, 90, 120 Hz; sort same-tick Jolt contacts; prove new guards with planted faults.
- **Honest results:** A PASS with a `SCRIPT ERROR` line is not a pass. Call a red "known" only after comparing its log with the trunk's. Never weaken a check to get a pass; name every changed check in the pull request. Without `--table=park` a test may play an old map.
- **The player's saves:** never open, list or change the player's real `app_userdata/core-loop` folder. Every engine start gets its own absolute save folder under `artifacts/local/` (`XDG_DATA_HOME`, on a Mac `HOME`).

## Every change proves its check

A second small agent writes the quickest check (type or lint rule before test, 60 s at most) and shows it red without the change. Commit line `Check: <test>` if one exists, `No-check: <why>` if nothing can turn red. `npm run prove:check` proves it.

## Hand work over

- `git fetch origin t3/trunk`, then branch from it. `gh pr create --draft --base t3/trunk`, which stays a draft: the Build thread joins drafts in batches, which play the affected tests. Tools and tests go first.
- Before: the tests you changed pass (Node: `node --test <file>`), for the game also `npm run sketch:ready -- --full`; `gh pr checks <number>` is green; a reader who did not build it says yes to the full final SHA. A later commit needs a new yes.
- Put SHA and yes in the pull request; tell Build or whoever asked you.
- A game test says `# guards: <file> <function>` (`npm run sketch:fast -- --guards-only --base origin/t3/trunk`), a new one over 60 s `# slow: <why>`.
- Address refused: `git config user.email 215390099+bananahana720@users.noreply.github.com`.
- Join the trunk again only for something you need or a conflict. Once yours is in an open batch, later work goes into a new pull request.

## Verification map

- First `npm run worktree:deps` (a clone: `npm ci`), then `npm run preflight`. Godot imports: `node scripts/import-stamp.mjs import`.
- `npm run sketch:ready` — **required before work on the game is done**: scripts, warnings, scenes. It plays nothing; `-- --full` does. The stop hook and a cloud push ask for a pass for exactly your files. Not finished: `-- --unfinished "<why>"`. Exit 3: a broken check.
- `npm run sketch:load -- --base ORIG_HEAD` — after a merge: changed scripts compile.
- `npm run sketch:lint` — scripts, layers, words. Stale map: `npm run park:bake`.
- `npm run sketch:fast -- --base origin/t3/trunk --shuffle` — tests, lint and docs for what you committed.
- PC: `~/.local/bin/cpuq` gives heavy jobs their turn. Frame times count only alone: `npm run sketch:frametime` or `cpuq --cores 4 --kind timing --limit <min> --name <name> -- <command>`.
- `npm test` (Node), `npm run check:docs`, `npm run sketch:ui-audit`.
