import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { askedByMerge, renderAsked, stillAsked, unknownConstants } from "./asked-names.mjs";

const SKETCH = "sketches/core-loop";

function repo(files, run) {
  const root = mkdtempSync(path.join(os.tmpdir(), "asked-names-"));
  const env = { ...process.env };
  for (const key of Object.keys(env)) if (key.startsWith("GIT_")) delete env[key];
  const git = (...args) => {
    const ran = spawnSync("git", args, { cwd: root, env, encoding: "utf8" });
    assert.equal(ran.status, 0, ran.stderr);
  };
  const write = (changes) => {
    for (const [file, body] of Object.entries(changes)) {
      const at = path.join(root, SKETCH, file);
      mkdirSync(path.dirname(at), { recursive: true });
      writeFileSync(at, body);
    }
    git("add", "-A");
  };
  try {
    git("init", "-q");
    write(files);
    git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "first");
    return run({ root, write, git, asked: () => stillAsked(root) });
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

const REACTOR =
  "const SHEET_SECONDS := 3.0\nconst KEPT := 1\n\nfunc in_sheet() -> bool:\n\treturn true\n";
const USERS = {
  "src/reactor.gd": REACTOR,
  "tests/untyped_test.gd":
    "func run(w):\n\tvar sheet = w.mount_driver\n\tprint(sheet.SHEET_SECONDS, sheet.in_sheet())\n",
  "tests/typed_test.gd":
    'const Reactor = preload("res://src/reactor.gd")\nfunc run():\n\tprint(Reactor.KEPT)\n',
};

test("taking a name out names every script that still asks for it", () => {
  repo(USERS, ({ write, asked }) => {
    write({ "src/reactor.gd": "const KEPT := 1\n" });
    const found = asked();
    assert.deepEqual(
      found.map(({ name, file, line }) => `${name} ${file.slice(SKETCH.length + 1)}:${line}`),
      ["SHEET_SECONDS tests/untyped_test.gd:3", "in_sheet tests/untyped_test.gd:3"],
    );
    assert.match(renderAsked(found), /takes SHEET_SECONDS out of .*src\/reactor\.gd/);
  });
});

test("a name that is only moved or still kept by someone is not reported", () => {
  repo(
    {
      ...USERS,
      "src/base.gd": "const UNUSED := 0\n",
      "src/other.gd": "class_name Other\nenum { RISING }\nfunc tick():\n\tpass\n",
      "src/cycle.gd": "const RISING := 2\nfunc tick():\n\tpass\n",
      "tests/enum_test.gd": "func run(o):\n\to.tick()\n\tprint(Other.RISING)\n",
    },
    ({ write, asked }) => {
      write({
        "src/reactor.gd": 'extends "base.gd"\nconst KEPT := 1\n',
        "src/base.gd": "const SHEET_SECONDS := 3.0\nfunc in_sheet():\n\treturn true\n",
        "src/cycle.gd": "const OTHER := 2\n",
      });
      assert.deepEqual(asked(), []);
    },
  );
});

test("a test that goes away takes its names only from the scripts that load it", () => {
  repo(
    {
      "tests/old_test.gd": "const T := 3\n",
      "tools/probe.gd": "func run(relay):\n\tprint(relay.rule.T)\n",
      "tools/reuse.gd":
        'const Old = preload("res://tests/old_test.gd")\nfunc run():\n\tprint(Old.T)\n',
    },
    ({ root, asked }) => {
      rmSync(path.join(root, SKETCH, "tests/old_test.gd"));
      spawnSync("git", ["add", "-A"], { cwd: root });
      assert.deepEqual(
        asked().map(({ file }) => path.basename(file)),
        ["reuse.gd"],
      );
    },
  );
});

test("asking the script by its own name is reported even when the name lives elsewhere", () => {
  repo(
    {
      "src/a.gd": "const SPAN := 1\n",
      "src/b.gd": "const SPAN := 2\n",
      "tests/a_test.gd": 'const A = preload("res://src/a.gd")\nfunc run():\n\tprint(A.SPAN)\n',
      "tests/b_test.gd": "func run(b):\n\tprint(b.SPAN)\n",
    },
    ({ write, asked }) => {
      write({ "src/a.gd": "const OTHER := 1\n" });
      assert.deepEqual(
        asked().map(({ file }) => path.basename(file)),
        ["a_test.gd"],
      );
    },
  );
});

test("the commit hook stops the commit and says who asks", () => {
  repo(USERS, ({ root, write }) => {
    const hook = path.join(import.meta.dirname, "asked-names.mjs");
    const run = () => spawnSync(process.execPath, [hook], { cwd: root, encoding: "utf8" });
    assert.equal(run().status, 0);
    write({ "src/reactor.gd": "const KEPT := 1\n" });
    const red = run();
    assert.equal(red.status, 1, red.stderr);
    assert.match(red.stderr, /untyped_test\.gd:3/);
  });
});

test("a constant no script declares is found behind a variable, but a dictionary key is not", () => {
  const texts = new Map([
    ["src/reactor.gd", "const KEPT := 1\nenum Phase { RISING }\nvar camp_hub\n"],
    [
      "tests/a_test.gd",
      'func run(sheet, game, primitive):\n\tprint(sheet.SHEET_SECONDS, sheet.KEPT, sheet.RISING)\n\tprint(game.camp_hub.GROUND_R)\n\tprint(primitive.attributes.POSITION, "x.GONE_NAME") # y.GONE_NAME\n',
    ],
    ["addons/kit/ui.gd", "func run(data):\n\tprint(data.REGION_SIZE)\n"],
  ]);
  assert.deepEqual(
    unknownConstants(texts).map(
      ({ file, line, message }) => `${file}:${line} ${message.split(",")[0]}`,
    ),
    [
      "tests/a_test.gd:2 asks for sheet.SHEET_SECONDS",
      "tests/a_test.gd:3 asks for camp_hub.GROUND_R",
    ],
  );
});

// quirk: commits one change on each side and merges them without committing, as the hook sees it.
function merged(files, mine, theirs, byHand, run) {
  repo(files, ({ root, write, git }) => {
    const commit = (message) =>
      git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", message);
    git("checkout", "-qb", "trunk");
    write(theirs);
    commit("theirs");
    git("checkout", "-q", "-");
    write(mine);
    commit("mine");
    git(
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@t",
      "merge",
      "-q",
      "--no-ff",
      "--no-commit",
      "trunk",
    );
    write(byHand);
    return run({
      found: askedByMerge(root).map(({ name, file }) => `${name} ${path.basename(file)}`),
      ordinary: stillAsked(root).map(({ name, file }) => `${name} ${path.basename(file)}`),
    });
  });
}

const GAUGE = "const Gauge := 1\nconst KEPT := 2\n";

test("a merge that brings a removal to a new use of the name warns", () => {
  merged(
    { "src/a.gd": GAUGE },
    { "tools/new_use.gd": "func run(a):\n\tprint(a.Gauge)\n" },
    { "src/a.gd": "const KEPT := 2\n" },
    {},
    ({ found }) => assert.deepEqual(found, ["Gauge new_use.gd"]),
  );
});

test("a merge is silent about what came in with the other side", () => {
  merged(
    { "src/a.gd": GAUGE, "tools/probe.gd": "func run(rule):\n\tprint(rule.Gauge)\n" },
    { "src/other.gd": "const MINE := 1\n" },
    { "src/a.gd": "const KEPT := 2\n" },
    {},
    ({ found, ordinary }) => {
      assert.deepEqual(found, []);
      assert.deepEqual(ordinary, ["Gauge probe.gd"]);
    },
  );
});

test("a merge that loses a name by hand warns", () => {
  merged(
    { "src/a.gd": GAUGE, "tools/probe.gd": "func run(a):\n\tprint(a.Gauge)\n" },
    { "src/mine.gd": "const MINE := 1\n" },
    { "src/theirs.gd": "const THEIRS := 1\n" },
    { "src/a.gd": "const KEPT := 2\n" },
    ({ found }) => assert.deepEqual(found, ["Gauge probe.gd"]),
  );
});
