import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { KEEPER, lintLayeredTextures } from "./layered-textures.mjs";
import { walkEntries } from "./lib/fs-walk.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";

const layered = 'importer="2d_array_texture"\n';
const FEW = {
  imports: [
    { rel: "assets/rock_ah.webp.import", text: layered },
    { rel: "assets/iron_ah.webp.import", text: layered },
    { rel: "assets/flat.webp.import", text: 'importer="texture"\n' },
  ],
  keeper: {
    rel: KEEPER,
    text: 'const WHOLE_RUN: Array[String] = [\n\t"res://assets/iron_ah.webp",\n]\n',
  },
};
const at = (scripts, resources = []) =>
  lintLayeredTextures({
    imports: FEW.imports,
    resources,
    scripts: [FEW.keeper, ...scripts],
  }).map(({ rule, rel, line }) => `${rule} ${rel}:${line}`);
const script = (text, rel = "src/a.gd") => ({ rel, text });

for (const [what, text] of [
  ["a preload", 'const R := preload("res://assets/rock_ah.webp")'],
  ["a load", 'var r = load("res://assets/rock_ah.webp")'],
  ["a load through the engine's class", 'var r = ResourceLoader.load("res://assets/rock_ah.webp")'],
  ["a load of a whole-run picture", 'var r = load("res://assets/iron_ah.webp")'],
  ["a made one that nobody holds", "var stack := Texture2DArray.new()"],
])
  test(`L61 names ${what}`, () => assert.deepEqual(at([script(text)]), ["L61 src/a.gd:1"]));

test("L61 follows a constant, also one with places to fill in and one of another script", () => {
  const own = 'const ROCK := "res://assets/rock_ah.webp"\nvar r = load(ROCK)';
  const shape = 'const ANY := "res://assets/%s_ah.webp"\nvar r = load(ANY % id)';
  assert.deepEqual(at([script(own)]), ["L61 src/a.gd:2"]);
  assert.deepEqual(at([script(shape)]), ["L61 src/a.gd:2"]);
  assert.deepEqual(
    at([
      script('const ROCK := "res://assets/rock_ah.webp"'),
      script("var r = load(Other.ROCK)", "src/b.gd"),
    ]),
    ["L61 src/b.gd:1"],
  );
});

test("L61 names a material that brings a layered picture along, unless it stays for the whole run", () => {
  const material = (name) => ({
    rel: "assets/m.tres",
    text: `[gd_resource]\n[ext_resource type="CompressedTexture2DArray" path="res://assets/${name}" id="1"]`,
  });
  assert.deepEqual(at([], [material("rock_ah.webp")]), ["L61 assets/m.tres:2"]);
  assert.deepEqual(at([], [material("iron_ah.webp"), material("flat.webp")]), []);
});

test("L61 leaves the loader, a whole-run preload, a flat picture, a held one and a comment alone", () => {
  assert.deepEqual(
    at([
      script('var r := BackgroundLoads.scan("res://assets/rock_ah.webp")'),
      script('const I := preload("res://assets/iron_ah.webp")'),
      script('var f = load("res://assets/flat.webp")'),
      script('# load("res://assets/rock_ah.webp")'),
      script('var known := ResourceLoader.exists("res://assets/rock_ah.webp")'),
      script("func a():\n\tvar s := Texture2DArray.new()\n\tLayeredTextures.keep(name, s)"),
      script("var r = load(path)", "src/core/background_loads.gd"),
    ]),
    [],
  );
});

test("L61 does not take the keep of the next function for this one", () => {
  const text =
    "func a():\n\tvar s := Texture2DArray.new()\n\nfunc b():\n\tLayeredTextures.keep(name, s)";
  assert.deepEqual(at([script(text)]), ["L61 src/a.gd:2"]);
});

const sketch = path.join(REPO_ROOT, "sketches", "core-loop");
const real = (folders, ending) =>
  folders.flatMap((folder) =>
    walkEntries(path.join(sketch, folder))
      .filter((entry) => !entry.dir && ending.test(entry.rel))
      .map((entry) => ({
        rel: path.posix.join(folder, entry.rel.split(path.sep).join("/")),
        text: readFileSync(entry.full, "utf8"),
      })),
  );

test("L61 finds nothing in the game, and each planted fault", { skip: !existsSync(sketch) }, () => {
  const game = {
    imports: real(["assets"], /\.import$/),
    resources: real(["assets", "src"], /\.(?:tres|tscn)$/),
    scripts: real(["src"], /\.gd$/),
  };
  assert.deepEqual(lintLayeredTextures(game), []);
  const plant = (list, rel, from, to) => {
    const files = game[list].map((file) =>
      file.rel === rel ? { ...file, text: file.text.replace(from, to) } : file,
    );
    assert.notDeepEqual(files, game[list], `${rel} holds ${from}`);
    return lintLayeredTextures({ ...game, [list]: files });
  };
  const surfaces = "res://assets/textures/surfaces/";
  for (const [list, rel, from, to, count] of [
    ["scripts", "src/presentation/riveted_iron.gd", `${surfaces}works_ah`, `${surfaces}worn_ah`, 1],
    ["scripts", "src/core/worn_paint.gd", "BackgroundLoads.scan(", "load(", 1],
    [
      "scripts",
      "src/presentation/mind_surfaces.gd",
      "BackgroundLoads.scan(AH_PATH",
      "load(AH_PATH",
      1,
    ],
    [
      "scripts",
      "src/presentation/world_surface.gd",
      "BackgroundLoads.scan(path)",
      'load(STACK % [id, "ah"])',
      1,
    ],
    ["scripts", "src/presentation/far_land.gd", "LayeredTextures.keep(", "print(", 1],
    [
      "resources",
      "assets/park/weir_apron.tres",
      `${surfaces}works_ah`,
      `${surfaces}world_one_ah`,
      1,
    ],
  ])
    assert.equal(plant(list, rel, from, to).length, count, `${rel}: ${to}`);
});
