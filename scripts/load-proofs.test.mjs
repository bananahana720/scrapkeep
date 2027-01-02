import assert from "node:assert/strict";
import {
  appendFileSync,
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { exitCode, loadCheck, render } from "./load-check.mjs";
import { openProofs, preloadNames } from "./lib/load-proofs.mjs";

// quirk: notes every script it was asked for, and names each one that holds the word BROKEN. One with SHY fails only
// quirk: when it is loaded by itself, as in Godot; with SAYS_SO the group at least says that something is wrong.
const GODOT = `#!/usr/bin/env node
const fs = require("node:fs");
const path = require("node:path");
const list = fs.readFileSync(process.argv.at(-2), "utf8").split("\\n");
const shadow = process.argv[process.argv.indexOf("--path") + 1];
const real = (res) => path.join(shadow, res.slice(6));
const asked = list.flatMap((res) =>
  res.startsWith("res://_stand_in/")
    ? [...fs.readFileSync(real(res), "utf8").matchAll(/"(res:[^"]+)"/g)].map((m) => m[1])
    : [res],
);
for (const res of new Set(asked)) {
  fs.appendFileSync(path.join(__dirname, "asked"), res.slice(6) + "\\n");
  const text = fs.readFileSync(real(res), "utf8");
  if (text.includes("SHY") && list.includes(res))
    process.stderr.write("SCRIPT ERROR: Parse Error: shy\\n   at: f (" + res + ":1)\\n");
  if (text.includes("SAYS_SO") && !list.includes(res))
    process.stderr.write("SCRIPT ERROR: Parse Error: Could not preload\\n   at: f (res://_stand_in/users_0.gd:1)\\n");
  if (text.includes("BROKEN"))
    process.stderr.write("SCRIPT ERROR: Parse Error: broken\\n   at: f (" + res + ":1)\\n");
}
const slow = path.join(__dirname, "while-loading.js");
if (fs.existsSync(slow)) require(slow);
const cut = path.join(__dirname, "cut");
const end = fs.existsSync(cut) ? fs.readFileSync(cut, "utf8") : "";
console.log("LOADED " + (end && list.length > 1 ? 2 : list.length));
if (end === "crash" && list.length > 1) process.exit(9);
`;

const FILES = {
  "project.godot": "config_version=5\n",
  "tools/load_check.gd": "extends SceneTree\n",
  "assets/rock.glb": "x",
  "src/deep.gd": "var depth := 1\n",
  "src/ball.gd": 'class_name Ball\nconst Deep = preload("deep.gd")\n',
  "src/far.gd": "var far := 1\n",
  "src/hill.tscn": '[ext_resource type="Script" path="res://src/far.gd" id="1"]\n',
  "src/user.gd": 'const Rock = preload("res://assets/rock.glb")\nvar ball: Ball\n',
  "src/scene_user.gd": 'const Hill = preload("res://src/hill.tscn")\nvar ball: Ball\n',
  "tests/ball_test.gd": 'extends "res://src/ball.gd"\n',
  "tests/alone_test.gd": "var nothing := 1\n",
};

async function game(run) {
  const root = mkdtempSync(path.join(os.tmpdir(), "load-proofs-"));
  const at = (rel) => path.join(root, "sketches/core-loop", rel);
  const put = (rel, text) => {
    mkdirSync(path.dirname(at(rel)), { recursive: true });
    writeFileSync(at(rel), text);
  };
  const godot = path.join(root, "godot");
  const asked = path.join(root, "asked");
  writeFileSync(godot, GODOT, { mode: 0o755 });
  for (const [rel, text] of Object.entries(FILES)) put(rel, text);
  const load = async (changed, options = {}, checkout = root) => {
    rmSync(asked, { force: true });
    // quirk: a file written in the same moment as the start would count as edited during the run.
    await new Promise((resolve) => setTimeout(resolve, 60)); // quirk: waits: the clock of the files has to move on
    const proofs = openProofs(path.join(root, "proofs"));
    const result = await loadCheck(checkout, {
      changed,
      godot,
      proofs,
      room: () => true,
      ...options,
    });
    const read = existsSync(asked) ? readFileSync(asked, "utf8").trim().split("\n") : [];
    return { result, read: [...new Set(read)].sort() };
  };
  try {
    await run({ root, at, put, load });
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

const BALL = ["src/ball.gd"];
const ALL = ["src/ball.gd", "src/scene_user.gd", "src/user.gd", "tests/ball_test.gd"];

test("what loaded before is not loaded again, and the line and the numbers say so", async () => {
  await game(async ({ load }) => {
    const first = await load(BALL);
    assert.deepEqual(first.read, ALL);
    assert.equal(first.result.known, 0);

    const again = await load(BALL);
    assert.deepEqual(again.read, []);
    assert.equal(exitCode(again.result), 0);
    const { planned, loaded, changed, known } = again.result;
    assert.deepEqual([planned, loaded, changed, known], [4, 4, 1, 4]);
    assert.match(render(again.result, 1), /1 changed and 3 using them load .*4 of them known/);

    assert.deepEqual((await load(BALL, { fresh: true })).read, ALL);
    assert.ok((await load(BALL, { all: true })).read.length > ALL.length);
  });
});

for (const [what, rel, text, read] of [
  ["a script two steps away", "src/deep.gd", "var depth := 2\n", ALL],
  ["a scene on the way", "src/hill.tscn", "[node]\n", ["src/scene_user.gd"]],
  ["a script only that scene names", "src/far.gd", "var far := 2\n", ["src/scene_user.gd"]],
  ["the project", "project.godot", "config_version=6\n", ALL],
  ["the loader", "tools/load_check.gd", "extends Node\n", ALL],
  ["a new class", "src/new.gd", "class_name Rocky\n", ALL],
  ["one user", "src/user.gd", "var ball: Ball\nvar more := 1\n", ["src/user.gd"]],
  ["nothing they name", "tests/alone_test.gd", "var other := 1\n", []],
])
  test(`after a change of ${what} exactly what may break is loaded again`, async () => {
    await game(async ({ put, load }) => {
      await load(BALL);
      put(rel, text);
      assert.deepEqual((await load(BALL)).read, read);
    });
  });

test("a model that is gone brings its user back", async () => {
  await game(async ({ at, load }) => {
    await load(BALL);
    rmSync(at("assets/rock.glb"));
    assert.deepEqual((await load(BALL)).read, ["src/user.gd"]);
  });
});

test("a run with an error proves nothing, and the error comes back every time", async () => {
  await game(async ({ put, load }) => {
    put("src/user.gd", "var ball: Ball # BROKEN\n");
    for (let i = 0; i < 2; i += 1) {
      const { result, read } = await load(BALL);
      assert.deepEqual(read, ALL);
      assert.equal(exitCode(result), 1);
    }
    put("src/user.gd", FILES["src/user.gd"]);
    assert.deepEqual((await load(BALL)).read, ALL);
  });
});

test("what loaded in a group is loaded by itself once it counts as changed, and its error is found", async () => {
  await game(async ({ put, load }) => {
    put("src/user.gd", "var ball: Ball # SHY\n");
    assert.equal(exitCode((await load(BALL)).result), 0);
    const { result } = await load(["src/user.gd"]);
    assert.deepEqual(
      result.errors.map(({ file }) => file),
      ["src/user.gd"],
    );
  });
});

test("a group that says something is wrong proves nothing", async () => {
  await game(async ({ put, load }) => {
    put("src/user.gd", "var ball: Ball # SAYS_SO\n");
    await load(BALL);
    assert.deepEqual((await load(BALL)).read, ALL);
  });
});

test("a file edited while Godot reads proves nothing", async () => {
  await game(async ({ root, at, load }) => {
    const edit = `require("node:fs").writeFileSync(${JSON.stringify(at("src/deep.gd"))}, "var depth := 3\\n");`;
    writeFileSync(path.join(root, "while-loading.js"), edit);
    await load(BALL);
    assert.equal(existsSync(path.join(root, "proofs")), false);
  });
});

for (const option of ["fresh", "all"])
  test(`a file edited in place while Godot reads proves nothing, also with ${option}`, async () => {
    await game(async ({ root, at, load }) => {
      const edit = [
        [at("src/hill.tscn"), "[node]\n"],
        [at("src/ball.gd"), `${FILES["src/ball.gd"]}# BROKEN\n`],
      ];
      const slow = path.join(root, "while-loading.js");
      writeFileSync(
        slow,
        `for (const e of ${JSON.stringify(edit)}) require("node:fs").writeFileSync(...e);`,
      );
      // quirk: nothing extends these two, so no earlier proof of the run reads the files that are edited.
      const changed = ["src/deep.gd", "src/scene_user.gd"];
      await load(changed, { [option]: true });
      rmSync(slow);
      const { result, read } = await load(changed);
      assert.equal(exitCode(result), 1);
      assert.deepEqual(read, ["src/ball.gd", ...changed]);
    });
  });

for (const [what, text] of [
  ["a name with a space that no file has", 'extends "res://src/my far.gd"\n'],
  ["a way out of the folder", 'const F := preload(DIR + "../../lib/far2.gd")\n'],
])
  test(`a script that needs ${what} gets no proof`, async () => {
    await game(async ({ put, load }) => {
      put("src/deep.gd", text);
      await load(BALL);
      assert.deepEqual((await load(BALL)).read, ALL);
    });
  });

for (const name of ["Rock.PNG", "rock.unheard"])
  test(`a scene that has lost its ${name} is loaded again`, async () => {
    await game(async ({ at, put, load }) => {
      put(`assets/${name}`, "x");
      put("src/hill.tscn", `[ext_resource path="res://assets/${name}" id="1"]\n`);
      await load(BALL);
      rmSync(at(`assets/${name}`));
      assert.deepEqual((await load(BALL)).read, ["src/scene_user.gd"]);
    });
  });

test("proofs older than two weeks go, and a line cut short is no proof", async () => {
  await game(async ({ root }) => {
    const folder = path.join(root, "kept");
    const now = Date.parse("2026-01-20T12:00:00Z");
    openProofs(folder, { now: Date.parse("2026-01-02T12:00:00Z") }).add(["old"]);
    openProofs(folder, { now }).add(["abcdef"]);
    writeFileSync(path.join(folder, "2026-01-19.txt"), "\n12345\n\n678");
    const proofs = openProofs(folder, { now });
    assert.deepEqual(readdirSync(folder).sort(), ["2026-01-19.txt", "2026-01-20.txt"]);
    assert.ok(proofs.has("abcdef") && proofs.has("12345"));
    assert.ok(!proofs.has("old") && !proofs.has("6789"));
  });
});

test("a file name put together from parts is followed as far as it stands in the text", () => {
  const names = (inside, before = "") => preloadNames(`${before}const X := preload(${inside})\n`);
  assert.deepEqual(names('"res://src/a.gd"'), []);
  assert.deepEqual(names('DIR + "part.glb"'), ["part.glb"]);
  assert.deepEqual(names('DIR + WHO + "_part.gd"'), ["_part.gd"]);
  assert.deepEqual(names("PATH", 'const PATH := "res://a.png" # why\n'), []);
  for (const unclear of [
    'DIR + WHO + ".gd"',
    '"res://%s.gd" % WHO',
    "PATH",
    "Other.PATH",
    '"a.gd" + END',
  ])
    assert.equal(names(unclear), null, unclear);
  assert.equal(names("PATH", 'const PATH := DIR + ".gd"\n'), null);
  assert.equal(names('"res://a.unheard"'), null);
});

test("a script whose needs cannot be read from the text is loaded every time, and so is what uses it", async () => {
  await game(async ({ put, load }) => {
    put(
      "src/deep.gd",
      'const DIR := "res://src/"\nconst WHO := "far"\nconst F := preload(DIR + WHO + ".gd")\n',
    );
    await load(BALL);
    assert.deepEqual((await load(BALL)).read, ALL);
    put("src/deep.gd", 'const DIR := "res://src/"\nconst F := preload(DIR + "far.gd")\n');
    await load(BALL);
    assert.deepEqual((await load(BALL)).read, []);
    put("src/far.gd", "var far := 3\n");
    assert.deepEqual((await load(BALL)).read, ALL);
  });
});

test("nothing is proven when a script loaded alone has an error", async () => {
  await game(async ({ put, load }) => {
    put("tests/ball_test.gd", 'extends "res://src/ball.gd" # SHY\n');
    assert.equal(exitCode((await load(BALL)).result), 1);
    const { result, read } = await load(BALL);
    assert.deepEqual(read, ALL);
    assert.equal(exitCode(result), 1);
  });
});

test("another checkout takes the proofs for the same files and for no others", async () => {
  await game(async ({ root, load }) => {
    await load(BALL);
    const twin = path.join(root, "twin");
    cpSync(path.join(root, "sketches"), path.join(twin, "sketches"), { recursive: true });
    assert.deepEqual((await load(BALL, {}, twin)).read, []);
    writeFileSync(path.join(twin, "sketches/core-loop/src/user.gd"), "var ball: Ball # BROKEN\n");
    const there = await load(BALL, {}, twin);
    assert.deepEqual(there.read, ["src/user.gd"]);
    assert.equal(exitCode(there.result), 1);
    assert.deepEqual((await load(BALL)).read, []);
  });
});

test("another engine in the same place trusts no proof of the old one", async () => {
  await game(async ({ root, load }) => {
    await load(BALL);
    appendFileSync(path.join(root, "godot"), "// a newer engine\n");
    assert.deepEqual((await load(BALL)).read, ALL);
    assert.deepEqual((await load(BALL)).read, []);
  });
});

test("a run broken off proves only what was read, and a crash nothing", async () => {
  await game(async ({ root, load }) => {
    const cut = path.join(root, "cut");
    writeFileSync(cut, "crash");
    await assert.rejects(() => load(BALL), /Godot ended with 9/);
    assert.equal(existsSync(path.join(root, "proofs")), false);

    writeFileSync(cut, "time ran out");
    const { result } = await load(BALL);
    assert.deepEqual([result.planned, result.loaded], [4, 1]);
    rmSync(cut);
    const rest = await load(BALL);
    assert.deepEqual(rest.read, ["src/scene_user.gd", "src/user.gd", "tests/ball_test.gd"]);
    assert.equal(exitCode(rest.result), 0);
  });
});

test("when the proofs cannot be read, kept or worked out, every script is loaded", async () => {
  await game(async ({ root, at, put, load }) => {
    const folder = path.join(root, "proofs");
    writeFileSync(folder, "a file where the folder belongs");
    for (let i = 0; i < 2; i++) {
      const { result, read } = await load(BALL);
      assert.deepEqual(read, ALL);
      assert.equal(exitCode(result), 0);
    }
    rmSync(folder);
    await load(BALL);
    mkdirSync(path.join(folder, "9999-12-31.txt"));
    assert.deepEqual((await load(BALL)).read, []);
    symlinkSync("nowhere", at("src/far.json"));
    put("src/deep.gd", 'const F := preload("res://src/far.json")\n');
    for (let i = 0; i < 2; i++) assert.deepEqual((await load(BALL)).read, ALL);
    mkdirSync(path.join(root, "elsewhere"));
    writeFileSync(path.join(root, "elsewhere/far.json"), "{}");
    symlinkSync(path.join(root, "elsewhere"), at("src/linked"));
    put("src/deep.gd", 'const F := preload("res://src/linked/far.json")\n');
    for (let i = 0; i < 2; i++) assert.deepEqual((await load(BALL)).read, ALL);
  });
});
