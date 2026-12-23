import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { actionOf, addRow, collect, dollars, render, summary } from "./agent-cost.mjs";

const usage = {
  input_tokens: 1_000_000,
  output_tokens: 100_000,
  cache_read_input_tokens: 10_000_000,
  cache_creation_input_tokens: 1_000_000,
  cache_creation: { ephemeral_1h_input_tokens: 1_000_000 },
};
const answer = (id, more = {}, message = {}) =>
  JSON.stringify({
    type: "assistant",
    timestamp: "2026-12-23T10:00:00.000Z",
    effort: "high",
    gitBranch: "t3/water",
    ...more,
    message: { id, model: "claude-opus-5-6", usage, content: [], ...message },
  });
const read = (...lines) => {
  const answers = new Map();
  for (const line of lines) addRow(answers, line);
  return answers;
};
const bash = (command) => ({ type: "tool_use", name: "Bash", input: { command } });

test("a cached token costs what the price list says", () => {
  assert.equal(dollars("claude-opus-5-6", usage), 4 + 2 + 2 + 8);
  assert.equal(dollars("claude-sonnet-5-6", usage), 2 + 1 + 1 + 4);
  const short = { cache_creation_input_tokens: 1_000_000 };
  assert.equal(dollars("claude-opus-5-6", short), 5);
  assert.equal(dollars("claude-nobody-9", usage), null);
});

test("an answer written as several rows is counted once, with all its tools", () => {
  const early = { ...usage, output_tokens: 1 };
  const answers = read(
    answer("a", {}, { usage: early, content: [bash("cat x.gd")] }),
    answer("a", {}, { content: [bash("git log")] }),
    answer("a", {}, { usage: early }),
  );
  const [row] = summary(answers);
  assert.equal(row.calls, 1);
  assert.equal(row.dollars, 16);
  assert.deepEqual(
    summary(answers, { by: "action" }).map(({ name, dollars: cost }) => [name, cost]),
    [
      ["read", 8],
      ["git", 8],
    ],
  );
});

test("rows of tools, broken rows and answers before the time asked for are left out", () => {
  const old = answer("old", { timestamp: "2026-12-22T10:00:00.000Z" });
  const quoted = JSON.stringify({ type: "user", message: { content: answer("b") } });
  const answers = read(old, quoted, "{broken", answer("c"));
  assert.equal(summary(answers, { since: "2026-12-23T00:00:00.000Z" })[0].calls, 1);
});

test("a look at a queue, a log or a sleep is a wait, a test run is not", () => {
  const named = (command) => actionOf({ name: "Bash", input: { command } });
  assert.equal(named("~/.local/bin/cpuq --list"), "wait");
  assert.equal(named("tail -5 /tmp/x/tasks/b12.output"), "wait");
  assert.equal(named("sleep 30; echo"), "wait");
  assert.equal(named("shorttest npm run sketch:smoke"), "test, film, import");
  assert.equal(actionOf({ name: "mcp__t3-code__t3_background_wait" }), "wait");
  assert.equal(actionOf({ name: "Read", input: {} }), "read");
});

test("a model without a price is named, not hidden", () => {
  const rows = summary(read(answer("a", {}, { model: "claude-nobody-9" })), { by: "model" });
  assert.match(render(rows), /claude-nobody-9 \(no price known\)/);
});

test("the records are found in every folder of the project, also those of helpers", async () => {
  const base = mkdtempSync(path.join(tmpdir(), "agent-cost-"));
  try {
    const helpers = path.join(base, "-t3-scrapkeep-a", "one", "subagents");
    mkdirSync(helpers, { recursive: true });
    mkdirSync(path.join(base, "-other"));
    writeFileSync(path.join(base, "-t3-scrapkeep-a", "one.jsonl"), `${answer("a")}\n`);
    writeFileSync(path.join(helpers, "agent-1.jsonl"), `${answer("b")}\n`);
    writeFileSync(path.join(base, "-other", "two.jsonl"), `${answer("c")}\n`);
    assert.deepEqual([...(await collect(base, 0)).keys()].sort(), ["a", "b"]);
  } finally {
    rmSync(base, { recursive: true, force: true });
  }
});

test("the command groups by what was asked for and refuses what it does not know", () => {
  const home = mkdtempSync(path.join(tmpdir(), "agent-cost-"));
  try {
    const folder = path.join(home, "projects", "-t3-scrapkeep-a");
    mkdirSync(folder, { recursive: true });
    const now = { timestamp: new Date().toISOString() };
    writeFileSync(path.join(folder, "one.jsonl"), `${answer("a", now)}\n`);
    const run = (...args) =>
      spawnSync(process.execPath, ["scripts/agent-cost.mjs", ...args], {
        encoding: "utf8",
        env: { ...process.env, CLAUDE_CONFIG_DIR: home },
      });
    assert.match(run("--by", "effort").stdout, /claude-opus-5-6 high/);
    assert.match(run("--by", "branch", "--hours", "1").stdout, /t3\/water/);
    assert.equal(run("--by", "nothing").status, 2);
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
});
