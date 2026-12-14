# Scrapkeep

Scrapkeep is a 3D physics-rolling roguelite in Godot 4.7.2 + Jolt.

## Repo map

- `sketches/core-loop/` — Godot 4.7.2 game (`src/`, `tests/`, `tools/`, `assets/`, `formal/`).
- `scripts/` — Node toolchain (linting, fast diff-scoped test runner, doc/project/agent checks, gate scripts).
- `src/`, `public/` — preserved browser proofs (separate from the native Godot game; never use browser tests to qualify Godot changes).

## Verification commands

Run commands in the foreground to completion:

```bash
npm run worktree:deps                         # link node_modules in a fresh worktree
npm run sketch:lint                           # GDScript lint, layer & word-budget checks
npm run sketch:fast -- --base main --shuffle  # diff-scoped Godot tests + lint + docs
npm test                                      # Node toolchain tests
npm run check:docs                            # markdown links, rules, and hooks
node scripts/import-stamp.mjs import          # stamp imports before lab/band reads (never copy .godot across worktrees)
```

- **Mac Godot save isolation:** Resolve `GODOT_BIN` *before* overriding `HOME` and `XDG_DATA_HOME` into a scratch directory under `artifacts/local/` so `~/Library/Application Support/Godot/` is never touched.

## Safety boundaries

Get explicit user approval before touching live Godot saves (`~/.local/share/godot/app_userdata/core-loop`), `sketches/core-loop/package.json`, dependencies or engine versions, paid services, or deployments, and before changing anything outside this repository that other work shares: other repositories, config under `~/.config` and `~/.claude`, and system settings. Your own scratch space (the session scratchpad, `artifacts/local/`) and memory notes need no approval. Never force-push or rewrite shared history.

## Domain judgment calls

- **Movement & combat feel:** Momentum is sacred. Press slowed or stopped balls harder; never stop or hijack a rolling/turning ball, and never clamp player camera aim.
- **Player-facing UI & legibility:** Marks, shape, colour, motion, and spatial sound outrank words. Always pair colour with a colour-independent shape carrier. Apply spatial hysteresis (separate show/hide thresholds) to screen-edge and proximity indicators so boundaries never flicker. Keep captions `>= WordBudget.CAPTION_MIN_PX` (15 px) and copy in plain player language (zero internal IDs, CLI flags, or jargon like "Overtime" collisions).
- **Deep modules & data-driven scope:** Put new state and behaviour behind narrow public methods on the owning module — zero cross-module private `_` reach-ins or upward layer imports. Encode stage, world, and pilot rules as data-row fields (`park_defs.gd`, `alpha_defs.gd`, `shift_board.gd`), never `if map_id ==` switches in shared systems.
- **Determinism & verification:**
  - Read ball position via `PlayerBall.shown_position()` (the node stays at origin; place it via `reset_to()`).
  - Keep save schemas backwards-compatible with legacy JSON lacking new keys.
  - Reset any new static/global state cleanly in `_reset()` for warm-batched `--shuffle` Godot runs, and clean temp dirs in `finally` for Node tests.
  - Test countdowns and clocks across `60 / 90 / 120 Hz` tick rates.
  - Sort same-tick Jolt contacts deterministically.
  - Prove new guards with planted faults, and rerun any red check solo before classifying it as a failure.
