import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import {
  checkPreset,
  covered,
  filterList,
  openedFiles,
  rawLiterals,
  resolveLiterals,
  uncoveredFiles,
} from "./export-include-check.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const sketch = path.join(root, "sketches/core-loop");
const presetText = readFileSync(path.join(sketch, "export_presets.cfg"), "utf8");
const opened = openedFiles(sketch);

test("rawLiterals finds raw data names and skips resource names", () => {
  const source =
    'a("res://assets/park/%s/graph.bin")\nb(dir + "/ground.bin")\nc("x.glb")\nd("runs.ndjson")';
  assert.deepEqual(
    rawLiterals(source).map((item) => item.text),
    ["res://assets/park/%s/graph.bin", "/ground.bin", "runs.ndjson"],
  );
});

test("resolveLiterals maps %s paths and tails, skips user writes, reports a missing res:// file", () => {
  const files = ["assets/park/a/graph.bin", "assets/park/a/ground.bin", "assets/x.glb"];
  const found = resolveLiterals(
    [
      { text: "res://assets/park/%s/graph.bin", res: "assets/park/%s/graph.bin" },
      { text: "/ground.bin", res: null },
      { text: "runs.ndjson", res: null },
      { text: "res://nope/%s.bin", res: "nope/%s.bin" },
    ],
    files,
  );
  assert.deepEqual(found.files, ["assets/park/a/graph.bin", "assets/park/a/ground.bin"]);
  assert.deepEqual(found.unresolved, ["res://nope/%s.bin"]);
});

test("a pattern covers a file by Godot glob and an exclude beats nothing here", () => {
  assert.equal(covered("assets/park/a/graph.bin", ["assets/park/*/graph.bin"]), true);
  assert.equal(covered("assets/park/a/graph.bin", ["assets/park/*/ground.bin"]), false);
  assert.deepEqual(filterList('"a/*.bin, res://b/*"'), ["a/*.bin", "b/*"]);
  assert.deepEqual(
    uncoveredFiles({ files: ["tests/x.bin"], include: [], exclude: ["tests/*"] }),
    [],
  );
});

for (const name of ["Linux x64", "Linux x64 proof", "macOS"]) {
  test(`every raw file the game opens is in the "${name}" include filter`, () => {
    const { problems, files } = checkPreset({ sketch, presetText, presetName: name, opened });
    assert.ok(files.length >= 30, "the scan found " + files.length + " raw files");
    assert.deepEqual(problems, []);
  });
}

test("dropping the ground.bin pattern fails the check", () => {
  const broken = presetText.replaceAll("assets/park/*/ground.bin, ", "");
  assert.notEqual(broken, presetText);
  const { problems } = checkPreset({ sketch, presetText: broken, presetName: "Linux x64", opened });
  assert.ok(problems.length > 0);
  assert.ok(problems.every((line) => line.includes("/ground.bin ")));
});

test("dropping the surface.bin pattern fails the check for every park's surface", () => {
  const broken = presetText.replaceAll("assets/park/*/surface.bin, ", "");
  assert.notEqual(broken, presetText);
  const { problems } = checkPreset({ sketch, presetText: broken, presetName: "Linux x64", opened });
  assert.ok(problems.length >= 6);
  assert.ok(problems.every((line) => line.includes("/surface.bin ")));
});

test("an empty include filter fails for every park file", () => {
  const broken = presetText.replace(/^include_filter=.*$/gm, 'include_filter=""');
  const { problems } = checkPreset({ sketch, presetText: broken, presetName: "Linux x64", opened });
  assert.ok(problems.length >= 30);
});

test("no shipped preset packs dev, experimental, or the run recorder", () => {
  const recorder = readdirSync(path.join(sketch, "src/dev"))
    .filter((file) => file.startsWith("run_telemetry") && file.endsWith(".gd"))
    .map((file) => `src/dev/${file}`);
  assert.ok(recorder.includes("src/dev/run_telemetry.gd"));
  const excludedSamples = [
    ...recorder,
    "src/dev/dev_console.gd",
    "src/dev/pinball_toybox.tscn",
    "src/experimental/encounter_engine.gd",
    "assets/audio/experimental/sample.ogg",
  ];
  const names = [...presetText.matchAll(/^name="(.*)"$/gm)].map((found) => found[1]);
  const filters = [...presetText.matchAll(/^exclude_filter=(.*)$/gm)].map((found) => found[1]);
  assert.deepEqual(names, ["Linux x64", "Linux x64 proof", "macOS"]);
  assert.equal(filters.length, names.length);
  for (const [i, filter] of filters.entries())
    for (const file of excludedSamples)
      assert.ok(covered(file, filterList(filter)), `${names[i]} would pack ${file}`);
});

test("checkPreset falls back to openedFiles(sketch) when opened is omitted", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-export-include-"));
  try {
    mkdirSync(path.join(tmp, "src"), { recursive: true });
    mkdirSync(path.join(tmp, "assets/park/a"), { recursive: true });
    writeFileSync(
      path.join(tmp, "src/loader.gd"),
      'const PATH := "res://assets/park/%s/graph.bin"\n',
    );
    writeFileSync(path.join(tmp, "assets/park/a/graph.bin"), "ok");
    const cfg = (includeFilter) =>
      `[preset.0]\nname="Linux x64"\ninclude_filter="${includeFilter}"\nexclude_filter=""\n[preset.0.options]\n`;

    const ok = checkPreset({ sketch: tmp, presetText: cfg("assets/park/*/graph.bin") });
    assert.deepEqual(ok, { problems: [], files: ["assets/park/a/graph.bin"] });

    const missing = checkPreset({ sketch: tmp, presetText: cfg("") });
    assert.equal(missing.files.length, 1);
    assert.equal(missing.problems.length, 1);
    assert.ok(missing.problems[0].includes("assets/park/a/graph.bin "));
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("uncoveredFiles matches covered() across globs, case, excludes, and real sketch files", () => {
  const cases = [
    {
      files: [],
      include: ["assets/*.bin"],
      exclude: ["tests/*"],
    },
    {
      files: [
        "assets/park/a/graph.bin",
        "assets/park/a/GRAPH.BIN",
        "assets/park/ab/graph.bin",
        "assets/park/a/ground.bin",
        "tests/tmp.bin",
        "assets/other/data.csv",
      ],
      include: ["assets/park/?/graph.bin", "assets/other/*.txt"],
      exclude: ["tests/*"],
    },
    {
      files: opened.files,
      include: ["assets/park/*/graph.bin", "assets/park/*/surface.bin"],
      exclude: ["assets/park/w1_*/surface.bin", "tests/*"],
    },
  ];
  for (const { files, include, exclude } of cases) {
    const expected = files.filter((file) => !covered(file, exclude) && !covered(file, include));
    assert.deepEqual(uncoveredFiles({ files, include, exclude }), expected);
  }
});
