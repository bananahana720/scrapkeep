import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "../lib/cli.mjs";

const TESTS = path.join(REPO_ROOT, "sketches/core-loop/tests");
const SETUP_S = 180;

const jobSeconds = (workflow) =>
  60 * Number(/^ {2}godot-affected:\n[\s\S]*?^ {4}timeout-minutes: (\d+)$/m.exec(workflow)[1]);

const askedSeconds = (source) => Number(/^# smoke:.*\btimeout=(\d+)s/m.exec(source)?.[1] ?? 0);

const tooLong = (tests, limitS) =>
  tests.filter(({ source }) => askedSeconds(source) > limitS).map(({ name }) => name);

const limitS =
  jobSeconds(readFileSync(path.join(REPO_ROOT, ".github/workflows/ci.yml"), "utf8")) - SETUP_S;

test("no game test allows itself more time than the job that plays it to its end", () => {
  const tests = readdirSync(TESTS)
    .filter((name) => name.endsWith("_test.gd"))
    .map((name) => ({ name, source: readFileSync(path.join(TESTS, name), "utf8") }));
  assert.ok(tests.length > 1000, "the tests were found");
  assert.deepEqual(
    tooLong(tests, limitS),
    [],
    `these ask for more than ${limitS} s: tell them over several files (tests/support/shares.gd)`,
  );
});

test("a test that asks for an hour is caught, one that asks for less is not", () => {
  const source = (seconds) => `# smoke: solo timeout=${seconds}s fixed-fps=90\n`;
  assert.deepEqual(
    tooLong(
      [
        { name: "hour", source: source(3600) },
        { name: "short", source: source(1200) },
        { name: "silent", source: "extends SceneTree\n" },
      ],
      limitS,
    ),
    ["hour"],
  );
});
