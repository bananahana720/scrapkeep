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
} from "./phase4-shift-left-gate.mjs";

function withTemp(run) {
  const dir = mkdtempSync(join(tmpdir(), "phase4-test-"));
  try {
    return run(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const slices = {};
const requirements = [];
for (const [slice, group, first, last] of [
  ["4.1A", "SYS", 1, 6],
  ["4.1B", "UI", 1, 7],
  ["4.2", "SYS", 7, 10],
  ["4.3", "WORLD", 1, 6],
  ["4.4", "ENC", 1, 5],
]) {
  slices[slice] = {
    owned_files: ["sketches/core-loop/src/build/build.gd"],
    owned_test_globs: ["sketches/core-loop/tests/*forge*_test.gd"],
  };
  for (let i = first; i <= last; i++) {
    const id = "P4-" + group + "-" + String(i).padStart(2, "0");
    requirements.push({ id, slice, probe_key: "probe_" + requirements.length });
  }
}
const contract = { schema: "scrapkeep-phase4-shift-left-contract/1", slices, requirements };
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
  assert.equal(select(contract, "all").length, 28);
  for (const change of [
    (r) => r.pop(),
    (r) => r.push(r[0]),
    (r) => (r[0].slice = "4.2"),
    (r) => (r[0].probe_key = r[1].probe_key),
  ]) {
    const copy = structuredClone(contract);
    change(copy.requirements);
    assert.throws(() => select(copy, "4.3"));
  }
  assert.throws(() => select(contract, "4.1"));
});

test("CLI selects just the requested rows, enforces receipt and exact red polarity", () =>
  withTemp((dir) => {
    const path = join(dir, "contract.json");
    const out = join(dir, "out.json");
    writeFileSync(path, JSON.stringify(contract));
    const args = ["--contract", path, "--slice", "4.2", "--out", out];
    const result = report(requirements.filter((r) => r.slice === "4.2"));
    const run = (slice) => {
      assert.equal(slice, "4.2");
      return result;
    };
    assert.throws(() => main(args, run), /unexpected results/);
    args.push("--expect-red");
    assert.match(main(args, run), /4\/4 red/);
    assert.deepEqual(JSON.parse(readFileSync(out, "utf8")), result);
    result.results[0].passed = true;
    assert.throws(() => main(args, run), /P4-SYS-07/);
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
    checkBase(base, slices["4.1A"], cwd);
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
    assert.throws(() => checkBase(allowed, slices["4.1A"], cwd), /outside file fence/);
    writeFileSync(lint, '{"W1":{"a":2}}');
    commit();
    assert.throws(() => checkBase(renamed, undefined, cwd), /baseline increase/);
    assert.throws(() => checkBaseline({ L1: ["a"] }, { L1: ["b"] }), /baseline increase/);
  }));

test("all 28 emitted ID and key pairs match the local audit contract when installed", (t) => {
  const path = "/home/andrew/Projects/scrapkeep/artifacts/local/audit/phase4-contract.json";
  if (!existsSync(path)) return t.skip("local audit contract unavailable");
  const rows = select(JSON.parse(readFileSync(path, "utf8")), "all");
  const gd = readFileSync(
    new URL("../sketches/core-loop/tools/phase4_experience_probe.gd", import.meta.url),
    "utf8",
  );
  const emitted = [...gd.matchAll(/_record\("([^"]+)", "([^"]+)"/g)].map(
    ([, id, key]) => "P4-" + id + " " + key,
  );
  assert.deepEqual(emitted.sort(), rows.map((row) => row.id + " " + row.probe_key).sort());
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
      "ObjectDB instances leaked",
      "Resource was leaked at exit",
      "2 ObjectDB instances were leaked at exit",
    ])
      assert.throws(() => checkRun({ ...clean, [stream]: warning }), /leaked/);
});
