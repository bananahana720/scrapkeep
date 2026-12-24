import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { once } from "node:events";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { describe, it } from "node:test";

import { claimState, settleState } from "./lib/run-state.mjs";
import { toolArgs } from "./look-walk.mjs";
import { checkStates } from "./preflight.mjs";
import { statesClear, surveyStates } from "./states-clear.mjs";

const repo = path.resolve(import.meta.dirname, "..");
const free = () => false;

function scratch(run) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-states-"));
  const out = (result) => {
    rmSync(dir, { recursive: true, force: true });
    return result;
  };
  try {
    const result = run(dir);
    return result?.then ? result.finally(out) : out(result);
  } catch (error) {
    out();
    throw error;
  }
}

function game(dir, bytes = 10) {
  const support = process.platform === "darwin" ? "Library/Application Support" : "";
  const file = path.join(dir, "data", support, "godot/app_userdata/core-loop/save.bin");
  mkdirSync(path.dirname(file), { recursive: true });
  writeFileSync(file, Buffer.alloc(bytes, 1));
  return dir;
}

function age(dir, hours) {
  const then = new Date(Date.now() - hours * 3600_000);
  const ran = spawnSync("find", [dir]);
  for (const entry of String(ran.stdout).split("\n").filter(Boolean)) utimesSync(entry, then, then);
}

function ranOnce(root, name, settle, claim) {
  const state = path.join(root, name, "state");
  claimState(state, claim);
  game(state);
  settleState(state, settle);
  return existsSync(state);
}

describe("a run's own state folder", () => {
  it("goes when the run ended well and stays after any trouble", () => {
    scratch((root) => {
      const log = path.join(root, "play.log");
      writeFileSync(log, "SCRIPT ERROR: Invalid call\n");
      assert.equal(ranOnce(root, "good", { ok: true }), false);
      assert.equal(ranOnce(root, "failed", { ok: false }), true);
      assert.equal(ranOnce(root, "script", { logs: [log] }), true);
      assert.equal(ranOnce(root, "shader", { text: "SHADER ERROR: no" }), true);
      assert.equal(ranOnce(root, "no-log", { logs: [path.join(root, "gone.log")] }), true);
      assert.equal(ranOnce(root, "asked", { keep: true }), true);
      assert.equal(ranOnce(root, "kept-at-start", { ok: true }, { keep: true }), true);
    });
  });

  it("never loses a folder it did not create", () => {
    scratch((root) => {
      game(path.join(root, "older/state"));
      assert.equal(ranOnce(root, "older", { ok: true }), true);
      assert.equal(ranOnce(root, "given", { ok: true }, { borrowed: true }), true);
      const again = path.join(root, "twice/state");
      claimState(again);
      claimState(again);
      assert.equal(settleState(again, { ok: true }), false);
    });
  });

  it("removes the shader link and leaves the shared store", () => {
    scratch((root) => {
      const store = path.join(root, "store");
      mkdirSync(store);
      writeFileSync(path.join(store, "shader.bin"), "x");
      const state = path.join(root, "run/state");
      claimState(state);
      symlinkSync(store, path.join(game(state), "shader_cache"));
      assert.equal(settleState(state), true);
      assert.ok(existsSync(path.join(store, "shader.bin")));
    });
  });
});

function yard(root, body) {
  const engine = path.join(root, "engine.sh");
  writeFileSync(
    engine,
    `#!/bin/sh\nmkdir -p "$XDG_DATA_HOME/godot/app_userdata/core-loop"\n${body}\n`,
  );
  chmodSync(engine, 0o755);
  const seed = `${process.pid}${Math.floor(Math.random() * 1e6)}`;
  const out = path.join(repo, "artifacts/local/yard", `zz_states-ram-${seed}`);
  try {
    spawnSync(process.execPath, ["scripts/yard.mjs", "zz_states", "--seed", seed], {
      cwd: repo,
      env: { ...process.env, GODOT_BIN: engine },
    });
    assert.ok(existsSync(path.join(out, "play.log")), "the run wrote its log");
    return existsSync(path.join(out, "state"));
  } finally {
    rmSync(out, { recursive: true, force: true });
  }
}

describe("a real runner with a stand-in engine", () => {
  it("removes its folder after a clean run only", () => {
    scratch((root) => {
      assert.equal(yard(root, 'echo "yard done"'), false);
      assert.equal(yard(root, "exit 3"), true);
      assert.equal(yard(root, 'echo "SCRIPT ERROR: planted"'), true);
    });
  });
});

function devRun(root, say, words = []) {
  const engine = path.join(root, "engine.sh");
  writeFileSync(
    engine,
    `#!/bin/sh
for a in "$@"; do case "$a" in --dev-out=*) out=\${a#--dev-out=};; esac; done
mkdir -p "$XDG_DATA_HOME/godot/app_userdata/core-loop"
echo "${say}"
printf '{"ok":true,"steps":[],"failures":[],"completed":true}' > "$out/receipt.json"
`,
  );
  chmodSync(engine, 0o755);
  const work = path.join(repo, `artifacts/local/zz_states-dev-${process.pid}`);
  let home;
  try {
    const ran = spawnSync(
      process.execPath,
      ["scripts/dev-console.mjs", "run", "tick 1", "--json", "--out", work, ...words],
      { cwd: repo, env: { ...process.env, GODOT_BIN: engine }, encoding: "utf8" },
    );
    const said = JSON.parse(ran.stdout.slice(ran.stdout.indexOf("{")));
    home = said.home;
    return { code: ran.status, kept: existsSync(home) };
  } finally {
    rmSync(work, { recursive: true, force: true });
    if (home) rmSync(path.dirname(home), { recursive: true, force: true });
  }
}

const PLAYER = `
const { readdirSync, readFileSync, writeFileSync, watch } = require("node:fs");
const path = require("node:path");
const out = process.argv[1];
watch(path.join(out, "in"), () => {
  for (const file of readdirSync(path.join(out, "in")).filter((f) => f.endsWith(".req.json"))) {
    const { id } = JSON.parse(readFileSync(path.join(out, "in", file)));
    writeFileSync(path.join(out, "out", id + ".res.json"), JSON.stringify({ id, ok: true }));
    setTimeout(() => process.exit(0), 100);
  }
});
writeFileSync(path.join(out, "ready.json"), JSON.stringify({ ready: true, pid: process.pid }));
console.log("up");
`;

async function stopped({ crashed = false, fromSave = false, words = [] }) {
  const session = `zz_states-${process.pid}-${Math.floor(Math.random() * 1e6)}`;
  const out = path.join(repo, "artifacts/local/first-player", session);
  const state = path.join(out, "state");
  let child;
  try {
    mkdirSync(path.join(out, "in"), { recursive: true });
    mkdirSync(path.join(out, "out"));
    if (fromSave) game(state);
    claimState(state, { keep: false });
    game(state);
    writeFileSync(path.join(out, "play.log"), "ok\n");
    writeFileSync(path.join(out, "cursor.json"), '{"total":0}');
    if (crashed) writeFileSync(path.join(out, "ready.json"), '{"pid":999999999}');
    else {
      child = spawn(process.execPath, ["-e", PLAYER, out]);
      await once(child.stdout, "data");
    }
    const ran = spawn(
      process.execPath,
      ["scripts/agent-play.mjs", "stop", "--session", session, ...words],
      { cwd: repo, stdio: "ignore" },
    );
    const [code] = await once(ran, "exit");
    assert.equal(code, 0);
    assert.ok(existsSync(path.join(out, "save/save.bin")), "the save was copied out first");
    return existsSync(state);
  } finally {
    child?.kill();
    rmSync(out, { recursive: true, force: true });
  }
}

describe("agent play stop", () => {
  it("removes the folder of a game that was still running", async () => {
    assert.equal(await stopped({}), false);
  });

  it("keeps it after a game that had already died, a start from a save or --keep-state", async () => {
    assert.equal(await stopped({ crashed: true }), true);
    assert.equal(await stopped({ fromSave: true }), true);
    assert.equal(await stopped({ words: ["--keep-state"] }), true);
  });
});

describe("the keep switch", () => {
  it("is not handed on to the game by a look walk", () => {
    const { game: words } = toolArgs(["walk", "--camp", "--keep-state"]);
    assert.ok(!words.some((word) => word.includes("keep-state")), words.join(" "));
  });
});

describe("dev console run with a stand-in engine", () => {
  it("removes its own home after a clean run only", () => {
    scratch((root) => {
      assert.deepEqual(devRun(root, "fine"), { code: 0, kept: false });
      assert.equal(devRun(root, "SCRIPT ERROR: planted").kept, true);
      assert.equal(devRun(root, "fine", ["--keep-state"]).kept, true);
    });
  });
});

function checkout(dir) {
  const local = path.join(dir, "artifacts/local");
  const at = (name) => path.join(local, name);
  for (const name of ["old/state", "young/state", "serve/home", "power/state/pylon-d1"])
    game(at(name));
  game(at("kept/state"));
  writeFileSync(at("kept/state/.keep-state"), "");
  game(at("nested/state"));
  writeFileSync(at("nested/.git"), "gitdir: elsewhere\n");
  game(at("gpu/view"));
  writeFileSync(at("gpu/view/target.json"), "{}");
  mkdirSync(at("gpu/view/home"));
  mkdirSync(at("source/state"), { recursive: true });
  writeFileSync(at("source/state/machine.gd"), "extends Node\n");
  age(local, 3);
  const now = new Date();
  utimesSync(at("young/state/data"), now, now);
  return at;
}

describe("states:clear", () => {
  it("lists old state folders and removes them only when told to", () => {
    scratch((dir) => {
      const at = checkout(dir);
      const listed = statesClear(dir, { held: free });
      assert.match(listed, /old and unused: 4 /);
      assert.match(listed, /artifacts\/local\/gpu\/view\n/);
      assert.match(listed, /1 \(.*\) under two hours old.* 1 \(.*\) kept on purpose/);
      assert.match(listed, /artifacts\/local\/old\/state/);
      assert.ok(existsSync(at("old/state")));

      statesClear(dir, { yes: true, held: free });
      for (const gone of ["old/state", "serve/home", "power/state/pylon-d1", "gpu/view/data"])
        assert.equal(existsSync(at(gone)), false, gone);
      assert.equal(existsSync(at("gpu/view/home")), false);
      for (const stays of ["young/state", "kept/state", "nested/state", "source/state"])
        assert.ok(existsSync(at(stays)), stays);
      assert.ok(existsSync(at("gpu/view/target.json")), "the results of the view stay");
    });
  });

  it("leaves a folder that a running process uses", async () => {
    await scratch(async (dir) => {
      const at = checkout(dir);
      symlinkSync(path.join(dir, "artifacts/local"), path.join(dir, "link"));
      const linked = (name) => path.join(dir, "link", name);
      const holders = [
        { env: { XDG_DATA_HOME: linked("old/state/data") } },
        { cwd: at("serve/home") },
        { args: [`--out=${linked("power")}`] },
      ].map(({ env, cwd, args = [] }) =>
        spawn(
          process.execPath,
          ["-e", "console.log(1); setInterval(() => {}, 1e3)", "--", ...args],
          {
            cwd,
            env: { ...process.env, ...env },
          },
        ),
      );
      try {
        await Promise.all(holders.map((child) => once(child.stdout, "data")));
        const found = surveyStates(dir);
        const used = found.used.map((row) => path.basename(path.dirname(row.at))).sort();
        assert.deepEqual(used, ["old", "serve", "state"]);
        statesClear(dir, { yes: true });
        assert.ok(existsSync(at("old/state")));
        assert.ok(existsSync(at("power/state/pylon-d1")));
      } finally {
        for (const child of holders) child.kill();
      }
    });
  });

  it("refuses to start outside its own checkout", () => {
    scratch((dir) => {
      const script = path.join(repo, "scripts/states-clear.mjs");
      const ran = spawnSync(process.execPath, [script, "--yes"], { cwd: dir, encoding: "utf8" });
      assert.equal(ran.status, 1);
      assert.match(ran.stderr, /clears that checkout only/);
    });
  });

  it("warns in preflight above the limit and stays silent below it", () => {
    scratch((dir) => {
      game(path.join(dir, "artifacts/local/big/state"), 2_000_000);
      const [warning] = checkStates(dir, { limit: 1_000_000 });
      assert.equal(warning.level, "note");
      assert.match(warning.repair, /states:clear/);
      assert.deepEqual(checkStates(dir), []);
    });
  });

  it("is the command package.json names", () => {
    const { scripts } = JSON.parse(readFileSync(path.join(repo, "package.json"), "utf8"));
    assert.equal(scripts["states:clear"], "node scripts/states-clear.mjs");
  });
});
