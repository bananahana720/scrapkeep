import assert from "node:assert/strict";
import test from "node:test";

import { BOSSES, PARKS, merged, sessions } from "./arrival-pictures.mjs";

test("without names every picture is drawn, the parks in one game and each boss in its own", () => {
  assert.deepEqual(sessions([]), [PARKS, ...BOSSES.map((name) => [name])]);
});

test("named pictures are drawn alone, parks in the order of the run", () => {
  assert.deepEqual(sessions(["mind", "park_pit", "park_dam"]), [
    ["park_dam", "park_pit"],
    ["mind"],
  ]);
});

test("an unknown name stops the command before it draws", () => {
  assert.throws(() => sessions(["park_damm"]), /Unknown picture: park_damm/);
});

test("a redrawn picture replaces its own entry and leaves the others", () => {
  const record = { park_dam: { map: "a" }, mind: { arena: "b" } };
  assert.deepEqual(merged(record, { park_dam: { map: "c" } }), {
    park_dam: { map: "c" },
    mind: { arena: "b" },
  });
});
