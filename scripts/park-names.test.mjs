import assert from "node:assert/strict";
import { test } from "node:test";
import { namedParkBranches } from "./park-names.mjs";

const lines = (rel, ...text) =>
  namedParkBranches(rel, text.join("\n"), ["dam", "pit"]).map((item) => item.line);

test("a shared test that makes an exception for a park by name is named", () => {
  assert.deepEqual(
    lines(
      "tests/scenery_test.gd",
      '\tif id == "park_pit":',
      '\telif map.park.get("map") != &"park_dam":',
      '\t\t"park_dam", "park_pit":',
      '\tvar n := 3 if map_id == "park_dam" else 2',
    ),
    [1, 2, 3, 4],
  );
});

test("a park's own test, a data table and an assertion pass", () => {
  assert.deepEqual(lines("tests/park_dam_test.gd", 'if id == "park_dam":'), []);
  assert.deepEqual(
    lines(
      "tests/scenery_test.gd",
      'const WANT := {"park_dam": 3, "park_pit": 2}',
      '\t"park_dam": {',
      '\tif not _t.check("built the dam", map.title == "park_dam"):',
      '\tvar map = table.by_id("park_dam")',
    ),
    [],
  );
});
