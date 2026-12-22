import assert from "node:assert/strict";
import { lstatSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  budgetSeconds,
  buildShadow,
  passed,
  readErrors,
  render,
  scriptsToLoad,
  writeErrors,
} from "./load-check.mjs";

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

test("a result says what a player would suffer, and running out of time is not a pass", () => {
  const broken = { errors: [{ file: "src/a.gd", line: 2, message: "Unexpected indent." }] };
  const text = render({ ...broken, planned: 1, loaded: 1, changed: 1 }, 3);
  assert.match(text, /does not start/);
  assert.match(text, /src\/a\.gd:2 {2}Unexpected indent\./);
  assert.match(render({ errors: [], planned: 9, loaded: 0, changed: 2 }, 20), /time ran out/);
  assert.match(render({ errors: [], planned: 9, loaded: 5, changed: 2 }, 20), /4 users .* reached/);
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
  assert.equal(passed({ ...short, all: false }), true);
});

test("a change with a thousand users is given the time to reach the last one", () => {
  assert.ok(budgetSeconds(31, 1199) >= 1230 * 0.06, "a busy PC must reach the last user");
  assert.equal(budgetSeconds(1, 3), 22);
});
