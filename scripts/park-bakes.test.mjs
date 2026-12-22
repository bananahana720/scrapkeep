import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { staleMaps } from "./park-bakes.mjs";

const sha = (text) => createHash("sha256").update(text).digest("hex");

function withProject(run) {
  const dir = mkdtempSync(path.join(tmpdir(), "park-bakes-test-"));
  try {
    run(dir, fill(dir));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function fill(dir) {
  const write = (name, text) => {
    mkdirSync(path.dirname(path.join(dir, name)), { recursive: true });
    writeFileSync(path.join(dir, name), text);
  };
  const tools = {};
  for (const tool of ["park_bake", "park_graph", "park_region_bake", "park_cliff_bake"]) {
    const text = `const TOOL_FILES := [\n\t"res://tools/${tool}.gd",\n\t"res://src/shared.gd",\n]\n`;
    write(`tools/${tool}.gd`, text);
    tools[tool] = sha(`${text}shared`);
  }
  write("src/shared.gd", "shared");
  for (const id of ["park_a", "park_b", "park_pit"]) {
    const layout = `{"id": "${id}"}`;
    write(`src/world/park/${id}.json`, layout);
    const maps = `assets/park/${id}`;
    write(`${maps}/ground.bin`, "ground");
    write(`${maps}/graph.bin`, "graph");
    write(`${maps}/region_0.bin`, "region");
    const bake = JSON.stringify({
      park_sha256: sha(layout),
      tool_sha256: tools.park_bake,
      files: { "ground.bin": sha("ground") },
    });
    write(`${maps}/bake.json`, bake);
    write(
      `${maps}/graph.json`,
      JSON.stringify({
        park_sha256: sha(layout),
        bake_sha256: sha(bake),
        graph_sha256: sha("graph"),
        tool_sha256: tools.park_graph,
      }),
    );
    write(
      `${maps}/terrain3d_bake.json`,
      JSON.stringify({
        park_sha256: sha(layout),
        bake_json_sha256: sha(bake),
        tool_sha256: tools.park_region_bake,
        files: { "region_0.bin": sha("region") },
      }),
    );
    if (id !== "park_pit") continue;
    write(
      `${maps}/cliffs.json`,
      JSON.stringify({
        park_sha256: sha(layout),
        bake_json_sha256: sha(bake),
        tool_sha256: tools.park_cliff_bake,
      }),
    );
  }
  return write;
}

const named = (stale) => stale.map(({ id, tool }) => `${id} ${tool}`);

test("maps made from the current layouts and tools are up to date", () => {
  withProject((dir) => assert.deepEqual(staleMaps(dir), []));
});

test("editing one layout makes that park's maps stale, in the order they must be rebuilt", () =>
  withProject((dir, write) => {
    write("src/world/park/park_b.json", '{"id": "park_b", "moved": true}');
    assert.deepEqual(named(staleMaps(dir)), [
      "park_b park_bake",
      "park_b park_graph",
      "park_b park_region_bake",
    ]);
  }));

test("editing a file two tools share makes every park stale", () =>
  withProject((dir, write) => {
    write("src/shared.gd", "shared, edited");
    assert.equal(staleMaps(dir).length, 10);
  }));

test("editing one tool leaves the maps it does not make alone", () =>
  withProject((dir, write) => {
    const tool = readFileSync(path.join(dir, "tools/park_region_bake.gd"), "utf8");
    write("tools/park_region_bake.gd", `${tool}# edited\n`);
    assert.deepEqual(named(staleMaps(dir)), [
      "park_a park_region_bake",
      "park_b park_region_bake",
      "park_pit park_region_bake",
    ]);
  }));

test("a damaged or missing map file is stale, and a rebuilt bake takes the later maps with it", () =>
  withProject((dir, write) => {
    write("assets/park/park_a/region_0.bin", "torn");
    assert.deepEqual(named(staleMaps(dir)), ["park_a park_region_bake"]);
    rmSync(path.join(dir, "assets/park/park_b/ground.bin"));
    assert.deepEqual(named(staleMaps(dir, ["park_b"])), [
      "park_b park_bake",
      "park_b park_graph",
      "park_b park_region_bake",
    ]);
  }));

test("a park whose walls are drawn as rock needs that rock, and no other park does", () =>
  withProject((dir) => {
    rmSync(path.join(dir, "assets/park/park_pit/cliffs.json"));
    assert.deepEqual(named(staleMaps(dir)), ["park_pit park_cliff_bake"]);
  }));

test("the real bake tools still name their source files where this script looks", () => {
  const sketch = path.join(REPO_ROOT, "sketches", "core-loop");
  assert.doesNotThrow(() => staleMaps(sketch, ["park_test"]));
});
