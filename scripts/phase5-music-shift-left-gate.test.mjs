import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readFileSync, rmSync, mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import test from "node:test";
import { gitExec } from "./lib/git.mjs";
import {
  checkBase,
  checkImports,
  checkRun,
  checkBaseline,
  main,
  select,
  verifyReceipt,
  verifyReport,
} from "./phase5-music-shift-left-gate.mjs";

function withTemp(run) {
  const dir = mkdtempSync(join(tmpdir(), "phase5-music-test-"));
  try {
    return run(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const slices = {};
const requirements = [];
for (const [slice, group, first, last] of [
  ["5.1A", "MUS", 1, 2],
  ["5.1B", "MUS", 3, 12],
]) {
  slices[slice] = {
    owned_files: ["sketches/core-loop/src/build/build.gd"],
    owned_test_globs: ["sketches/core-loop/tests/*forge*_test.gd"],
  };
  for (let i = first; i <= last; i++) {
    const id = "P5-" + group + "-" + String(i).padStart(2, "0");
    requirements.push({ id, slice, probe_key: "probe_" + requirements.length });
  }
}
const contract = { schema: "scrapkeep-phase5-music-contract/1", slices, requirements };
function report(rows) {
  return {
    registry_errors: [],
    results: rows.map((row) => ({
      ...row,
      passed: false,
      checks: ["observed"],
      detail: { observed: false },
    })),
  };
}

test("missing, duplicate and misassigned contract rows fail even outside selected slice", () => {
  assert.equal(select(contract, "all").length, 12);
  for (const change of [
    (r) => r.pop(),
    (r) => r.push(r[0]),
    (r) => (r[0].slice = "5.1B"),
    (r) => (r[0].probe_key = r[1].probe_key),
  ]) {
    const copy = structuredClone(contract);
    change(copy.requirements);
    assert.throws(() => select(copy, "5.1B"));
  }
  assert.throws(() => select(contract, "5.1"));
});

test("CLI selects just the requested rows, enforces receipt and exact red polarity", () =>
  withTemp((dir) => {
    const path = join(dir, "contract.json");
    const out = join(dir, "out.json");
    writeFileSync(path, JSON.stringify(contract));
    const args = ["--contract", path, "--slice", "5.1B", "--out", out];
    const result = report(requirements.filter((r) => r.slice === "5.1B"));
    const run = (slice) => {
      assert.equal(slice, "5.1B");
      return result;
    };
    assert.throws(() => main(args, run), /unexpected results/);
    args.push("--expect-red");
    assert.match(main(args, run), /10\/10 red/);
    assert.deepEqual(JSON.parse(readFileSync(out, "utf8")), result);
    result.results[0].passed = result.results[0].detail.observed = true;
    assert.throws(() => main(args, run), /P5-MUS-03/);
    for (const row of result.results) row.passed = row.detail.observed = true;
    assert.equal(main(args.slice(0, -1), run), "5.1B 10/10 passed");
    writeFileSync(out, JSON.stringify({ ok: true, flaky: 0, deferred: 1 }));
    assert.throws(() => main([...args, "--verify-receipt", out], run), /deferred/);
  }));

test("missing evidence, duplicates, stale hashes and wrong keys cannot count as red", () => {
  for (const change of [
    (r) => r.results.pop(),
    (r) => r.results.push(r.results[0]),
    (r) => r.registry_errors.push("hash"),
    (r) => (r.results[0].detail = {}),
    (r) => (r.results[0].passed = 0),
    (r) => (r.results[0].detail.observed = true),
    (r) => (r.results[0].checks = []),
    (r) => (r.results[0].probe_key = "wrong"),
  ]) {
    const result = report(requirements);
    change(result);
    assert.throws(() => verifyReport(requirements, result, true));
  }
  const green = report(requirements);
  for (const row of green.results) row.passed = row.detail.observed = true;
  verifyReport(requirements, green, false);
});

test("both count receipts and actual sketch-fast lists must be clear", () => {
  verifyReceipt({ ok: true, deferred: 0, flaky: 0 });
  verifyReceipt({
    ok: true,
    selection: { deferred_to_full_gate: [] },
    flaky: [],
    ledger_flaky: [],
  });
  for (const bad of [
    { ok: false },
    { flaky: 1 },
    { flaky: ["a"] },
    { deferred: 1 },
    { deferred: null },
    { selection: { deferred_to_full_gate: ["a"] } },
    { ledger_flaky: ["a"] },
  ])
    assert.throws(() => verifyReceipt({ ok: true, flaky: 0, deferred: 0, ...bad }));
  assert.throws(() => verifyReceipt({ ok: true }));
});

test("committed paths include both sides of renames and nested lint counts", () =>
  withTemp((cwd) => {
    const git = (...args) => gitExec(args, { cwd });
    git("init", "-q");
    const commit = () => {
      git("add", ".");
      git("-c", "user.email=test@example.org", "-c", "user.name=test", "commit", "-qm", "fixture");
      return git("rev-parse", "HEAD");
    };
    mkdirSync(join(cwd, "scripts"));
    const lint = join(cwd, "scripts/sketch-lint.baseline.json");
    writeFileSync(lint, '{"W1":{"a":1}}');
    writeFileSync(join(cwd, "outside"), "text");
    const base = commit();
    const tests = "sketches/core-loop/tests";
    mkdirSync(join(cwd, tests), { recursive: true });
    writeFileSync(join(cwd, tests, "forge_test.gd"), "test");
    const allowed = commit();
    checkBase(base, slices["5.1A"], cwd);
    mkdirSync(join(cwd, ".claude"));
    writeFileSync(join(cwd, ".claude/settings.json"), "{}");
    checkBase(base, undefined, cwd);
    rmSync(join(cwd, ".claude/settings.json"));
    writeFileSync(join(cwd, "extra"), "x");
    assert.throws(() => checkBase(base, undefined, cwd), /dirty tree/);
    rmSync(join(cwd, "extra"));
    writeFileSync(join(cwd, "outside"), "edited");
    assert.throws(() => checkBase(base, undefined, cwd), /dirty tree/);
    git("add", "outside");
    assert.throws(() => checkBase(base, undefined, cwd), /dirty tree/);
    git("mv", "outside", tests + "/forge2_test.gd");
    const renamed = commit();
    assert.throws(() => checkBase(allowed, slices["5.1A"], cwd), /outside file fence/);
    writeFileSync(lint, '{"W1":{"a":2}}');
    commit();
    assert.throws(() => checkBase(renamed, undefined, cwd), /baseline increase/);
    assert.throws(() => checkBaseline({ L1: ["a"] }, { L1: ["b"] }), /baseline increase/);
  }));

test("the installed audit contract separates the two data routes from the ten playback routes", (t) => {
  const path = "/home/andrew/Projects/scrapkeep/artifacts/local/audit/phase5-music-contract.json";
  if (!existsSync(path)) return t.skip("local audit contract unavailable");
  const audit = JSON.parse(readFileSync(path, "utf8"));
  assert.equal(select(audit, "5.1A").length, 2);
  assert.equal(select(audit, "5.1B").length, 10);
});

test("missing imports fail before running Godot", () =>
  withTemp((cwd) => {
    assert.throws(() => checkImports(cwd), /import-stamp.mjs import/);
    mkdirSync(join(cwd, "sketches/core-loop/.godot/imported"), { recursive: true });
    checkImports(cwd);
  }));

test("a successful exit cannot mask leaked objects", () => {
  const clean = { status: 0, stdout: "", stderr: "" };
  checkRun(clean);
  for (const stream of ["stdout", "stderr"])
    for (const warning of [
      "ERROR: failed",
      "SCRIPT ERROR",
      "ObjectDB instances leaked",
      "Resource was leaked at exit",
      "2 ObjectDB instances were leaked at exit",
    ])
      assert.throws(() => checkRun({ ...clean, [stream]: warning }), /Godot probe failed/);
});

test("contract limits script and sketch globs to their allowed roots", () => {
  for (const [field, path] of [
    ["owned_files", "scripts/../outside"],
    ["owned_files", "sketches/core-loop/**"],
    ["owned_files", "outside"],
    ["owned_test_globs", "sketches/core-loop/src/*.gd"],
    ["owned_test_globs", "scripts/**/*.mjs"],
  ]) {
    const copy = structuredClone(contract);
    copy.slices["5.1A"][field] = [path];
    assert.throws(() => select(copy, "all"), /invalid fence/);
  }
  assert.throws(() => select({ ...contract, schema: "bad" }, "all"), /invalid Phase/);
});

test("each slice allows only its production files, tests, registry and shrinking lint baseline", () =>
  withTemp((cwd) => {
    const git = (...args) => gitExec(args, { cwd });
    git("init", "-q");
    const commit = (files) => {
      for (const [path, body] of Object.entries(files)) {
        mkdirSync(join(cwd, path, ".."), { recursive: true });
        writeFileSync(join(cwd, path), body);
      }
      git("add", ".");
      git("-c", "user.name=test", "-c", "user.email=test@example.org", "commit", "-qm", "fixture");
      return git("rev-parse", "HEAD");
    };
    const baseline = "scripts/sketch-lint.baseline.json";
    const a = {
      owned_files: ["scripts/stems-sync.mjs"],
      owned_test_globs: ["scripts/*stems-sync*.test.mjs"],
    };
    const b = {
      owned_files: ["sketches/core-loop/src/presentation/audio.gd"],
      owned_test_globs: ["sketches/core-loop/tests/*music*_test.gd"],
    };
    const base = commit({ [baseline]: '{"G":2}' });
    const first = commit({
      [baseline]: '{"G":1}',
      [a.owned_files[0]]: "a",
      "scripts/stems-sync.test.mjs": "test",
      "sketches/core-loop/src/core/content_registry.gd": "registry",
    });
    checkBase(base, a, cwd);
    assert.throws(() => checkBase(base, b, cwd), /outside file fence/);
    const second = commit({
      [b.owned_files[0]]: "b",
      "sketches/core-loop/tests/music_test.gd": "test",
    });
    checkBase(first, b, cwd);
    assert.throws(() => checkBase(first, a, cwd), /outside file fence/);
    commit({ [baseline]: '{"G":2}' });
    assert.throws(() => checkBase(second, b, cwd), /baseline increase/);
  }));
