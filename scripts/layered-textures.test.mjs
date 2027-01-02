import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { KEEPER, lintLayeredTextures } from "./layered-textures.mjs";
import { walkEntries } from "./lib/fs-walk.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";

const layered = 'importer="2d_array_texture"\n';
const uid = (name) => `${layered}uid="uid://${name}"\n`;
const FEW = {
  imports: [
    { rel: "assets/rock_ah.webp.import", text: uid("c770rock") },
    { rel: "assets/iron_ah.webp.import", text: layered },
    { rel: "assets/flat.webp.import", text: 'importer="texture"\nuid="uid://c770flat"\n' },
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
  ["a load in single quotes", "var r = load('res://assets/rock_ah.webp')"],
  ["a load by uid", 'var r = load("uid://c770rock")'],
  ["a made one that nobody holds", "var stack := Texture2DArray.new()"],
])
  test(`L63 names ${what}`, () => assert.deepEqual(at([script(text)]), ["L63 src/a.gd:1"]));

test("L63 follows a constant, also one with places to fill in and one of another script", () => {
  const own = 'const ROCK := "res://assets/rock_ah.webp"\nvar r = load(ROCK)';
  const shape = 'const ANY := "res://assets/%s_ah.webp"\nvar r = load(ANY % id)';
  assert.deepEqual(at([script(own)]), ["L63 src/a.gd:2"]);
  assert.deepEqual(at([script(shape)]), ["L63 src/a.gd:2"]);
  assert.deepEqual(
    at([
      script('const ROCK := "res://assets/rock_ah.webp"'),
      script("var r = load(Other.ROCK)", "src/b.gd"),
    ]),
    ["L63 src/b.gd:1"],
  );
});

test("L63 follows a constant in single quotes or with a uid", () => {
  for (const written of ["'res://assets/rock_ah.webp'", '"uid://c770rock"'])
    assert.deepEqual(at([script(`const ROCK := ${written}\nvar r = load(ROCK)`)]), [
      "L63 src/a.gd:2",
    ]);
});

test("L63 asks the script behind the name, not one with a constant of the same name", () => {
  const third = script('const R := "res://assets/rock_ah.webp"', "src/third.gd");
  const flat = 'const R := "res://assets/flat.webp"';
  const other = script(flat, "src/other.gd");
  const preloaded = 'const Other := preload("res://src/other.gd")\nvar r = load(Other.R)';
  assert.deepEqual(at([other, third, script(preloaded)]), []);
  const named = script(`class_name Other\n${flat}`, "src/other.gd");
  assert.deepEqual(at([named, third, script("var r = load(Other.R)")]), []);
  assert.deepEqual(at([other, third, script(preloaded.replace("other.gd", "third.gd"))]), [
    "L63 src/a.gd:2",
  ]);
});

test("L63 names the second made one beside a held one", () => {
  const text =
    "func a():\n\tvar s := Texture2DArray.new()\n\tvar t: Texture2DArray = Texture2DArray.new()\n\tLayeredTextures.keep(name, s)";
  assert.deepEqual(at([script(text)]), ["L63 src/a.gd:3"]);
});

test("L63 stays silent where only running the script would tell the path", () => {
  assert.deepEqual(
    at([
      script('var path := "res://assets/rock_ah.webp"\nvar r = load(path)'),
      script('const ALL := ["res://assets/rock_ah.webp"]\nvar r = load(ALL[0])'),
      script('const BY := {"rock": "res://assets/rock_ah.webp"}\nvar r = load(BY.rock)'),
      script('var r = load("res://assets/" + "rock_ah.webp")'),
    ]),
    [],
  );
});

test("L63 names a material that brings a layered picture along, unless it stays for the whole run", () => {
  const material = (name) => ({
    rel: "assets/m.tres",
    text: `[gd_resource]\n[ext_resource type="CompressedTexture2DArray" path="res://assets/${name}" id="1"]`,
  });
  assert.deepEqual(at([], [material("rock_ah.webp")]), ["L63 assets/m.tres:2"]);
  assert.deepEqual(at([], [material("iron_ah.webp"), material("flat.webp")]), []);
});

test("L63 leaves the loader, a whole-run preload, a flat picture, a held one and a comment alone", () => {
  assert.deepEqual(
    at([
      script('var r := BackgroundLoads.scan("res://assets/rock_ah.webp")'),
      script('const I := preload("res://assets/iron_ah.webp")'),
      script('var f = load("res://assets/flat.webp")'),
      script('var f = load("uid://c770flat")'),
      script('# load("res://assets/rock_ah.webp")'),
      script('var known := ResourceLoader.exists("res://assets/rock_ah.webp")'),
      script("func a():\n\tvar s := Texture2DArray.new()\n\tLayeredTextures.keep(name, s)"),
      script("var r = load(path)", "src/core/background_loads.gd"),
    ]),
    [],
  );
});

test("L63 does not take the keep of the next function for this one", () => {
  const text =
    "func a():\n\tvar s := Texture2DArray.new()\n\nfunc b():\n\tLayeredTextures.keep(name, s)";
  assert.deepEqual(at([script(text)]), ["L63 src/a.gd:2"]);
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

test("L63 finds nothing in the game, and each planted fault", { skip: !existsSync(sketch) }, () => {
  const game = {
    imports: real(["assets"], /\.import$/),
    resources: real(["assets", "src"], /\.(?:tres|tscn)$/),
    scripts: real(["src"], /\.gd$/),
  };
  assert.deepEqual(lintLayeredTextures(game), []);
  // quirk: game.gd reaches this script by preloads, so a scan it preloads is read before the menu.
  const iron = game.scripts.find((file) => file.rel === "src/presentation/riveted_iron.gd");
  assert.doesNotMatch(iron.text, /preload\("[^"]+\/works_(?:ah|nr)\.webp"\)/);
  const plant = (list, rel, from, to) => {
    const files = game[list].map((file) =>
      file.rel === rel ? { ...file, text: file.text.replace(from, to) } : file,
    );
    assert.notDeepEqual(files, game[list], `${rel} holds ${from}`);
    return lintLayeredTextures({ ...game, [list]: files });
  };
  const surfaces = "res://assets/textures/surfaces/";
  for (const [list, rel, from, to, count] of [
    ["scripts", "src/presentation/trough_feet.gd", `${surfaces}works_ah`, `${surfaces}worn_ah`, 1],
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
