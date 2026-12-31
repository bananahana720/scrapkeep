import assert from "node:assert/strict";
import { test } from "node:test";
import { pick } from "./clip-look.mjs";

test("the sheet shows the first and the last picture and never one twice", () => {
  assert.deepEqual(pick(3, 16), [0, 1, 2]);
  const chosen = pick(255, 16);
  assert.equal(chosen.length, 16);
  assert.deepEqual([chosen[0], chosen.at(-1)], [0, 254]);
  assert.equal(new Set(chosen).size, 16);
});
