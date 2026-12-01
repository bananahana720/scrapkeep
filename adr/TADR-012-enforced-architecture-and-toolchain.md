# TADR-012. Enforced architecture boundaries and canonical toolchain

Status: **Accepted.**

Date: 1 December 2026. Depends on [TADR-001](TADR-001-engine-language-platforms.md), [TADR-002](TADR-002-runtime-model.md), and [TADR-006](TADR-006-physics-authority-and-verification.md). Canonical subsystem map: [ARCHITECTURE-MAP.md](../docs/architecture/ARCHITECTURE-MAP.md).

## Context

Over two months of rapid multi-agent iteration on the Godot roguelite (`sketches/core-loop`), prose-only architectural rules eroded into compile-time dependency cycles, upward layer imports, hundreds of cross-file private `_` member reach-ins, duplicated Node tooling helpers, inconsistent Godot/XDG scratch-home wiring, and scattered documentation with broken links.

Under `AGENTS.md` Rule 6 (one home for every fact), Rule 7 (deep modules, simple interfaces), and `ruling ep` (`/no-comments`, flat `main` development), structural invariants must be mechanically enforced in CI and the `< 9 s` local pre-push gate rather than left to prose review alone.

## Decision

Three mechanical enforcement boundaries govern the repository going forward. All three run in the local pre-push hook (`scripts/hooks/pre-push.mjs`) and CI gates.

### 1. GDScript 7-tier acyclic layer DAG and encapsulation

Owned and enforced by `scripts/sketch-lint-arch.mjs` and `scripts/sketch-lint.mjs` (`npm run sketch:lint`):

- **Layer hierarchy (`0` lowest to `6` highest):**
  - `0`: `src/core/` (pure simulation state, tables, events, saves)
  - `1`: `src/movement/`, `src/build/`
  - `2`: `src/combat/`
  - `3`: `src/boss/`, `src/world/`
  - `4`: `src/presentation/`
  - `5`: `src/ui/`
  - `6`: `src/game.gd` (top-level composition root)
  - `boot`: cold-start allowlist (`src/boot/`), kept strictly isolated from gameplay simulation.
- **Rule `L11a` (zero compile-time cycles):** Static dependency cycles across `preload(...)`, `extends`, `class_name`, and `.tscn` references are forbidden. Existing cycles are ratcheted monotonically to `0`; no new cycle may be introduced.
- **Rule `L11b` (layer direction and test-import ban):**
  - `src/**` and `tools/**` are **unconditionally banned** from importing `res://tests/*.gd`.
  - Upward cross-tier imports (lower tier importing higher tier) are governed by a monotonic ratchet baseline — counts may only decrease.
- **Rule `L12` (encapsulation):** Cross-file reach-ins into private `_` methods or fields are governed by a monotonic ratchet baseline. New behavior belongs inside the module that owns the state behind a narrow public method (`AGENTS.md` Rule 7).
- **Monotonic baseline sync:** `node scripts/sketch-lint.mjs --sketch core-loop --sync-baseline` automatically lowers or removes paid-down `L11a`/`L11b`/`L12` baseline entries and never raises a ceiling.

### 2. Canonical Node toolchain and enforced Node, web, and env invariants

Owned by `scripts/lib/` and enforced by `scripts/check-node-arch.mjs` (`npm run check:project`):

- **Single-source shared helpers (`scripts/lib/`):**
  - `scripts/lib/cli.mjs` — CLI argument parsing and formatting
  - `scripts/lib/git.mjs` — git worktree, rev-parse, and diff helpers
  - `scripts/lib/godot-runtime.mjs` — canonical `GODOT_BIN` resolution and macOS + Linux scratch `HOME`/`XDG_DATA_HOME` isolation (never touching Andrew's live user-data saves)
  - `scripts/lib/fs-walk.mjs` — repository filesystem traversal, TSV parsing, and ignore handling
  - `scripts/lib/markdown.mjs` — Markdown fence stripping, heading/slug/anchor collection, link extraction, and YAML frontmatter parsing
  - `scripts/lib/env-registry.mjs` — canonical registry of supported environment variables
- **Enforced rules (`N1`–`N5`):**
  - **`N1` (zero orphaned tests):** Every `*.test.{js,mjs}` file under `scripts/`, `tests/`, or `project-guide/` must be registered in the test runner (`package.json` / `scripts/ci/node-tests.mjs`).
  - **`N2` (canonical Godot runtime & save isolation):** Scripts invoking Godot must resolve `GODOT_BIN` and isolated `HOME`/`XDG_DATA_HOME` through `scripts/lib/godot-runtime.mjs`.
  - **`N3` (JS/MJS `/no-comments`):** Enforce the repo-wide `/no-comments` standard on Node scripts (allowing only shebangs and explicit `// lint:`, `// oxlint-disable*`, and `// quirk:` annotations).
  - **`N4` (preserved web-proof isolation):** Keep the preserved browser proofs (`/` and `/orchard.html`) isolated from `sketches/core-loop` and enforce the Iron Orchard DAG (`simulation -> models -> scene -> main`).
  - **`N5` (`.env.example` / `env-registry.mjs` parity):** Every documented environment variable in `.env.example` and `scripts/lib/env-registry.mjs` stays in strict sync.

### 3. Centralized documentation and state ownership

Enforced across all `280+` repository Markdown files by `scripts/check-docs.mjs` (`npm run check:docs`) and `scripts/check-project.mjs` (`npm run check:project`):

- **Architecture governance:** [ARCHITECTURE-MAP.md](../docs/architecture/ARCHITECTURE-MAP.md), [OPTIMIZATION-POOL.md](../docs/architecture/OPTIMIZATION-POOL.md), [PROGRESS.md](../docs/architecture/PROGRESS.md), and [PENDING-DECISIONS.md](../docs/architecture/PENDING-DECISIONS.md).
- **Operational state and owner inquiries:** [START-HERE.md](../project-guide/handoff/START-HERE.md), [STATE.md](../project-guide/handoff/STATE.md), [DECISIONS.md](../project-guide/handoff/DECISIONS.md), [LESSONS.md](../project-guide/handoff/LESSONS.md), and [OPEN-INQUIRIES.md](../project-guide/handoff/OPEN-INQUIRIES.md).
- **Mechanical checks:** `check:docs` and `check:project` validate local file links, `#anchor` slugs, unique `DECISIONS.md` ruling letters, `STATE.md` / `POINTER_FILES` wave-state hygiene, `KNOWN-FAILING.tsv` schema, and cited `npm run <script>` command existence against `package.json`.

## Consequences

- Any new Godot compile cycle, `src -> tests` import, upward layer edge, private `_` reach-in, orphaned Node test, ad-hoc Godot launcher, broken Markdown link, or nonexistent `npm run` citation fails immediately in `< 9 s` at pre-push and in CI.
- Existing legacy debt shrinks monotonically as refactoring batches run `--sync-baseline`, preventing architectural entropy from returning.
