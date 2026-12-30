import assert from "node:assert/strict";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import {
  bareCover,
  heightAt,
  measureLining,
  measureLinings,
  offGround,
  readGround,
  readTriangles,
  readTrianglesFlat,
  readTurned,
} from "./lib/linings.mjs";
import { parkIds } from "./park-bakes.mjs";

const SKETCH = path.join(REPO_ROOT, "sketches", "core-loop");
const SIDE = 801;

test("a cell of the ground is two triangles that meet between its +x and its +z corner, a turned one between the others", () => {
  const ground = new Float32Array(SIDE * SIDE);
  ground[SIDE + 1] = 4;
  const turned = Buffer.alloc((SIDE - 1) ** 2);
  assert.equal(heightAt(ground, turned, -799.5, -799.5), 0);
  assert.equal(heightAt(ground, turned, -798.5, -798.5), 2);
  assert.equal(heightAt(ground, turned, -798, -798), 4);
  turned[0] = 1;
  assert.equal(heightAt(ground, turned, -799.5, -799.5), 1);
  assert.equal(heightAt(ground, turned, -798.5, -799.5), 1);
  assert.equal(heightAt(ground, turned, -799.5, -798.5), 1);
  assert.equal(heightAt(ground, turned, -798, -798), 4);
});

test("every drawn lining of every park lies on the ground, and no ground is left out beside one", () => {
  const linings = measureLinings(SKETCH);
  assert.ok(linings.length >= 6, `only ${linings.length} linings measured`);
  assert.deepEqual(offGround(linings), []);
  for (const park of parkIds(SKETCH)) assert.deepEqual(bareCover(SKETCH, park), [], park);
});

test("ground that moved 1 m under a part of a lining, or at the point it hangs from, is caught", () => {
  const triangles = readTriangles(path.join(SKETCH, "assets/models/park/liner_weir_chute.glb"));
  const row = { id: "weir_chute", at: [-299, -595], y: null, yaw_deg: 90 };
  const baked = readGround(path.join(SKETCH, "assets/park/park_flume/ground.bin"));
  const turned = readTurned(path.join(SKETCH, "assets/park/park_flume/turned.bin"));
  const at = (x, z) => ((z + 800) / 2) * SIDE + (x + 800) / 2;
  assert.equal(measureLining(row, triangles, baked, turned).off, 0);
  for (const metres of [-1, 1]) {
    const dug = baked.slice();
    dug[at(-260, -594)] += metres;
    assert.ok(measureLining(row, triangles, dug, turned).off > 0, `one point ${metres} m`);
    const hung = baked.slice();
    for (const [x, z] of [
      [-300, -596],
      [-298, -596],
      [-300, -594],
      [-298, -594],
    ])
      hung[at(x, z)] += metres;
    assert.ok(
      measureLining(row, triangles, hung, turned).off > 0.5 * triangles.length,
      `its middle ${metres} m`,
    );
  }
});

test("a lining laid on ground whose squares are split the other way is caught", () => {
  const triangles = readTriangles(path.join(SKETCH, "assets/models/park/liner_weir_chute.glb"));
  const row = { id: "weir_chute", at: [-299, -595], y: null, yaw_deg: 90 };
  const baked = readGround(path.join(SKETCH, "assets/park/park_flume/ground.bin"));
  assert.ok(measureLining(row, triangles, baked, Buffer.alloc((SIDE - 1) ** 2)).off > 0);
});

test("readTriangles keeps its nested [p, q, r] shape and readTrianglesFlat matches bit-for-bit", () => {
  const model = path.join(SKETCH, "assets/models/park/liner_weir_chute.glb");
  const nested = readTriangles(model);
  const flat = readTrianglesFlat(model);
  assert.ok(Array.isArray(nested));
  assert.ok(flat instanceof Float32Array);
  assert.equal(flat.length, nested.length * 9);
  const [p, q, r] = nested[0];
  assert.equal(p.length, 3);
  assert.equal(q.length, 3);
  assert.equal(r.length, 3);
  assert.deepEqual(
    [...flat.subarray(0, 9)],
    [p[0], p[1], p[2], q[0], q[1], q[2], r[0], r[1], r[2]],
  );
  const row = { id: "weir_chute", at: [-299, -595], y: null, yaw_deg: 90 };
  const baked = readGround(path.join(SKETCH, "assets/park/park_flume/ground.bin"));
  const turned = readTurned(path.join(SKETCH, "assets/park/park_flume/turned.bin"));
  assert.deepEqual(
    measureLining(row, flat, baked, turned),
    measureLining(row, nested, baked, turned),
  );
  assert.deepEqual(
    measureLinings(SKETCH, ["park_flume"], readTrianglesFlat),
    measureLinings(SKETCH, ["park_flume"], readTriangles),
  );
  assert.deepEqual(
    bareCover(SKETCH, "park_flume", readTrianglesFlat),
    bareCover(SKETCH, "park_flume", readTriangles),
  );
});
