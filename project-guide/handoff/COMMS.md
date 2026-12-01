# How we write to each other

`Ruling cz` (Andrew, 11 Nov 2026). Governs every brief, review, verification receipt, swarm board post, pull request body, hand-off, and message to Andrew. Player-facing in-game text is governed separately by [LEGIBILITY.md](../../sketches/core-loop/design-v3/LEGIBILITY.md) §13 (`ruling cx`).

## Core rules (ASD-STE100 plain English)

1. **Stand on its own:** Write for an intelligent reader with zero session context (Andrew on mobile, a fresh coordinator, an isolated worker, or a read-only reviewer). State the branch/commit SHA, scope, and outcome inside the message.
2. **Lead with action or outcome:** Put what changed, what the reader must decide or do, and what remains undone in the first two sentences. Put evidence and method below.
3. **Strict forward order:** Introduce every concept before referencing it. Use short active sentences, one idea per sentence, and one consistent name per concept.
4. **No invented jargon:** Never coin ad-hoc abbreviations during a task. Define registered IDs on first mention (e.g., "`ruling cu`, the movement-difficulty rule"; "`PF-54`, the Brindle target-tag finding"). Keep code identifiers, file paths, CLI flags, and SHAs verbatim.
5. **Portable references only:** Another session or machine cannot read your local scratch disk (`artifacts/local/...`, `~/scratch/...`, private memory). Cite tracked repo paths, commit SHAs, pushed branches, pull requests, or paste the decisive output lines directly.

## Standard message formats

| Artifact | Opens with | Must include |
| --- | --- | --- |
| **Worker brief** | One-sentence end state a fresh session can execute | Base SHA (`git rev-parse HEAD` check), workspace/branch, file fence, foreground check commands, forbidden actions, required receipt |
| **Verification / PR receipt** | `VERDICT <PASS \| PASS+NOTES \| FAIL \| BLOCKED \| INCONCLUSIVE> head <sha>` + one-sentence user/engineering delta | Exact foreground commands with exit codes and nonzero test counts, evidence limits, actual model and effort (`AGENTS.md` Rule 11) |
| **Independent review** | `VERDICT: PASS` or `VERDICT: FAIL` | Blocking issues separated from non-blocking notes, whether a Gate fix needs re-review, commits inspected, model/effort, and what was not run |
| **Escalation / decision ask** | Question in one plain sentence | Context, concise options with `(Recommended)` default first (`ruling dp`), and what work continues meanwhile |
| **Hand-off** | Status table of completed, handed-off, and open items (`ruling dn`) | Ordered next commands, active overturnable assumptions ([OPEN-INQUIRIES.md](OPEN-INQUIRIES.md)), and exact commit SHAs |

## Writing to Andrew

- Lead with what changed or the exact numbered steps he needs to take; place any caution *before* the step it guards.
- Ask each decision once on its own line with options and a recommended default; use his words (giving the code name once if different).
- State numbers together on one line or in a compact table, and state plainly what was **not** checked. All timestamps use UTC (`YYYY-MM-DD HH:MMZ`).
