import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";

function trySkillsBlockWithStandIns(dir, { git = "", claude = "" }) {
  const whole = readFileSync(path.join(REPO_ROOT, "tools/cloud/setup.sh"), "utf8");
  const start = whole.indexOf("# Five plugins with");
  assert.ok(start > 0, "the skills block is in setup.sh");
  writeFileSync(
    path.join(dir, "block.sh"),
    `set -euo pipefail\ntoolchain="${dir}"\n${whole.slice(start)}`,
  );
  const pin = whole.match(/^pin=(\w+)$/m)[1];
  const fake = (name, body) =>
    writeFileSync(path.join(dir, name), `#!/bin/bash\n${body}\n`, { mode: 0o755 });
  fake(
    "git",
    `${git}\ncase "$*" in *rev-parse*) echo ${pin} ;; init*) mkdir -p "\${@: -1}" ;; esac`,
  );
  fake("claude", `cd "${dir}"\necho "$*" >> log\n${claude}`);
  return () => {
    writeFileSync(path.join(dir, "log"), "");
    const run = spawnSync("bash", [path.join(dir, "block.sh")], {
      encoding: "utf8",
      env: { ...process.env, PATH: `${dir}:${process.env.PATH}` },
    });
    const installs = readFileSync(path.join(dir, "log"), "utf8").match(/plugin install/g) ?? [];
    return { status: run.status, installs: installs.length, stderr: run.stderr };
  };
}

function inTempDir(body) {
  const dir = mkdtempSync(path.join(tmpdir(), "cloud-setup-"));
  try {
    body(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("a half-finished install of the skills warns, and the next start finishes it", () =>
  inTempDir((dir) => {
    const start = trySkillsBlockWithStandIns(dir, {
      claude: 'if [[ "$3" == godot@* && ! -e failed ]]; then touch failed; exit 1; fi',
    });
    const first = start();
    assert.equal(first.status, 0);
    assert.match(first.stderr, /skills not installed/);
    assert.equal(start().installs, 5);
    assert.equal(start().installs, 0);
  }));

test("an unreachable download host does not stop the setup", () =>
  inTempDir((dir) => {
    const run = trySkillsBlockWithStandIns(dir, {
      git: 'case "$*" in *fetch*) exit 128 ;; esac',
    })();
    assert.equal(run.status, 0);
    assert.equal(run.installs, 0);
    assert.match(run.stderr, /skills not installed/);
  }));
