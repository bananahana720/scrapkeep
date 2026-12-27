import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import {
  checkPreset,
  checkPresets,
  covered,
  filterList,
  listProjectFiles,
  rawLiterals,
  resolveLiterals,
  uncoveredFiles,
} from "./export-include-check.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const sketch = path.join(root, "sketches/core-loop");
const presetText = readFileSync(path.join(sketch, "export_presets.cfg"), "utf8");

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
    const { problems, files } = checkPreset({ sketch, presetText, presetName: name });
    assert.ok(files.length >= 30, "the scan found " + files.length + " raw files");
    assert.deepEqual(problems, []);
  });
}

test("checkPresets shares one scan across presets and matches checkPreset", () => {
  const names = ["Linux x64", "Linux x64 proof", "macOS"];
  const batch = checkPresets(sketch, names, { presetText });
  assert.equal(batch.length, names.length);
  for (const entry of batch) {
    assert.ok(entry.files.length >= 30);
    assert.deepEqual(entry.problems, []);
  }
});

test("dropping the ground.bin pattern fails the check", () => {
  const broken = presetText.replaceAll("assets/park/*/ground.bin, ", "");
  assert.notEqual(broken, presetText);
  const { problems } = checkPreset({ sketch, presetText: broken, presetName: "Linux x64" });
  assert.ok(problems.length > 0);
  assert.ok(problems.every((line) => line.includes("/ground.bin ")));
});

test("dropping the surface.bin pattern fails the check for every park's surface", () => {
  const broken = presetText.replaceAll("assets/park/*/surface.bin, ", "");
  assert.notEqual(broken, presetText);
  const { problems } = checkPreset({ sketch, presetText: broken, presetName: "Linux x64" });
  assert.ok(problems.length >= 6);
  assert.ok(problems.every((line) => line.includes("/surface.bin ")));
});

test("an empty include filter fails for every park file", () => {
  const broken = presetText.replace(/^include_filter=.*$/gm, 'include_filter=""');
  const { problems } = checkPreset({ sketch, presetText: broken, presetName: "Linux x64" });
  assert.ok(problems.length >= 30);
});

function git(cwd, args) {
  return execFileSync("git", args, { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
}

test("git repo listing includes untracked local files and excludes locally deleted files", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "export-include-git-"));
  try {
    const repo = path.join(tmp, "repo");
    const sketchDir = path.join(repo, "sketches/core-loop");
    mkdirSync(path.join(sketchDir, "src"), { recursive: true });
    mkdirSync(path.join(sketchDir, "assets/park/a"), { recursive: true });
    writeFileSync(
      path.join(sketchDir, "src/load.gd"),
      'const DATA := "res://assets/park/a/kept.bin"\n',
    );
    writeFileSync(path.join(sketchDir, "assets/park/a/kept.bin"), "ok");
    writeFileSync(path.join(sketchDir, "assets/park/a/deleted.bin"), "bye");
    const cfg = [
      "[preset.0]",
      'name="Linux x64"',
      'include_filter="assets/park/*/kept.bin"',
      'exclude_filter=""',
      "[preset.0.options]",
    ].join("\n");
    writeFileSync(path.join(sketchDir, "export_presets.cfg"), cfg);

    git(repo, ["init"]);
    git(repo, ["config", "user.email", "test@example.com"]);
    git(repo, ["config", "user.name", "Test"]);
    git(repo, ["add", "."]);
    git(repo, ["commit", "-m", "init"]);

    rmSync(path.join(sketchDir, "assets/park/a/deleted.bin"));
    writeFileSync(path.join(sketchDir, "assets/park/a/untracked.bin"), "new");

    const listed = listProjectFiles(sketchDir);
    assert.ok(listed.includes("assets/park/a/kept.bin"));
    assert.ok(listed.includes("assets/park/a/untracked.bin"));
    assert.ok(!listed.includes("assets/park/a/deleted.bin"));

    const [{ problems, files }] = checkPresets(sketchDir, ["Linux x64"], { presetText: cfg });
    assert.deepEqual(files, ["assets/park/a/kept.bin"]);
    assert.deepEqual(problems, [
      "assets/park/a/untracked.bin is baked data under assets/ but no include_filter pattern covers it",
    ]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("git sparse checkout still includes sparse-excluded tracked .bin files", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "export-include-sparse-"));
  try {
    const origin = path.join(tmp, "origin");
    const clone = path.join(tmp, "clone");
    const originSketch = path.join(origin, "sketches/core-loop");
    mkdirSync(path.join(originSketch, "src"), { recursive: true });
    mkdirSync(path.join(originSketch, "assets/park/a"), { recursive: true });
    writeFileSync(
      path.join(originSketch, "src/load.gd"),
      'const DATA := "res://assets/park/a/ground.bin"\n',
    );
    writeFileSync(path.join(originSketch, "assets/park/a/ground.bin"), "baked");
    const cfg = [
      "[preset.0]",
      'name="Linux x64"',
      'include_filter="assets/park/*/ground.bin"',
      'exclude_filter=""',
      "[preset.0.options]",
    ].join("\n");
    writeFileSync(path.join(originSketch, "export_presets.cfg"), cfg);

    git(origin, ["init"]);
    git(origin, ["config", "user.email", "test@example.com"]);
    git(origin, ["config", "user.name", "Test"]);
    git(origin, ["add", "."]);
    git(origin, ["commit", "-m", "init"]);

    git(tmp, ["clone", "--no-checkout", origin, clone]);
    git(clone, ["sparse-checkout", "init", "--cone"]);
    git(clone, ["sparse-checkout", "set", "sketches/core-loop/src"]);
    git(clone, ["checkout"]);

    const cloneSketch = path.join(clone, "sketches/core-loop");
    const listed = listProjectFiles(cloneSketch);
    assert.ok(listed.includes("assets/park/a/ground.bin"));
    const [{ problems, files }] = checkPresets(cloneSketch, ["Linux x64"], {
      presetText: cfg,
      preloadedSrcFiles: [
        { rel: "src/load.gd", text: 'const DATA := "res://assets/park/a/ground.bin"\n' },
      ],
    });
    assert.deepEqual(files, ["assets/park/a/ground.bin"]);
    assert.deepEqual(problems, []);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("listProjectFiles falls back to walkFiles outside a git repo and skips .godot", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "export-include-nongit-"));
  try {
    mkdirSync(path.join(tmp, "src"), { recursive: true });
    mkdirSync(path.join(tmp, "assets/park/a"), { recursive: true });
    mkdirSync(path.join(tmp, ".godot/imported"), { recursive: true });
    writeFileSync(
      path.join(tmp, "src/load.gd"),
      'const DATA := "res://assets/park/a/ground.bin"\n',
    );
    writeFileSync(path.join(tmp, "assets/park/a/ground.bin"), "baked");
    writeFileSync(path.join(tmp, ".godot/imported/ignored.bin"), "cache");
    const cfg = [
      "[preset.0]",
      'name="Linux x64"',
      'include_filter="assets/park/*/ground.bin"',
      'exclude_filter=""',
      "[preset.0.options]",
    ].join("\n");
    writeFileSync(path.join(tmp, "export_presets.cfg"), cfg);

    const listed = listProjectFiles(tmp);
    assert.ok(listed.includes("src/load.gd"));
    assert.ok(listed.includes("assets/park/a/ground.bin"));
    assert.ok(!listed.some((rel) => rel.startsWith(".godot/")));

    const [{ problems, files }] = checkPresets(tmp, ["Linux x64"], { presetText: cfg });
    assert.deepEqual(files, ["assets/park/a/ground.bin"]);
    assert.deepEqual(problems, []);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});
