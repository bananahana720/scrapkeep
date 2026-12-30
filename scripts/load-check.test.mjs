import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  MEASURING,
  NOT_COMPLETE,
  atRisk,
  atRiskFirst,
  buildShadow,
  exitCode,
  hangGuard,
  roomForMore,
  slowdown,
  loadCheck,
  loadedAlone,
  passed,
  queueHint,
  readErrors,
  readLoaded,
  render,
  scriptsToLoad,
  textsAt,
  writeErrors,
} from "./load-check.mjs";

const LOAD_CHECK = path.join(import.meta.dirname, "load-check.mjs");

function sketch(files, run) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "load-check-"));
  try {
    for (const [file, body] of Object.entries(files)) {
      mkdirSync(path.dirname(path.join(dir, file)), { recursive: true });
      writeFileSync(path.join(dir, file), body);
    }
    return run(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("the changed scripts come first, then the ones that use them, game code before tests", () => {
  sketch(
    {
      "tests/a_test.gd": 'const Rig = preload("res://src/rig.gd")\n',
      "src/rig.gd": "class_name Rig\n",
      "src/near.gd": 'extends "rig.gd"\n',
      "src/by_name.gd": "var rig: Rig\n",
      "src/other.gd": "var rigid := 1\n",
    },
    (dir) => {
      const plan = scriptsToLoad(dir, ["src/rig.gd", "src/gone.gd"]);
      assert.deepEqual(plan.first, ["src/rig.gd"]);
      assert.deepEqual(plan.users.toSorted(), ["src/by_name.gd", "src/near.gd", "tests/a_test.gd"]);
      assert.equal(plan.users.at(-1), "tests/a_test.gd");
    },
  );
});

test("the users of a deleted script are still loaded", () => {
  sketch({ "src/user.gd": 'const Gone = preload("res://src/gone.gd")\n' }, (dir) => {
    assert.deepEqual(scriptsToLoad(dir, ["src/gone.gd"]).users, ["src/user.gd"]);
  });
});

test("the copy that is loaded stands in for every asset that needs an import", () => {
  sketch(
    { "assets/a.glb": "x", "assets/b.png": "x", "assets/b.png.import": "x", "src/c.gd": "" },
    (dir) => {
      const shadow = path.join(dir, "..", `${path.basename(dir)}-shadow`);
      try {
        buildShadow(dir, shadow, new Map([["src/c.gd", "class_name C\nextends Node\n"]]));
        const remap = (file) => readFileSync(path.join(shadow, "assets", `${file}.remap`), "utf8");
        assert.match(remap("a.glb"), /_stand_in\/scene\.tscn/);
        assert.match(remap("b.png"), /_stand_in\/texture\.tres/);
        assert.throws(() => lstatSync(path.join(shadow, "assets", "b.png")));
        assert.ok(lstatSync(path.join(shadow, "src", "c.gd")).isSymbolicLink());
        assert.match(
          readFileSync(path.join(shadow, ".godot", "global_script_class_cache.cfg"), "utf8"),
          /"class": &"C"/,
        );
      } finally {
        rmSync(shadow, { recursive: true, force: true });
      }
    },
  );
});

const error = (message, file, line = 3) =>
  `SCRIPT ERROR: Parse Error: ${message}\n          at: GDScript::reload (res://${file}:${line})\n`;

test("errors name the script at fault, not the ones that only follow from it", () => {
  const log = [
    error('Function "tick" has the same name as a previously declared function.', "src/rig.gd", 9),
    error('Function "tick" has the same name as a previously declared function.', "src/rig.gd", 9),
    error('Could not preload script "res://src/rig.gd".', "src/user.gd"),
    error("Could not preload resource file.", "_stand_in/group_0.gd"),
  ].join("");
  assert.deepEqual(readErrors(log), [
    {
      file: "src/rig.gd",
      line: 9,
      message: 'Function "tick" has the same name as a previously declared function.',
    },
  ]);
});

test("what Godot prints at exit does not hide how far the loader came", () => {
  assert.equal(readLoaded("Godot Engine\nLOADED 1\nLOADED 2\n"), 2);
  assert.equal(
    readLoaded("LOADED 1\nLOADED 2\nERROR: 19 RID allocations were leaked at exit.\n"),
    2,
  );
  assert.equal(readLoaded("Godot Engine\nERROR: 3 RID allocations were leaked at exit.\n"), 0);
});

test("a result says what a player would suffer, and running out of time is not a pass", () => {
  const broken = { errors: [{ file: "src/a.gd", line: 2, message: "Unexpected indent." }] };
  const text = render({ ...broken, planned: 1, loaded: 1, changed: 1 }, 3);
  assert.match(text, /does not start/);
  assert.match(text, /src\/a\.gd:2 {2}Unexpected indent\./);
  assert.match(render({ errors: [], planned: 9, loaded: 0, changed: 2 }, 20), /time ran out/);
  assert.match(
    render({ errors: [], planned: 9, loaded: 5, changed: 2 }, 20),
    /4 scripts NOT reached/,
  );
});

test("every broken file is on the screen, and every error is in the list", () => {
  const errors = Array.from({ length: 30 }, (_, i) => ({
    file: `tests/${i % 15}_test.gd`,
    line: i + 1,
    message: `fault ${i}`,
  }));
  const text = render({ errors, planned: 15, loaded: 15, changed: 0 }, 3, { list: "errors.txt" });
  for (let i = 0; i < 15; i++) assert.match(text, new RegExp(`tests/${i}_test\\.gd`));
  assert.equal(text.match(/\(\+1 more\)/g).length, 15);
  assert.match(text, /Every error: errors\.txt/);
  sketch({}, (dir) => {
    const listed = readFileSync(writeErrors(dir, errors), "utf8").trim().split("\n");
    assert.equal(listed.length, 30);
    assert.match(listed[29], /tests\/14_test\.gd:30 {2}fault 29$/);
  });
});

test("a full load that ran out of time is not a pass", () => {
  const short = { errors: [], planned: 900, loaded: 400, changed: 0, all: true };
  assert.equal(passed(short), false);
  assert.match(render(short, 900), /500 scripts not read/);
  assert.equal(passed({ ...short, loaded: 900 }), true);
  const scoped = { ...short, all: false };
  assert.equal(passed(scoped), false);
  assert.equal(exitCode(scoped), NOT_COMPLETE);
  assert.match(render(scoped, 1).split("\n")[0], /NOT COMPLETE, 500 scripts NOT reached/);
  assert.equal(exitCode({ ...scoped, loaded: 900 }), 0);
  assert.equal(exitCode({ ...scoped, loaded: 900, notAlone: 2 }), NOT_COMPLETE);
});

test("a load of more than 100 scripts outside the queue is told to go in, and nothing else", () => {
  const home = mkdtempSync(path.join(os.tmpdir(), "load-check-home-"));
  try {
    const cpuq = path.join(home, ".local", "bin", "cpuq");
    mkdirSync(path.dirname(cpuq), { recursive: true });
    writeFileSync(cpuq, "#!/bin/sh\n");
    chmodSync(cpuq, 0o755);
    const outside = { home, env: {} };
    assert.match(queueHint(101, "abc123", outside), /101 scripts.*cpuq --cores 2 .*--base abc123$/);
    assert.equal(queueHint(100, "abc123", outside), null);
    assert.equal(queueHint(500, "abc123", { home, env: { CPUQ_HELD: "1" } }), null);
    assert.equal(queueHint(500, "abc123", { home: path.join(home, "none"), env: {} }), null);
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
});

test("a busy computer gets longer limits, at most four times, and is named in the line", () => {
  assert.equal(slowdown(8, 32), 1);
  assert.equal(slowdown(96, 32), 3);
  assert.equal(slowdown(900, 32), 4);
  assert.ok(hangGuard(21, 0, 1) < 31, "what may be cut is cut at the limit");
  assert.ok(hangGuard(21, 2, 1) > 120, "what must be read is stopped only when it hangs");
  assert.ok(hangGuard(63, 2, 3) > 360);
  const result = { errors: [], planned: 4, loaded: 4, changed: 2, load: 96.4, slower: 3 };
  assert.match(render(result, 40), /\(40\.0 s at load 96, time limits 3\.0 times as long\)$/);
  assert.match(render({ ...result, slower: 1 }, 2), /\(2\.0 s\)$/);
  const nothing = { errors: [], planned: 4, loaded: 0, changed: 0 };
  assert.equal(exitCode(nothing), 1);
  assert.match(render(nothing, 30), /time ran out before any of 4 scripts was read/);
});

// quirk: reads what must be read and no more, and writes down the seconds it was given.
const TIMED_GODOT = `#!/usr/bin/env node
const fs = require("node:fs");
const [must, list, seconds] = process.argv.slice(-3);
fs.appendFileSync(__filename + ".seen", must + " " + seconds + "\\n");
console.log("LOADED " + Math.min(Number(must), fs.readFileSync(list, "utf8").split("\\n").length));
`;

test("every changed script is read before the time limit counts, however many there are", async () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "load-check-"));
  const put = (rel, text) => {
    mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
    writeFileSync(path.join(root, rel), text);
  };
  try {
    put("godot", TIMED_GODOT);
    chmodSync(path.join(root, "godot"), 0o755);
    const changed = Array.from({ length: 130 }, (_, i) => `src/a${i}.gd`);
    for (const rel of changed) put(`sketches/core-loop/${rel}`, "var x\n");
    put("sketches/core-loop/tests/uses.gd", 'const A = preload("res://src/a0.gd")\n');
    const result = await loadCheck(root, {
      changed,
      push: true,
      godot: path.join(root, "godot"),
      load: 96,
      threads: 32,
    });
    assert.equal(result.loaded, 130);
    assert.equal(result.planned, 131);
    assert.equal(exitCode(result), NOT_COMPLETE);
    assert.match(readFileSync(path.join(root, "godot.seen"), "utf8"), /^131 159\n$/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("a signature over several lines, a table and an enum count; a local name does not", () => {
  const before =
    'const TABLE := {\n\t"a": 1,\n}\nenum Mode { SLOW }\nfunc pull(\n\tkit,\n) -> void:\n\tvar step := 1\n';
  const after =
    'const TABLE := {\n\t"a": 2,\n}\nenum Mode { FAST }\nfunc pull(\n\tkit,\n\taim,\n) -> void:\n\tvar step := 2\n';
  const users = ["a", "b", "c", "d"];
  const texts = new Map([
    ["src/core.gd", after],
    ["a", "Core.pull(kit)"],
    ["b", "Core.TABLE"],
    ["c", "Core.Mode.SLOW"],
    ["d", "var step := 3"],
  ]);
  assert.deepEqual(atRisk(users, texts, [["src/core.gd", before]]), ["a", "b", "c"]);
  const rebased = [["src/core.gd", `extends Node3D\n${after}`]];
  texts.set("a", 'preload("res://src/core.gd")');
  assert.deepEqual(atRisk(users, texts, rebased), ["a"]);
});

// quirk: a computer so slow that only what must be read is read.
const SLOW_GODOT = `#!/usr/bin/env node
const fs = require("node:fs");
const must = Number(process.argv.at(-3));
const lines = fs.readFileSync(process.argv.at(-2), "utf8").split("\\n");
console.log("LOADED " + Math.min(must || 1, lines.length));
`;

test("the time limit does not cut a script that asks for what changed, nor any user after a merge", async () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "load-check-"));
  const env = Object.fromEntries(
    Object.entries(process.env).filter(([key]) => !key.startsWith("GIT_")),
  );
  const git = (...args) => assert.equal(spawnSync("git", args, { cwd: root, env }).status, 0);
  const put = (rel, text) => {
    mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
    writeFileSync(path.join(root, rel), text);
  };
  const user = 'const Core = preload("res://src/core.gd")\n';
  try {
    put("godot", SLOW_GODOT);
    chmodSync(path.join(root, "godot"), 0o755);
    put("sketches/core-loop/src/core.gd", "static func pull(kit):\n\tpass\n\nconst KEPT := 1\n");
    for (let i = 0; i < 40; i += 1)
      put(`sketches/core-loop/src/u${i}.gd`, `${user}var x = Core.KEPT\n`);
    put("sketches/core-loop/tests/pull_test.gd", `${user}var x = Core.pull(1)\n`);
    git("init", "-q");
    git("add", "-A");
    git("-c", "user.name=t", "-c", "user.email=t@example.org", "commit", "-qm", "base");
    put(
      "sketches/core-loop/src/core.gd",
      "static func pull(kit, aim):\n\tpass\n\nconst KEPT := 1\n",
    );
    const run = (push) =>
      loadCheck(root, {
        changed: ["src/core.gd"],
        base: "HEAD",
        push,
        godot: path.join(root, "godot"),
      });
    const pushed = await run(true);
    assert.equal(pushed.planned, 42);
    assert.equal(pushed.loaded, 26, "the group that holds the caller is read, the rest is not");
    assert.equal(exitCode(pushed), NOT_COMPLETE);
    let told = 0;
    await loadCheck(root, {
      changed: ["src/core.gd"],
      godot: path.join(root, "godot"),
      planned: (count) => (told = count),
    });
    assert.equal(told, 42);
    const merged = await run(false);
    assert.equal(merged.loaded, 42);
    assert.equal(exitCode(merged), 0);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("the users that ask for a changed name are loaded first", () => {
  const texts = new Map([
    ["src/core.gd", "const KEPT := 1\nfunc near(a, b):\n\tpass\n"],
    ["tests/a.gd", "print(Core.KEPT)"],
    ["tests/y.gd", "Core.DAMAGE"],
    ["tests/z.gd", "core.near(1)"],
  ]);
  const earlier = [["src/core.gd", "const KEPT := 1\nconst DAMAGE := 2\nfunc near(a):\n\tpass\n"]];
  const users = ["tests/a.gd", "tests/y.gd", "tests/z.gd"];
  assert.deepEqual(atRiskFirst(users, texts, earlier), ["tests/y.gd", "tests/z.gd", "tests/a.gd"]);
  assert.deepEqual(atRiskFirst(users, texts, []), users);
});

test("how many scripts were not reached is the last thing said, errors or not", () => {
  const short = { errors: [], planned: 900, loaded: 400, changed: 1 };
  assert.match(render(short, 20).split("\n").at(-1), /500 scripts NOT reached/);
  const broken = { ...short, errors: [{ file: "src/a.gd", line: 1, message: "gone" }] };
  assert.match(render(broken, 20).split("\n").at(-1), /500 scripts NOT reached/);
});

test("for every changed base one script that extends it is chosen, a changed one first", () => {
  const texts = new Map([
    ["src/base.gd", "class_name Base\n"],
    ["src/real.gd", 'extends "base.gd"\n'],
    ["src/other_base.gd", ""],
    ["tests/by_name.gd", "extends Base\n"],
    ["tests/new.gd", 'extends "res://src/other_base.gd"\n'],
    ["tests/user.gd", 'const Base2 = preload("res://src/base.gd")\n'],
  ]);
  assert.deepEqual(loadedAlone(texts, ["src/base.gd"]), ["tests/by_name.gd"]);
  assert.deepEqual(loadedAlone(texts, ["src/base.gd", "src/real.gd"]), ["src/real.gd"]);
  assert.deepEqual(loadedAlone(texts, ["tests/new.gd"]), ["tests/new.gd"]);
  assert.deepEqual(loadedAlone(texts, ["tests/user.gd"]), []);
  texts.set(
    "tests/probe.gd",
    'const Real = preload("res://src/real.gd")\n\nclass Probe extends Real:\n\tpass\n',
  );
  assert.ok(loadedAlone(texts, ["src/real.gd"]).includes("tests/probe.gd"));
});

// quirk: like Godot with a base class it cannot resolve: the error shows only to the one script a start loads alone.
const SHY_GODOT = `#!/usr/bin/env node
const fs = require("node:fs");
const lines = fs.readFileSync(process.argv.at(-2), "utf8").split("\\n");
if (lines.join() === "res://tests/momentum_test.gd")
  process.stderr.write('SCRIPT ERROR: Parse Error: Could not resolve class "res://src/natural.gd".\\n   at: f (res://tests/momentum_test.gd:126)\\n');
console.log("LOADED " + lines.length);
`;

test("a test that no longer compiles is found although only its base changed", async () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "load-check-"));
  const put = (rel, text) => {
    mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
    writeFileSync(path.join(root, rel), text);
  };
  try {
    put("godot", SHY_GODOT);
    chmodSync(path.join(root, "godot"), 0o755);
    put("sketches/core-loop/src/natural.gd", "var water\n");
    put(
      "sketches/core-loop/tests/momentum_test.gd",
      'extends SceneTree\nconst Natural = preload("res://src/natural.gd")\n\nclass Probe extends Natural:\n\tpass\n',
    );
    const result = await loadCheck(root, {
      changed: ["src/natural.gd"],
      godot: path.join(root, "godot"),
    });
    assert.deepEqual(
      result.errors.map(({ file, line }) => `${file}:${line}`),
      ["tests/momentum_test.gd:126"],
    );
    assert.equal(passed(result), false);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

// quirk: the later a script stands in the order, the sooner its start ends.
const UNEVEN_GODOT = `#!/usr/bin/env node
const fs = require("node:fs");
const lines = fs.readFileSync(process.argv.at(-2), "utf8").split("\\n");
const [, at] = /^res:\\/\\/tests\\/t(\\d)\\.gd$/.exec(lines.join()) ?? [];
setTimeout(() => {
  if (at && at !== "3") process.stderr.write("SCRIPT ERROR: Parse Error: gone\\n   at: f (res://tests/t" + at + ".gd:3)\\n");
  if (at !== "3") console.log("LOADED " + lines.length);
}, at ? 400 - 60 * at : 0);
`;

test("starts side by side lose no error, keep the order, and count the one that read nothing", async () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "load-check-"));
  const put = (rel, text) => {
    mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
    writeFileSync(path.join(root, rel), text);
  };
  try {
    put("godot", UNEVEN_GODOT);
    chmodSync(path.join(root, "godot"), 0o755);
    const changed = [0, 1, 2, 3, 4, 5].map((i) => `src/b${i}.gd`);
    changed.forEach((rel, i) => {
      put(`sketches/core-loop/${rel}`, "var x\n");
      put(`sketches/core-loop/tests/t${i}.gd`, `extends "res://${rel}"\n`);
    });
    const result = await loadCheck(root, { changed, godot: path.join(root, "godot") });
    assert.deepEqual(
      result.errors.map(({ file }) => file),
      [0, 1, 2, 4, 5].map((i) => `tests/t${i}.gd`),
    );
    assert.equal(result.notAlone, 1);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

// quirk: each start notes how many run at that moment, itself included.
const COUNTING_GODOT = `#!/usr/bin/env node
const fs = require("node:fs");
const path = require("node:path");
const lines = fs.readFileSync(process.argv.at(-2), "utf8").split("\\n");
const here = path.join(__dirname, "running");
fs.mkdirSync(here, { recursive: true });
fs.writeFileSync(path.join(here, String(process.pid)), "");
fs.appendFileSync(path.join(__dirname, "seen"), fs.readdirSync(here).length + "\\n");
setTimeout(() => {
  fs.rmSync(path.join(here, String(process.pid)));
  console.log("LOADED " + lines.length);
}, 300);
`;

test("with little memory left the separate starts go one after the other, and none is left out", async () => {
  const most = async (room) => {
    const root = mkdtempSync(path.join(os.tmpdir(), "load-check-"));
    try {
      writeFileSync(path.join(root, "godot"), COUNTING_GODOT, { mode: 0o755 });
      const changed = [0, 1, 2, 3].map((i) => `src/b${i}.gd`);
      for (const dir of ["src", "tests"])
        mkdirSync(path.join(root, "sketches/core-loop", dir), { recursive: true });
      changed.forEach((rel, i) => {
        writeFileSync(path.join(root, "sketches/core-loop", rel), "var x\n");
        writeFileSync(
          path.join(root, `sketches/core-loop/tests/t${i}.gd`),
          `extends "res://${rel}"\n`,
        );
      });
      const result = await loadCheck(root, { changed, godot: path.join(root, "godot"), room });
      assert.equal(result.notAlone, 0);
      const seen = readFileSync(path.join(root, "seen"), "utf8").trim().split("\n").map(Number);
      assert.equal(seen.length, 5);
      return Math.max(...seen);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  };
  assert.equal(await most(() => false), 1);
  assert.ok((await most(() => true)) > 1);
  assert.equal(roomForMore(4 * 2 ** 30, "linux"), false);
  assert.equal(roomForMore(30 * 2 ** 30, "linux"), true);
  assert.equal(roomForMore(2 ** 28, "darwin"), true);
});

test("every script that was broken before is named, not only the first", () => {
  const already = ["tests/a.gd", "tests/b.gd"].map((file) => ({ file, line: 4, message: "old" }));
  const said = render({ errors: [], already, planned: 1, loaded: 1, changed: 1 }, 1);
  assert.match(said, /2 other scripts were broken before/);
  for (const file of ["tests/a.gd", "tests/b.gd"]) assert.ok(said.includes(`${file}:4  old`), file);
});

const FAKE_GODOT = `#!/usr/bin/env node
const fs = require("node:fs");
const [list, shadow] = [process.argv.at(-2), process.argv[process.argv.indexOf("--path") + 1]];
const broken = fs.readFileSync(shadow + "/src/core.gd", "utf8").includes("BROKEN");
const say = (file) => process.stderr.write("SCRIPT ERROR: Parse Error: gone\\n   at: f (res://" + file + ":3)\\n");
say("tests/old_test.gd");
if (broken) say("tests/new_test.gd");
console.log("LOADED " + fs.readFileSync(list, "utf8").split("\\n").length);
`;

test("a push is stopped for what it breaks and not for what was broken before", async () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "load-check-"));
  const env = Object.fromEntries(
    Object.entries(process.env).filter(([key]) => !key.startsWith("GIT_")),
  );
  const git = (...args) => assert.equal(spawnSync("git", args, { cwd: root, env }).status, 0);
  const put = (rel, text) => {
    mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
    writeFileSync(path.join(root, rel), text);
  };
  const user = 'const Core = preload("res://src/core.gd")\n';
  try {
    put("godot", FAKE_GODOT);
    chmodSync(path.join(root, "godot"), 0o755);
    put("sketches/core-loop/src/core.gd", "var fine\n");
    put("sketches/core-loop/tests/old_test.gd", user);
    put("sketches/core-loop/tests/new_test.gd", user);
    git("init", "-q");
    git("add", "-A");
    git("-c", "user.name=t", "-c", "user.email=t@example.org", "commit", "-qm", "base");
    put("sketches/core-loop/src/core.gd", "var BROKEN\n");
    const run = (base) =>
      loadCheck(root, { changed: ["src/core.gd"], base, godot: path.join(root, "godot") });
    const result = await run("HEAD");
    assert.deepEqual(
      result.errors.map(({ file }) => file),
      ["tests/new_test.gd"],
    );
    assert.deepEqual(
      result.already.map(({ file }) => file),
      ["tests/old_test.gd"],
    );
    assert.match(render(result, 1), /1 other scripts were broken before/);
    assert.equal(passed(result), false);
    assert.equal((await run(undefined)).errors.length, 2);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("while the computer is measuring no engine starts, and the end is neither a pass nor a red script", async () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "load-check-"));
  const quiet = path.join(dir, "quiet-until");
  const started = path.join(dir, "started");
  const godot = path.join(dir, "godot");
  writeFileSync(godot, `#!/bin/sh\ntouch "${started}"\necho "LOADED 9"\n`);
  chmodSync(godot, 0o755);
  mkdirSync(path.join(dir, "game/src"), { recursive: true });
  writeFileSync(path.join(dir, "game/src/a.gd"), "extends Node\n");
  const now = Math.floor(Date.now() / 1000);
  try {
    writeFileSync(quiet, `${now + 600}\n`);
    const env = { ...process.env, GODOT_BIN: godot, SCRAPKEEP_QUIET_FILE: quiet };
    for (const words of [["sketches/core-loop/src/main.gd"], ["--all"]]) {
      const ran = spawnSync(process.execPath, [LOAD_CHECK, ...words], { env, encoding: "utf8" });
      assert.equal(ran.status, MEASURING);
      assert.match(ran.stderr, /NOT RUN, this computer is measuring until \d\d:\d\d/);
      assert.equal(ran.stdout, "");
    }
    const load = () => loadCheck(dir, { changed: ["src/a.gd"], sketch: "game", godot, quiet });
    await assert.rejects(load, /measuring until/);
    assert.equal(existsSync(started), false);

    writeFileSync(quiet, `${now - 1}\n`);
    await load();
    assert.equal(existsSync(started), true);
    assert.equal([0, 1, NOT_COMPLETE].includes(MEASURING), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("textsAt batches UTF-8 blobs byte-for-byte, omits missing or non-blob entries, and skips git on empty lists", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "load-check-texts-"));
  const nonGit = mkdtempSync(path.join(os.tmpdir(), "load-check-nogit-"));
  const binDir = mkdtempSync(path.join(os.tmpdir(), "load-check-gitbin-"));
  const env = Object.fromEntries(
    Object.entries(process.env).filter(([key]) => !key.startsWith("GIT_")),
  );
  const git = (...args) => assert.equal(spawnSync("git", args, { cwd: root, env }).status, 0);
  const put = (rel, text) => {
    mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
    writeFileSync(path.join(root, rel), text);
  };
  try {
    const utf8Body = 'var label := "dash — arrow → rocket 🚀"\nfunc go():\n\tpass';
    const afterBody = "extends Node\nvar ok := true\n";
    put("sketches/core-loop/src/utf8.gd", utf8Body);
    put("sketches/core-loop/src/empty.gd", "");
    put("sketches/core-loop/src/after.gd", afterBody);
    git("init", "-q");
    git("add", "-A");
    git("-c", "user.name=t", "-c", "user.email=t@example.org", "commit", "-qm", "base");

    const asked = ["src/utf8.gd", "src/missing.gd", "src", "src/empty.gd", "src/after.gd"];
    const got = textsAt(root, "HEAD", asked);
    assert.deepEqual(got, [
      ["src/utf8.gd", utf8Body],
      ["src/empty.gd", ""],
      ["src/after.gd", afterBody],
    ]);
    for (const [rel, text] of got) {
      const shown = spawnSync("git", ["show", `HEAD:sketches/core-loop/${rel}`], {
        cwd: root,
        env,
        encoding: "utf8",
      });
      assert.equal(shown.status, 0);
      assert.equal(text, shown.stdout);
    }
    assert.deepEqual(textsAt(root, "no-such-ref", ["src/utf8.gd"]), []);
    assert.deepEqual(textsAt(nonGit, "HEAD", ["src/utf8.gd"]), []);
    assert.deepEqual(textsAt(root, "HEAD", []), []);

    const logFile = path.join(binDir, "spawns.log");
    const realGit = spawnSync("which", ["git"], { encoding: "utf8" }).stdout.trim();
    const wrapper = path.join(binDir, "git");
    writeFileSync(wrapper, `#!/bin/sh\necho "$1" >> "${logFile}"\nexec "${realGit}" "$@"\n`);
    chmodSync(wrapper, 0o755);
    const wrappedEnv = { ...env, PATH: `${binDir}:${env.PATH ?? ""}` };

    const countSpawns = (files) => {
      writeFileSync(logFile, "");
      const ran = spawnSync(
        process.execPath,
        [
          "--input-type=module",
          "-e",
          `import { textsAt } from ${JSON.stringify(LOAD_CHECK)}; textsAt(${JSON.stringify(root)}, "HEAD", ${JSON.stringify(files)});`,
        ],
        { cwd: root, env: wrappedEnv, encoding: "utf8" },
      );
      assert.equal(ran.status, 0, ran.stderr);
      return readFileSync(logFile, "utf8").split("\n").filter(Boolean).length;
    };
    assert.equal(countSpawns([]), 0);
    assert.equal(countSpawns(asked), 1);
  } finally {
    rmSync(root, { recursive: true, force: true });
    rmSync(nonGit, { recursive: true, force: true });
    rmSync(binDir, { recursive: true, force: true });
  }
});
