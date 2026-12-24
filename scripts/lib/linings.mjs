import { existsSync, readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import { zstdDecompressSync } from "node:zlib";

// A lining (a park row with a liner_* recipe) is drawn stone without a body: the baked ground below it holds the ball. Its model is
// shaped to that ground and hung by the ground at one point, so a new bake can leave it in the air. This compares the two.
// The ball sinks into the stone by as much: with a radius of 1 m, the builder's 0.12 m hides no more than its lowest hand's breadth.
export const LINING_MAX_M = 0.13;
const LINING_MIN_M = -0.05;
const SIDE = 801;
const STEP = 2;
const HALF = 800;

export function readGround(file) {
  const raw = readFileSync(file);
  if (raw.toString("latin1", 0, 4) !== "GCPF")
    throw new Error(`${file} is not a compressed Godot file`);
  const block = raw.readUInt32LE(8);
  const count = Math.floor(raw.readUInt32LE(12) / block) + 1;
  const parts = [];
  let at = 16 + 4 * count;
  for (let i = 0; i < count; i++) {
    const size = raw.readUInt32LE(16 + 4 * i);
    if (size > 0) parts.push(zstdDecompressSync(raw.subarray(at, at + size)));
    at += size;
  }
  const bytes = Buffer.concat(parts);
  return new Float32Array(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + 4 * SIDE * SIDE));
}

// The solid ground's height: each cell of the grid is two triangles that meet between its +x and its +z corner.
export function heightAt(ground, x, z) {
  const fx = Math.min(Math.max((x + HALF) / STEP, 0), SIDE - 1 - 1e-6);
  const fz = Math.min(Math.max((z + HALF) / STEP, 0), SIDE - 1 - 1e-6);
  const i = Math.floor(fx);
  const j = Math.floor(fz);
  const [u, v] = [fx - i, fz - j];
  const [a, b, c, d] = [0, 1, SIDE, SIDE + 1].map((k) => ground[j * SIDE + i + k]);
  return u + v <= 1 ? a + u * (b - a) + v * (c - a) : d + (1 - u) * (c - d) + (1 - v) * (b - d);
}

export function readTriangles(file) {
  const raw = readFileSync(file);
  const size = raw.readUInt32LE(12);
  const doc = JSON.parse(raw.toString("utf8", 20, 20 + size));
  const body = raw.subarray(28 + size);
  const values = (index, width, read, bytes) => {
    const accessor = doc.accessors[index];
    const view = doc.bufferViews[accessor.bufferView];
    const start = (view.byteOffset ?? 0) + (accessor.byteOffset ?? 0);
    const stride = view.byteStride ?? width * bytes;
    return Array.from({ length: accessor.count }, (_, n) =>
      Array.from({ length: width }, (_byte, k) => read(start + n * stride + k * bytes)),
    );
  };
  return doc.nodes
    .filter((node) => node.mesh !== undefined && !node.name.includes("-col"))
    .flatMap((node) => doc.meshes[node.mesh].primitives)
    .flatMap((part) => {
      const points = values(part.attributes.POSITION, 3, (at) => body.readFloatLE(at), 4);
      const wide = part.indices !== undefined && doc.accessors[part.indices].componentType === 5125;
      const order =
        part.indices === undefined
          ? points.map((_point, n) => n)
          : values(
              part.indices,
              1,
              (at) => (wide ? body.readUInt32LE(at) : body.readUInt16LE(at)),
              wide ? 4 : 2,
            ).flat();
      return Array.from({ length: Math.floor(order.length / 3) }, (_, t) =>
        [0, 1, 2].map((k) => points[order[3 * t + k]]),
      );
    });
}

// How far a lining stands over the ground at every corner, edge middle and middle of its triangles.
export function measureLining(row, triangles, ground) {
  const turn = ((row.yaw_deg ?? 0) * Math.PI) / 180;
  const [c, s] = [Math.cos(turn), Math.sin(turn)];
  const base = row.y ?? heightAt(ground, ...row.at);
  const out = {
    id: row.id,
    points: 0,
    high: -Infinity,
    low: Infinity,
    off: 0,
    at: null,
  };
  const look = (x, y, z) => {
    const world = [row.at[0] + x * c + z * s, row.at[1] - x * s + z * c];
    const gap = base + y - heightAt(ground, ...world);
    if (out.at === null || Math.abs(gap) > Math.max(out.high, -out.low))
      out.at = world.map(Math.round);
    out.high = Math.max(out.high, gap);
    out.low = Math.min(out.low, gap);
    out.off += gap > LINING_MAX_M || gap < LINING_MIN_M ? 1 : 0;
    out.points += 1;
  };
  const middle = (...points) =>
    [0, 1, 2].map((k) => points.reduce((sum, p) => sum + p[k], 0) / points.length);
  for (const [p, q, r] of triangles)
    for (const point of [p, q, r, middle(p, q), middle(q, r), middle(r, p), middle(p, q, r)])
      look(...point);
  return out;
}

export function measureLinings(sketchDir, ids) {
  const layouts = path.join(sketchDir, "src", "world", "park");
  if (!existsSync(layouts)) return [];
  const parks =
    ids ?? readdirSync(layouts).flatMap((name) => name.match(/^(park_\w+)\.json$/)?.[1] ?? []);
  return parks.sort().flatMap((park) => {
    const rows = (
      JSON.parse(readFileSync(path.join(layouts, `${park}.json`), "utf8")).park_rows ?? []
    ).filter((row) => row.recipe?.startsWith("liner_"));
    const baked = path.join(sketchDir, "assets", "park", park, "ground.bin");
    if (rows.length === 0 || !existsSync(baked)) return [];
    const ground = readGround(baked);
    return rows.map((row) => {
      const model = path.join(sketchDir, "assets", "models", "park", `${row.recipe}.glb`);
      return {
        park,
        model: `${row.recipe}.glb`,
        ...measureLining(row, readTriangles(model), ground),
      };
    });
  });
}

// Ground points the park does not draw (lining_cover.bin) although no stone lies over them: a player would see a hole there.
export function bareCover(sketchDir, park) {
  const file = path.join(sketchDir, "assets", "park", park, "lining_cover.bin");
  if (!existsSync(file)) return [];
  const raw = readFileSync(file);
  const bare = new Set(Array.from({ length: raw.length / 4 }, (_, n) => raw.readInt32LE(4 * n)));
  const layout = path.join(sketchDir, "src", "world", "park", `${park}.json`);
  for (const row of JSON.parse(readFileSync(layout, "utf8")).park_rows) {
    if (!row.recipe?.startsWith("liner_")) continue;
    const turn = ((row.yaw_deg ?? 0) * Math.PI) / 180;
    const [c, s] = [Math.cos(turn), Math.sin(turn)];
    const model = path.join(sketchDir, "assets", "models", "park", `${row.recipe}.glb`);
    for (const corners of readTriangles(model)) {
      const [p, q, r] = corners.map(([x, , z]) => [
        row.at[0] + x * c + z * s,
        row.at[1] - x * s + z * c,
      ]);
      const area = (q[0] - p[0]) * (r[1] - p[1]) - (r[0] - p[0]) * (q[1] - p[1]);
      if (Math.abs(area) < 1e-9) continue;
      const range = (k) => [
        Math.ceil((Math.min(p[k], q[k], r[k]) + HALF) / STEP - 1e-3),
        Math.floor((Math.max(p[k], q[k], r[k]) + HALF) / STEP + 1e-3),
      ];
      const [[i0, i1], [j0, j1]] = [range(0), range(1)];
      for (let j = j0; j <= j1; j++)
        for (let i = i0; i <= i1; i++) {
          const [x, z] = [i * STEP - HALF, j * STEP - HALF];
          const u = ((x - p[0]) * (r[1] - p[1]) - (r[0] - p[0]) * (z - p[1])) / area;
          const v = ((q[0] - p[0]) * (z - p[1]) - (x - p[0]) * (q[1] - p[1])) / area;
          if (Math.min(u, v, 1 - u - v) > -1e-3) bare.delete(j * SIDE + i);
        }
    }
  }
  return [...bare].map((at) => [(at % SIDE) * STEP - HALF, Math.floor(at / SIDE) * STEP - HALF]);
}

export const offGround = (linings) => linings.filter(({ off }) => off > 0);
