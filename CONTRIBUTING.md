# Contributing to Scrapkeep

Command reference, editing conventions, and verification gates for Scrapkeep. Read [AGENTS.md](AGENTS.md), [START-HERE.md](project-guide/handoff/START-HERE.md), [STATE.md](project-guide/handoff/STATE.md), and [ARCHITECTURE-MAP.md](docs/architecture/ARCHITECTURE-MAP.md) before making changes.

## Handoff and version control

- **Active branch model (`ruling ep`):** Full-Alpha work runs flat on `main` (`Open stage: main`). Legacy `stage/alpha-w<N>` wave stacking is retired.
- **Worktree setup:** Always work in an isolated worktree and run `npm run worktree:deps` if `node_modules` is missing. Install the fast pre-push hook (`< 9 s`) via `npm run hooks:install` (also wired into `prepare`).
- **Save isolation:** Never touch `~/.local/share/godot/app_userdata/core-loop` or `~/Library/Application Support/Godot/app_userdata/core-loop`. Every automated Godot invocation must use a scratch user-data folder ([DEVICES.md](project-guide/handoff/DEVICES.md)).
- **Standing approvals vs go-ahead required:** See [AGENTS.md](AGENTS.md) for actions that require Andrew's explicit go-ahead (deleting files/branches, force-pushing, editing `sketches/core-loop/package.json`, upgrading dependencies, paid services, or touching live saves).
- **Disposable evidence:** Write temporary screenshots, logs, and captures under `artifacts/local/` (gitignored).

## Editing conventions

- **Deep modules, simple interfaces (`AGENTS.md` Rule 7):** Put new state and behavior inside the owning module behind a narrow call; never reach into private `_` members across modules. See [DEEP-SWEEP.md](project-guide/handoff/DEEP-SWEEP.md) and [ARCHITECTURE-MAP.md](docs/architecture/ARCHITECTURE-MAP.md).
- **Comments (`/no-comments`, `ruling ep`):** Encode invariants into static types, `assert(...)`, unit tests, or `npm run sketch:lint` rules rather than prose; comments survive only for unchangeable external Godot, OS, driver, or hardware quirks and machine-parsed headers such as `# lint:` or test block markers.
- **Player-facing copy & UI (`AGENTS.md` Rule 8):** Check [LEGIBILITY.md](sketches/core-loop/design-v3/LEGIBILITY.md) section 13 before adding or changing any player-visible text or screen.
- **Godot core-loop (`sketches/core-loop/`):**
  - Keep `PlayerBall` node at origin (`shown_position()` for presentation/UI; `reset_to()` for placement).
  - Warm-batched tests (`tools/test_batch_driver.gd`) share one Godot process: reset any static/global state in `_reset()` (or mark the test solo) and verify under `npm run sketch:fast -- --shuffle`.
  - Keep new GDScript files clean under `npm run sketch:lint` (no magic strings where data rows belong, no `transparency` fades on opaque debris that trigger Forward+ shader compiles).
- **Preserved browser proofs (`/` and `/orchard.html`):** Keep separate from `sketches/core-loop`. In `src/orchard/`, combat state lives in `simulation.js`, rendering in `scene.js`, procedural models in `models.js`, and input/UI in `main.js`. Damage and telegraphs consume the same committed geometry.
- **Node scripts & tests:** Clean up temporary directories in `finally` blocks and verify under `node scripts/ci/node-tests.mjs --shuffle`.
- **Root files:** `scripts/sketch-fast.mjs` restricts new root-level files (`ROOT_FILES_ALLOWED`); place new docs in `project-guide/handoff/` or `docs/` rather than repo root.

## Verification

Run commands in the foreground to completion. Choose the smallest gate that qualifies your diff ([ORCHESTRATOR.md](ORCHESTRATOR.md#light-play-lane) and [GATE.md](project-guide/handoff/GATE.md)):

| Command | What it verifies | When to run |
| --- | --- | --- |
| `npm run sketch:fast -- --base main` | Diff-scoped Godot tests, `sketch:lint`, `sketch:placeholders`, `check:docs`, `check:skills`, `check:agents` | Every Godot or core-loop PR (`AGENTS.md` Rule 4) |
| `npm run sketch:lint` | GDScript static lint, word budget, ownership & style rules | Any edit under `sketches/core-loop/` |
| `npm run sketch:smoke` / `npm run sketch:gate` | Full headless Godot test suite (warm-batched) and promotion gate | Promotion gates, broad core-loop refactors |
| `npm run sketch:world1-bands -- --sitting --head <sha>` | World 1 sitting gate bands and promise rows | Difficulty/economy tuning and sitting release cuts |
| `npm run check:docs` | Markdown links, anchors, `DECISIONS.md` ruling uniqueness, `KNOWN-FAILING.tsv` & `STATE.md` contracts | Any `.md` or `.tsv` edit |
| `npm run check:project` | Root & `docs/` structure and link integrity | Any root or `docs/` edit |
| `npm run check:skills` | `.agents/skills/` integrity and cross-links | Any skill or cited-doc edit |
| `npm run check:agents` | Agent config & pointer file hygiene | Any `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, or `.agents/` edit |
| `npm run check:scope -- <base> HEAD --no-build` | Scope compliance for docs-only / no-build changes | Docs-only or config-only PRs |
| `npm test` | Full Node unit & contract test suite (`scripts/ci/node-tests.mjs`) | Any `scripts/`, `tests/`, or doc-parser-adjacent edit |
| `npm run verify` | Preserved browser proofs (`/`, `/orchard.html`) build & tests | Only when touching preserved browser proofs |
| `node scripts/hooks/pre-push.mjs --base <base>` | Local `< 9 s` pre-push gate | Before pushing or handing off a commit |
