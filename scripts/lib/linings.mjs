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
  const total = raw.readUInt32LE(12);
  const count = Math.floor(total / block) + 1;
  const opts = { chunkSize: Math.max(16384, block) };
  const out = Buffer.allocUnsafe(total);
  let parts = null;
  let at = 16 + 4 * count;
  let offset = 0;
  for (let i = 0; i < count; i++) {
    const size = raw.readUInt32LE(16 + 4 * i);
    if (size > 0) {
      const piece = zstdDecompressSync(raw.subarray(at, at + size), opts);
      if (parts !== null) {
        parts.push(piece);
      } else if (offset + piece.length <= total) {
        piece.copy(out, offset);
        offset += piece.length;
      } else {
        parts = [out.subarray(0, offset), piece];
      }
    }
    at += size;
  }
  if (parts !== null) return Buffer.concat(parts);
  return offset === total ? out : out.subarray(0, offset);
}

export function readGround(file) {
  const bytes = unpacked(file);
  const expected = 4 * SIDE * SIDE;
  if (bytes.byteOffset % 4 === 0 && bytes.byteLength >= expected) {
    return new Float32Array(bytes.buffer, bytes.byteOffset, SIDE * SIDE);
  }
  return new Float32Array(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + expected));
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

export function readTrianglesFlat(file) {
  const raw = readFileSync(file);
  const size = raw.readUInt32LE(12);
  const doc = JSON.parse(raw.toString("utf8", 20, 20 + size));
  const body = raw.subarray(28 + size);
  const view = new DataView(body.buffer, body.byteOffset, body.byteLength);
  const parts = [];
  let totalTriangles = 0;
  for (const node of doc.nodes) {
    if (node.mesh === undefined || node.name.includes("-col")) continue;
    for (const part of doc.meshes[node.mesh].primitives) {
      const posAcc = doc.accessors[part.attributes.POSITION];
      const posView = doc.bufferViews[posAcc.bufferView];
      const posStart = (posView.byteOffset ?? 0) + (posAcc.byteOffset ?? 0);
      const posStride = posView.byteStride ?? 12;
      let idxCount = posAcc.count;
      let idxStart = 0;
      let idxStride = 0;
      let wide = false;
      const indexed = part.indices !== undefined;
      if (indexed) {
        const idxAcc = doc.accessors[part.indices];
        const idxView = doc.bufferViews[idxAcc.bufferView];
        wide = idxAcc.componentType === 5125;
        idxCount = idxAcc.count;
        idxStart = (idxView.byteOffset ?? 0) + (idxAcc.byteOffset ?? 0);
        idxStride = idxView.byteStride ?? (wide ? 4 : 2);
      }
      totalTriangles += Math.floor(idxCount / 3);
      parts.push({ posStart, posStride, indexed, idxCount, idxStart, idxStride, wide });
    }
  }
  const out = new Float32Array(totalTriangles * 9);
  let write = 0;
  for (const { posStart, posStride, indexed, idxCount, idxStart, idxStride, wide } of parts) {
    for (let t = 0; t + 2 < idxCount; t += 3) {
      for (let k = 0; k < 3; k += 1) {
        const v = indexed
          ? wide
            ? view.getUint32(idxStart + (t + k) * idxStride, true)
            : view.getUint16(idxStart + (t + k) * idxStride, true)
          : t + k;
        const at = posStart + v * posStride;
        out[write] = view.getFloat32(at, true);
        out[write + 1] = view.getFloat32(at + 4, true);
        out[write + 2] = view.getFloat32(at + 8, true);
        write += 3;
      }
    }
  }
  return out;
}

export function measureLining(row, triangles, ground, turned) {
  const turn = ((row.yaw_deg ?? 0) * Math.PI) / 180;
  const c = Math.cos(turn);
  const s = Math.sin(turn);
  const rowX = row.at[0];
  const rowZ = row.at[1];
  const base = row.y ?? heightAt(ground, turned, rowX, rowZ);
  const out = {
    id: row.id,
    points: 0,
    high: -Infinity,
    low: Infinity,
    off: 0,
    at: null,
  };
  const look = (x, y, z) => {
    const east = rowX + x * c + z * s;
    const south = rowZ - x * s + z * c;
    const gap = base + y - heightAt(ground, turned, east, south);
    if (out.at === null || Math.abs(gap) > Math.max(out.high, -out.low))
      out.at = [Math.round(east), Math.round(south)];
    out.high = Math.max(out.high, gap);
    out.low = Math.min(out.low, gap);
    out.off += gap > LINING_MAX_M || gap < LINING_MIN_M ? 1 : 0;
    out.points += 1;
  };
  const visitTriangle = (px, py, pz, qx, qy, qz, rx, ry, rz) => {
    look(px, py, pz);
    look(qx, qy, qz);
    look(rx, ry, rz);
    look((px + qx) / 2, (py + qy) / 2, (pz + qz) / 2);
    look((qx + rx) / 2, (qy + ry) / 2, (qz + rz) / 2);
    look((rx + px) / 2, (ry + py) / 2, (rz + pz) / 2);
    look((px + qx + rx) / 3, (py + qy + ry) / 3, (pz + qz + rz) / 3);
  };
  if (triangles instanceof Float32Array) {
    for (let i = 0; i < triangles.length; i += 9) {
      visitTriangle(
        triangles[i],
        triangles[i + 1],
        triangles[i + 2],
        triangles[i + 3],
        triangles[i + 4],
        triangles[i + 5],
        triangles[i + 6],
        triangles[i + 7],
        triangles[i + 8],
      );
    }
  } else {
    for (const [p, q, r] of triangles) {
      visitTriangle(p[0], p[1], p[2], q[0], q[1], q[2], r[0], r[1], r[2]);
    }
  }
  return out;
}

export function measureLinings(
  sketchDir,
  ids,
  triangles = readTrianglesFlat,
  { groundCache } = {},
) {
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
    let ground = groundCache?.get(baked);
    if (!ground) {
      ground = readGround(baked);
      groundCache?.set(baked, ground);
    }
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

export function bareCover(sketchDir, park, triangles = readTrianglesFlat) {
  const file = path.join(sketchDir, "assets", "park", park, "lining_cover.bin");
  if (!existsSync(file)) return [];
  const raw = readFileSync(file);
  const bare = new Set();
  for (let n = 0; n < raw.length; n += 4) bare.add(raw.readInt32LE(n));
  const layout = path.join(sketchDir, "src", "world", "park", `${park}.json`);
  for (const row of JSON.parse(readFileSync(layout, "utf8")).park_rows) {
    if (bare.size === 0) break;
    if (!row.recipe?.startsWith("liner_")) continue;
    const turn = ((row.yaw_deg ?? 0) * Math.PI) / 180;
    const c = Math.cos(turn);
    const s = Math.sin(turn);
    const rowX = row.at[0];
    const rowZ = row.at[1];
    const model = path.join(sketchDir, "assets", "models", "park", `${row.recipe}.glb`);
    const coverTriangle = (ax, az, bx, bz, dx, dz) => {
      const px = rowX + ax * c + az * s;
      const pz = rowZ - ax * s + az * c;
      const qx = rowX + bx * c + bz * s;
      const qz = rowZ - bx * s + bz * c;
      const rx = rowX + dx * c + dz * s;
      const rz = rowZ - dx * s + dz * c;
      const area = (qx - px) * (rz - pz) - (rx - px) * (qz - pz);
      if (Math.abs(area) < 1e-9) return;
      const i0 = Math.ceil((Math.min(px, qx, rx) + HALF) / STEP - 1e-3);
      const i1 = Math.floor((Math.max(px, qx, rx) + HALF) / STEP + 1e-3);
      const j0 = Math.ceil((Math.min(pz, qz, rz) + HALF) / STEP - 1e-3);
      const j1 = Math.floor((Math.max(pz, qz, rz) + HALF) / STEP + 1e-3);
      for (let j = j0; j <= j1; j += 1) {
        const z = j * STEP - HALF;
        const rowBase = j * SIDE;
        for (let i = i0; i <= i1; i += 1) {
          const x = i * STEP - HALF;
          const u = ((x - px) * (rz - pz) - (rx - px) * (z - pz)) / area;
          const v = ((qx - px) * (z - pz) - (x - px) * (qz - pz)) / area;
          if (Math.min(u, v, 1 - u - v) > -1e-3) bare.delete(rowBase + i);
        }
      }
    };
    const meshTriangles = triangles(model);
    if (meshTriangles instanceof Float32Array) {
      for (let t = 0; t < meshTriangles.length && bare.size > 0; t += 9) {
        coverTriangle(
          meshTriangles[t],
          meshTriangles[t + 2],
          meshTriangles[t + 3],
          meshTriangles[t + 5],
          meshTriangles[t + 6],
          meshTriangles[t + 8],
        );
      }
    } else {
      for (const [a, b, d] of meshTriangles) {
        if (bare.size === 0) break;
        coverTriangle(a[0], a[2], b[0], b[2], d[0], d[2]);
      }
    }
  }
  return [...bare].map((at) => [(at % SIDE) * STEP - HALF, Math.floor(at / SIDE) * STEP - HALF]);
}

export const offGround = (linings) => linings.filter(({ off }) => off > 0);
