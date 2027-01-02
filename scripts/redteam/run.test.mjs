import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { checkImportStamp, godotIdentity, stampPath, writeImportStamp } from "../import-stamp.mjs";

const scriptsDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

function baseEnv(extra = {}) {
  const env = { ...process.env };
  for (const key of Object.keys(env)) {
    if (key.startsWith("GIT_")) delete env[key];
  }
  delete env.SMOKE_FORCE_IMPORT;
  return { ...env, ...extra };
}

function git(cwd, ...args) {
  const res = spawnSync(
    "git",
    ["-c", "user.name=t", "-c", "user.email=t@example.com", "-C", cwd, ...args],
    { encoding: "utf8", env: baseEnv() },
  );
  assert.equal(res.status, 0, res.stderr);
}

function buildFixture(scratch, { initGit = true } = {}) {
  const repo = path.join(scratch, initGit ? "repo" : "nongit");
  const sketch = path.join(repo, "sketches/core-loop");
  mkdirSync(path.join(sketch, "tests"), { recursive: true });
  writeFileSync(path.join(sketch, "project.godot"), "config_version=5\n");
  writeFileSync(path.join(repo, ".gitignore"), ".godot/\nartifacts/\n");
  cpSync(scriptsDir, path.join(repo, "scripts"), { recursive: true });
  // quirk: the exported program here is a two-line shell script, which holds no pack to look into.
  writeFileSync(path.join(repo, "scripts/export-pack-check.mjs"), "");
  if (initGit) {
    git(repo, "init", "-q", "-b", "trunk");
    git(repo, "add", "-A");
    git(repo, "commit", "-q", "-m", "fixture");
  }

  const logFile = path.join(scratch, `${initGit ? "git" : "nongit"}-imports.log`);
  const modeFile = path.join(scratch, `${initGit ? "git" : "nongit"}-mode.txt`);
  const fakeGodot = path.join(scratch, `${initGit ? "git" : "nongit"}-godot`);
  writeFileSync(modeFile, "ok");
  writeFileSync(
    fakeGodot,
    `#!/bin/sh
mode=$(cat "${modeFile}")
is_import=0
project=""
export_out=""
prev=""
for arg in "$@"; do
  if [ "$arg" = "--import" ]; then is_import=1; fi
  if [ "$prev" = "--path" ]; then project="$arg"; fi
  if [ "$prev" = "Linux x64" ]; then export_out="$arg"; fi
  prev="$arg"
done
if [ "$is_import" = "1" ]; then
  echo "IMPORT:$*" >> "${logFile}"
  mkdir -p "$project/.godot"
  if [ "$mode" = "script-error" ]; then
    printf 'uid' > "$project/.godot/uid_cache.bin"
    echo "SCRIPT ERROR: import error"
    exit 0
  fi
  if [ "$mode" = "no-uid" ]; then
    exit 0
  fi
  printf 'uid' > "$project/.godot/uid_cache.bin"
  exit 0
fi
if [ -n "$export_out" ]; then
  printf '#!/bin/sh\\nexit 0\\n' > "$export_out"
  chmod +x "$export_out"
  exit 0
fi
case "$*" in
  *release_gate_placeholder_test.gd*)
    echo "release_gate_placeholder_test: PASS (1 checks)"
    exit 0
    ;;
esac
exit 0
`,
  );
  chmodSync(fakeGodot, 0o755);

  const importCount = () =>
    existsSync(logFile)
      ? readFileSync(logFile, "utf8")
          .split("\n")
          .filter((l) => l.startsWith("IMPORT:")).length
      : 0;
  const resetLog = () => rmSync(logFile, { force: true });
  const clearCache = () => rmSync(path.join(sketch, ".godot"), { recursive: true, force: true });

  return { repo, sketch, fakeGodot, modeFile, importCount, resetLog, clearCache };
}

test("redteam/run.mjs and cloud/export-headless.mjs gate --editor --import with import stamps", async (t) => {
  const scratch = mkdtempSync(path.join(os.tmpdir(), "redteam-import-stamp-"));
  try {
    const f = buildFixture(scratch, { initGit: true });

    await t.test(
      "cold redteam -> export-headless imports once and skips the redundant second pass",
      () => {
        f.resetLog();
        f.clearCache();
        writeFileSync(f.modeFile, "ok");
        const res = spawnSync(
          process.execPath,
          [
            path.join(f.repo, "scripts/redteam/run.mjs"),
            "--wave=1",
            "--quick",
            "--runs=1",
            "--slots=1",
          ],
          { cwd: f.repo, encoding: "utf8", env: baseEnv({ GODOT_BIN: f.fakeGodot }) },
        );
        assert.equal(res.status, 0, res.stdout + "\n" + res.stderr);
        assert.equal(f.importCount(), 1);
        assert.equal(
          checkImportStamp(f.repo, "sketches/core-loop", { godot: godotIdentity(f.fakeGodot) }).ok,
          true,
        );
      },
    );

    await t.test(
      "stamped redteam -> export-headless skips --editor --import in both scripts",
      () => {
        f.resetLog();
        writeFileSync(f.modeFile, "ok");
        const res = spawnSync(
          process.execPath,
          [
            path.join(f.repo, "scripts/redteam/run.mjs"),
            "--wave=1",
            "--quick",
            "--runs=1",
            "--slots=1",
          ],
          { cwd: f.repo, encoding: "utf8", env: baseEnv({ GODOT_BIN: f.fakeGodot }) },
        );
        assert.equal(res.status, 0, res.stdout + "\n" + res.stderr);
        assert.equal(f.importCount(), 0);
        assert.match(res.stdout, /editor import: cached \(import stamp matches HEAD\)/);
      },
    );

    await t.test(
      "SMOKE_FORCE_IMPORT=1 bypasses valid stamp in both redteam and export-headless",
      () => {
        f.resetLog();
        writeFileSync(f.modeFile, "ok");
        const res = spawnSync(
          process.execPath,
          [
            path.join(f.repo, "scripts/redteam/run.mjs"),
            "--wave=1",
            "--quick",
            "--runs=1",
            "--slots=1",
          ],
          {
            cwd: f.repo,
            encoding: "utf8",
            env: baseEnv({ GODOT_BIN: f.fakeGodot, SMOKE_FORCE_IMPORT: "1" }),
          },
        );
        assert.equal(res.status, 0, res.stdout + "\n" + res.stderr);
        assert.equal(f.importCount(), 2);
      },
    );

    await t.test(
      "SCRIPT ERROR during redteam import prevents writing import stamp even on exit 0",
      () => {
        f.resetLog();
        f.clearCache();
        writeFileSync(f.modeFile, "script-error");
        const res = spawnSync(
          process.execPath,
          [
            path.join(f.repo, "scripts/redteam/run.mjs"),
            "--wave=1",
            "--quick",
            "--runs=1",
            "--slots=1",
            "--no-export",
          ],
          { cwd: f.repo, encoding: "utf8", env: baseEnv({ GODOT_BIN: f.fakeGodot }) },
        );
        assert.equal(res.status, 0, res.stdout + "\n" + res.stderr);
        assert.equal(f.importCount(), 1);
        assert.equal(existsSync(stampPath(f.repo, "sketches/core-loop")), false);
      },
    );

    await t.test(
      "cloud/export-headless skips import on valid stamp, honors SMOKE_FORCE_IMPORT, and skips writing stamp without uid cache",
      () => {
        f.resetLog();
        f.clearCache();
        writeFileSync(f.modeFile, "no-uid");
        const noUid = spawnSync(
          process.execPath,
          [path.join(f.repo, "scripts/cloud/export-headless.mjs")],
          { cwd: f.repo, encoding: "utf8", env: baseEnv({ GODOT_BIN: f.fakeGodot }) },
        );
        assert.equal(noUid.status, 0, noUid.stdout + "\n" + noUid.stderr);
        assert.equal(f.importCount(), 1);
        assert.equal(existsSync(stampPath(f.repo, "sketches/core-loop")), false);

        f.resetLog();
        f.clearCache();
        writeFileSync(f.modeFile, "ok");
        const cold = spawnSync(
          process.execPath,
          [path.join(f.repo, "scripts/cloud/export-headless.mjs")],
          { cwd: f.repo, encoding: "utf8", env: baseEnv({ GODOT_BIN: f.fakeGodot }) },
        );
        assert.equal(cold.status, 0, cold.stdout + "\n" + cold.stderr);
        assert.equal(f.importCount(), 1);
        assert.match(cold.stdout, /^PASS editor import$/m);
        assert.equal(existsSync(stampPath(f.repo, "sketches/core-loop")), true);

        f.resetLog();
        const warm = spawnSync(
          process.execPath,
          [path.join(f.repo, "scripts/cloud/export-headless.mjs")],
          { cwd: f.repo, encoding: "utf8", env: baseEnv({ GODOT_BIN: f.fakeGodot }) },
        );
        assert.equal(warm.status, 0, warm.stdout + "\n" + warm.stderr);
        assert.equal(f.importCount(), 0);
        assert.match(warm.stdout, /^PASS editor import \(cached\)$/m);

        f.resetLog();
        const forced = spawnSync(
          process.execPath,
          [path.join(f.repo, "scripts/cloud/export-headless.mjs")],
          {
            cwd: f.repo,
            encoding: "utf8",
            env: baseEnv({ GODOT_BIN: f.fakeGodot, SMOKE_FORCE_IMPORT: "1" }),
          },
        );
        assert.equal(forced.status, 0, forced.stdout + "\n" + forced.stderr);
        assert.equal(f.importCount(), 1);
      },
    );

    await t.test(
      "non-git directory fails closed in cloud/export-headless and never treats stamp as cached",
      () => {
        const ng = buildFixture(scratch, { initGit: false });
        mkdirSync(path.join(ng.sketch, ".godot"), { recursive: true });
        writeFileSync(path.join(ng.sketch, ".godot/uid_cache.bin"), "uid");
        writeImportStamp(ng.repo, "sketches/core-loop", { godot: godotIdentity(ng.fakeGodot) });
        const res = spawnSync(
          process.execPath,
          [path.join(ng.repo, "scripts/cloud/export-headless.mjs")],
          { cwd: ng.repo, encoding: "utf8", env: baseEnv({ GODOT_BIN: ng.fakeGodot }) },
        );
        assert.equal(ng.importCount(), 1);
        assert.match(res.stdout, /^PASS editor import$/m);
        assert.doesNotMatch(res.stdout, /PASS editor import \(cached\)/);
      },
    );
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
});
