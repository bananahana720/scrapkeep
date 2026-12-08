import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  agentJson,
  BACKLOG_FILE,
  BUDGETS,
  liveBoard,
  openStage,
  parseArgs,
  parseCards,
  plan,
  refusal,
  render,
  reviewPrompt,
  reviewVerdict,
  STATE_FILE,
  takenIds,
} from "./card-runner.mjs";

const SCRIPT_PATH = fileURLToPath(new URL("./card-runner.mjs", import.meta.url));

const BACKLOG = `# Backlog

### World 1 now: ready to build

| ID | What the player gets | Files | Size | Proof | Source |
| --- | --- | --- | --- | --- | --- |
| W1-01 | Scale on | \`tuning.gd\` | S | tuning test | ruling dd. Built 12 Nov on branch \`x\` |
| W1-07 | Pop-ups wait | toast queue | S | prologue test | PF-19 |
| W1-14 | Camera | camera rig | M | PC film of Brindle; feel goes on the sitting watch list | PF-06 |
| W1-19 | Quit under swipe | PC lane run only | S | one rendered quit | SA-F |
| W1-30 | Big | many | L | a pin test | x |
| W1-65 | Lessons | lock_rows.gd | S | 24-seed w1 band read; lock ring tests. After PR 845 | y |
| W1-13 | Cone | material | S | PC stills against the washout | PF-07 |
| W1-62 | Break pays | gates.gd | S | gate test; band read unchanged for the Novice | z |
| FX-05 | Path | fx.gd | S | fx test | Build after W1-05 lands |
| FX-09 | Boss | boss.gd (board-owned) | S | test | not built here |
| W1-120 | Design call: armour before damage? | run_state.gd | S | contact_orders_all_test unpinned | F-C |
| W1-999 | Wait call | foo.gd | S | foo_test | waiting on Andrew |

### Elsewhere

| ID | What it does | Files | Size | Proof that world 1 is unchanged | Notes |
| --- | --- | --- | --- | --- | --- |
| SC-01 | Flag | a.gd | M | the same hash; schema test | y |
| SC-04 | Label | b.tsv | S | check:docs | done with this section |
| SC-05 | Notch | c.gd | S | a still of the notch | |
| SC-06 | Hook | d.gd | S | a probe | |
| SC-02 | Move | b.gd | S | a film still of the dam | Built 12 Nov |
| SC-03 | Move | c.gd | S | a film still of the dam | |
`;

const STATE = `| Open stage | stage/alpha-w39 |\n| Live board | #848 |\n`;

test("parses card rows under their section with header keys", () => {
  const cards = parseCards(BACKLOG);
  assert.deepEqual(
    cards.map((card) => card.id),
    [
      "W1-01",
      "W1-07",
      "W1-14",
      "W1-19",
      "W1-30",
      "W1-65",
      "W1-13",
      "W1-62",
      "FX-05",
      "FX-09",
      "W1-120",
      "W1-999",
      "SC-01",
      "SC-04",
      "SC-05",
      "SC-06",
      "SC-02",
      "SC-03",
    ],
  );
  assert.equal(cards[1].section, "World 1 now: ready to build");
  assert.equal(cards[1]["what the player gets"], "Pop-ups wait");
  assert.equal(cards[12].section, "Elsewhere");
});

test("refuses built, PC-only, feel-proof and oversize cards", () => {
  const byId = Object.fromEntries(parseCards(BACKLOG).map((card) => [card.id, card]));
  assert.match(refusal(byId["W1-01"]), /built/);
  assert.equal(refusal(byId["W1-07"]), null);
  assert.match(refusal(byId["W1-14"]), /film or PC capture/);
  assert.match(refusal(byId["W1-19"]), /PC lane run/);
  assert.match(refusal(byId["W1-30"]), /no unattended budget/);
  assert.match(refusal(byId["W1-65"]), /band read/);
  assert.match(refusal(byId["W1-13"]), /film or PC capture/);
  assert.match(refusal(byId["W1-62"]), /band read/);
  assert.match(refusal(byId["FX-05"]), /waits on another/);
  assert.match(refusal(byId["FX-09"]), /owned/);
  assert.match(refusal(byId["W1-120"]), /design call/i);
  assert.match(refusal(byId["W1-999"]), /waiting on Andrew/i);
  assert.match(refusal(byId["SC-02"]), /built/);
  assert.match(refusal(byId["SC-03"]), /film/);
  assert.equal(refusal(byId["SC-01"]), null);
  assert.match(refusal(byId["SC-04"]), /done/);
  assert.match(refusal(byId["SC-05"]), /film or PC capture/);
  assert.match(refusal(byId["SC-06"]), /names no test/);
});

test("reads the open stage and board from STATE.md", () => {
  assert.equal(openStage(STATE), "stage/alpha-w39");
  assert.equal(liveBoard(STATE), 848);
});

test("plans a capped writer, the fast lane, and a push only when green", () => {
  const result = plan({ backlog: BACKLOG, state: STATE, ids: ["W1-07", "NOPE-1"] });
  const [card, missing] = result.cards;
  assert.equal(missing.skip, "no such card in BACKLOG.md");
  assert.deepEqual(card.budget, BUDGETS.S);
  const steps = Object.fromEntries(card.steps.map(({ step, run }) => [step, run]));
  assert.match(steps.base, /git worktree add -b card\/w1-07 .* origin\/stage\/alpha-w39/);
  assert.match(steps.write, /timeout -k 60 30m gemini -p /);
  assert.match(steps.write, /--max-budget-usd 4 /);
  assert.doesNotMatch(steps.write, /claude/i);
  assert.match(steps.review, /gemini -p /);
  assert.doesNotMatch(steps.review, /claude/i);
  assert.match(steps.gate, /sketch:fast -- --base origin\/stage\/alpha-w39 --budget 600/);
  assert.match(steps["land if green"], /draft PR/);
  assert.doesNotMatch(JSON.stringify(card), /stack/i);
});

test("the limit counts runnable cards, after the skips", () => {
  const result = plan({
    backlog: BACKLOG,
    state: STATE,
    section: "World 1 now: ready to build",
    limit: 1,
  });
  const runnable = result.cards.filter((card) => !card.skip).map((card) => card.id);
  assert.deepEqual(runnable, ["W1-07"]);
});

test("a run cut off with no JSON is charged its whole cap", () => {
  assert.equal(agentJson("", 4).cost, 4);
  assert.equal(agentJson('{"total_cost_usd":0.42,"result":"ok"}', 4).cost, 0.42);
  assert.equal(agentJson('{"cost_usd":0.18,"response":"done"}', 4).text, "done");
});

test("cards named in pull requests or board comments are skipped", () => {
  const taken = takenIds("CLAIM W1-07 (#858); PR 851 built branch card/w1-08 and W1-12a");
  assert.ok(taken.has("W1-07") && taken.has("W1-08") && taken.has("W1-12A"));
  const result = plan({ backlog: BACKLOG, state: STATE, ids: ["W1-07"], taken });
  assert.equal(result.cards[0].skip, "already claimed or in a pull request");
});

test("the review must end on a PASS line to land", () => {
  assert.equal(reviewVerdict("fine\nVERDICT: PASS"), "PASS");
  assert.equal(reviewVerdict("VERDICT: PASS\nbut one more thing"), "NONE");
  assert.equal(reviewVerdict("blocking: x.gd:3\nVERDICT: FAIL\n"), "FAIL");
  const card = parseCards(BACKLOG).find((row) => row.id === "W1-07");
  assert.match(reviewPrompt(card, "diff --git a b"), /Files: toast queue[\s\S]*diff --git a b$/);
});

test("flat main with no live board returns stage main, board null, and emits zero null references", () => {
  const flatState = "| Open stage | main |\n| Live board | none |\n";
  assert.equal(openStage(flatState), "main");
  assert.equal(liveBoard(flatState), null);
  const result = plan({ backlog: BACKLOG, state: flatState, ids: ["W1-07"] });
  assert.equal(result.stage, "main");
  assert.equal(result.board, null);
  const serialized = JSON.stringify(result.cards[0]);
  assert.doesNotMatch(serialized, /\bnull\b/);
  assert.match(serialized, /origin\/main/);
  assert.doesNotMatch(render(result), /#null|board null/);
});

test("--base overrides origin/stage without forcing git fetch for local branches", () => {
  const flatState = "| Open stage | main |\n| Live board | none |\n";
  const result = plan({
    backlog: BACKLOG,
    state: flatState,
    ids: ["W1-07"],
    base: "cand/full-alpha-rc",
  });
  assert.equal(result.stage, "main");
  assert.equal(result.board, null);
  const steps = Object.fromEntries(result.cards[0].steps.map(({ step, run }) => [step, run]));
  assert.doesNotMatch(steps.base, /git fetch/);
  assert.match(steps.base, /git worktree add -b card\/w1-07 .* cand\/full-alpha-rc$/);
  assert.match(steps.gate, /sketch:fast -- --base cand\/full-alpha-rc --budget 600/);
  assert.match(render(result), /from cand\/full-alpha-rc/);
});

test("parseArgs rejects trailing value flags cleanly", () => {
  assert.throws(() => parseArgs(["--cards", "W1-115", "--base"]), /--base takes a non-empty ref/);
  assert.throws(() => parseArgs(["--cards"]), /--cards takes a value/);
  assert.throws(() => parseArgs(["--cards", "W1-115", "--section"]), /--section takes a value/);
  assert.throws(() => parseArgs(["--cards", "W1-115", "--limit"]), /--limit takes a value/);
  assert.throws(() => parseArgs(["--cards", "W1-115", "--taken"]), /--taken takes a value/);
  assert.throws(
    () => parseArgs(["--cards", "W1-115", "--max-total-usd"]),
    /--max-total-usd takes a value/,
  );
  assert.throws(
    () => parseArgs(["--cards", "W1-115", "--cards-root"]),
    /--cards-root takes a value/,
  );
});

test("CLI exits 1 with archive/pre-ablation-docs guidance when pruned files are missing", () => {
  const dir = mkdtempSync(path.join(tmpdir(), "card-runner-missing-"));
  try {
    const bothMissing = spawnSync(process.execPath, [SCRIPT_PATH, "--cards", "W1-07"], {
      cwd: dir,
      encoding: "utf8",
    });
    assert.equal(bothMissing.status, 1);
    assert.equal(bothMissing.stdout, "");
    assert.equal(bothMissing.stderr.trim().split("\n").length, 1);
    assert.match(bothMissing.stderr, /git show archive\/pre-ablation-docs:BACKLOG\.md/);
    assert.match(
      bothMissing.stderr,
      /git show archive\/pre-ablation-docs:project-guide\/handoff\/STATE\.md/,
    );
    assert.doesNotMatch(bothMissing.stderr, /ENOENT|Error:|^\s+at\s+/m);

    writeFileSync(path.join(dir, BACKLOG_FILE), BACKLOG);
    const stateMissing = spawnSync(process.execPath, [SCRIPT_PATH, "--cards", "W1-07"], {
      cwd: dir,
      encoding: "utf8",
    });
    assert.equal(stateMissing.status, 1);
    assert.equal(stateMissing.stdout, "");
    assert.equal(stateMissing.stderr.trim().split("\n").length, 1);
    assert.match(
      stateMissing.stderr,
      /git show archive\/pre-ablation-docs:project-guide\/handoff\/STATE\.md/,
    );
    assert.doesNotMatch(stateMissing.stderr, /BACKLOG\.md/);
    assert.doesNotMatch(stateMissing.stderr, /ENOENT|Error:|^\s+at\s+/m);

    mkdirSync(path.join(dir, path.dirname(STATE_FILE)), { recursive: true });
    writeFileSync(path.join(dir, STATE_FILE), STATE);
    const bothPresent = spawnSync(process.execPath, [SCRIPT_PATH, "--cards", "W1-07"], {
      cwd: dir,
      encoding: "utf8",
    });
    assert.equal(bothPresent.status, 0);
    assert.equal(bothPresent.stderr, "");
    assert.match(bothPresent.stdout, /Dry run on stage\/alpha-w39/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
