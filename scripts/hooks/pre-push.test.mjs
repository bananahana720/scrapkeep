import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  HIGH_LOAD_RATIO,
  HOOK_BUDGET_S,
  changedFilesForRange,
  checkNeverPublic,
  checkTrunkGate,
  evaluateHookOutcome,
  executeHookPlan,
  guardsBase,
  isHighLoad,
  onlyCloudTrials,
  parseHookArgs,
  parsePushStdin,
  writtenFiles,
  planHookChecks,
} from "./pre-push.mjs";
import { fingerprint } from "../lib/never-public.mjs";
import { MEASURING } from "../load-check.mjs";
import { quietFile, quietUntil } from "../lib/quiet.mjs";

const HOOK = path.join(import.meta.dirname, "pre-push.mjs");

test("a branch that holds a commit from the never-public list is refused, and the commit is not named", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "never-public-"));
  const git = (...args) =>
    execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], {
      cwd: dir,
      encoding: "utf8",
    }).trim();
  try {
    git("init", "-q");
    const commit = (text) => {
      git("-c", "core.hooksPath=/dev/null", "commit", "-q", "--allow-empty", "-m", text);
      return git("rev-parse", "HEAD");
    };
    const clean = commit("clean");
    const hidden = commit("hidden");
    const above = commit("above");
    const list = new Set([fingerprint(hidden)]);
    const said = [];
    const check = (tips) =>
      checkNeverPublic(tips, { cwd: dir, list, errLog: (line) => said.push(line) });
    assert.equal(check([clean]), true);
    assert.equal(check([]), true);
    assert.deepEqual(said, []);
    assert.equal(check([above]), false);
    assert.equal(check([clean, hidden]), false);
    assert.ok(!said.join("\n").includes(hidden.slice(0, 7)));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("parsePushStdin skips branch deletions and keeps updates and new branches", () => {
  const input = [
    "refs/heads/feat aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa refs/heads/feat bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    "refs/heads/new cccccccccccccccccccccccccccccccccccccccc refs/heads/new 0000000000000000000000000000000000000000",
    "(delete) 0000000000000000000000000000000000000000 refs/heads/old dddddddddddddddddddddddddddddddddddddddd",
  ].join("\n");
  assert.deepEqual(parsePushStdin(input), [
    {
      localSha: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      remoteSha: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    },
    {
      localSha: "cccccccccccccccccccccccccccccccccccccccc",
      remoteSha: null,
    },
  ]);
});

test("changedFilesForRange walks all unpushed commits on new branches and preserves deletions", () => {
  let newBranchArgs = null;
  const newFiles = changedFilesForRange(
    { localSha: "abc123", remoteSha: null },
    {
      spawn: (_cmd, args) => {
        newBranchArgs = args;
        return { status: 0, stdout: "README.md\nscripts/ci/affected.mjs\nREADME.md\n" };
      },
    },
  );
  assert.equal(newBranchArgs[0], "log");
  assert.ok(newBranchArgs.includes("--not"));
  assert.ok(newBranchArgs.includes("--remotes"));
  assert.ok(!newBranchArgs.includes("--diff-filter=ACM"));
  assert.deepEqual(newFiles, ["README.md", "scripts/ci/affected.mjs"]);

  let updateArgs = null;
  changedFilesForRange(
    { localSha: "def456", remoteSha: "abc123" },
    {
      spawn: (_cmd, args) => {
        updateArgs = args;
        return { status: 0, stdout: "docs/deleted.md\n" };
      },
    },
  );
  assert.deepEqual(updateArgs, ["diff", "--no-renames", "--name-only", "abc123..def456"]);
});

test("planHookChecks selects only matching checks and keeps doc/sketch deletions active", () => {
  const existing = new Set(["scripts/ci/affected.mjs"]);
  const deletedDocAndJs = planHookChecks(
    ["docs/deleted.md", "sketches/core-loop/src/removed.gd", "scripts/ci/deleted.mjs"],
    (f) => existing.has(f),
  );
  assert.deepEqual(deletedDocAndJs, {
    jsFiles: [],
    scripts: ["sketches/core-loop/src/removed.gd"],
    hasSketch: true,
    hasDocsOrPkg: true,
    hasUiAudit: false,
    hasBriefs: false,
    hasKnownFailing: false,
  });

  const jsOnly = planHookChecks(["scripts/ci/affected.mjs"], (f) => existing.has(f));
  assert.deepEqual(jsOnly, {
    jsFiles: ["scripts/ci/affected.mjs"],
    scripts: [],
    hasSketch: false,
    hasDocsOrPkg: false,
    hasUiAudit: false,
    hasBriefs: false,
    hasKnownFailing: false,
  });

  const knownFailing = planHookChecks(["project-guide/handoff/KNOWN-FAILING.tsv"], (f) =>
    existing.has(f),
  );
  assert.deepEqual(knownFailing, {
    jsFiles: [],
    scripts: [],
    hasSketch: false,
    hasDocsOrPkg: true,
    hasUiAudit: false,
    hasBriefs: false,
    hasKnownFailing: true,
  });

  const nearMissLedger = planHookChecks(["docs/KNOWN-FAILING.tsv"], (f) => existing.has(f));
  assert.deepEqual(nearMissLedger, {
    jsFiles: [],
    scripts: [],
    hasSketch: false,
    hasDocsOrPkg: false,
    hasUiAudit: false,
    hasBriefs: false,
    hasKnownFailing: false,
  });

  const uiAndBriefs = planHookChecks(
    ["project-guide/handoff/UI-FINDINGS.tsv", "sketches/core-loop/design-v3/sound/briefs/w1.json"],
    (f) => existing.has(f),
  );
  assert.deepEqual(uiAndBriefs, {
    jsFiles: [],
    scripts: [],
    hasSketch: true,
    hasDocsOrPkg: true,
    hasUiAudit: true,
    hasBriefs: true,
    hasKnownFailing: false,
  });
});

test("parseHookArgs validates --base values", () => {
  assert.deepEqual(parseHookArgs([]), { base: null });
  assert.deepEqual(parseHookArgs(["--base", "origin/main"]), { base: "origin/main" });
  assert.throws(() => parseHookArgs(["--base"]), /--base requires/);
  assert.throws(() => parseHookArgs(["--base", ""]), /--base requires/);
  assert.throws(() => parseHookArgs(["--bogus"]), /unknown argument/);
});

test("isHighLoad checks max(loadStart, loadEnd) >= cpus * HIGH_LOAD_RATIO", () => {
  assert.equal(HIGH_LOAD_RATIO, 0.5);
  assert.equal(isHighLoad({ loadStart: 4, loadEnd: 1, cpus: 8 }), true);
  assert.equal(isHighLoad({ loadStart: 1, loadEnd: 4, cpus: 8 }), true);
  assert.equal(isHighLoad({ loadStart: 3.9, loadEnd: 3.9, cpus: 8 }), false);
  assert.equal(isHighLoad({ loadStart: 4, loadEnd: 4, cpus: 0 }), false);
});

test("evaluateHookOutcome waives OVER_BUDGET with PASS_UNDER_LOAD only when ok and isHighLoad", () => {
  const overNormal = evaluateHookOutcome({
    ok: true,
    elapsedS: HOOK_BUDGET_S + 1,
    loadStart: 1,
    loadEnd: 1,
    cpus: 8,
    ranLabels: ["oxfmt(1)"],
  });
  assert.equal(overNormal.exitCode, 1);
  assert.equal(overNormal.status, "OVER_BUDGET");
  assert.match(overNormal.message, /OVER_BUDGET/);

  const overHighLoad = evaluateHookOutcome({
    ok: true,
    elapsedS: HOOK_BUDGET_S + 1,
    loadStart: 1,
    loadEnd: 5,
    cpus: 8,
    ranLabels: ["oxfmt(1)"],
  });
  assert.equal(overHighLoad.exitCode, 0);
  assert.equal(overHighLoad.status, "PASS_UNDER_LOAD");
  assert.match(overHighLoad.message, /PASS_UNDER_LOAD/);

  const failedHighLoad = evaluateHookOutcome({
    ok: false,
    elapsedS: HOOK_BUDGET_S + 1,
    loadStart: 8,
    loadEnd: 8,
    cpus: 8,
    ranLabels: ["oxfmt(1)"],
  });
  assert.equal(failedHighLoad.exitCode, 1);
  assert.equal(failedHighLoad.status, "FAIL");
});

test("executeHookPlan runs all planned checks strictly with zero skipped checks and fails on missing bins", () => {
  const ran = [];
  const resAll = executeHookPlan(
    {
      jsFiles: ["scripts/a.mjs"],
      hasSketch: true,
      hasDocsOrPkg: true,
      hasUiAudit: true,
      hasBriefs: true,
      hasKnownFailing: true,
    },
    {
      cwd: "/repo",
      exists: () => true,
      ensureModules: () => ({ ok: true }),
      spawn: (cmd, args) => {
        ran.push([cmd, ...args]);
        return { status: ran.length === 1 ? 1 : 0 };
      },
    },
  );
  assert.equal(resAll.ok, false);
  assert.deepEqual(resAll.ranLabels, [
    "oxfmt(1)",
    "oxlint(1)",
    "sketch:lint",
    "check:project",
    "check:docs",
    "sketch:ui-audit",
    "check:briefs",
    "known-failing",
  ]);
  assert.equal(ran.length, 8);

  const missingBins = executeHookPlan(
    {
      jsFiles: ["scripts/a.mjs"],
      hasSketch: true,
      hasDocsOrPkg: false,
      hasKnownFailing: false,
    },
    {
      cwd: "/repo",
      exists: () => false,
      ensureModules: () => ({ ok: false }),
      errLog: () => {},
      spawn: () => ({ status: 0 }),
    },
  );
  assert.equal(missingBins.ok, false);
  assert.deepEqual(missingBins.ranLabels, [
    "oxfmt/oxlint(missing)",
    "check:node-arch",
    "sketch:lint",
  ]);

  const scriptsOnly = executeHookPlan(
    { jsFiles: ["scripts/a.mjs"], hasSketch: false, hasDocsOrPkg: false },
    {
      cwd: "/repo",
      exists: () => true,
      ensureModules: () => ({ ok: true }),
      spawn: (cmd, args) => ({ status: /check-node-arch/.test(args[0]) ? 1 : 0 }),
    },
  );
  assert.equal(scriptsOnly.ok, false);
  assert.deepEqual(scriptsOnly.ranLabels, ["oxfmt(1)", "oxlint(1)", "check:node-arch"]);
});

test("a changed script is handed to the load check, and a failure there stops the push", () => {
  const ran = [];
  const result = executeHookPlan(
    { jsFiles: [], scripts: ["sketches/core-loop/src/a.gd"] },
    {
      cwd: "/repo",
      spawn: (cmd, args) => {
        ran.push(args);
        return { status: 1 };
      },
    },
  );
  assert.equal(result.ok, false);
  assert.deepEqual(result.ranLabels, ["load(1)"]);
  assert.match(ran[0][0], /load-check\.mjs$/);
  assert.deepEqual(ran[0].slice(1), ["sketches/core-loop/src/a.gd"]);
});

test("a load check that could not read everything is named and does not hold the push back", () => {
  const result = executeHookPlan(
    { jsFiles: [], scripts: ["sketches/core-loop/src/a.gd"] },
    { cwd: "/repo", spawn: () => ({ status: 3, stdout: "7 scripts NOT reached\n" }) },
  );
  assert.equal(result.ok, true);
  assert.deepEqual(result.ranLabels, [
    "load(1, 7 scripts NOT reached: npm run sketch:load -- --all)",
  ]);
});

test("a load check that a measurement kept from starting holds the push back", () => {
  const result = executeHookPlan(
    { jsFiles: [], scripts: ["sketches/core-loop/src/a.gd"] },
    { cwd: "/repo", spawn: () => ({ status: MEASURING, stdout: "" }) },
  );
  assert.equal(result.ok, false);
});

test("the guards are read only for a push of the checked out commit, with the trunk at hand", () => {
  const cwd = mkdtempSync(path.join(os.tmpdir(), "pre-push-guards-"));
  try {
    const git = (...args) =>
      execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@example.com", ...args], {
        cwd,
        encoding: "utf8",
        stdio: ["ignore", "pipe", "ignore"],
      }).trim();
    const commit = (text) => {
      git("-c", "core.hooksPath=/dev/null", "commit", "-q", "--allow-empty", "-m", text);
      return git("rev-parse", "HEAD");
    };
    git("init", "-q");
    const other = commit("other");
    const head = commit("head");
    const pushed = (tip) => guardsBase([tip, "--not", "--remotes"], { cwd });
    assert.equal(pushed(head), null);
    git("update-ref", "refs/remotes/origin/t3/trunk", other);
    assert.equal(pushed(head), "origin/t3/trunk");
    assert.equal(pushed(other), null);
    assert.equal(guardsBase([], { cwd }), null);
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
});

test("a push that wrote a script is told which guards are missing and is not held back", () => {
  const ran = [];
  const told = [];
  const read = (stdout) =>
    executeHookPlan(
      { jsFiles: [], guardsSince: "origin/t3/trunk" },
      {
        cwd: "/repo",
        errLog: (line) => told.push(line),
        spawn: (cmd, args) => {
          ran.push([cmd, ...args]);
          return { status: 1, stdout };
        },
      },
    );
  const red = read(
    "  carries a branch\nPASS carried branches current\n  a removed check\n  to say: tests/a_test.gd: says nothing\n" +
      "FAIL tests say what they guard and what turns them red (1 to say)\n",
  );
  assert.equal(red.ok, true);
  assert.match(red.ranLabels[0], /^test-guards\(1 to say/);
  assert.deepEqual(told, ["pre-push[test-guards]: tests/a_test.gd: says nothing"]);
  assert.deepEqual(ran, [
    [
      process.execPath,
      path.join("/repo", "scripts/sketch-fast.mjs"),
      "--guards-only",
      "--base",
      "origin/t3/trunk",
    ],
  ]);
  const stale = "  carries a branch (stale)\nFAIL carried branches current (1 stale)\n";
  assert.deepEqual(read(stale).ranLabels, ["test-guards(not read)"]);
  assert.deepEqual(read("  a notice\nPASS tests say what they guard\n").ranLabels, ["test-guards"]);
  assert.deepEqual(read(undefined).ranLabels, ["test-guards(not read)"]);
  assert.equal(told.length, 1);
  const runner = readFileSync(new URL("../sketch-fast.mjs", import.meta.url), "utf8");
  assert.ok(runner.includes('stage("tests say what they guard'), "the runner still says it so");
  assert.ok(runner.includes("log(`  to say: ${line}`)"), "the runner still marks what is to say");
  const body = readFileSync(HOOK, "utf8").split("if (isMain(import.meta.url))")[1];
  assert.match(body, /if \(plan\.scripts\.length\) plan\.guardsSince = guardsBase\(unpublished\);/);
});

test("a merged trunk is not loaded again, but what the merge itself changed is", () => {
  const cwd = mkdtempSync(path.join(os.tmpdir(), "pre-push-merge-"));
  try {
    const git = (...args) =>
      execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@example.com", ...args], {
        cwd,
        encoding: "utf8",
        stdio: ["ignore", "pipe", "ignore"],
      }).trim();
    const commit = (file, body) => {
      writeFileSync(path.join(cwd, file), body);
      git("add", file);
      git("commit", "-q", "-m", file);
    };
    git("init", "-q", "-b", "main");
    commit("both.gd", "a\n\n\n\n\n\nz\n");
    git("branch", "trunk");
    commit("both.gd", "mine\n\n\n\n\n\nz\n");
    const published = git("rev-parse", "HEAD");
    git("switch", "-q", "trunk");
    commit("theirs.gd", "theirs\n");
    commit("both.gd", "a\n\n\n\n\n\ntheirs\n");
    const trunk = git("rev-parse", "HEAD");
    git("switch", "-q", "main");
    git("merge", "-q", "--no-edit", "trunk");
    assert.deepEqual([...writtenFiles(["HEAD", "--not", published, trunk], { cwd })], ["both.gd"]);
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
});

test("a push is refused while the computer is measuring, and only then", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "quiet-"));
  try {
    const file = path.join(dir, "quiet-until");
    assert.equal(quietUntil(file, 1_000_000), null);
    writeFileSync(file, "2000\n");
    assert.equal(quietUntil(file, 1_000_000)?.getTime(), 2_000_000);
    assert.equal(quietUntil(file, 2_000_000), null);
    writeFileSync(file, "not a time\n");
    assert.equal(quietUntil(file, 1_000_000), null);

    const push = (until) => {
      writeFileSync(file, `${until}\n`);
      return spawnSync(process.execPath, [HOOK], {
        input: "",
        encoding: "utf8",
        env: { ...process.env, SCRAPKEEP_QUIET_FILE: file },
      });
    };
    const now = Math.floor(Date.now() / 1000);
    const refused = push(now + 600);
    assert.equal(refused.status, 1);
    assert.match(refused.stderr, /REFUSED, this computer is measuring until \d\d:\d\d/);
    assert.equal(push(now - 1).status, 0);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("the quiet file does not follow a redirected cache folder", () => {
  assert.equal(
    quietFile({ XDG_CACHE_HOME: "/elsewhere" }, "/home/somebody"),
    path.join("/home/somebody", ".cache", "scrapkeep-engine", "quiet-until"),
  );
  assert.equal(quietFile({ SCRAPKEEP_QUIET_FILE: "/a/b" }, "/home/somebody"), "/a/b");
});

test("only a push that goes to cloud trial branches alone skips lint and load check", () => {
  const a = "a".repeat(40);
  const zero = "0".repeat(40);
  const to = (ref, sha = a) => `x ${sha} ${ref} ${zero}`;
  const trial = to("refs/heads/scratch/cloud-aaaaaaaaaa");
  assert.equal(onlyCloudTrials(trial), true);
  assert.equal(onlyCloudTrials([trial, to("refs/heads/t3/trunk")].join("\n")), false);
  assert.equal(onlyCloudTrials(to("refs/heads/scratch/other")), false);
  assert.equal(onlyCloudTrials(to("refs/heads/t3/scratch/cloud-a")), false);
  assert.equal(onlyCloudTrials(""), false);
  assert.equal(onlyCloudTrials(to("refs/heads/scratch/cloud-a", zero)), false);
});

test("the trunk takes only a commit whose gate is green, or a written reason", () => {
  const sha = "c".repeat(40);
  const push = (ref) => `refs/heads/x ${sha} ${ref} ${"0".repeat(40)}`;
  const check = (ref, state, reason = "") => {
    const said = [];
    const ask = () => {
      if (state === "silent") throw new Error("GitHub did not answer: 403");
      return { state, names: [] };
    };
    return [
      checkTrunkGate(push(ref), { reason, ask, errLog: (line) => said.push(line) }),
      said.join(" "),
    ];
  };
  const trunk = "refs/heads/t3/trunk";
  assert.deepEqual(check(trunk, "green"), [true, ""]);
  for (const state of ["red", "running", "missing", "silent"]) {
    assert.equal(check(trunk, state)[0], false, state);
    assert.deepEqual(check("refs/heads/claude/mine", state), [true, ""]);
  }
  assert.equal(check(trunk, "red", "because")[0], false);
  const [sent, words] = check(trunk, "red", "off_shift_test is red on the trunk too");
  assert.equal(sent, true);
  assert.match(words, /off_shift_test is red on the trunk too/);
});

test("the trunk's gate is asked for every ref, never for a deletion, and the hook does ask", () => {
  const trunk = "refs/heads/t3/trunk";
  const none = "0".repeat(40);
  const asked = [];
  const ask = (sha) => {
    asked.push(sha[0]);
    return { state: sha[0] === "a" ? "green" : "red", names: [] };
  };
  const text = [`x ${"a".repeat(40)} ${trunk} ${none}`, `y ${"b".repeat(40)} ${trunk} ${none}`];
  assert.equal(checkTrunkGate(text.join("\n"), { reason: "", ask, errLog: () => {} }), false);
  assert.deepEqual(asked, ["a", "b"]);
  assert.equal(checkTrunkGate(`(delete) ${none} ${trunk} ${none}`, { reason: "", ask }), true);
  assert.deepEqual(asked, ["a", "b"]);
  const body = readFileSync(HOOK, "utf8").split("if (isMain(import.meta.url))")[1];
  assert.match(body, /if \(!checkTrunkGate\(pushed\)\) process\.exit\(1\);/);
});
