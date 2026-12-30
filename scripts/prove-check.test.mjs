import assert from "node:assert/strict";
import test from "node:test";
import { bareCode, judgeRun, planProof, prove, readLines } from "./prove-check.mjs";

const src = "sketches/core-loop/src/rig.gd";
const own = "sketches/core-loop/tests/rig_test.gd";
const change = (file, old, now, status = "M") => ({ file, status, old, now });
const wheel = change(src, "speed = 1.0\n", "speed = 2.0\n");
const plan = (files, messages = [], options = {}) => planProof(files, messages, options);

test("only words and comments: nothing to prove; an identifier in quotes is code", () => {
  const say = (old, now) => plan([change(src, old, now)]).state;
  assert.equal(say('say("The gate opens")', 'say("The gate is open") # new'), "nothing");
  assert.equal(say('call("open_gate")', 'call("shut_gate")'), "missing");
  assert.equal(plan([change("docs/a.md", "", "")]).state, "nothing");
  assert.equal(
    bareCode("scripts/a.mjs", 'const a = "http://x"; // word'),
    'const a = "http://x"; '.trimEnd(),
  );
});

test("code needs a check of its own, a named one or a reason", () => {
  assert.equal(plan([wheel]).state, "missing");
  assert.deepEqual(plan([wheel, change(own, "", "")]).tries, [own]);
  assert.deepEqual(plan([wheel], ["fix: a\n\nCheck: rig_test"]).tries, [own]);
  assert.equal(plan([wheel], ["a\n\nCheck: rig_test"], { exists: () => false }).state, "missing");
  assert.equal(plan([wheel], ["a\n\nNo-check: only the look"]).state, "excused");
  assert.equal(plan([wheel], ["a\n\nNo-check:"]).state, "missing");
  assert.equal(plan([change("scripts/a.mjs", "a", "b")]).state, "missing");
});

test("the game is proven by a test of the game, the tools by a test of the tools", () => {
  const node = "scripts/a.test.mjs";
  const both = [change(own, "", ""), change(node, "", "")];
  assert.deepEqual(plan([wheel, ...both]).tries, [own]);
  assert.deepEqual(plan([change("scripts/a.mjs", "a", "b"), ...both]).tries, [node]);
  assert.deepEqual(plan([wheel, change(node, "", "")]).tries, [node]);
});

test("new tests are tried first, then the quick ones; a deleted one is none", () => {
  const files = ["slow", "quick", "new", "gone"].map((name) =>
    change(
      `sketches/core-loop/tests/${name}_test.gd`,
      "",
      "",
      { new: "A", gone: "D" }[name] ?? "M",
    ),
  );
  const ms = (file) => (file.includes("slow") ? 9 : 1);
  assert.deepEqual(
    plan([wheel, ...files], [], { ms }).tries.map((file) => file.match(/(\w+)_test/)[1]),
    ["new", "quick", "slow"],
  );
});

test("a test that comes alone has to have a plant", () => {
  const lone = change(own, "", "", "A");
  assert.equal(plan([lone]).state, "missing");
  assert.equal(plan([lone], [], { plants: () => 1 }).state, "nothing");
});

test("the lines are read from any message", () => {
  assert.deepEqual(readLines(["a\nCheck: x_test, y_test\n", "b\nNo-check: slow road\n"]), {
    checks: ["x_test", "y_test"],
    why: "slow road",
  });
});

test("a run without the change is judged by what stopped it", () => {
  assert.equal(judgeRun({ ok: true }), "green");
  assert.equal(judgeRun({ ok: false, timedOut: true }), "slow");
  assert.equal(judgeRun({ ok: false, scriptErrors: 2 }), "name");
  assert.equal(judgeRun({ ok: false }), "red");
});

function lab(results) {
  let isOut = false;
  const runs = [];
  const go = (tries, need) =>
    prove(tries, {
      need,
      log: () => {},
      takeOutChange: () => {
        isOut = true;
        return () => (isOut = false);
      },
      runOne: (name) => {
        runs.push(`${name}${isOut ? "-" : "+"}`);
        const ok = results[name][isOut ? 0 : 1];
        if (ok === "name") return { ok: false, scriptErrors: 1, ms: 1 };
        if (ok === null) throw new Error("stopped");
        return { ok, ms: 1, checks: [] };
      },
    });
  return { go, runs, isOut: () => isOut };
}

test("one test of its own that turns red is enough; every named one has to", async () => {
  const results = { deaf: [true, true], good: [false, true], broken: [false, false] };
  const one = lab(results);
  assert.equal((await one.go(["deaf", "broken", "good"], "one")).isProven, true);
  assert.deepEqual(one.runs, ["deaf-", "broken-", "broken+", "good-", "good+"]);
  assert.equal((await lab(results).go(["deaf", "broken"], "one")).isProven, false);
  assert.equal((await lab(results).go(["good", "deaf"], "all")).isProven, false);
  assert.equal((await lab(results).go(["good"], "all")).isProven, true);
});

test("the change comes back when a run is stopped", async () => {
  const one = lab({ bad: [null, true] });
  await assert.rejects(one.go(["bad"], "one"), /stopped/);
  assert.equal(one.isOut(), false);
});

test("a test that only misses a new name is weak, and a real proof is still looked for", async () => {
  const results = { newName: ["name", true], good: [false, true], deaf: [true, true] };
  const both = lab(results);
  const found = await both.go(["newName", "good"], "one");
  assert.deepEqual(
    [found.isProven, found.isWeak, both.runs.includes("good-")],
    [true, false, true],
  );
  const weak = await lab(results).go(["newName", "deaf"], "one");
  assert.deepEqual([weak.isProven, weak.isWeak], [false, true]);
  const named = await lab(results).go(["newName", "deaf"], "all");
  assert.deepEqual([named.isProven, named.isWeak], [false, false]);
});
