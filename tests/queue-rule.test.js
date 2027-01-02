import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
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

const SELF_QUEUED = [
  "import-stamp.mjs import",
  "sketch-fast.mjs --test unit_suite_test",
  "sketch-smoke.mjs",
  "dev-console.mjs run quit",
  "dev-console.mjs recipe combat-visual-check",
  "play.mjs test",
  "agent-play.mjs start --session gate-proof",
  "agent-play.mjs reach --stage 1 --save gate-proof",
  "live-film.mjs artifacts/local/gate-proof 1 --smooth",
  "look-walk.mjs artifacts/local/gate-proof --stage=1",
  "pacing-check.mjs --run",
  "frametime-check.mjs",
  "gauntlet/eyes.mjs capture gate-proof",
];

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
    `${test1} 2>&1 | tail -3 &`,
    `( cd sketches/core-loop; ${test1} ) &`,
    `for t in a b; do ${save} godot --headless -s res://tests/a_test.gd; done`,
    `for t in a b; do echo $t; ${test1}; done`,
    `while read t; do ${test1}; done < list`,
    `for i in 1 2 3; do bash -c '${test1}'; done`,
    `ls tests | xargs -I{} env ${save} godot --headless -s res://tests/{}`,
    `find tests -name '*_test.gd' -exec godot --headless -s {} \\;`,
    `bash -c '${save} godot --headless -s res://tools/x.gd'`,
    `~/.local/bin/cpuq --cores 2 --name x -- npm run sketch:lint && ${save} godot --headless -s tools/x.gd`,
    `CPUQ_HELD=1 ${save} godot --headless -s tools/x.gd`,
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
    "godot --headless -s res://tests/a_test.gd",
    "nice -n 10 godot --headless -s res://tests/a_test.gd",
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
    `for f in a b; do echo $f; done; ${save} godot --headless -s tests/a_test.gd`,
    `sleep 1 & ${test1}`,
    `ls | xargs echo; ${test1}`,
    `(sleep 1) & ${test1}`,
    `export XDG_DATA_HOME="$PWD/artifacts/local/h"; godot --headless -s res://tests/a_test.gd`,
    `~/.local/bin/cpuq --cores 2 --name a -- env ${save} godot --headless -s tools/x.gd`,
    `${save} ~/.local/bin/cpuq --cores 2 --name a -- godot --headless -s tools/x.gd`,
    "~/.local/bin/cpuq --cores 2 --name a -- bash -c 'for t in a b; do godot -s $t; done'",
    `${root}/artifacts/local/bin/macrun --slots 2 --tests a_test b_test`,
    "godot --version",
    "command -v godot && which godot",
    "npm run sketch:lint && npm test",
    "grep -rn 'godot --headless' scripts && which godot && pgrep godot",
    'git commit -m "chore: godot --headless runs through cpuq; godot too"',
    "cat > artifacts/local/how.md <<'EOF'\nXDG_DATA_HOME=a godot -s tools/x.gd; XDG_DATA_HOME=a godot -s tools/y.gd\nEOF",
    "echo done # then godot --headless",
  ];
  for (const command of allowed) assert.equal(run(command).decision, "allow", command);
});

test("a quoted assignment in front no longer hides a godot call from the old question", () => {
  assert.equal(run('XDG_CONFIG_HOME="$PWD/c" godot --path .', null).decision, "ask");
  assert.equal(
    run('XDG_DATA_HOME="$PWD/artifacts/local/h" godot --path .', null).decision,
    "allow",
  );
});

test("a run script the gate lets through takes its own place in the queue", () => {
  const home = mkdtempSync(path.join(os.tmpdir(), "gate-queue-"));
  try {
    mkdirSync(path.join(home, ".local/bin"), { recursive: true });
    const cpuq = path.join(home, ".local/bin/cpuq");
    // quirk: starts what it is given the way the queue does, with an exit 7 in place of the script behind the start mark.
    writeFileSync(
      cpuq,
      `#!/bin/sh
# --kind)
echo "$@" > "$HOME/ticket"
while [ "$1" != -- ]; do shift; done
exec "$2" "$3" "$4" "$5" sh -c 'exit 7'
`,
    );
    chmodSync(cpuq, 0o755);
    const env = { ...process.env, HOME: home, GODOT_BIN: "/bin/false" };
    for (const key of ["CPUQ_HELD", "CI", "GITHUB_ACTIONS", "NODE_TEST_CONTEXT"]) delete env[key];
    const ticket = path.join(home, "ticket");
    for (const script of SELF_QUEUED) {
      assert.equal(run(`node scripts/${script}`).decision, "allow", script);
      rmSync(ticket, { force: true });
      const [file, ...args] = script.split(" ");
      const result = spawnSync(process.execPath, [path.join(root, "scripts", file), ...args], {
        cwd: root,
        env,
        encoding: "utf8",
        timeout: 20_000,
      });
      assert.equal(result.status, 7, `${script}\n${result.stderr}`);
      const asked = readFileSync(ticket, "utf8").trim();
      assert.match(asked, /--cores \d/, script);
      assert.ok(asked.endsWith(path.join(root, "scripts", script)), `${script}\n${asked}`);
    }
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
});

test("without a queue nothing changes, and inside a queued job starts are free", () => {
  const start = `${save} godot --headless -s tools/x.gd`;
  assert.equal(run(start, null).decision, "allow");
  assert.equal(run("godot --path .", null).decision, "ask");
  assert.equal(run(start, { held: true }).decision, "allow");
  assert.equal(run("godot --path .", { held: true }).decision, "deny");
});

test("where there is a queue, a call that would write the live saves asks nobody", () => {
  for (const command of [
    "godot --path .",
    'XDG_CONFIG_HOME="$PWD/c" godot --path .',
    "godot --headless -s res://tests/a_test.gd",
    "timeout 60 godot --headless -s res://tests/a_test.gd",
  ]) {
    for (const queue of [{}, { held: true }]) {
      const result = run(command, queue);
      assert.equal(result.decision, "deny", command);
      assert.match(result.reason, /^Refused: .*XDG_DATA_HOME=/, command);
    }
  }
  assert.equal(run("godot --path .", null).decision, "ask");
  assert.equal(run("git rebase main").decision, "ask");
  assert.equal(run("git commit --amend --no-edit").decision, "ask");
  assert.equal(run("git reset --hard HEAD~1").decision, "ask");
  assert.equal(run("npm install left-pad").decision, "ask");
});

test("everything the gate stopped before is still stopped", () => {
  for (const command of ["git push --force origin x", "npm publish"]) {
    assert.equal(run(`${command} && godot --path .`).decision, "deny");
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
          tool_input: { command: "godot --headless --editor --import" },
          cwd: root,
        }),
        env: { ...process.env, HOME: home, CPUQ_HELD: "" },
        encoding: "utf8",
      }).stdout;
    const decision = () => JSON.parse(hook()).hookSpecificOutput.permissionDecision;
    assert.equal(decision(), "ask");
    mkdirSync(path.join(home, ".local/bin"), { recursive: true });
    writeFileSync(path.join(home, ".local/bin/cpuq"), "#!/bin/sh\n");
    chmodSync(path.join(home, ".local/bin/cpuq"), 0o755);
    assert.equal(decision(), "deny");
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
});
