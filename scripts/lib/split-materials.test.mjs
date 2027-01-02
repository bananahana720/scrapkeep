import assert from "node:assert/strict";
import {
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  realpathSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { LIST, materialFiles, stageProject, writeWholeList } from "./split-materials.mjs";

const CODE = `code = "shader_type spatial;

[not_a_block]
[another id=\\"9\\"]

void fragment() {}
"`;
const EXT = {
  shader: '[ext_resource type="Shader" uid="uid://s" path="res://shared.gdshader" id="shader"]',
  image: '[ext_resource type="Texture2D" path="res://image.png" id="image"]',
};
const SUB = {
  inner: `[sub_resource type="Shader" id="inner"]\n${CODE}`,
  pass: '[sub_resource type="ShaderMaterial" id="pass"]\nshader = ExtResource("shader")\nglow = 2.0',
  first:
    '[sub_resource type="ShaderMaterial" id="first"]\nshader = SubResource("inner")\nnext_pass = SubResource("pass")\nshader_parameter/image = ExtResource("image")',
  second:
    '[sub_resource type="ShaderMaterial" id="second"]\nshader = ExtResource("shader")\nglow = 1.0',
  third: '[sub_resource type="StandardMaterial3D" id="third"]\nroughness = 0.5',
};
const listOf = (materials, { ext = Object.values(EXT), sub = Object.values(SUB) } = {}) =>
  [
    '[gd_resource type="Resource" format=4]',
    ext.join("\n"),
    ...sub,
    `[resource]\nmaterials = [${materials.map((id) => `SubResource("${id}")`).join(", ")}]\n`,
  ].join("\n\n");
const matches = (text, pattern) => [...text.matchAll(pattern)].map((match) => match.slice(1));

test("each material becomes a complete file", () => {
  const texts = [...materialFiles(listOf(["first", "second", "third"])).values()];
  assert.equal(texts.length, 3);
  const [first, second, third] = texts;
  for (const text of texts) {
    const defined = matches(text, /^\[(ext|sub)_resource .* id="([^"]+)"\]$/gm);
    const named = matches(text, /\b(Ext|Sub)Resource\("([^"]+)"\)/g);
    const keys = defined.map(([kind, id]) => `${kind}:${id}`);
    const used = named.map(([kind, id]) => `${kind.toLowerCase()}:${id}`);
    assert.equal(new Set(keys).size, keys.length);
    assert.deepEqual([...new Set(used)].sort(), keys.sort());
    assert.equal(matches(text, /^(\[resource\])$/gm).length, 1);
  }
  assert.match(first, /^\[gd_resource type="ShaderMaterial" format=4\]\n/);
  assert.ok(first.includes(CODE));
  assert.ok(first.includes('uid="uid://s" path="res://shared.gdshader"'));
  assert.ok(first.includes('path="res://image.png"'));
  assert.match(
    first,
    /\n\[resource\]\nshader = Sub.*\nnext_pass = Sub.*\nshader_parameter\/image = Ext.*\n$/,
  );
  const id = (text, pattern) => pattern.exec(text)[1];
  const pass = id(first, /type="ShaderMaterial" id="([^"]+)"/);
  const inner = id(first, /type="Shader" id="([^"]+)"/);
  assert.ok(
    first.includes(`\nshader = SubResource("${inner}")\nnext_pass = SubResource("${pass}")`),
  );
  assert.ok(first.indexOf('"res://shared.gdshader"') < first.indexOf("glow = 2.0"));
  assert.match(second, /shared\.gdshader[^]*\[resource\]\nshader = Ext.*\nglow = 1\.0\n$/);
  assert.equal(
    third,
    '[gd_resource type="StandardMaterial3D" format=4]\n\n[resource]\nroughness = 0.5\n',
  );
});

test("another material or other ids leave a file's name and text alone", () => {
  const before = [...materialFiles(listOf(["first", "second"]))];
  assert.deepEqual([...materialFiles(listOf(["third", "first", "second"]))].slice(1), before);
  const renamed = Object.keys({ ...EXT, ...SUB }).reduce(
    (text, id, i) => text.replaceAll(`"${id}"`, `"new_${9 - i}"`),
    listOf(["first", "second"]),
  );
  assert.deepEqual([...materialFiles(renamed)], before);
});

test("a list with a missing part or no materials throws", () => {
  const without = (id) => ({ sub: Object.values(SUB).filter((block) => block !== SUB[id]) });
  assert.throws(() => materialFiles(listOf(["first", "gone"])), /names Sub:gone/);
  assert.throws(() => materialFiles(listOf(["first"], without("inner"))), /names Sub:inner/);
  assert.throws(() => materialFiles(listOf(["first"], { ext: [EXT.image] })), /names Ext:shader/);
  const outside = listOf(["first"]).replace('SubResource("first")', 'ExtResource("gone")');
  assert.throws(() => materialFiles(outside), /names Ext:gone/);
  assert.throws(() => materialFiles(listOf([])), /lists no materials/);
});

test("the staged project is links and made files, and the project stays as it was", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "split-materials-"));
  try {
    const project = path.join(root, "project");
    const staging = path.join(root, "staging");
    const own = ["project.godot", "assets/own.cfg"];
    const linked = ["main.tscn", "scenes/a.tscn", "assets/b.png", "assets/generated/c.tres"];
    const text = listOf(["first", "second"]);
    const files = {
      ...Object.fromEntries([...own, ...linked].map((rel) => [rel, rel])),
      [LIST]: text,
    };
    for (const [rel, content] of Object.entries(files)) {
      mkdirSync(path.dirname(path.join(project, rel)), { recursive: true });
      writeFileSync(path.join(project, rel), content);
    }
    const tree = () => readdirSync(project, { recursive: true }).sort();
    const before = tree();
    const made = stageProject(project, staging, own);
    assert.deepEqual(tree(), before);
    for (const [rel, content] of Object.entries(files))
      assert.equal(readFileSync(path.join(project, rel), "utf8"), content);
    for (const rel of [...own, LIST]) assert.ok(!existsSync(path.join(staging, rel)), rel);
    for (const rel of linked)
      assert.equal(realpathSync(path.join(staging, rel)), realpathSync(path.join(project, rel)));
    const folder = LIST.replace(".tres", "");
    const wanted = [...materialFiles(text)].map(([name, content]) => [
      `${folder}/${name}`,
      content,
    ]);
    assert.deepEqual([...made], wanted);
    assert.equal(readdirSync(path.join(staging, folder)).length, wanted.length);
    for (const [rel, content] of made) {
      assert.ok(lstatSync(path.join(staging, rel)).isFile());
      assert.equal(readFileSync(path.join(staging, rel), "utf8"), content);
    }
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("an export takes the list the engine just made, or stops", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "whole-list-"));
  try {
    const out = path.join(dir, "whole.tres");
    const engine = (said, { status = 0, writes = true } = {}) => ({
      binary: "godot",
      project: dir,
      env: {},
      out,
      run: (_binary, args) => {
        if (writes) writeFileSync(args.at(-1).replace("--out=", ""), listOf(["third"]));
        return { status, stdout: said, stderr: "" };
      },
    });
    assert.equal(writeWholeList(engine("CODE_MATERIALS count=1 error=0\n")), 1);
    const staging = path.join(dir, "staging");
    mkdirSync(path.join(dir, path.dirname(LIST)), { recursive: true });
    writeFileSync(path.join(dir, LIST), listOf(["first", "second"]));
    assert.equal(stageProject(dir, staging, [], out).size, 1);
    const good = "CODE_MATERIALS count=1 error=0\n";
    for (const bad of [
      engine(good, { status: 1 }),
      engine("CODE_MATERIALS count=1 error=7\n"),
      engine(`SHADER ERROR: no\n${good}`),
    ])
      assert.throws(() => writeWholeList(bad), /was not made/);
    rmSync(out);
    assert.throws(() => writeWholeList(engine(good, { writes: false })), /was not made/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
