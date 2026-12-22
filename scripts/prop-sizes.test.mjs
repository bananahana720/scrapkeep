import assert from "node:assert/strict";
import { test } from "node:test";
import { lintPropSizes } from "./prop-sizes.mjs";

const PARK = "src/world/park/props/park_x.json";
const KIT = "assets/models/park/props/x/manifest.json";

function findings({ scale = 1, height = 0.5, kind = "lunch_pail", litter = [], record }) {
  const files = {
    [PARK]: JSON.stringify({
      map: "park_x",
      kit: `res://${KIT}`,
      templates: { t: { props: [{ kind, v: "a", scale }] } },
      litter: { kinds: litter },
    }),
    [KIT]: JSON.stringify({
      kinds: { [kind]: { variants: { a: { height, lod: ["res://assets/x/a.glb"] } } } },
    }),
    "src/presentation/park_props.gd":
      "const LITTER_SCALE_MIN := 0.9\nconst LITTER_SCALE_MAX := 1.15\n",
  };
  return lintPropSizes([PARK], (rel) => files[rel], { lunch_pail: [0.3, 0.6, "a pail"] }, record);
}

test("a prop built and placed at its real size passes", () => {
  assert.deepEqual(findings({}), []);
  assert.deepEqual(findings({ litter: [{ kind: "lunch_pail" }] }), []);
});

test("a giant, a miniature and a stretched placement are named", () => {
  assert.match(findings({ height: 1.2 })[0].message, /1\.20 m .* giant toy/);
  assert.match(findings({ height: 0.15 })[0].message, /0\.15 m .* miniature toy/);
  assert.ok(findings({ scale: 1.5 }).some((item) => /1\.5 times the size/.test(item.message)));
  assert.ok(findings({ scale: 1.5 }).some((item) => item.rel === PARK));
});

test("litter stretches a prop past its real size", () => {
  assert.deepEqual(findings({ height: 0.75 }), []);
  assert.equal(findings({ height: 0.75, litter: [{ kind: "lunch_pail" }] }).length, 1);
});

test("a kind with no real size is refused and cannot be baselined", () => {
  const [item] = findings({ kind: "new_thing" });
  assert.match(item.message, /no real size/);
  assert.equal(item.unconditional, true);
});

test("an old offence may only shrink", () => {
  const record = { "x/lunch_pail/a": [2] };
  const only = (height) => findings({ height, record }).map((item) => item.message);
  assert.deepEqual(only(1.2), []);
  assert.match(only(1.5)[0], /got worse: 2\.5 times now, 2 in/);
  assert.match(only(0.9)[0], /got better: write \[1\.5\]/);
  assert.match(only(0.5)[0], /no longer offends/);
});

test("an old stretched placement may not stretch further", () => {
  const record = { "park_x/t/lunch_pail/a": [1.5] };
  assert.deepEqual(findings({ height: 0.4, scale: 1.5, record }), []);
  assert.match(findings({ height: 0.4, scale: 1.6, record })[0].message, /got worse/);
});
