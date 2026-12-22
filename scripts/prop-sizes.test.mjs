import assert from "node:assert/strict";
import { test } from "node:test";
import { lintPropSizes } from "./prop-sizes.mjs";

const PARK = "src/world/park/props/park_x.json";
const KIT = "assets/models/park/props/x/manifest.json";

function findings({ scale = 1, height = 0.5, kind = "lunch_pail", litter = [] }) {
  const files = {
    [PARK]: JSON.stringify({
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
  return lintPropSizes([PARK], (rel) => files[rel], { lunch_pail: [0.3, 0.6, "a pail"] });
}

test("a prop built and placed at its real size passes", () => {
  assert.deepEqual(findings({}), []);
  assert.deepEqual(findings({ litter: [{ kind: "lunch_pail" }] }), []);
});

test("a giant, a miniature and a stretched placement are named", () => {
  assert.match(findings({ height: 1.2 })[0].message, /1\.20 m .* giant toy/);
  assert.match(findings({ height: 0.15 })[0].message, /0\.15 m .* miniature toy/);
  assert.match(findings({ scale: 1.5 })[0].message, /1\.5 times the size/);
  assert.equal(findings({ scale: 1.5 })[0].rel, PARK);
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
