**Breakable supports, Islands and Crown: the list is done. No game file changed.**

A ball can break 117 things. 19 of them break without any result, all in Islands; Crown has none.

- `net_span_housing`: confirmed. I propose `solid`. Needs the park json and a new map bake.
- The 4 covers of each big cable wheel (8), and the capstan, bitts and windlass on the lookout: `result`, code only.
- Three bulkheads and cribs that only sound like supports: `solid`, json and bake.
- Four loose crates and walls that hold nothing: probably leave them.

List: `artifacts/breakable-supports.md`, commit e922eb7ea. Tool: `sketches/core-loop/tools/breakable_supports.gd`.

**Checks**
- Known result: the Crown pegs drop the sheet, the Islands cage ropes free the cage.
- Planted support: exactly one more without a result in each park.
- Broken by call instead of by rolling: the same 19.
- `sketch:lint`: pass, 0 findings. `check:node-arch`: passed, 341 files. `check:docs`: pass, 0 failures.
- `sketch:load` against e50d497680: 1 changed script loads. Against the newer trunk (316 commits ahead) it did not finish in 100 s.
- `preflight`: 2 complaints, the branch is behind trunk and the import stamp is from uncommitted edits. Left as they are.

**Not proven**
- The place of about 70 kinds of drawn copies per park cannot be read without a graphics card.
- The five cloth lines were broken by call; the ball did not reach them.
- Two events did not start: `fin_rim_collapse`, `raft_drop`.
- The crowd library does not load here; crowds were not part of this.

**Open:** you decide `solid` or `result` per row. Somebody with a screen should look at the wheels and the lookout gear first.
