import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import test from "node:test";

const TESTS = path.join(import.meta.dirname, "../sketches/core-loop/tests");

// The runner plays every script directly in tests/. One that only saves pictures has no verdict and burns its whole time.
const isTest = (name, source) =>
  name.endsWith("_test.gd") ||
  /\.verdict\(|\bPASS\b|^extends "res:\/\/tests\//m.test(source);

test("every script in tests/ gives a verdict; a tool that only draws lives in tools/", () => {
  const others = readdirSync(TESTS)
    .filter((name) => name.endsWith(".gd"))
    .filter(
      (name) => !isTest(name, readFileSync(path.join(TESTS, name), "utf8")),
    );
  assert.deepEqual(others, []);
});

test("a picture tool is caught", () => {
  assert.equal(
    isTest("isle_look.gd", "func _run():\n\timage.save_jpg(path)\n"),
    false,
  );
  assert.equal(
    isTest("draw_tally.gd", "func _run():\n\tquit(_t.verdict())\n"),
    true,
  );
});
