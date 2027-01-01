import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { lintDeviceRoom } from "./device-room.mjs";

const vent = { id: "vent", kind: "launcher", at: [10, 0], radius: 3 };
const lint = (map) =>
  lintDeviceRoom({ path: "park_x.json", text: JSON.stringify(map, null, 1) }).map(
    ({ message }) => message.split(" stands in the ")[0],
  );

test("what stands in a launcher, a lift or an updraft is named", () => {
  const crate = (x, more = {}) => ({ id: "crate", at: [x, 0, 0], size: [2, 1, 2], ...more });
  const near = (row) => lint({ contraption_rows: [vent], destructible_rows: [row] });
  assert.deepEqual(near(crate(14)), ["crate"]);
  assert.deepEqual(near(crate(16)), []);
  assert.deepEqual(near(crate(18, { size: [12, 1, 1] })), ["crate"]);
  assert.deepEqual(near(crate(18, { size: [12, 1, 1], yaw_deg: 90 })), []);
  const other = { ...vent, id: "lift", kind: "lift", at: [12, 0] };
  assert.deepEqual(lint({ contraption_rows: [vent, other] }).toSorted(), ["lift", "vent"]);
  assert.deepEqual(
    lint({ contraption_rows: [vent], activity_rows: [{ id: "camp", at: [9, 1] }] }),
    ["camp"],
  );
});

test("a different storey is not in the way, and a cable or a valve needs no room", () => {
  const high = { id: "beam", at: [10, 30, 0] };
  assert.deepEqual(
    lint({ contraption_rows: [{ ...vent, at: [10, 5, 0] }], destructible_rows: [high] }),
    [],
  );
  assert.deepEqual(
    lint({ contraption_rows: [{ ...vent, kind: "valve" }], destructible_rows: [high] }),
    [],
  );
});

test("the sketch lint asks every map", () => {
  const source = readFileSync(new URL("../sketch-lint.mjs", import.meta.url), "utf8");
  assert.match(source, /findings\.push\(\.\.\.lintDeviceRoom\(/);
});
