import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { describe, it } from "node:test";

import { goneNames, memberNames, renderGone } from "./gone-names.mjs";
import { executeHookPlan } from "./hooks/pre-push.mjs";

const SKETCH = "sketches/core-loop";

function repo(run) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-gone-"));
  try {
    const git = (...args) =>
      execFileSync(
        "git",
        [
          "-c",
          "user.name=t",
          "-c",
          "user.email=t@example.com",
          "-c",
          "commit.gpgsign=false",
        ].concat(args),
        { cwd: dir, encoding: "utf8" },
      );
    const commit = (message, files) => {
      for (const [rel, lines] of Object.entries(files)) {
        const file = path.join(dir, SKETCH, rel);
        mkdirSync(path.dirname(file), { recursive: true });
        writeFileSync(file, `${lines.join("\n")}\n`);
      }
      git("add", "-A");
      git("commit", "-q", "-m", message);
    };
    git("init", "-q", "-b", "join");
    return run({ dir, git, commit });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const BUILD = [
  "extends Node",
  "signal sold",
  "var economy",
  "var silent := false",
  "func sell() -> void:",
  "\tvar station := 1",
];

// quirk: the join removes the names first, then the branch merges it, so ORIG_HEAD is the branch.
function joined(uses, run) {
  return repo(({ dir, git, commit }) => {
    commit("base", { "src/build.gd": BUILD, "src/user.gd": ["extends Node"] });
    git("branch", "mine");
    commit("the racks sell everything", { "src/build.gd": ["extends Node"] });
    git("checkout", "-q", "mine");
    commit("uses", { "src/user.gd": ["extends Node", "func f(game):", ...uses] });
    git("merge", "-q", "--no-edit", "join");
    return run({ dir, git, commit });
  });
}

const found = (dir) => goneNames(dir, { base: "ORIG_HEAD" });
const names = (uses) => joined(uses, ({ dir }) => found(dir).map(({ name }) => name));

describe("a name the other side removed", () => {
  it("is named with its file, line and the commit that removed it", () => {
    joined(["\tif game.build.economy.station:", "\t\tpass"], ({ dir }) => {
      const [hit] = found(dir);
      assert.equal(hit.file, `${SKETCH}/src/user.gd`);
      assert.equal(hit.line, 3);
      assert.equal(hit.name, "economy");
      assert.match(hit.commit, /^[0-9a-f]+ the racks sell everything$/);
      assert.match(renderGone([hit]), /user\.gd:3 {2}economy, removed by/);
    });
  });

  it("is seen after a dot and in call, has_method, connect and get", () => {
    assert.deepEqual(names(["\tgame.sell()"]), ["sell"]);
    assert.deepEqual(names(['\tgame.call("sell")']), ["sell"]);
    assert.deepEqual(names(['\tgame.call_deferred(&"sell")']), ["sell"]);
    assert.deepEqual(names(['\tif game.has_method("sell"):', "\t\tpass"]), ["sell"]);
    assert.deepEqual(names(['\tgame.connect("sold", f)']), ["sold"]);
    assert.deepEqual(names(["\tCallable(game, &'sell').call()"]), ["sell"]);
    assert.deepEqual(names(['\tvar e = game.get("economy")']), ["economy"]);
  });

  it("is not raised by a dictionary key, a comment, a string, a local or a marked line", () => {
    assert.deepEqual(
      names([
        '\tvar row := {"silent": true}',
        '\trow["silent"] = not row.get("silent", false)',
        "\tprint(row.silent)",
        '\tprint("game.economy")  # game.economy',
        '\tprint(game.get("station"))',
        "\tgame.economy = 1  # gone-name-ok",
      ]),
      [],
    );
  });

  it("is not raised when a script still declares it", () => {
    joined(["\tgame.sell()"], ({ dir, commit }) => {
      commit("moved", { "src/rack.gd": ["extends Node", "func sell() -> void:", "\tpass"] });
      assert.deepEqual(goneNames(dir, { base: "ORIG_HEAD" }), []);
    });
  });

  it("leaves a line that was already broken on the side that removed it", () => {
    repo(({ dir, git, commit }) => {
      commit("base", { "src/build.gd": BUILD, "src/user.gd": ["extends Node"] });
      git("branch", "mine");
      commit("broken", {
        "src/build.gd": ["extends Node"],
        "src/old.gd": ["extends Node", "func f(game):", "\tgame.sell()"],
      });
      git("checkout", "-q", "mine");
      commit("mine", { "src/user.gd": ["extends Node", "# mine"] });
      git("merge", "-q", "--no-edit", "join");
      assert.deepEqual(found(dir), []);
    });
  });
});

describe("which names count", () => {
  it("counts members, inner class members and no local", () => {
    assert.deepEqual(
      memberNames(
        [
          "var a",
          "@export var b := 1",
          "static func c():",
          "\tvar local := 2",
          "class Probe:",
          "\tvar d",
          "\tfunc e():",
          "\t\tvar deep",
          "const F = 1",
        ].join("\n"),
      ),
      ["a", "b", "c", "Probe", "d", "e", "F"],
    );
  });
});

describe("a script that was deleted whole", () => {
  const raised = (more) =>
    repo(({ dir, git, commit }) => {
      const asks = ["extends Node", "func f(row):", "\tprint(row.economy)"];
      commit("base", { "src/build.gd": BUILD, "src/other.gd": asks, ...more });
      git("rm", "-q", `${SKETCH}/src/build.gd`);
      git("commit", "-q", "-m", "gone");
      return goneNames(dir, { base: "HEAD~1" }).map(({ name }) => name);
    });

  it("takes no name along if nothing ever loaded it", () => assert.deepEqual(raised({}), []));

  it("takes its names along if a script or a scene loaded it", () => {
    assert.deepEqual(raised({ "src/user.gd": ['var b = load("res://src/build.gd")'] }), [
      "economy",
    ]);
    assert.deepEqual(raised({ "src/a.tscn": ['path="res://src/build.gd"'] }), ["economy"]);
  });
});

describe("where it runs", () => {
  it("is part of sketch:load after a merge, without an engine", () => {
    joined(["\tgame.sell()"], ({ dir }) => {
      const script = path.resolve(import.meta.dirname, "load-check.mjs");
      const ran = spawnSync(process.execPath, [script, "--base", "ORIG_HEAD"], {
        cwd: dir,
        encoding: "utf8",
        env: { ...process.env, GODOT_BIN: path.join(dir, "no-engine") },
      });
      assert.match(ran.stdout, /user\.gd:3 {2}sell, removed by/);
      assert.equal(ran.status, 1);
    });
  });

  it("is a step of the push check that stops the push", () => {
    const asked = [];
    const spawn = (command, args) => {
      asked.push(args.map((arg) => path.basename(arg)).join(" "));
      return { status: 1, stdout: "" };
    };
    const plan = { jsFiles: [], scripts: [], goneSince: "abc123" };
    const ran = executeHookPlan(plan, { spawn });
    assert.equal(ran.ok, false);
    assert.deepEqual(asked, ["gone-names.mjs --base abc123"]);
    assert.deepEqual(ran.ranLabels, ["gone-names"]);
  });
});
