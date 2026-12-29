import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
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

  it("takes no name along when two deleted scripts only load each other", () => {
    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/a.gd": ["extends Node", "var mutual_dead", 'var b = load("res://src/b.gd")'],
        "src/b.gd": ["extends Node", 'var a = load("res://src/a.gd")'],
        "src/other.gd": ["extends Node", "func f(row):", "\tprint(row.mutual_dead)"],
      });
      git("rm", "-q", `${SKETCH}/src/a.gd`, `${SKETCH}/src/b.gd`);
      git("commit", "-q", "-m", "drop mutual dead pair");
      assert.deepEqual(goneNames(dir, { base: "HEAD~1" }), []);
    });

    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/a.gd": ["extends Node", "var mutual_live", 'var b = load("res://src/b.gd")'],
        "src/b.gd": ["extends Node", 'var a = load("res://src/a.gd")'],
        "src/root.gd": ["extends Node", 'var b = load("res://src/b.gd")'],
        "src/other.gd": ["extends Node", "func f(row):", "\tprint(row.mutual_live)"],
      });
      git("rm", "-q", `${SKETCH}/src/a.gd`, `${SKETCH}/src/b.gd`);
      git("commit", "-q", "-m", "drop loaded chain");
      assert.deepEqual(
        goneNames(dir, { base: "HEAD~1" }).map(({ name }) => name),
        ["mutual_live"],
      );
    });
  });

  it("catches an uncommitted working-tree deletion of a loaded script", () => {
    repo(({ dir, commit }) => {
      commit("base", {
        "src/build.gd": BUILD,
        "src/user.gd": ["extends Node", 'var b = load("res://src/build.gd")'],
        "src/other.gd": ["extends Node", "func f(row):", "\tprint(row.economy)"],
      });
      commit("unrelated", { "src/unrelated.gd": ["extends Node"] });
      rmSync(path.join(dir, SKETCH, "src/build.gd"));
      assert.deepEqual(
        goneNames(dir, { base: "HEAD~1" }).map(({ name }) => name),
        ["economy"],
      );
    });
  });

  it("still reports a removed name declared in both a dead deleted script and a surviving script", () => {
    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/dead.gd": ["extends Node", "var shared_token"],
        "src/live.gd": ["extends Node", "var shared_token"],
        "src/other.gd": ["extends Node", "func f(row):", "\tprint(row.shared_token)"],
      });
      git("rm", "-q", `${SKETCH}/src/dead.gd`);
      commit("remove shared name", { "src/live.gd": ["extends Node"] });
      assert.deepEqual(
        goneNames(dir, { base: "HEAD~1" }).map(({ name }) => name),
        ["shared_token"],
      );
    });
  });

  it("runs zero git grep calls when deleted files have no unbroken dangling callers", () => {
    const traceGit = (dir, base) => {
      const realGit =
        (process.env.PATH ?? "")
          .split(path.delimiter)
          .map((entry) => path.join(entry, "git"))
          .find((candidate) => existsSync(candidate)) ?? "/usr/bin/git";
      const spyDir = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-gitspy-"));
      try {
        const logFile = path.join(spyDir, "git.log");
        const shim = path.join(spyDir, "git");
        const quote = (value) => `'${value.replace(/'/g, "'\\''")}'`;
        writeFileSync(
          shim,
          `#!/bin/sh\nprintf '%s\\n' "$1" >> ${quote(logFile)}\nexec ${quote(realGit)} "$@"\n`,
        );
        chmodSync(shim, 0o755);
        const script = path.resolve(import.meta.dirname, "gone-names.mjs");
        const ran = spawnSync(process.execPath, [script, "--base", base], {
          cwd: dir,
          encoding: "utf8",
          env: { ...process.env, PATH: `${spyDir}${path.delimiter}${process.env.PATH ?? ""}` },
        });
        const calls = existsSync(logFile)
          ? readFileSync(logFile, "utf8").trim().split("\n").filter(Boolean)
          : [];
        return {
          status: ran.status,
          stdout: ran.stdout,
          grepCount: calls.filter((cmd) => cmd === "grep").length,
        };
      } finally {
        rmSync(spyDir, { recursive: true, force: true });
      }
    };

    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/build.gd": BUILD,
        "src/user.gd": ["extends Node", 'var b = load("res://src/build.gd")'],
        "src/other.gd": ["extends Node"],
      });
      git("rm", "-q", `${SKETCH}/src/build.gd`);
      git("commit", "-q", "-m", "drop unused build");
      const ran = traceGit(dir, "HEAD~1");
      assert.equal(ran.status, 0);
      assert.equal(ran.grepCount, 0);
    });

    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/dead.gd": ["extends Node", "var unused_dead"],
        "src/live.gd": ["extends Node", "var taken"],
        "src/other.gd": ["extends Node", "func f(row):", "\tprint(row.taken)"],
      });
      git("rm", "-q", `${SKETCH}/src/dead.gd`);
      commit("remove live name and dead script", { "src/live.gd": ["extends Node"] });
      const ran = traceGit(dir, "HEAD~1");
      assert.equal(ran.status, 1);
      assert.match(ran.stdout, /taken, removed by/);
      assert.equal(ran.grepCount, 0);
    });

    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/build.gd": BUILD,
        "src/other.gd": ["extends Node", "func f(row):", "\tprint(row.economy)"],
      });
      git("branch", "stale");
      git("rm", "-q", `${SKETCH}/src/build.gd`);
      git("commit", "-q", "-m", "drop dead build on trunk");
      git("checkout", "-q", "stale");
      commit("unrelated branch work", { "src/branch.gd": ["extends Node"] });
      git("checkout", "-q", "join");
      git("merge", "-q", "--no-edit", "stale");
      const ran = traceGit(dir, "HEAD~1");
      assert.equal(ran.status, 0);
      assert.equal(ran.grepCount, 0);
    });

    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/build.gd": BUILD,
        "src/other.gd": ["extends Node", "func f(row):", "\tprint(row.economy)"],
      });
      git("rm", "-q", `${SKETCH}/src/build.gd`);
      git("commit", "-q", "-m", "drop dead build with caller");
      const ran = traceGit(dir, "HEAD~1");
      assert.equal(ran.status, 0);
      assert.ok(ran.grepCount > 0);
    });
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

describe("pull request synthetic merge mode (--pr)", () => {
  const script = path.resolve(import.meta.dirname, "gone-names.mjs");

  it("catches a direct PR removal on refs/pull/N/merge even when trunk moved ahead", () => {
    for (const trunkMoved of [false, true]) {
      repo(({ dir, git, commit }) => {
        commit("base", {
          "src/build.gd": BUILD,
          "src/user.gd": ["extends Node", "func f(game):", "\tgame.sell()"],
        });
        git("branch", "pr-head");
        if (trunkMoved) {
          commit("trunk moved", { "src/other.gd": ["extends Node", "var x := 1"] });
        }
        const baseSha = git("rev-parse", "HEAD").trim();
        git("checkout", "-q", "pr-head");
        commit("pr removes sell", { "src/build.gd": ["extends Node"] });
        git("checkout", "-q", "join");
        git("merge", "-q", "--no-ff", "--no-edit", "pr-head");

        assert.deepEqual(goneNames(dir, { base: baseSha }), []);
        const hits = goneNames(dir, { base: baseSha, pr: true });
        assert.equal(hits.length, 1);
        assert.equal(hits[0].file, `${SKETCH}/src/user.gd`);
        assert.equal(hits[0].line, 3);
        assert.equal(hits[0].name, "sell");

        const cli = spawnSync(process.execPath, [script, "--base", baseSha, "--pr"], {
          cwd: dir,
          encoding: "utf8",
        });
        assert.equal(cli.status, 1, cli.stdout + cli.stderr);
        assert.match(cli.stdout, /user\.gd:3 {2}sell, removed by/);
      });
    }
  });

  it("catches cross-branch merge breaks where trunk removed a name and PR added a caller", () => {
    repo(({ dir, git, commit }) => {
      commit("base", { "src/build.gd": BUILD });
      git("branch", "pr-head");
      commit("trunk removes sell", { "src/build.gd": ["extends Node"] });
      const baseSha = git("rev-parse", "HEAD").trim();
      git("checkout", "-q", "pr-head");
      commit("pr adds caller", {
        "src/new_user.gd": ["extends Node", "func f(game):", "\tgame.sell()"],
      });
      git("checkout", "-q", "join");
      git("merge", "-q", "--no-ff", "--no-edit", "pr-head");

      const cli = spawnSync(process.execPath, [script, "--base", baseSha, "--pr"], {
        cwd: dir,
        encoding: "utf8",
      });
      assert.equal(cli.status, 1, cli.stdout + cli.stderr);
      assert.match(cli.stdout, /new_user\.gd:3 {2}sell, removed by/);
    });
  });

  it("excuses pre-existing broken lines on trunk and passes when PR updates all callers", () => {
    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/build.gd": ["extends Node"],
        "src/old.gd": ["extends Node", "func f(game):", "\tgame.sell()"],
      });
      const baseSha = git("rev-parse", "HEAD").trim();
      git("checkout", "-qb", "pr-head");
      commit("unrelated", { "src/unrelated.gd": ["extends Node"] });
      git("checkout", "-q", "join");
      git("merge", "-q", "--no-ff", "--no-edit", "pr-head");

      assert.deepEqual(goneNames(dir, { base: baseSha, pr: true }), []);
    });

    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/build.gd": BUILD,
        "src/user.gd": ["extends Node", "func f(game):", "\tgame.sell()"],
      });
      const baseSha = git("rev-parse", "HEAD").trim();
      git("checkout", "-qb", "pr-head");
      commit("clean removal", {
        "src/build.gd": ["extends Node"],
        "src/user.gd": ["extends Node", "func f(_game):", "\tpass"],
      });
      git("checkout", "-q", "join");
      git("merge", "-q", "--no-ff", "--no-edit", "pr-head");

      const cli = spawnSync(process.execPath, [script, "--base", baseSha, "--pr"], {
        cwd: dir,
        encoding: "utf8",
      });
      assert.equal(cli.status, 0, cli.stdout + cli.stderr);
    });
  });

  it("checks deleted files lazily under --pr, catching loaded scripts and excusing never-loaded ones", () => {
    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/live.gd": BUILD,
        "src/dead.gd": ["extends Node", "func ghost():", "\tpass"],
        "src/loader.gd": ["extends Node", 'const LIVE := preload("res://src/live.gd")'],
        "src/user.gd": ["extends Node", "func f(game):", "\tgame.sell()", "\tgame.ghost()"],
      });
      const baseSha = git("rev-parse", "HEAD").trim();
      git("checkout", "-qb", "pr-head");
      git("rm", "-q", `${SKETCH}/src/live.gd`, `${SKETCH}/src/dead.gd`);
      git("commit", "-q", "-m", "pr deletes loaded and dead scripts");
      git("checkout", "-q", "join");
      git("merge", "-q", "--no-ff", "--no-edit", "pr-head");

      assert.deepEqual(goneNames(dir, { base: baseSha }), []);
      const hits = goneNames(dir, { base: baseSha, pr: true });
      assert.equal(hits.length, 1);
      assert.equal(hits[0].file, `${SKETCH}/src/user.gd`);
      assert.equal(hits[0].line, 3);
      assert.equal(hits[0].name, "sell");
    });
  });

  it("does not let test stubs in tests/*.gd mask removed src/ var or signal for src/ callers", () => {
    repo(({ dir, git, commit }) => {
      commit("base", {
        "src/build.gd": BUILD,
        "src/user.gd": [
          "extends Node",
          "func f(game):",
          "\tprint(game.economy)",
          '\tgame.connect("sold", f)',
        ],
        "tests/stub_test.gd": [
          "extends Node",
          "class Fake:",
          "\tvar economy := 0",
          "\tsignal sold",
          "func run(fake):",
          "\tprint(fake.economy)",
        ],
      });
      const baseSha = git("rev-parse", "HEAD").trim();
      git("checkout", "-qb", "pr-head");
      commit("pr removes economy and sold", { "src/build.gd": ["extends Node"] });
      git("checkout", "-q", "join");
      git("merge", "-q", "--no-ff", "--no-edit", "pr-head");

      const hits = goneNames(dir, { base: baseSha, pr: true });
      assert.deepEqual(
        hits.map(({ file, name }) => `${file.slice(SKETCH.length + 1)}:${name}`),
        ["src/user.gd:economy", "src/user.gd:sold"],
      );
    });
  });

  it("catches deleted loaded scripts whose basenames contain non-word or regex metacharacters", () => {
    for (const basename of ["foo(1).gd", "foo+bar.gd", "special name+x[1].gd"]) {
      repo(({ dir, git, commit }) => {
        commit("base", {
          [`src/${basename}`]: ["extends Node", "func special_call() -> void:", "\tpass"],
          "src/unloaded(1).gd": ["extends Node", "func quiet_call() -> void:", "\tpass"],
          "src/caller.gd": [
            "extends Node",
            `const S := preload("res://src/${basename}")`,
            "func run(x):",
            "\tx.special_call()",
            "\tx.quiet_call()",
          ],
        });
        const baseSha = git("rev-parse", "HEAD").trim();
        git("checkout", "-qb", "pr-head");
        git("rm", "-q", `${SKETCH}/src/${basename}`, `${SKETCH}/src/unloaded(1).gd`);
        git("commit", "-q", "-m", `delete ${basename}`);
        git("checkout", "-q", "join");
        git("merge", "-q", "--no-ff", "--no-edit", "pr-head");

        const hits = goneNames(dir, { base: baseSha, pr: true });
        assert.deepEqual(
          hits.map(({ name }) => name),
          ["special_call"],
          basename,
        );
      });
    }
  });
});
