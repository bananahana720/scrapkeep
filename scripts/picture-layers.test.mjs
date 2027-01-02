import assert from "node:assert/strict";
import test from "node:test";
import { KEEPER, lintPictureLayers } from "./picture-layers.mjs";
import { maskGdStringsAndComments } from "./sketch-lint.mjs";

const all = (text, rel = "src/world/a.gd") =>
  lintPictureLayers([rel], () => text, maskGdStringsAndComments);
const found = (text, rel) => all(text, rel).map((item) => item.line);

test("L82 finds a change of a view's layers in every way it can be written", () => {
  for (const line of [
    "view.layers = 0",
    "view.layers=0",
    "view.layers |= SHADED",
    "view.layers &= ~2",
    "view.layers ^= 4",
    "(view as MeshInstance3D).layers = 1",
    "feet[i].layers = 1 if i > 0 else 0",
    "row.mesh.layers = row.layers",
    "self.layers = 2",
    "layers = 2",
    "layers |= 2",
    "if far: layers = 0",
    "if far: view.layers = 0",
    "view.set_layer_mask(0)",
    "view.set_layer_mask_value(3, true)",
    "view.set_layer_mask.call_deferred(0)",
    'view.set("layers", 0)',
    'view.set(&"layers", 0)',
    "view.set_deferred('layers', 0)",
    'view.call("set_layer_mask", 0)',
    "RenderingServer.instance_set_layer_mask(view.get_instance(), 0)",
    "RenderingServer.instance_set_layer_mask(drawn, 0)",
    'tween.tween_property(view, "layers", 0, 0.2)',
    'create_tween().tween_property(row[0].at(1, 2), ^"layers", 0, 0.2)',
    'view.propagate_call("set_layer_mask", [0])',
    'view.propagate_call("set_layer_mask_value", [3, true])',
    'view.propagate_call("set", ["layers", 0])',
    'get_tree().call_group("crew", "set_layer_mask", 0)',
    'get_tree().set_group("crew", "layers", 0)',
    'get_tree().set_group_flags(0, "crew", "layers", 0)',
    'get_tree().call_group("crew", "set", "layers", 0)',
    'Callable(view, "set_layer_mask").call(0)',
    'view.set.call_deferred("layers", 0)',
    "view.layers \\\n\t\t= 0",
    "view.layers = \\\n\t\t0",
    'view.set(\n\t\t"layers",\n\t\t0\n\t)',
    'tween.tween_property(\n\t\tview, # the crate\n\t\t"layers", 0, 0.2)',
    "RenderingServer.instance_set_layer_mask(\n\t\tdrawn, 0)",
  ])
    assert.deepEqual(found(`extends MeshInstance3D\nfunc f():\n\t${line}\n`), [3], line);
});

test("L82 passes what reads layers, goes through PictureLayers or only speaks of them", () => {
  for (const line of [
    "PictureLayers.put(view, view.layers | SHADED)",
    "PictureLayers.draw(view, 0)",
    "if view.layers == 0:",
    "if view.layers != 0 and view.layers <= 4:",
    'var rec := {"layers": view.layers}',
    "rec.layers[n] = {}",
    'view.set_meta("drawn_layers", view.layers)',
    "body.collision_layer = 0",
    "body.set_collision_layer_value(3, true)",
    "# view.layers = 0",
    'print("view.layers = 0")',
    "print('say set(\"layers\", 0)')",
    'tween.tween_property(label, "text", "layers", 0.2)',
    'view.propagate_call("set_process", [false])',
    'var told := {"layers": 1, "mask": 2}',
  ])
    assert.deepEqual(found(`func f():\n\t${line}\n`), [], line);
  assert.deepEqual(found("func put(view):\n\tview.layers = 0\n", KEEPER), []);
  for (const rel of ["tests/a_test.gd", "tools/qa/a.gd"])
    assert.deepEqual(found("func f():\n\tview.layers = 0\n", rel), [2], rel);
});

test("L82 tells a view's [\"layers\"] from a dictionary's by what the script says it is", () => {
  const set = (head) => `func f(${head}\n\tit["layers"] = 0\n`;
  for (const head of [
    "it: MeshInstance3D):",
    "):\n\tvar it: Node3D = pick()",
    "):\n\tvar it := MeshInstance3D.new()",
    "):\n\tvar it = row[0] as GeometryInstance3D",
    '):\n\tvar it = find_child("Body", true, false)',
    "):\n\tvar it = $Body",
    "):\n\tfor it: VisualInstance3D in all: pass",
    '):\n\tfor it in art.find_children("*", "MeshInstance3D", true, false):\n\t\tpass',
  ])
    assert.equal(found(set(head)).length, 1, head);
  for (const head of [
    "it: Dictionary):",
    "it):",
    "):\n\tvar it := {}",
    "):\n\tvar it: Dictionary[String, int] = {}",
    "):\n\tvar it = rows[0]",
    '):\n\tvar it = body.get_child(0).get_meta("row")',
    "):\n\tfor it in rows:\n\t\tpass",
  ])
    assert.deepEqual(found(set(head)), [], head);
  for (const line of [
    '(row[0] as MeshInstance3D)["layers"] |= 2',
    'self["layers"] = 2',
    '$Body["layers"] = 2',
    'get_child(0)["layers"] = 2',
  ])
    assert.deepEqual(found(`func f():\n\t${line}\n`), [2], line);
  for (const line of ['rows[0]["layers"] = 2', 'rec.hull["layers"] = 2', 'if view["layers"] == 2:'])
    assert.deepEqual(found(`func f(view: Node3D):\n\t${line}\n`), [], line);
  assert.deepEqual(found('var it: MeshInstance3D\nfunc f():\n\tit["layers"] = 0\n'), [3]);
  assert.deepEqual(found('func f(it: Dictionary):\n\tit.set("layers", 0)\n'), []);
  assert.deepEqual(found("func f():\n\tg({\n\t\tlayers = 2,\n\t})\n"), []);
});

test("L82 leaves a variable called layers alone, but only where it is one", () => {
  for (const text of [
    "func f(all: Array, layers: Array) -> void:\n\tif all:\n\t\tlayers = []\n",
    "func f(\n\tall: Array,\n\tlayers: Array\n) -> void:\n\tlayers = []\n",
    "func f():\n\tvar layers := []\n\tlayers = [1]\n",
    "var layers: Array = []\nfunc f():\n\tlayers = [1]\n",
    "func f():\n\tvar g := func(layers: int):\n\t\tlayers = 1\n",
    "func f(layers: int):\n\tvar g := func(n: int):\n\t\tlayers = n\n",
  ])
    assert.deepEqual(found(text), [], text);
  const next = "func f(layers: int):\n\tlayers = 1\n\nfunc g():\n\tlayers = 1\n";
  assert.deepEqual(found(next), [5]);
  assert.deepEqual(found("func f(layers: int):\n\tview.layers = layers\n"), [2]);
});

test("L82 lets near_lens.gd set the mask of the line it has just made, and nothing else", () => {
  const lens = "src/combat/near_lens.gd";
  const set = (what) => `func f():\n\tRenderingServer.instance_set_layer_mask(${what}, 0)\n`;
  assert.deepEqual(found(set("drawn"), lens), []);
  assert.deepEqual(found(set("part.get_instance()"), lens), [2]);
});

test("L82 says what to write instead, where it comes from and why, and takes no baseline", () => {
  const [put] = all("func f():\n\tview.layers = 0\n");
  const [draw] = all("func f():\n\tRenderingServer.instance_set_layer_mask(a, 0)\n");
  assert.match(put.message, /PictureLayers\.put\(view, layers\)/);
  assert.match(draw.message, /PictureLayers\.draw\(view, layers\)/);
  for (const { rule, message, unconditional } of [put, draw]) {
    assert.equal(rule, "L82");
    assert.match(message, /freed memory.*preload\("res:\/\/src\/core\/picture_layers\.gd"\)/);
    assert.equal(unconditional, true);
  }
});
