import { existsSync, readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import { zstdDecompressSync } from "node:zlib";

export const LINING_MAX_M = 0.13;
const LINING_MIN_M = -0.05;
const SIDE = 801;
const STEP = 2;
const HALF = 800;

function unpacked(file) {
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
  return Buffer.concat(parts);
}

export function readGround(file) {
  const bytes = unpacked(file);
  return new Float32Array(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + 4 * SIDE * SIDE));
}

// quirk: 1 is a square that the game splits from its north-west to its south-east corner (ground_squares.gd).
export function readTurned(file) {
  const cells = (SIDE - 1) ** 2;
  const turned = existsSync(file) ? unpacked(file) : Buffer.alloc(cells);
  if (turned.length !== cells) throw new Error(`${file} holds ${turned.length} squares`);
  return turned;
}

export function heightAt(ground, turned, x, z) {
  const fx = Math.min(Math.max((x + HALF) / STEP, 0), SIDE - 1 - 1e-6);
  const fz = Math.min(Math.max((z + HALF) / STEP, 0), SIDE - 1 - 1e-6);
  const i = Math.floor(fx);
  const j = Math.floor(fz);
  const u = fx - i;
  const v = fz - j;
  const at = j * SIDE + i;
  const a = ground[at];
  const b = ground[at + 1];
  const c = ground[at + SIDE];
  const d = ground[at + SIDE + 1];
  if (turned[j * (SIDE - 1) + i] === 1)
    return u >= v ? a + (b - a) * u + (d - b) * v : a + (d - c) * u + (c - a) * v;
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
    const rows = [];
    for (let n = 0; n < accessor.count; n++) {
      const row = [];
      for (let k = 0; k < width; k++) row.push(read(start + n * stride + k * bytes));
      rows.push(row);
    }
    return rows;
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
      const triangles = [];
      for (let t = 0; t + 2 < order.length; t += 3)
        triangles.push([points[order[t]], points[order[t + 1]], points[order[t + 2]]]);
      return triangles;
    });
}

export function measureLining(row, triangles, ground, turned) {
  const turn = ((row.yaw_deg ?? 0) * Math.PI) / 180;
  const [c, s] = [Math.cos(turn), Math.sin(turn)];
  const base = row.y ?? heightAt(ground, turned, ...row.at);
  const out = {
    id: row.id,
    points: 0,
    high: -Infinity,
    low: Infinity,
    off: 0,
    at: null,
  };
  const look = (x, y, z) => {
    const east = row.at[0] + x * c + z * s;
    const south = row.at[1] - x * s + z * c;
    const gap = base + y - heightAt(ground, turned, east, south);
    if (out.at === null || Math.abs(gap) > Math.max(out.high, -out.low))
      out.at = [Math.round(east), Math.round(south)];
    out.high = Math.max(out.high, gap);
    out.low = Math.min(out.low, gap);
    out.off += gap > LINING_MAX_M || gap < LINING_MIN_M ? 1 : 0;
    out.points += 1;
  };
  const between = (p, q) => look((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, (p[2] + q[2]) / 2);
  for (const [p, q, r] of triangles) {
    for (const [x, y, z] of [p, q, r]) look(x, y, z);
    between(p, q);
    between(q, r);
    between(r, p);
    look((p[0] + q[0] + r[0]) / 3, (p[1] + q[1] + r[1]) / 3, (p[2] + q[2] + r[2]) / 3);
  }
  return out;
}

export function measureLinings(sketchDir, ids, triangles = readTriangles) {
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
    const turned = readTurned(path.join(path.dirname(baked), "turned.bin"));
    return rows.map((row) => {
      const model = path.join(sketchDir, "assets", "models", "park", `${row.recipe}.glb`);
      return {
        park,
        model: `${row.recipe}.glb`,
        ...measureLining(row, triangles(model), ground, turned),
      };
    });
  });
}

export function bareCover(sketchDir, park, triangles = readTriangles) {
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
    for (const corners of triangles(model)) {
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
