import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import test from "node:test";
import {
  MAX_TOTAL_MS,
  bareCode,
  halfOf,
  isToolCode,
  judgeRun,
  planProof,
  prove,
  readLines,
  takeOut,
} from "./prove-check.mjs";
import * as proof from "./prove-check.mjs";
import { GITHUB_SLOWNESS } from "./sketch-fast.mjs";

const src = "sketches/core-loop/src/rig.gd";
const own = "sketches/core-loop/tests/rig_test.gd";
const change = (file, old, now, status = "M") => ({ file, status, old, now });
const wheel = change(src, "speed = 1.0\n", "speed = 2.0\n");
const plan = (files, messages = [], options = {}) =>
  planProof(
    files,
    messages.map((text) => ({ text, files: files.map(({ file }) => file) })),
    options,
  );

test("only words and comments: nothing to prove; an identifier in quotes is code", () => {
  const say = (old, now) => plan([change(src, old, now)]).state;
  assert.equal(say('say("The gate opens")', 'say("The gate is open") # new'), "nothing");
  assert.equal(say('call("open_gate")', 'call("shut_gate")'), "missing");
  assert.equal(plan([change("docs/a.md", "", "")]).state, "nothing");
  assert.equal(bareCode("scripts/a.mjs", "// word\nconst a = 1;"), "const a = 1;");
});

test("a few quick checks a batch names are tried before a long one, which is still tried in time", () => {
  const at = (name) => `sketches/core-loop/tests/${name}_test.gd`;
  const lamp = {
    file: "sketches/core-loop/src/lamp.gd",
    status: "M",
    old: "var a = 1",
    now: "var a = 2",
  };
  const edited = { file: at("edited"), status: "M", old: "", now: "" };
  const quick = Array.from({ length: 12 }, (_, i) => `q${i}`);
  const text = `a\n\n${["long", ...quick].map((name) => `Check: ${name}_test`).join("\n")}`;
  const ms = (file) => (file === at("long") ? 515_000 : 17_000);
  const { tries } = planProof([lamp, edited], [{ text, files: [lamp.file] }], { ms });
  const order = [...quick.slice(0, 9), "long", ...quick.slice(9), "edited"];
  assert.deepEqual(tries, order.map(at));
  const before = tries.slice(0, tries.indexOf(at("long")));
  const onGithub = before.reduce((sum, file) => sum + ms(file) * GITHUB_SLOWNESS, 0);
  assert.ok(onGithub <= MAX_TOTAL_MS);
  const slower = planProof([lamp], [{ text, files: [lamp.file] }], { ms: (file) => ms(file) + 1 });
  assert.equal(slower.tries[0], at("long"), "nothing over the limit moves forward");
});

test("the quick checks take no slow one's turn, and no play outlasts the step", async () => {
  const quick = Array.from({ length: 9 }, (_, i) => `q${i}`);
  const took = (name) => (quick.includes(name) ? 28_000 : 200_000);
  const ask = async (options) => {
    const asked = [];
    await prove([...quick, "slow", "slower", "last", "never"], {
      runOne: async (name) => {
        asked.push(name);
        return { ok: true, ms: took(name) };
      },
      takeOutChange: () => () => {},
      log: () => {},
      quick,
      ...options(asked),
    });
    return asked.slice(quick.length);
  };
  assert.deepEqual(await ask(() => ({})), ["slow", "slower"]);
  assert.deepEqual(await ask((asked) => ({ isLate: () => asked.includes("slow") })), ["slow"]);
  assert.equal(proof.playMs(900_000, 400_000, 100_000), 300_000);
  assert.equal(proof.playMs(60_000, 400_000, 100_000), 60_000);
});

test("code needs a check of its own, a named one or a reason", () => {
  assert.equal(plan([wheel]).state, "missing");
  assert.deepEqual(plan([wheel, change(own, "", "")]).tries, [own]);
  assert.deepEqual(plan([wheel], ["fix: a\n\nCheck: rig_test"]).tries, [own]);
  assert.equal(plan([wheel], ["a\n\nCheck: rig_test"], { exists: () => false }).state, "missing");
  assert.equal(plan([wheel], ["a\n\nCheck: the warden falls"]).state, "missing");
  assert.deepEqual(plan([wheel, change(own, "", "")], ["Check: the warden falls"]).tries, [own]);
  assert.deepEqual(plan([wheel, change(own, "", "")], ["Check: b_test"]).tries, [
    "sketches/core-loop/tests/b_test.gd",
    own,
  ]);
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

test("the cloud's setup is a tool too: its change can be taken out", () => {
  assert.equal(isToolCode("tools/cloud/setup.sh"), true);
  assert.equal(isToolCode("tools/cloud/README.md"), false);
  assert.equal(isToolCode("scripts/lib/exec.ts"), true);
  assert.equal(isToolCode("scripts/lib/exec.test.ts"), false);
  assert.deepEqual(
    plan([change("scripts/lib/exec.ts", "a", "b"), change("scripts/lib/exec.test.ts", "", "")])
      .tries,
    ["scripts/lib/exec.test.ts"],
  );
  assert.deepEqual(readLines([{ text: "Check: scripts/lib/exec.test.ts", files: [] }]).checks, [
    "scripts/lib/exec.test.ts",
  ]);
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
  const commits = [
    { text: "a\nCheck: x_test, y_test\n", files: ["a"] },
    { text: "b\nNo-check: slow road\n", files: ["b"] },
  ];
  assert.deepEqual(readLines(commits), {
    checks: ["x_test", "y_test"],
    excuses: [
      { why: "", files: ["a"] },
      { why: "slow road", files: ["b"] },
    ],
  });
});

test("a run without the change is judged by what stopped it", () => {
  assert.equal(judgeRun({ ok: true }), "green");
  assert.equal(judgeRun({ ok: false, timedOut: true }), "slow");
  assert.equal(judgeRun({ ok: false, scriptErrors: 2 }), "name");
  assert.equal(judgeRun({ ok: false, checks: ["the wheel turns"] }), "red");
  assert.equal(judgeRun({ ok: false, checks: [] }), "name");
  assert.equal(judgeRun({ ok: false, checks: ["a"], output: "ERROR: Failed to load" }), "name");
});

function lab(results) {
  let isOut = false;
  const runs = [];
  const go = (tries) =>
    prove(tries, {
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
        return { ok, ms: 1, checks: ok ? [] : ["it turns"] };
      },
    });
  return { go, runs, isOut: () => isOut };
}

test("one test that turns red is enough, whichever else stays green", async () => {
  const results = { deaf: [true, true], good: [false, true], broken: [false, false] };
  const one = lab(results);
  assert.equal((await one.go(["deaf", "broken", "good"])).isProven, true);
  assert.deepEqual(one.runs, ["deaf-", "broken-", "broken+", "good-", "good+"]);
  assert.equal((await lab(results).go(["deaf", "broken"])).isProven, false);
  assert.equal((await lab(results).go(["good"])).isProven, true);
});

test("the change comes back when a run is stopped", async () => {
  const one = lab({ bad: [null, true] });
  await assert.rejects(one.go(["bad"]), /stopped/);
  assert.equal(one.isOut(), false);
});

test("a test that only misses a new name is weak, and a real proof is still looked for", async () => {
  const results = { newName: ["name", true], good: [false, true], deaf: [true, true] };
  const both = lab(results);
  const found = await both.go(["newName", "good"]);
  assert.deepEqual(
    [found.isProven, found.isWeak, both.runs.includes("good-")],
    [true, false, true],
  );
  const weak = await lab(results).go(["newName", "deaf"]);
  assert.deepEqual([weak.isProven, weak.isWeak], [false, true]);
});

test("code inside quotes is code", () => {
  const isSame = (old, now) => bareCode(src, old) === bareCode(src, now);
  assert.ok(isSame('say("The gate opens")', 'say("The gate is open now")'));
  assert.ok(isSame('say("Round %d is won" % n)', 'say("You won round %d" % n)'));
  assert.ok(!isSame('say("%d / %d" % [a, b])', 'say("%d / %d %d" % [a, b])'));
  assert.ok(!isSame('say("Round %d is won" % n)', 'say("Round %s is won" % n)'));
  assert.ok(!isSame('x = """void fragment() { a; }"""', 'x = """void fragment() { b; }"""'));
  assert.ok(!isSame('c = Color("#fff"); speed = 1', 'c = Color("#fff"); speed = 2'));
  assert.ok(!isSame('code = "uniform float a = 1.0;"', 'code = "uniform float a = 2.0;"'));
  assert.ok(isSame("a = 1 # one", "a = 1 # two"));
  assert.notEqual(bareCode("scripts/a.mjs", 'a = "// b"'), bareCode("scripts/a.mjs", 'a = "// c"'));
});

test("a reason speaks for the files of its own commit and for those it names", () => {
  const fix = { text: "fix: cover", files: [src] };
  const readme = { text: "docs\n\nNo-check: only a line in the readme", files: ["README.md"] };
  const state = (...commits) => planProof([wheel], commits).state;
  assert.equal(state(fix, readme), "missing");
  assert.equal(state(fix, { text: "No-check: rig.gd only the look", files: [] }), "excused");
  assert.equal(state(fix, { text: "b\n\nNo-check: a word", files: [src] }), "missing");
  assert.equal(state({ text: "a\n\nNo-check: only the look", files: [src] }, readme), "excused");
});

test("a named test of the tools is not asked when no tool changes", () => {
  const messages = ["fix\n\nCheck: scripts/a.test.mjs"];
  const game = change(own, "", "", "A");
  const tool = change("scripts/a.mjs", "a = 1;", "a = 2;");
  assert.deepEqual(plan([wheel, game], messages).tries, [own]);
  assert.deepEqual(plan([wheel, game, tool], messages).tries, ["scripts/a.test.mjs", own]);
  assert.deepEqual(plan([wheel], messages).tries, ["scripts/a.test.mjs"]);
});

test("a park map is code, and its repair is proven by its test", () => {
  const map = change("sketches/core-loop/src/world/park/park_flume.json", "", "");
  const bake = change("sketches/core-loop/assets/park/park_flume/cliffs.res", "", "");
  assert.equal(plan([map]).state, "missing");
  assert.equal(plan([bake]).state, "missing");
  assert.deepEqual(plan([map, bake, change(own, "", "", "A")]).tries, [own]);
});

test("comments are free in every language, a // in a quote or a pattern is not one", () => {
  const isSame = (file, old, now) => bareCode(file, old) === bareCode(file, now);
  const js = "scripts/a.mjs";
  assert.ok(isSame(js, "a = 1; // one", "a = 1; /* two */"));
  assert.ok(isSame(js, "/* a\n b */\na = 1;", "a = 1;"));
  assert.ok(isSame(js, 'say("The gate opens")', "say('The gate is open')"));
  assert.ok(isSame("a/b.gdshader", "a = 1.0; // one", "a = 1.0; /* two */"));
  assert.ok(isSame("scripts/a.py", "a = 1  # one", "a = 1"));
  assert.ok(!isSame("scripts/a.py", 'a = "#1"', 'a = "#2"'));
  assert.ok(!isSame(js, "a = /x\\/\\//.test(b) && one;", "a = /x\\/\\//.test(b) && two;"));
  assert.ok(
    !isSame(js, "a = /\"/.test(b); c = '//'; d = 1;", "a = /\"/.test(b); c = '//'; d = 2;"),
  );
  assert.ok(!isSame(js, "a = `http://${b}`;", "a = `http://${c}`;"));
  assert.ok(!isSame(js, "a = `x-${m(`res://${b}`)}`;", "a = `x-${m(`res://${c}`)}`;"));
});

test("a quote used as a key is code", () => {
  const isSame = (old, now) => bareCode(src, old) === bareCode(src, now);
  assert.ok(!isSame('get_node("Left Arm")', 'get_node("Right Arm")'));
  assert.ok(!isSame('if a == "the dam":', 'if a == "the pit":'));
  assert.ok(!isSame('parts["Left Arm"]', 'parts["Right Arm"]'));
  assert.ok(!isSame('{"Left Arm": 1}', '{"Right Arm": 1}'));
});

test("the change goes out and comes back byte for byte, with the right to run", () => {
  const dir = mkdtempSync(path.join(tmpdir(), "prove-"));
  try {
    const git = (...args) =>
      execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], { cwd: dir });
    const put = (name, bytes, mode = 0o644) => writeFileSync(path.join(dir, name), bytes, { mode });
    const has = (name) => existsSync(path.join(dir, name));
    git("init", "-q");
    put("map.res", Buffer.from([0, 255, 13, 10]));
    put("old.sh", "a\n");
    git("add", ".");
    git("commit", "-qm", "a");
    put("map.res", Buffer.from([0, 254, 13]));
    put("new.sh", "b\n", 0o755);
    rmSync(path.join(dir, "old.sh"));
    git("add", ".");
    git("commit", "-qm", "b");
    const code = [
      { file: "map.res", status: "M" },
      { file: "new.sh", status: "A" },
      { file: "old.sh", status: "D" },
    ];
    const putBack = takeOut(dir, "HEAD~1", code);
    assert.deepEqual([...readFileSync(path.join(dir, "map.res"))], [0, 255, 13, 10]);
    assert.deepEqual([has("new.sh"), has("old.sh")], [false, true]);
    putBack();
    assert.equal(String(git("status", "--porcelain")), "");
    assert.ok(statSync(path.join(dir, "new.sh")).mode & 0o100);
    // quirk: git marks a file that the checkout leaves out, as the job on GitHub does with the big ones.
    git("update-index", "--skip-worktree", "map.res");
    rmSync(path.join(dir, "map.res"));
    takeOut(dir, "HEAD~1", code)();
    assert.equal(String(git("status", "--porcelain")), "");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("the sketch lint is proven in the job that has every file it reads, and every check in just one job", () => {
  assert.equal(halfOf("sketch:lint"), "lint");
  assert.equal(halfOf("scripts/a.test.mjs"), "node");
  assert.equal(halfOf("sketches/core-loop/tests/a_test.gd"), "godot");
});

test("--ask runs no check, --lint leaves every other check alone, and an unknown word is refused", () => {
  const run = (...args) =>
    spawnSync(process.execPath, ["scripts/prove-check.mjs", ...args], {
      cwd: path.resolve(import.meta.dirname, ".."),
      encoding: "utf8",
    });
  for (const half of ["--ask", "--lint"]) {
    const { status, stdout } = run(half, "--base", "HEAD");
    assert.equal(status, 0, half);
    assert.doesNotMatch(stdout, /turns red|does not notice/);
  }
  assert.notEqual(run("--asks", "--base", "HEAD").status, 0);
});
