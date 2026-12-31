import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { glibcFindings, neededVersions, tooNew } from "./glibc-floor.mjs";

const SKETCH = path.join(REPO_ROOT, "sketches/core-loop");
const STEPPER = "native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so";
const shipped = readFileSync(path.join(SKETCH, STEPPER));

function renamed(from, to) {
  assert.equal(from.length, to.length);
  const copy = Buffer.from(shipped);
  const at = copy.indexOf(`${from}\0`);
  assert.ok(at > 0, `${from} is in the shipped library`);
  copy.write(to, at, "latin1");
  return copy;
}

function findingsFor(bytes) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "glibc-floor-"));
  try {
    mkdirSync(path.join(dir, path.dirname(STEPPER)), { recursive: true });
    writeFileSync(path.join(dir, STEPPER), bytes);
    return glibcFindings(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("every shipped Linux library loads on the oldest glibc we support", () => {
  assert.deepEqual(glibcFindings(SKETCH), []);
  assert.ok(neededVersions(shipped).includes("GLIBC_2.29"));
});

test("planted: a library that asks for a newer glibc is named with the version", () => {
  const [found, ...rest] = findingsFor(renamed("GLIBC_2.29", "GLIBC_2.43"));
  assert.equal(rest.length, 0);
  assert.equal(found.file, STEPPER);
  assert.match(found.message, /asks for GLIBC_2\.43,/);
});

test("planted: a file that is no library is named, not skipped", () => {
  const [found] = findingsFor(Buffer.from("not a library"));
  assert.match(found.message, /could not read which glibc/);
});

test("versions compare as numbers and markers without a number count as too new", () => {
  assert.deepEqual(
    tooNew(["GLIBC_2.4", "GLIBC_2.31", "GLIBC_2.2.5", "GLIBCXX_3.4.32", "CXXABI_1.3.9"]),
    [],
  );
  assert.deepEqual(tooNew(["GLIBC_2.43", "GLIBC_2.32", "GLIBC_ABI_DT_RELR", "GLIBC_2.31.1"]), [
    "GLIBC_2.31.1",
    "GLIBC_2.32",
    "GLIBC_2.43",
    "GLIBC_ABI_DT_RELR",
  ]);
});
