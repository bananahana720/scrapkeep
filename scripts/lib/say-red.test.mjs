import test from "node:test";
import assert from "node:assert/strict";
import { sayRed } from "./say-red.mjs";

const said = (title, text, env = { GITHUB_ACTIONS: "true" }) => {
  const lines = [];
  sayRed(title, text, { env, log: (line) => lines.push(line) });
  return lines;
};

test("a red is one GitHub error line that no text can break out of", () => {
  assert.deepEqual(said("lint:x, 100%\r\ny", "50%\r\n::warning::no, a:b"), [
    "::error title=lint%3Ax%2C 100%25%0D%0Ay::50%25%0D%0A::warning::no, a:b",
  ]);
});

test("off GitHub nothing is said, a long text is cut, and a red without words still speaks", () => {
  assert.deepEqual(said("x", "y", {}), []);
  assert.deepEqual(said("x", "a".repeat(2000)), [`::error title=x::${"a".repeat(1000)}`]);
  assert.deepEqual(said("x", ""), ["::error title=x::red"]);
});
