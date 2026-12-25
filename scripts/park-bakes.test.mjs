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
  for (const tool of [
    "park_bake",
    "park_feet_bake",
    "park_graph",
    "park_region_bake",
    "park_split_bake",
    "park_cliff_bake",
    "park_flora_seat",
  ]) {
    const text = `const TOOL_FILES := [\n\t"res://tools/${tool}.gd",\n\t"res://src/shared.gd",\n]\n`;
    write(`tools/${tool}.gd`, text);
    tools[tool] = sha(`${text}shared`);
  }
  write("src/shared.gd", "shared");
  for (const id of ["park_a", "park_b", "park_sinkhole"]) {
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
    if (id !== "park_sinkhole") continue;
    write(
      `${maps}/feet.json`,
      JSON.stringify({
        bake_json_sha256: sha(bake),
        stands_sha256: sha(""),
        tool_sha256: tools.park_feet_bake,
      }),
    );
    write(`${maps}/turned.bin`, "turned");
    write(
      `${maps}/turned.json`,
      JSON.stringify({
        bake_json_sha256: sha(bake),
        lining_sha256: "missing",
        tool_sha256: tools.park_split_bake,
        files: { "turned.bin": sha("turned") },
      }),
    );
    const cliffs = JSON.stringify({
      park_sha256: sha(layout),
      bake_json_sha256: sha(bake),
      turned_sha256: sha("turned"),
      tool_sha256: tools.park_cliff_bake,
    });
    write(`${maps}/cliffs.json`, cliffs);
    write(`${maps}/flora.json`, "[]");
    write(
      `${maps}/flora_seat.json`,
      JSON.stringify({
        park_sha256: sha(layout),
        cliffs_json_sha256: sha(cliffs),
        tool_sha256: tools.park_flora_seat,
        files: { "flora.json": sha("[]") },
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
    assert.equal(staleMaps(dir).length, 13);
  }));

test("a stamp's own file counts only for the parks that use that stamp", () =>
  withProject((dir, write) => {
    const reasons = () =>
      staleMaps(dir)
        .filter(({ tool }) => tool === "park_bake")
        .map((map) => [map.id, map.reasons]);
    const tool = `const TOOL_FILES := ["res://src/shared.gd"]\nconst STAMP_FILES := {\n\t"lay": "res://src/lay.gd",\n}\n`;
    write("tools/park_bake.gd", tool);
    write("src/lay.gd", "lay");
    const layout = (id, stamp) => {
      const text = JSON.stringify({ id, park_rows: [{ stamp }] });
      write(`src/world/park/${id}.json`, text);
      return sha(text);
    };
    const baked = (id, stamp, sum) =>
      write(
        `assets/park/${id}/bake.json`,
        JSON.stringify({ park_sha256: layout(id, stamp), tool_sha256: sum }),
      );
    baked("park_a", "lay", sha("sharedlay"));
    baked("park_b", "dune", sha("shared"));
    baked("park_sinkhole", "dune", sha("shared"));
    assert.deepEqual(reasons(), []);

    write("src/lay.gd", "lay, edited");
    const toolChanged = "tools/park_bake.gd or a file it uses changed";
    assert.deepEqual(reasons(), [["park_a", [toolChanged]]]);

    write("src/lay.gd", "lay");
    layout("park_b", "lay");
    assert.deepEqual(reasons(), [["park_b", ["park_b.json changed", toolChanged]]]);
  }));

test("editing one tool leaves the maps it does not make alone", () =>
  withProject((dir, write) => {
    const tool = readFileSync(path.join(dir, "tools/park_region_bake.gd"), "utf8");
    write("tools/park_region_bake.gd", `${tool}# edited\n`);
    assert.deepEqual(named(staleMaps(dir)), [
      "park_a park_region_bake",
      "park_b park_region_bake",
      "park_sinkhole park_region_bake",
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

test("a park whose walls are drawn as rock needs that rock and seated flora, and no other park does", () =>
  withProject((dir) => {
    rmSync(path.join(dir, "assets/park/park_sinkhole/cliffs.json"));
    assert.deepEqual(named(staleMaps(dir)), [
      "park_sinkhole park_cliff_bake",
      "park_sinkhole park_flora_seat",
    ]);
  }));

test("planted fault: a new lining or another cut of the squares marks the rock and the plants on it stale", () =>
  withProject((dir, write) => {
    write("assets/park/park_sinkhole/lining_cover.bin", "lining");
    assert.deepEqual(named(staleMaps(dir)), [
      "park_sinkhole park_split_bake",
      "park_sinkhole park_cliff_bake",
      "park_sinkhole park_flora_seat",
    ]);
    rmSync(path.join(dir, "assets/park/park_sinkhole/lining_cover.bin"));
    write("assets/park/park_sinkhole/turned.bin", "turned otherwise");
    assert.deepEqual(named(staleMaps(dir)), [
      "park_sinkhole park_split_bake",
      "park_sinkhole park_cliff_bake",
      "park_sinkhole park_flora_seat",
    ]);
  }));

test("an uncut park keeps the rock of the tool before, until that tool changes again or the park is cut", () =>
  withProject((dir, write) => {
    const maps = "assets/park/park_pit";
    const layout = JSON.stringify({ id: "park_pit", park_rows: [] });
    write("src/world/park/park_pit.json", layout);
    write(`${maps}/bake.json`, "{}");
    const note = { park_sha256: sha(layout), bake_json_sha256: sha("{}"), tool_sha256: "before" };
    write(`${maps}/cliffs.json`, JSON.stringify(note));
    const now = JSON.parse(
      readFileSync(path.join(dir, "assets/park/park_sinkhole/cliffs.json")),
    ).tool_sha256;
    const reasons = (...same) =>
      staleMaps(dir, ["park_pit"], { park_cliff_bake: same })
        .filter(({ tool }) => tool === "park_cliff_bake")
        .flatMap((map) => map.reasons)
        .filter((reason) => reason !== "the bake before it is rebuilt");
    assert.deepEqual(reasons({ was: "before", now }), []);
    assert.equal(reasons({ was: "before", now: "another" }).length, 2);
    assert.equal(reasons({ was: "older", now }).length, 2);
    assert.deepEqual(reasons({ was: "older", now }, { was: "before", now }), []);
    assert.equal(reasons({ was: "older", now }, { was: "before", now: "another" }).length, 2);
    write(`${maps}/turned.bin`, "turned");
    assert.equal(reasons({ was: "before", now }).length, 2);
  }));

test("a machine that moves makes the rounded ground stale, a new kind of litter does not", () =>
  withProject((dir, write) => {
    const props = (at, litter) =>
      write(
        "src/world/park/props/park_sinkhole.json",
        JSON.stringify({ templates: {}, litter, spots: [{ at, yaw_deg: 90 }] }),
      );
    props([1, -2.5], {});
    const file = path.join(dir, "assets/park/park_sinkhole/feet.json");
    const info = JSON.parse(readFileSync(file, "utf8"));
    write(
      "assets/park/park_sinkhole/feet.json",
      JSON.stringify({ ...info, stands_sha256: sha("100,-250,9000") }),
    );
    assert.deepEqual(staleMaps(dir), []);
    props([1, -2.5], { can: 3 });
    assert.deepEqual(staleMaps(dir), []);
    const moved = ["a machine of props/park_sinkhole.json or work_machine_rows.json moved"];
    props([1, -3], {});
    assert.equal(staleMaps(dir)[0].tool, "park_feet_bake");
    assert.deepEqual(staleMaps(dir)[0].reasons, moved);
    assert.equal(staleMaps(dir)[1].tool, "park_graph");
    props([1, -2.5], {});
    const works = { maps: { park_sinkhole: [{ at: [7, 8] }] } };
    write("src/presentation/work_machine_rows.json", JSON.stringify(works));
    assert.deepEqual(staleMaps(dir)[0].reasons, moved);
  }));

test("planted fault: changing cliffs, flora tool, or flora.json marks flora seating stale", () =>
  withProject((dir, write) => {
    const cliffsFile = path.join(dir, "assets/park/park_sinkhole/cliffs.json");
    write("assets/park/park_sinkhole/cliffs.json", `${readFileSync(cliffsFile, "utf8")} `);
    assert.deepEqual(named(staleMaps(dir)), ["park_sinkhole park_flora_seat"]);

    write("assets/park/park_sinkhole/cliffs.json", readFileSync(cliffsFile, "utf8").trimEnd());
    assert.deepEqual(staleMaps(dir), []);

    write("assets/park/park_sinkhole/flora.json", '[["deadgrass", 0, 0, 0, 1]]');
    assert.deepEqual(named(staleMaps(dir)), ["park_sinkhole park_flora_seat"]);
    assert.match(staleMaps(dir)[0].reasons.join(", "), /flora\.json/);

    write("assets/park/park_sinkhole/flora.json", "[]");
    const toolFile = path.join(dir, "tools/park_flora_seat.gd");
    write("tools/park_flora_seat.gd", `${readFileSync(toolFile, "utf8")}# edited\n`);
    assert.deepEqual(named(staleMaps(dir)), ["park_sinkhole park_flora_seat"]);
  }));

test("the real bake tools still name their source files where this script looks", () => {
  const sketch = path.join(REPO_ROOT, "sketches", "core-loop");
  assert.doesNotThrow(() => staleMaps(sketch, ["park_test", "park_dam"]));
});
