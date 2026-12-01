# World 1 promise cards

Fifteen player-promise cards (`W1-131.md`–`W1-145.md`) from Andrew's 17 November 2026 audit, paired with [GAPS.tsv](GAPS.tsv) and `scripts/world1-bands.rows.json`.

- **Current baseline (`rulings ef, ep, eq`):** Audited Wave 44 promise subtasks (`W1-131a`, `W1-134a`, `W1-135a`, `W1-137a`, `W1-141a`, `W1-143a/b`, `W1-144-mac-launch`) are folded onto flat `main`. Under `ruling ef`, the World 1 sitting gates on the 35 active `gate` rows in `scripts/world1-bands.rows.json`; remaining `W1-131`–`W1-144` rows stay at `status: "report"` until closed.
- **Worker & review rules (`rulings ec, ee, ej`):** Codex GPT-6.2 Astra threads may build `W1-131`–`W1-144` subtasks (`W1-145` is Gate-owned) with GPT-6.2 Sol visual/play QA evidence on player-facing work (`ruling ee`), while every admitting review runs on a fresh Gemini 4 Neon session at `high` (`AGENTS.md` Rules 4 & 11).
- **Open promise decisions (`A1`–`A13`, `D1`–`D6`, `G1`–`G2`):** Centralized in [OPEN-INQUIRIES.md](../../project-guide/handoff/OPEN-INQUIRIES.md#promise-decisions).

## Subtask kinds and close states

Each card states one player-facing promise and one `scripts/world1-bands.rows.json` measure (`npm run sketch:world1-bands`), split into S/M subtasks ([picture-proof.md](../../.agents/skills/scrapkeep-verify/references/picture-proof.md)):

- **`game`**: edits runtime game files; closes only when owned game files differ from base and pass checks.
- **`measure`**: adds a headless probe/tool; closes when its planted fault fails and Round 0 is recorded.
- **`board`**: closes with one frozen reference board.
- **`model`**: closes with a TLA+ receipt (`scripts/gate/model-receipts.mjs`) catching its planted fault.
- **`finding`**: closes with the owning `file:line` and a failing regression check.

Close verdicts follow [COMMS.md](../../project-guide/handoff/COMMS.md): **built** (`PASS`), **built in part** (`PASS+NOTES`, naming next lever), **already true** (`game` only, Round 0 passes with plant caught and independent review agreement), **blocked** (`BLOCKED`, naming missing input), or **not built** (`FAIL`, changes reverted, round record kept, `report` status retained).

## Execution workflow on flat `main`

Run from repo root on Mac Studio (`export PATH=/opt/homebrew/bin:$PATH GODOT_BIN="$HOME/Applications/Godot_4.7.2.app/Contents/MacOS/Godot"`, [DEVICES.md](../../project-guide/handoff/DEVICES.md)):

1. Read [AGENTS.md](../../AGENTS.md), your `W1-1NN.md` card, [OPEN-INQUIRIES.md](../../project-guide/handoff/OPEN-INQUIRIES.md), and [picture-proof.md](../../.agents/skills/scrapkeep-verify/references/picture-proof.md). Inspect the measure row in `scripts/world1-bands.rows.json`.
2. Create an isolated worktree from `main`, verify `git rev-parse HEAD`, and run `node scripts/import-stamp.mjs import` with scratch `HOME` / `XDG_DATA_HOME` under `artifacts/local/`.
3. Record Round 0 baseline, implement the subtask within its file fence, and capture drawn pairs on Mac Studio via `node scripts/gate/display-run.mjs --offscreen <script>` (never opening a visible window).
4. Run focused tests, `npm run sketch:fast -- --base main`, `npm run sketch:lint`, Sol QA (for player-facing subtasks), and one fresh Gemini 4 Neon `high` independent review before Gate integration.
