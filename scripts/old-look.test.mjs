import assert from "node:assert/strict";
import test from "node:test";
import { flatMaterials, lintOldLook, outlineUses, wordStamps } from "./old-look.mjs";

test("every draw of the ink outline through any name is found", () => {
  const text =
    'const Lines := preload("res://src/presentation/ink_outline.gd")\nfunc f(n):\n\tLines.apply(n, "enemy")\n\tif Lines.enabled:\n\t\tn.next_pass = Lines.ink("boss")\n# Lines.apply(n)\n';
  assert.equal(outlineUses(text).length, 2);
  assert.equal(outlineUses("func f(n):\n\tOther.apply(n)\n").length, 0);
});

test("a material without any picture is flat, a textured one is not", () => {
  const flat = "func a():\n\tvar m := StandardMaterial3D.new()\n\tm.albedo_color = Color.WHITE\n";
  const textured = "func b():\n\tvar m := StandardMaterial3D.new()\n\tm.albedo_texture = T\n";
  const later = `${flat}func c(m):\n\tm.normal_texture = T\n`;
  assert.equal(flatMaterials(flat).length, 1);
  assert.equal(flatMaterials(textured).length, 0);
  assert.equal(flatMaterials(later).length, 1);
  assert.equal(flatMaterials("\tview.material_override = StandardMaterial3D.new()\n").length, 1);
});

test("a shouted word in a world row or a stamp is found, a plain caption is not", () => {
  const rows =
    'const R := {"a": {"word": "KLANG!"}, "b": {"word": "Live current"}, "c": {"word": ""}}\n';
  assert.equal(wordStamps(rows, "src/core/x.gd").length, 1);
  assert.equal(wordStamps(rows, "src/ui/keys.gd").length, 0);
  const stamp =
    'const W := preload("res://src/presentation/world_fx/world_fx_word.gd")\nfunc f():\n\tW.stamp(self, w, at)\n';
  assert.equal(wordStamps(stamp, "src/a.gd").length, 1);
});

test("only game code is read, and each finding names its rule and line", () => {
  const read = () => "\n\tvar m := StandardMaterial3D.new()\n";
  assert.deepEqual(lintOldLook(["tests/a_test.gd", "tools/b.gd", "src/c.tres"], read), []);
  assert.deepEqual(
    lintOldLook(["src/c.gd"], read).map(({ rule, line }) => `${rule}:${line}`),
    ["L46:2"],
  );
});
