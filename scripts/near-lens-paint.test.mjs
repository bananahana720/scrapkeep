import assert from "node:assert/strict";
import test from "node:test";
import { lintGrain, lintLensOrder } from "./near-lens-paint.mjs";

const grain = (files, resources = {}) =>
  lintGrain({
    files: Object.keys(files),
    read: (rel) => files[rel],
    resources: Object.entries(resources).map(([rel, text]) => ({ rel, text })),
  });
const places = (found) => found.map(({ rule, rel, line }) => `${rule} ${rel}:${line}`);

test("L76 finds a paint that thins with grain, in a script, a shader and a resource", () => {
  const found = grain(
    {
      "src/world/basket.gd":
        "func setup():\n\tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH\n",
      "src/world/number.gd": "func setup():\n\tmat.transparency = 3\n",
      "src/ui/label.gd": "func setup():\n\tlabel.alpha_cut = Label3D.ALPHA_CUT_HASH\n",
      "assets/shaders/net.gdshader": "void fragment() {\n\tALPHA_HASH_SCALE = 1.0;\n}\n",
    },
    {
      "assets/models/net.tres":
        '[sub_resource type="StandardMaterial3D" id="1"]\ntransparency = 3\n',
      "src/ui/card.tscn": '[node name="A" type="Label3D"]\nalpha_cut = 3\n',
    },
  );
  assert.deepEqual(places(found), [
    "L76 src/world/basket.gd:2",
    "L76 src/world/number.gd:2",
    "L76 src/ui/label.gd:2",
    "L76 assets/shaders/net.gdshader:2",
    "L76 assets/models/net.tres:2",
    "L76 src/ui/card.tscn:2",
  ]);
  assert.ok(found.every((item) => item.unconditional));
  assert.match(found[0].message, /random grain.*HoopFade/);
});

test("L76 leaves smooth paints, remarks, tests, tools and the list of shipped paints alone", () => {
  const found = grain(
    {
      "src/world/a.gd":
        "# was TRANSPARENCY_ALPHA_HASH\nfunc f():\n\tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA\n\tview.transparency = 0.3\n\tif mat.transparency == 3:\n\t\tpass\n",
      "assets/shaders/a.gdshader": "// no ALPHA_HASH_SCALE\n/* ALPHA_HASH_SCALE\n*/\n",
      "tools/a.gd": "var a := BaseMaterial3D.TRANSPARENCY_ALPHA_HASH\n",
      "tests/a.gd": "var a := BaseMaterial3D.TRANSPARENCY_ALPHA_HASH\n",
    },
    {
      "assets/a.tres": "transparency = 1\nalpha_cut = 1\n",
      "assets/generated/code_materials.tres": "transparency = 3\n",
    },
  );
  assert.deepEqual(found, []);
});

const game = {
  "src/presentation/presentation.gd": "func setup():\n\tprocess_priority = 90\n",
  "src/world/lens_watch.gd": "extends Node\nconst AFTER_LENS := 100\n",
  "src/world/hoop.gd":
    "extends Node\nfunc _ready():\n\tprocess_priority = LensWatch.AFTER_LENS\nfunc _enter_tree():\n\tLensWatch.join(self, a, b, 1.0, true)\nfunc _process(delta):\n\tpass\n",
  "src/world/lamp.gd":
    'extends "res://src/world/hoop.gd"\nfunc _enter_tree():\n\tLensWatch.join(self, a, b, 1.0, true)\nfunc _process(delta):\n\tpass\n',
  "src/world/rope.gd":
    "class NearLens extends Node:\n\tfunc _enter_tree():\n\t\tLensWatch.join(self, a, b, 1.0, false)\n",
};
const order = (changed = {}) => {
  const files = { ...game, ...changed };
  return lintLensOrder({ files: Object.keys(files), read: (rel) => files[rel] });
};

test("L77 passes what looks after the lens has its place, by itself or through its parent", () => {
  assert.deepEqual(order(), []);
});

test("L77 finds whoever looks before the lens has its place", () => {
  const early = game["src/world/hoop.gd"].replace(
    "process_priority = LensWatch.AFTER_LENS",
    "pass # process_priority = LensWatch.AFTER_LENS",
  );
  const found = order({ "src/world/hoop.gd": early });
  assert.deepEqual(places(found), ["L77 src/world/hoop.gd:5", "L77 src/world/lamp.gd:3"]);
  assert.match(found[0].message, /stays solid/);
});

test("L77 reads both numbers, and says so when it cannot", () => {
  const low = "extends Node\nconst AFTER_LENS := 90\n";
  assert.deepEqual(places(order({ "src/world/lens_watch.gd": low })), [
    "L77 src/world/lens_watch.gd:2",
  ]);
  const later = "func setup():\n\tprocess_priority = 100\n";
  assert.deepEqual(places(order({ "src/presentation/presentation.gd": later })), [
    "L77 src/world/lens_watch.gd:2",
  ]);
  assert.deepEqual(
    places(
      order({
        "src/world/lens_watch.gd": "extends Node\n",
        "src/presentation/presentation.gd": "func setup():\n\tpass\n",
      }),
    ),
    ["L77 src/presentation/presentation.gd:1", "L77 src/world/lens_watch.gd:1"],
  );
});
