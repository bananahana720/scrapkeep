import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { evaluateHook } from "../.agents/hooks/safety-gate.mjs";

const root = path.resolve(import.meta.dirname, "..");
const gate = path.join(root, ".agents/hooks/safety-gate.mjs");
const run = (command, queue = {}) =>
  evaluateHook({ tool_name: "Bash", tool_input: { command }, cwd: root }, { queue });
const save = 'XDG_DATA_HOME="$PWD/artifacts/local/h/data"';
const test1 = `${save} godot --headless --path sketches/core-loop -s res://tests/a_test.gd`;

test("a Godot start past the queue is refused with the command to run instead", () => {
  const refused = [
    `${save} godot --headless --path sketches/core-loop -s tools/powerhouse_table.gd -- high`,
    "godot --headless --path sketches/core-loop --editor --import",
    `${save} "$GODOT_BIN" --path sketches/core-loop`,
    `${save} nice -n 10 /usr/bin/godot --headless -s res://tools/look_walk.gd`,
    `${save} timeout 90 gamescope --backend headless -- godot --path .`,
    `cd sketches/core-loop && ${save} godot --headless -s res://tests/a_test.gd -s res://tests/b_test.gd`,
    `${test1}; ${test1}`,
    `${test1} & ${test1}`,
    `${test1} > a.log &`,
    `for t in a b; do ${save} godot --headless -s res://tests/a_test.gd; done`,
    `while read t; do ${test1}; done < list`,
    `ls tests | xargs -I{} env ${save} godot --headless -s res://tests/{}`,
    `find tests -name '*_test.gd' -exec godot --headless -s {} \\;`,
    `bash -c '${save} godot --headless -s res://tools/x.gd'`,
    "node scripts/import-stamp.mjs import",
    "nice -n 10 node scripts/import-stamp.mjs import --double > log 2>&1",
    "npm run sketch:fast -- --test a_test",
    "npm run -s sketch:smoke",
    "node scripts/sketch-fast.mjs --test a_test",
    "npm run dev:console -- recipe combat-visual-check",
    "node scripts/dev-console.mjs run quit",
    "node scripts/agent-play.mjs start --session s",
    "node scripts/live-film.mjs artifacts/local/film 30 --smooth",
    "node scripts/look-walk.mjs artifacts/local/walk --stage=1",
    "npm run park:bake",
    "npm run gauntlet:eyes -- capture lane1",
    `~/.local/bin/cpuq --cores 2 --name x -- npm run sketch:lint && ${save} godot --headless -s tools/x.gd`,
  ];
  for (const command of refused) {
    const result = run(command);
    assert.equal(result.decision, "deny", command);
    assert.match(result.reason, /^Refused: .*cpuq --cores \d/, command);
    assert.ok(!result.reason.includes("\n"), command);
  }
});

test("the refusal hands over a command that the gate then allows", () => {
  for (const command of [
    "node scripts/import-stamp.mjs import",
    "npm run sketch:fast -- --test a_test",
    "godot --headless --path sketches/core-loop --editor --import",
    `${save} godot --headless -s tools/x.gd -- a`,
  ]) {
    const offered = run(command).reason.split("Run it as: ")[1];
    assert.equal(run(offered).decision, "allow", offered);
  }
});

test("queued calls, one test by name and commands that start nothing are allowed", () => {
  const allowed = [
    test1,
    `cd sketches/core-loop && ${test1} 2>&1 | tail -20`,
    `export XDG_DATA_HOME="$PWD/artifacts/local/h"; godot --headless -s res://tests/a_test.gd`,
    `~/.local/bin/cpuq --cores 2 --name a -- env ${save} godot --headless -s tools/x.gd`,
    `${save} ~/.local/bin/cpuq --cores 2 --name a -- godot --headless -s tools/x.gd`,
    "nice -n 10 ~/.local/bin/cpuq --cores 3 --name a -- node scripts/import-stamp.mjs import",
    '"$A/bin/lookq" --name a -- node scripts/agent-play.mjs start --session s',
    `${root}/artifacts/local/bin/macrun --slots 2 --tests a_test b_test`,
    "~/.local/bin/cpuq --cores 2 --name a -- bash -c 'for t in a b; do godot -s $t; done'",
    "godot --version",
    "command -v godot && which godot",
    "nice -n 10 $Q --name look --max-wait 1500 -- node scripts/look-walk.mjs artifacts/local/w --stage=1",
    "node scripts/import-stamp.mjs check",
    "node scripts/park-bakes.mjs",
    "node scripts/sketch-fast.mjs --dry-run",
    "node --test scripts/sketch-fast.test.mjs",
    "node --check scripts/sketch-smoke.mjs",
    'node scripts/dev-console.mjs send "wait 1" && node scripts/dev-console.mjs stop',
    'node scripts/agent-play.mjs act --session s "W 1"',
    'node scripts/look-walk.mjs artifacts/local/walk --do="snap 1"',
    "npm run sketch:lint && npm test",
    "grep -rn 'godot --headless' scripts && which godot && pgrep godot",
    'git commit -m "chore: godot --headless runs through cpuq; godot too"',
    "echo done # then godot --headless",
  ];
  for (const command of allowed) assert.equal(run(command).decision, "allow", command);
  const heredoc = "cat > artifacts/local/how.md <<'EOF'\nnpm run sketch:smoke\nEOF";
  assert.equal(run(heredoc).decision, "allow");
});

test("without a queue nothing changes, and inside a queued job starts are free", () => {
  const start = `${save} godot --headless -s tools/x.gd`;
  assert.equal(run(start, null).decision, "allow");
  assert.equal(run("godot --path .", null).decision, "ask");
  assert.equal(run(start, { held: true }).decision, "allow");
  assert.equal(run("godot --path .", { held: true }).decision, "ask");
});

test("everything the gate stopped before is still stopped", () => {
  for (const command of ["git push --force origin x", "npm publish"]) {
    assert.equal(run(`${command} && node scripts/import-stamp.mjs import`).decision, "deny");
  }
  assert.equal(run("git push origin main").decision, "ask");
  assert.equal(run(`git push origin main && ${test1}`).decision, "ask");
});

test("the hook itself refuses only on a machine that has the queue", () => {
  const home = mkdtempSync(path.join(os.tmpdir(), "gate-home-"));
  try {
    const hook = () =>
      spawnSync(process.execPath, [gate], {
        input: JSON.stringify({
          tool_name: "Bash",
          tool_input: { command: "node scripts/import-stamp.mjs import" },
          cwd: root,
        }),
        env: { ...process.env, HOME: home, CPUQ_HELD: "" },
        encoding: "utf8",
      }).stdout;
    assert.equal(hook(), "");
    mkdirSync(path.join(home, ".local/bin"), { recursive: true });
    writeFileSync(path.join(home, ".local/bin/cpuq"), "#!/bin/sh\n");
    chmodSync(path.join(home, ".local/bin/cpuq"), 0o755);
    assert.equal(JSON.parse(hook()).hookSpecificOutput.permissionDecision, "deny");
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
});
