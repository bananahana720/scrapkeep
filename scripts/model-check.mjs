import { createHash } from "node:crypto";
import { existsSync, readFileSync, statSync } from "node:fs";
import { availableParallelism } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { Worker, isMainThread, parentPort, workerData } from "node:worker_threads";
import { REPO_ROOT, isMain, parseCliArgs, writeJsonAtomic } from "./lib/cli.mjs";
import { sha256File, walkFiles } from "./lib/fs-walk.mjs";

export const BASELINE_FILE = path.join(REPO_ROOT, "scripts", "model-check.baseline.json");
export const DEFAULT_CACHE_FILE = path.join(
  REPO_ROOT,
  "artifacts",
  "local",
  "model-check-cache.json",
);
const SELF_PATH = fileURLToPath(import.meta.url);
const CACHE_VERSION = 2;
export const MODEL_RULES = {
  L33: "inside-out",
  L34: "disagreeing-faces",
  L35: "hanging-in-air",
  L36: "grain-direction",
  L37: "inside-faces-out",
};

const FIB_RAY_COUNT = 64;
const INSIDE_RAY_DIRS = (() => {
  const dirs = [];
  const golden = Math.PI * (3 - Math.sqrt(5));
  for (let i = 0; i < FIB_RAY_COUNT; i++) {
    const y = 1 - (i / (FIB_RAY_COUNT - 1)) * 2;
    const r = Math.sqrt(Math.max(0, 1 - y * y));
    const theta = golden * i;
    dirs.push([Math.cos(theta) * r, y, Math.sin(theta) * r]);
  }
  return dirs;
})();

export function loadSurfaceGrainMap(sketchDir = path.join(REPO_ROOT, "sketches", "core-loop")) {
  const parseGdGrain = (filePath, blockName) => {
    const out = {};
    if (!existsSync(filePath)) return out;
    const src = readFileSync(filePath, "utf8");
    const m = src.match(new RegExp(`const\\s+${blockName}\\s*:=\\s*\\{([\\s\\S]*?)\\n\\}`));
    if (!m) return out;
    for (const line of m[1].split("\n")) {
      const km = line.match(/"([a-z0-9_]+)"\s*:\s*\{/);
      const gm = line.match(/"grain"\s*:\s*"(vertical|horizontal)"/);
      if (km && gm) out[km[1]] = gm[1];
    }
    return out;
  };
  const w1 = parseGdGrain(
    path.join(sketchDir, "src", "presentation", "spillway_scenery.gd"),
    "W1_PBR_SETS",
  );
  const w2 = parseGdGrain(
    path.join(sketchDir, "src", "presentation", "dig_scenery.gd"),
    "NB3_W2_PBR",
  );
  const slotMaps = { 1: { ...w1 }, 2: { ...w2 }, 3: {} };
  const bodyPath = path.join(sketchDir, "src", "world", "enemy_camp_bodies.gd");
  if (existsSync(bodyPath)) {
    const src = readFileSync(bodyPath, "utf8");
    const m = src.match(/const\s+MATERIAL_SURFACES\s*:=\s*\{([\s\S]*?)\n\}/);
    if (m) {
      let curWorld = 0;
      for (const line of m[1].split("\n")) {
        const wm = line.match(/^\s*([123])\s*:\s*\{/);
        if (wm) curWorld = Number(wm[1]);
        const gm = line.match(/"([a-z0-9_]+)"\s*:\s*\{[^}]*"grain"\s*:\s*"(vertical|horizontal)"/);
        if (curWorld && gm) {
          slotMaps[curWorld][gm[1]] = gm[2];
          continue;
        }
        const sm = line.match(/"([a-z0-9_]+)"\s*:\s*\{[^}]*"kind"\s*:\s*"([a-z0-9_]+)"/);
        if (curWorld && sm && (curWorld === 1 || curWorld === 2)) {
          const table = curWorld === 1 ? w1 : w2;
          if (table[sm[2]]) slotMaps[curWorld][sm[1]] = table[sm[2]];
        }
      }
    }
  }
  return slotMaps;
}

export function loadInsidePoints(sketchDir = path.join(REPO_ROOT, "sketches", "core-loop")) {
  const regPath = path.join(sketchDir, "assets", "registry.json");
  if (!existsSync(regPath)) {
    throw new Error(`loadInsidePoints: missing registry file at ${regPath}`);
  }
  const raw = readFileSync(regPath, "utf8");
  let data;
  try {
    data = JSON.parse(raw);
  } catch (err) {
    throw new Error(
      `loadInsidePoints: invalid JSON in ${regPath}: ${err instanceof Error ? err.message : String(err)}`,
      { cause: err },
    );
  }
  if (!data || !Array.isArray(data.assets)) {
    throw new Error(`loadInsidePoints: ${regPath} is missing an "assets" array`);
  }
  const out = {};
  for (const row of data.assets) {
    if (row.inside === undefined) continue;
    if (!Array.isArray(row.inside) || typeof row.path !== "string") {
      throw new Error(`loadInsidePoints: malformed "inside" entry for ${row?.id ?? row?.path}`);
    }
    const pts = [];
    for (const p of row.inside) {
      if (!Array.isArray(p) || p.length !== 3 || !p.every((n) => Number.isFinite(n))) {
        throw new Error(
          `loadInsidePoints: invalid coordinate in "inside" for ${row.id ?? row.path}`,
        );
      }
      pts.push(p);
    }
    if (pts.length) {
      const rel = row.path.replace(/^res:\/\//, "");
      const norm = path.relative(REPO_ROOT, path.join(sketchDir, rel)).split(path.sep).join("/");
      out[norm] = pts;
    }
  }
  return out;
}

const GLB_MAGIC = 0x46546c67;
const GLB_JSON = 0x4e4f534a;
const GLB_BIN = 0x004e4942;
const WELD_SCALE = 10000;
const TOUCH_GAP_M = 0.03;
const TOUCH_GAP_SQ = TOUCH_GAP_M * TOUCH_GAP_M;
const GROUND_TOL_M = 0.05;
const VOLUME_EPS = 1e-9;
const BBOX_EPS = 1e-4;
const RAY_DIRS = [
  [0.7311, 0.4193, 0.5382],
  [-0.5773, 0.618, 0.5335],
  [0.3141, -0.7853, 0.5336],
];

const COMPONENT_SIZE = { 5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4 };
const COMPONENT_NORM = {
  5120: 127,
  5121: 255,
  5122: 32767,
  5123: 65535,
  5125: 4294967295,
  5126: 1,
};
const TYPE_WIDTH = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT2: 4, MAT3: 9, MAT4: 16 };
const CHUNK_NODE_RE = /(?:chunk|shard|pane|debris|rubble|gib|splinter)(?:s)?(?:[_-]?\d+)?$/i;
const CHUNK_STEM_RE = /(?:^|[_-])(?:chunks|shards|panes|debris|rubble|gibs|splinters)$/i;
const DETAIL_OVERLAY_RE = /_detail\d+[a-z]?\.glb$/i;

function readComponent(buf, offset, componentType) {
  switch (componentType) {
    case 5120:
      return buf.readInt8(offset);
    case 5121:
      return buf.readUInt8(offset);
    case 5122:
      return buf.readInt16LE(offset);
    case 5123:
      return buf.readUInt16LE(offset);
    case 5125:
      return buf.readUInt32LE(offset);
    case 5126:
      return buf.readFloatLE(offset);
    default:
      throw new Error(`unsupported componentType ${componentType}`);
  }
}

function mulMat4(a, b) {
  const out = new Float64Array(16);
  for (let c = 0; c < 4; c++) {
    const c4 = c * 4;
    const b0 = b[c4];
    const b1 = b[c4 + 1];
    const b2 = b[c4 + 2];
    const b3 = b[c4 + 3];
    out[c4] = a[0] * b0 + a[4] * b1 + a[8] * b2 + a[12] * b3;
    out[c4 + 1] = a[1] * b0 + a[5] * b1 + a[9] * b2 + a[13] * b3;
    out[c4 + 2] = a[2] * b0 + a[6] * b1 + a[10] * b2 + a[14] * b3;
    out[c4 + 3] = a[3] * b0 + a[7] * b1 + a[11] * b2 + a[15] * b3;
  }
  return out;
}

const IDENTITY = new Float64Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

function nodeLocalMatrix(node) {
  if (node.matrix) return Float64Array.from(node.matrix);
  const [x, y, z, w] = node.rotation ?? [0, 0, 0, 1];
  const [sx, sy, sz] = node.scale ?? [1, 1, 1];
  const [tx, ty, tz] = node.translation ?? [0, 0, 0];
  return new Float64Array([
    (1 - 2 * y * y - 2 * z * z) * sx,
    (2 * x * y + 2 * z * w) * sx,
    (2 * x * z - 2 * y * w) * sx,
    0,
    (2 * x * y - 2 * z * w) * sy,
    (1 - 2 * x * x - 2 * z * z) * sy,
    (2 * y * z + 2 * x * w) * sy,
    0,
    (2 * x * z + 2 * y * w) * sz,
    (2 * y * z - 2 * x * w) * sz,
    (1 - 2 * x * x - 2 * y * y) * sz,
    0,
    tx,
    ty,
    tz,
    1,
  ]);
}

function mat3Det(m) {
  return (
    m[0] * (m[5] * m[10] - m[6] * m[9]) -
    m[4] * (m[1] * m[10] - m[2] * m[9]) +
    m[8] * (m[1] * m[6] - m[2] * m[5])
  );
}

function makeAccessorReader(doc, bin, accessorIndex) {
  const acc = doc.accessors[accessorIndex];
  const cSize = COMPONENT_SIZE[acc.componentType];
  const width = TYPE_WIDTH[acc.type];
  if (!cSize || !width) throw new Error(`invalid accessor ${accessorIndex}`);
  const norm = acc.normalized ? COMPONENT_NORM[acc.componentType] : 1;
  const views = doc.bufferViews ?? [];
  const hasView = acc.bufferView !== undefined;
  const view = hasView ? views[acc.bufferView] : null;
  const stride = view?.byteStride ?? cSize * width;
  const base = hasView ? (view.byteOffset ?? 0) + (acc.byteOffset ?? 0) : 0;
  let sparse = null;
  if (acc.sparse) {
    const sp = acc.sparse;
    const idxView = views[sp.indices.bufferView];
    const idxBase = (idxView.byteOffset ?? 0) + (sp.indices.byteOffset ?? 0);
    const idxSize = COMPONENT_SIZE[sp.indices.componentType];
    const valView = views[sp.values.bufferView];
    const valBase = (valView.byteOffset ?? 0) + (sp.values.byteOffset ?? 0);
    sparse = new Map();
    for (let i = 0; i < sp.count; i++) {
      const elemIdx = readComponent(bin, idxBase + i * idxSize, sp.indices.componentType);
      sparse.set(elemIdx, valBase + i * cSize * width);
    }
  }
  return {
    count: acc.count,
    read(i, comp = 0) {
      if (sparse) {
        const spOff = sparse.get(i);
        if (spOff !== undefined) {
          const raw = readComponent(bin, spOff + comp * cSize, acc.componentType);
          return acc.normalized ? Math.max(-1, raw / norm) : raw;
        }
      }
      if (!hasView) return 0;
      const raw = readComponent(bin, base + i * stride + comp * cSize, acc.componentType);
      return acc.normalized ? Math.max(-1, raw / norm) : raw;
    },
  };
}

export function parseGlb(bytes) {
  if (bytes.length < 20) throw new Error("truncated GLB header");
  if (bytes.readUInt32LE(0) !== GLB_MAGIC || bytes.readUInt32LE(4) !== 2) {
    throw new Error("expected GLB version 2");
  }
  const declared = bytes.readUInt32LE(8);
  if (declared !== bytes.length) throw new Error("GLB length mismatch");
  let offset = 12;
  let doc = null;
  let bin = Buffer.alloc(0);
  while (offset < bytes.length) {
    if (offset + 8 > bytes.length) throw new Error("truncated GLB chunk header");
    const len = bytes.readUInt32LE(offset);
    const type = bytes.readUInt32LE(offset + 4);
    offset += 8;
    if (offset + len > bytes.length) throw new Error("truncated GLB chunk body");
    const data = bytes.subarray(offset, offset + len);
    if (type === GLB_JSON) doc = JSON.parse(data.toString("utf8"));
    else if (type === GLB_BIN) bin = data;
    offset += len;
  }
  if (!doc) throw new Error("missing JSON chunk");
  return { doc, bin };
}

function collectSceneMeshNodes(doc) {
  const nodes = doc.nodes ?? [];
  const childSet = new Set();
  for (const n of nodes) {
    for (const c of n.children ?? []) childSet.add(c);
  }
  let roots = [];
  if (Array.isArray(doc.scenes) && doc.scenes.length > 0) {
    const scene = doc.scenes[doc.scene ?? 0] ?? doc.scenes[0];
    roots = scene?.nodes ?? [];
  } else {
    for (let i = 0; i < nodes.length; i++) {
      if (!childSet.has(i)) roots.push(i);
    }
  }
  const out = [];
  const visit = (idx, parentMat) => {
    const node = nodes[idx];
    if (!node) return;
    const world = mulMat4(parentMat, nodeLocalMatrix(node));
    if (node.mesh !== undefined) {
      out.push({
        index: idx,
        name: node.name || `node_${idx}`,
        meshIndex: node.mesh,
        matrix: world,
        mirrored: mat3Det(world) < 0,
      });
    }
    for (const childIdx of node.children ?? []) visit(childIdx, world);
  };
  for (const r of roots) visit(r, IDENTITY);
  return out;
}

export function isChunkFile(relPath, meshNodes) {
  const stem = path.basename(relPath, path.extname(relPath));
  if (CHUNK_STEM_RE.test(stem)) return true;
  if (meshNodes.length < 2) return false;
  return meshNodes.every((n) => CHUNK_NODE_RE.test(n.name));
}

// quirk: the loose pieces of a broken machine each fly on their own, so none has to touch another.
export function isDetailOverlayFile(relPath) {
  return DETAIL_OVERLAY_RE.test(relPath) || /machines\/[a-z_]+_parts\.glb$/.test(relPath);
}

const IS_LITTLE_ENDIAN = new Uint8Array(new Uint16Array([1]).buffer)[0] === 1;

function nextPow2(n) {
  let p = 16;
  while (p < n) p *= 2;
  return p;
}

function tryFloat32Vec3View(doc, bin, accessorIndex) {
  if (!IS_LITTLE_ENDIAN) return null;
  const acc = doc.accessors?.[accessorIndex];
  if (!acc || acc.componentType !== 5126 || acc.type !== "VEC3") return null;
  if (acc.bufferView === undefined || acc.sparse || acc.normalized) return null;
  const view = (doc.bufferViews ?? [])[acc.bufferView];
  if (!view) return null;
  const stride = view.byteStride ?? 12;
  if (stride !== 12) return null;
  const base = (view.byteOffset ?? 0) + (acc.byteOffset ?? 0);
  if (base < 0 || base + acc.count * 12 > bin.byteLength) return null;
  if (((bin.byteOffset + base) & 3) !== 0) return null;
  return new Float32Array(bin.buffer, bin.byteOffset + base, acc.count * 3);
}

function tryScalarIndexView(doc, bin, accessorIndex) {
  if (!IS_LITTLE_ENDIAN) return null;
  const acc = doc.accessors?.[accessorIndex];
  if (!acc || acc.type !== "SCALAR") return null;
  if (acc.bufferView === undefined || acc.sparse || acc.normalized) return null;
  const cSize = COMPONENT_SIZE[acc.componentType];
  if (!cSize) return null;
  const view = (doc.bufferViews ?? [])[acc.bufferView];
  if (!view) return null;
  const stride = view.byteStride ?? cSize;
  if (stride !== cSize) return null;
  const base = (view.byteOffset ?? 0) + (acc.byteOffset ?? 0);
  if (base < 0 || base + acc.count * cSize > bin.byteLength) return null;
  if (((bin.byteOffset + base) & (cSize - 1)) !== 0) return null;
  if (acc.componentType === 5123) {
    return new Uint16Array(bin.buffer, bin.byteOffset + base, acc.count);
  }
  if (acc.componentType === 5125) {
    return new Uint32Array(bin.buffer, bin.byteOffset + base, acc.count);
  }
  if (acc.componentType === 5121) {
    return new Uint8Array(bin.buffer, bin.byteOffset + base, acc.count);
  }
  return null;
}

class UnionFind {
  constructor(n) {
    this.parent = new Int32Array(n);
    for (let i = 0; i < n; i++) this.parent[i] = i;
  }
  find(x) {
    let r = x;
    while (this.parent[r] !== r) r = this.parent[r];
    while (this.parent[x] !== r) {
      const next = this.parent[x];
      this.parent[x] = r;
      x = next;
    }
    return r;
  }
  union(a, b) {
    const ra = this.find(a);
    const rb = this.find(b);
    if (ra !== rb) this.parent[rb] = ra;
  }
}

function readAccessorVec3Fallback(doc, bin, accessorIndex) {
  const pos = makeAccessorReader(doc, bin, accessorIndex);
  const out = new Float64Array(pos.count * 3);
  for (let i = 0, j = 0; i < pos.count; i++, j += 3) {
    out[j] = pos.read(i, 0);
    out[j + 1] = pos.read(i, 1);
    out[j + 2] = pos.read(i, 2);
  }
  return out;
}

function weldOverflow(overflowMap, ix, iy, iz, tx, ty, tz, wx, wy, wz, vertCount) {
  const k = `${ix},${iy},${iz}`;
  let id = overflowMap.get(k);
  if (id === undefined) {
    id = vertCount;
    overflowMap.set(k, id);
    wx[id] = tx;
    wy[id] = ty;
    wz[id] = tz;
  }
  return id;
}

function growEdgeTable(oldCap, oldLo, oldHi, oldCount, oldPos, oldFirst) {
  const cap = oldCap * 2;
  const mask = cap - 1;
  const limit = Math.floor(cap * 0.65);
  const lo = new Int32Array(cap);
  const hi = new Int32Array(cap);
  const count = new Int32Array(cap);
  const pos = new Int32Array(cap);
  const first = new Int32Array(cap);
  for (let s = 0; s < oldCap; s++) {
    const cnt = oldCount[s];
    if (cnt === 0) continue;
    const eLo = oldLo[s];
    const eHi = oldHi[s];
    let h = Math.imul(eLo, 73856093) ^ Math.imul(eHi, 19349663);
    h = Math.imul(h ^ (h >>> 16), 0x45d9f3b);
    let slot = (h ^ (h >>> 16)) & mask;
    while (count[slot] !== 0) slot = (slot + 1) & mask;
    lo[slot] = eLo;
    hi[slot] = eHi;
    count[slot] = cnt;
    pos[slot] = oldPos[s];
    first[slot] = oldFirst[s];
  }
  return { cap, mask, limit, lo, hi, count, pos, first };
}

function extractNodeIslands(doc, bin, entry) {
  const mesh = doc.meshes?.[entry.meshIndex];
  if (!mesh?.primitives?.length) return [];
  const m = entry.matrix;
  const m0 = m[0];
  const m1 = m[1];
  const m2 = m[2];
  const m4 = m[4];
  const m5 = m[5];
  const m6 = m[6];
  const m8 = m[8];
  const m9 = m[9];
  const m10 = m[10];
  const m12 = m[12];
  const m13 = m[13];
  const m14 = m[14];
  let maxVerts = 0;
  let maxTris = 0;
  for (const prim of mesh.primitives) {
    const mode = prim.mode ?? 4;
    if (mode !== 4 || prim.attributes?.POSITION === undefined) continue;
    const posAcc = doc.accessors?.[prim.attributes.POSITION];
    const posCount = posAcc?.count ?? 0;
    maxVerts += posCount;
    if (prim.indices !== undefined) {
      const idxAcc = doc.accessors?.[prim.indices];
      maxTris += Math.floor((idxAcc?.count ?? 0) / 3);
    } else {
      maxTris += Math.floor(posCount / 3);
    }
  }
  const wx = new Float64Array(maxVerts);
  const wy = new Float64Array(maxVerts);
  const wz = new Float64Array(maxVerts);
  const qxyz = new Int32Array(maxVerts * 3);
  const weldCap = nextPow2(Math.max(16, maxVerts * 2));
  const weldMask = weldCap - 1;
  const weldBuckets = new Int32Array(weldCap);
  let overflowWeldMap = null;
  let vertCount = 0;
  const tris = new Int32Array(maxTris * 3);
  const triMatIdx = new Int32Array(maxTris);
  const primMatNames = [];
  let triCount = 0;
  for (const prim of mesh.primitives) {
    const mode = prim.mode ?? 4;
    if (mode !== 4 || prim.attributes?.POSITION === undefined) continue;
    const matName =
      prim.material !== undefined ? String(doc.materials?.[prim.material]?.name ?? "") : "";
    const pMat = primMatNames.length;
    primMatNames.push(matName);
    const posData =
      tryFloat32Vec3View(doc, bin, prim.attributes.POSITION) ??
      readAccessorVec3Fallback(doc, bin, prim.attributes.POSITION);
    const posCount = posData.length / 3;
    const localIds = new Int32Array(posCount);
    for (let i = 0, j = 0; i < posCount; i++, j += 3) {
      const x = posData[j];
      const y = posData[j + 1];
      const z = posData[j + 2];
      const tx = m0 * x + m4 * y + m8 * z + m12;
      const ty = m1 * x + m5 * y + m9 * z + m13;
      const tz = m2 * x + m6 * y + m10 * z + m14;
      const ix = Math.round(tx * WELD_SCALE) || 0;
      const iy = Math.round(ty * WELD_SCALE) || 0;
      const iz = Math.round(tz * WELD_SCALE) || 0;
      if (Math.abs(ix) <= 0x7fffffff && Math.abs(iy) <= 0x7fffffff && Math.abs(iz) <= 0x7fffffff) {
        let h = Math.imul(ix, 73856093) ^ Math.imul(iy, 19349663) ^ Math.imul(iz, 83492791);
        h = Math.imul(h ^ (h >>> 16), 0x45d9f3b);
        let slot = (h ^ (h >>> 16)) & weldMask;
        while (true) {
          const b = weldBuckets[slot];
          if (b === 0) {
            const id = vertCount++;
            weldBuckets[slot] = id + 1;
            const qo = id * 3;
            qxyz[qo] = ix;
            qxyz[qo + 1] = iy;
            qxyz[qo + 2] = iz;
            wx[id] = tx;
            wy[id] = ty;
            wz[id] = tz;
            localIds[i] = id;
            break;
          }
          const vid = b - 1;
          const qo = vid * 3;
          if (qxyz[qo] === ix && qxyz[qo + 1] === iy && qxyz[qo + 2] === iz) {
            localIds[i] = vid;
            break;
          }
          slot = (slot + 1) & weldMask;
        }
      } else {
        if (!overflowWeldMap) overflowWeldMap = new Map();
        const id = weldOverflow(overflowWeldMap, ix, iy, iz, tx, ty, tz, wx, wy, wz, vertCount);
        if (id === vertCount) vertCount++;
        localIds[i] = id;
      }
    }
    if (prim.indices !== undefined) {
      const idxView = tryScalarIndexView(doc, bin, prim.indices);
      if (idxView) {
        const idxCount = idxView.length;
        for (let i = 0; i + 2 < idxCount; i += 3) {
          const a = localIds[idxView[i]];
          const b = localIds[idxView[i + 1]];
          const c = localIds[idxView[i + 2]];
          if (a !== b && b !== c && c !== a) {
            const tOff = triCount * 3;
            tris[tOff] = a;
            tris[tOff + 1] = b;
            tris[tOff + 2] = c;
            triMatIdx[triCount++] = pMat;
          }
        }
      } else {
        const idx = makeAccessorReader(doc, bin, prim.indices);
        for (let i = 0; i + 2 < idx.count; i += 3) {
          const a = localIds[idx.read(i, 0)];
          const b = localIds[idx.read(i + 1, 0)];
          const c = localIds[idx.read(i + 2, 0)];
          if (a !== b && b !== c && c !== a) {
            const tOff = triCount * 3;
            tris[tOff] = a;
            tris[tOff + 1] = b;
            tris[tOff + 2] = c;
            triMatIdx[triCount++] = pMat;
          }
        }
      }
    } else {
      for (let i = 0; i + 2 < posCount; i += 3) {
        const a = localIds[i];
        const b = localIds[i + 1];
        const c = localIds[i + 2];
        if (a !== b && b !== c && c !== a) {
          const tOff = triCount * 3;
          tris[tOff] = a;
          tris[tOff + 1] = b;
          tris[tOff + 2] = c;
          triMatIdx[triCount++] = pMat;
        }
      }
    }
  }
  if (triCount === 0) return [];
  let edgeCap = nextPow2(Math.max(16, Math.ceil(triCount * 2.5)));
  let edgeMask = edgeCap - 1;
  let edgeLimit = Math.floor(edgeCap * 0.65);
  let edgeUsed = 0;
  let edgeLo = new Int32Array(edgeCap);
  let edgeHi = new Int32Array(edgeCap);
  let edgeCount = new Int32Array(edgeCap);
  let edgePos = new Int32Array(edgeCap);
  let edgeFirst = new Int32Array(edgeCap);
  const parent = new Int32Array(triCount);
  for (let i = 0; i < triCount; i++) parent[i] = i;
  for (let f = 0; f < triCount; f++) {
    const b = f * 3;
    const i0 = tris[b];
    const i1 = tris[b + 1];
    const i2 = tris[b + 2];
    for (let e = 0; e < 3; e++) {
      const u = e === 0 ? i0 : e === 1 ? i1 : i2;
      const v = e === 0 ? i1 : e === 1 ? i2 : i0;
      const lo = u < v ? u : v;
      const hi = u < v ? v : u;
      const isPos = u < v ? 1 : 0;
      let h = Math.imul(lo, 73856093) ^ Math.imul(hi, 19349663);
      h = Math.imul(h ^ (h >>> 16), 0x45d9f3b);
      let slot = (h ^ (h >>> 16)) & edgeMask;
      while (true) {
        const cnt = edgeCount[slot];
        if (cnt === 0) {
          edgeLo[slot] = lo;
          edgeHi[slot] = hi;
          edgeCount[slot] = 1;
          edgePos[slot] = isPos;
          edgeFirst[slot] = f;
          edgeUsed += 1;
          if (edgeUsed > edgeLimit) {
            const grown = growEdgeTable(edgeCap, edgeLo, edgeHi, edgeCount, edgePos, edgeFirst);
            edgeCap = grown.cap;
            edgeMask = grown.mask;
            edgeLimit = grown.limit;
            edgeLo = grown.lo;
            edgeHi = grown.hi;
            edgeCount = grown.count;
            edgePos = grown.pos;
            edgeFirst = grown.first;
          }
          break;
        }
        if (edgeLo[slot] === lo && edgeHi[slot] === hi) {
          edgeCount[slot] = cnt + 1;
          if (isPos) edgePos[slot] += 1;
          let ra = edgeFirst[slot];
          while (parent[ra] !== ra) {
            parent[ra] = parent[parent[ra]];
            ra = parent[ra];
          }
          let rb = f;
          while (parent[rb] !== rb) {
            parent[rb] = parent[parent[rb]];
            rb = parent[rb];
          }
          if (ra !== rb) parent[rb] = ra;
          break;
        }
        slot = (slot + 1) & edgeMask;
      }
    }
  }
  const rootToIsland = new Int32Array(triCount);
  rootToIsland.fill(-1);
  const faceIsland = new Int32Array(triCount);
  const islandCounts = [];
  let islandCount = 0;
  for (let f = 0; f < triCount; f++) {
    let r = f;
    while (parent[r] !== r) r = parent[r];
    let x = f;
    while (parent[x] !== r) {
      const next = parent[x];
      parent[x] = r;
      x = next;
    }
    let id = rootToIsland[r];
    if (id === -1) {
      id = islandCount++;
      rootToIsland[r] = id;
      islandCounts.push(0);
    }
    faceIsland[f] = id;
    islandCounts[id] += 1;
  }
  const nonManifold = new Int32Array(islandCount);
  const disagreeEdges = new Int32Array(islandCount);
  for (let s = 0; s < edgeCap; s++) {
    const cnt = edgeCount[s];
    if (cnt === 0) continue;
    const id = islandCount === 1 ? 0 : rootToIsland[parent[edgeFirst[s]]];
    if (cnt !== 2) {
      nonManifold[id] += 1;
    } else {
      const posCnt = edgePos[s];
      if (posCnt === 2 || posCnt === 0) disagreeEdges[id] += 1;
    }
  }
  let islandOffsets = null;
  let sortedFaces = null;
  if (islandCount > 1) {
    islandOffsets = new Int32Array(islandCount + 1);
    for (let i = 0; i < islandCount; i++) {
      islandOffsets[i + 1] = islandOffsets[i] + islandCounts[i];
    }
    const islandCursor = new Int32Array(islandOffsets.subarray(0, islandCount));
    sortedFaces = new Int32Array(triCount);
    for (let f = 0; f < triCount; f++) {
      const id = faceIsland[f];
      sortedFaces[islandCursor[id]++] = f;
    }
  }
  const islands = [];
  for (let id = 0; id < islandCount; id++) {
    const start = islandOffsets ? islandOffsets[id] : 0;
    const n = islandCounts[id];
    const coords = new Float64Array(n * 9);
    let minX = Infinity;
    let minY = Infinity;
    let minZ = Infinity;
    let maxX = -Infinity;
    let maxY = -Infinity;
    let maxZ = -Infinity;
    for (let k = 0; k < n; k++) {
      const f = (sortedFaces ? sortedFaces[start + k] : k) * 3;
      const a = tris[f];
      const b = tris[f + 1];
      const c = tris[f + 2];
      const ax = wx[a];
      const ay = wy[a];
      const az = wz[a];
      const bx = wx[b];
      const by = wy[b];
      const bz = wz[b];
      const cx = wx[c];
      const cy = wy[c];
      const cz = wz[c];
      const o = k * 9;
      coords[o] = ax;
      coords[o + 1] = ay;
      coords[o + 2] = az;
      coords[o + 3] = bx;
      coords[o + 4] = by;
      coords[o + 5] = bz;
      coords[o + 6] = cx;
      coords[o + 7] = cy;
      coords[o + 8] = cz;
      const tx0 = ax < bx ? (ax < cx ? ax : cx) : bx < cx ? bx : cx;
      const ty0 = ay < by ? (ay < cy ? ay : cy) : by < cy ? by : cy;
      const tz0 = az < bz ? (az < cz ? az : cz) : bz < cz ? bz : cz;
      const tx1 = ax > bx ? (ax > cx ? ax : cx) : bx > cx ? bx : cx;
      const ty1 = ay > by ? (ay > cy ? ay : cy) : by > cy ? by : cy;
      const tz1 = az > bz ? (az > cz ? az : cz) : bz > cz ? bz : cz;
      if (tx0 < minX) minX = tx0;
      if (ty0 < minY) minY = ty0;
      if (tz0 < minZ) minZ = tz0;
      if (tx1 > maxX) maxX = tx1;
      if (ty1 > maxY) maxY = ty1;
      if (tz1 > maxZ) maxZ = tz1;
    }
    const ox = (minX + maxX) * 0.5;
    const oy = (minY + maxY) * 0.5;
    const oz = (minZ + maxZ) * 0.5;
    const closed = nonManifold[id] === 0 && n >= 4;
    let signedVolume = 0;
    if (closed) {
      let vol6 = 0;
      for (let k = 0; k < n; k++) {
        const o = k * 9;
        const ax = coords[o] - ox;
        const ay = coords[o + 1] - oy;
        const az = coords[o + 2] - oz;
        const bx = coords[o + 3] - ox;
        const by = coords[o + 4] - oy;
        const bz = coords[o + 5] - oz;
        const cx = coords[o + 6] - ox;
        const cy = coords[o + 7] - oy;
        const cz = coords[o + 8] - oz;
        vol6 += ax * (by * cz - bz * cy) + ay * (bz * cx - bx * cz) + az * (bx * cy - by * cx);
      }
      signedVolume = (vol6 / 6) * (entry.mirrored ? -1 : 1);
    }
    const firstFace = sortedFaces ? sortedFaces[start] : 0;
    const matName = primMatNames[triMatIdx[firstFace]] ?? "";
    islands.push({
      node: entry.name,
      matName,
      mirrored: Boolean(entry.mirrored),
      triCount: n,
      coords,
      triBounds: null,
      bbox: [minX, minY, minZ, maxX, maxY, maxZ],
      center: [ox, oy, oz],
      size: [maxX - minX, maxY - minY, maxZ - minZ],
      closed,
      signedVolume,
      disagreeEdges: disagreeEdges[id],
      bvh: null,
    });
  }
  return islands;
}

function boxGapSq(a, b) {
  let dx = 0;
  if (a[3] < b[0]) dx = b[0] - a[3];
  else if (b[3] < a[0]) dx = a[0] - b[3];
  let dy = 0;
  if (a[4] < b[1]) dy = b[1] - a[4];
  else if (b[4] < a[1]) dy = a[1] - b[4];
  let dz = 0;
  if (a[5] < b[2]) dz = b[2] - a[5];
  else if (b[5] < a[2]) dz = a[2] - b[5];
  return dx * dx + dy * dy + dz * dz;
}

function boxContains(outer, inner) {
  return (
    outer[0] <= inner[0] + BBOX_EPS &&
    outer[1] <= inner[1] + BBOX_EPS &&
    outer[2] <= inner[2] + BBOX_EPS &&
    outer[3] >= inner[3] - BBOX_EPS &&
    outer[4] >= inner[4] - BBOX_EPS &&
    outer[5] >= inner[5] - BBOX_EPS
  );
}

function rayInsideIsland(point, island) {
  const px = point[0];
  const py = point[1];
  const pz = point[2];
  const coords = island.coords;
  const n = island.triCount;
  for (const dir of RAY_DIRS) {
    const dx = dir[0];
    const dy = dir[1];
    const dz = dir[2];
    let hits = 0;
    let grazed = false;
    for (let k = 0; k < n; k++) {
      const o = k * 9;
      const ax = coords[o];
      const ay = coords[o + 1];
      const az = coords[o + 2];
      const e1x = coords[o + 3] - ax;
      const e1y = coords[o + 4] - ay;
      const e1z = coords[o + 5] - az;
      const e2x = coords[o + 6] - ax;
      const e2y = coords[o + 7] - ay;
      const e2z = coords[o + 8] - az;
      const hx = dy * e2z - dz * e2y;
      const hy = dz * e2x - dx * e2z;
      const hz = dx * e2y - dy * e2x;
      const det = e1x * hx + e1y * hy + e1z * hz;
      if (Math.abs(det) < 1e-12) continue;
      const inv = 1 / det;
      const sx = px - ax;
      const sy = py - ay;
      const sz = pz - az;
      const u = inv * (sx * hx + sy * hy + sz * hz);
      if (u < -1e-7 || u > 1 + 1e-7) continue;
      const qx = sy * e1z - sz * e1y;
      const qy = sz * e1x - sx * e1z;
      const qz = sx * e1y - sy * e1x;
      const v = inv * (dx * qx + dy * qy + dz * qz);
      if (v < -1e-7 || u + v > 1 + 1e-7) continue;
      const t = inv * (e2x * qx + e2y * qy + e2z * qz);
      if (t <= 1e-7) continue;
      if (u < 1e-6 || v < 1e-6 || u + v > 1 - 1e-6) {
        grazed = true;
        break;
      }
      hits += 1;
    }
    if (!grazed) return (hits & 1) === 1;
  }
  return false;
}

function islandSamplePoint(island) {
  const c = island.coords;
  return [(c[0] + c[3] + c[6]) / 3, (c[1] + c[4] + c[7]) / 3, (c[2] + c[5] + c[8]) / 3];
}

function pointTriDistSq(px, py, pz, coords, o) {
  const ax = coords[o];
  const ay = coords[o + 1];
  const az = coords[o + 2];
  const bx = coords[o + 3];
  const by = coords[o + 4];
  const bz = coords[o + 5];
  const cx = coords[o + 6];
  const cy = coords[o + 7];
  const cz = coords[o + 8];
  const abx = bx - ax;
  const aby = by - ay;
  const abz = bz - az;
  const acx = cx - ax;
  const acy = cy - ay;
  const acz = cz - az;
  const apx = px - ax;
  const apy = py - ay;
  const apz = pz - az;
  const d1 = abx * apx + aby * apy + abz * apz;
  const d2 = acx * apx + acy * apy + acz * apz;
  if (d1 <= 0 && d2 <= 0) return apx * apx + apy * apy + apz * apz;
  const bpx = px - bx;
  const bpy = py - by;
  const bpz = pz - bz;
  const d3 = abx * bpx + aby * bpy + abz * bpz;
  const d4 = acx * bpx + acy * bpy + acz * bpz;
  if (d3 >= 0 && d4 <= d3) return bpx * bpx + bpy * bpy + bpz * bpz;
  const vc = d1 * d4 - d3 * d2;
  if (vc <= 0 && d1 >= 0 && d3 <= 0) {
    const v = d1 / (d1 - d3);
    const dx = px - (ax + abx * v);
    const dy = py - (ay + aby * v);
    const dz = pz - (az + abz * v);
    return dx * dx + dy * dy + dz * dz;
  }
  const cpx = px - cx;
  const cpy = py - cy;
  const cpz = pz - cz;
  const d5 = abx * cpx + aby * cpy + abz * cpz;
  const d6 = acx * cpx + acy * cpy + acz * cpz;
  if (d6 >= 0 && d5 <= d6) return cpx * cpx + cpy * cpy + cpz * cpz;
  const vb = d5 * d2 - d1 * d6;
  if (vb <= 0 && d2 >= 0 && d6 <= 0) {
    const w = d2 / (d2 - d6);
    const dx = px - (ax + acx * w);
    const dy = py - (ay + acy * w);
    const dz = pz - (az + acz * w);
    return dx * dx + dy * dy + dz * dz;
  }
  const va = d3 * d6 - d5 * d4;
  if (va <= 0 && d4 - d3 >= 0 && d5 - d6 >= 0) {
    const w = (d4 - d3) / (d4 - d3 + (d5 - d6));
    const dx = px - (bx + (cx - bx) * w);
    const dy = py - (by + (cy - by) * w);
    const dz = pz - (bz + (cz - bz) * w);
    return dx * dx + dy * dy + dz * dz;
  }
  const denom = 1 / (va + vb + vc);
  const v = vb * denom;
  const w = vc * denom;
  const dx = px - (ax + abx * v + acx * w);
  const dy = py - (ay + aby * v + acy * w);
  const dz = pz - (az + abz * v + acz * w);
  return dx * dx + dy * dy + dz * dz;
}

function segSegDistSq(p1x, p1y, p1z, q1x, q1y, q1z, p2x, p2y, p2z, q2x, q2y, q2z) {
  const d1x = q1x - p1x;
  const d1y = q1y - p1y;
  const d1z = q1z - p1z;
  const d2x = q2x - p2x;
  const d2y = q2y - p2y;
  const d2z = q2z - p2z;
  const rx = p1x - p2x;
  const ry = p1y - p2y;
  const rz = p1z - p2z;
  const a = d1x * d1x + d1y * d1y + d1z * d1z;
  const e = d2x * d2x + d2y * d2y + d2z * d2z;
  const f = d2x * rx + d2y * ry + d2z * rz;
  let s = 0;
  let t = 0;
  if (a <= 1e-18 && e <= 1e-18) return rx * rx + ry * ry + rz * rz;
  if (a <= 1e-18) {
    s = 0;
    t = Math.max(0, Math.min(1, f / e));
  } else {
    const c = d1x * rx + d1y * ry + d1z * rz;
    if (e <= 1e-18) {
      t = 0;
      s = Math.max(0, Math.min(1, -c / a));
    } else {
      const b = d1x * d2x + d1y * d2y + d1z * d2z;
      const denom = a * e - b * b;
      s = denom !== 0 ? Math.max(0, Math.min(1, (b * f - c * e) / denom)) : 0;
      t = (b * s + f) / e;
      if (t < 0) {
        t = 0;
        s = Math.max(0, Math.min(1, -c / a));
      } else if (t > 1) {
        t = 1;
        s = Math.max(0, Math.min(1, (b - c) / a));
      }
    }
  }
  const dx = p1x + d1x * s - (p2x + d2x * t);
  const dy = p1y + d1y * s - (p2y + d2y * t);
  const dz = p1z + d1z * s - (p2z + d2z * t);
  return dx * dx + dy * dy + dz * dz;
}

function segIntersectsTri(ox, oy, oz, dx, dy, dz, coords, o) {
  const ax = coords[o];
  const ay = coords[o + 1];
  const az = coords[o + 2];
  const e1x = coords[o + 3] - ax;
  const e1y = coords[o + 4] - ay;
  const e1z = coords[o + 5] - az;
  const e2x = coords[o + 6] - ax;
  const e2y = coords[o + 7] - ay;
  const e2z = coords[o + 8] - az;
  const hx = dy * e2z - dz * e2y;
  const hy = dz * e2x - dx * e2z;
  const hz = dx * e2y - dy * e2x;
  const det = e1x * hx + e1y * hy + e1z * hz;
  if (Math.abs(det) < 1e-12) return false;
  const inv = 1 / det;
  const sx = ox - ax;
  const sy = oy - ay;
  const sz = oz - az;
  const u = inv * (sx * hx + sy * hy + sz * hz);
  if (u < -1e-7 || u > 1 + 1e-7) return false;
  const qx = sy * e1z - sz * e1y;
  const qy = sz * e1x - sx * e1z;
  const qz = sx * e1y - sy * e1x;
  const v = inv * (dx * qx + dy * qy + dz * qz);
  if (v < -1e-7 || u + v > 1 + 1e-7) return false;
  const t = inv * (e2x * qx + e2y * qy + e2z * qz);
  return t >= -1e-7 && t <= 1 + 1e-7;
}

function trisWithinGap(cA, oA, cB, oB, gapSq) {
  for (let i = 0; i < 3; i++) {
    const p = oA + i * 3;
    const q = oA + ((i + 1) % 3) * 3;
    if (
      segIntersectsTri(
        cA[p],
        cA[p + 1],
        cA[p + 2],
        cA[q] - cA[p],
        cA[q + 1] - cA[p + 1],
        cA[q + 2] - cA[p + 2],
        cB,
        oB,
      )
    ) {
      return true;
    }
    const p2 = oB + i * 3;
    const q2 = oB + ((i + 1) % 3) * 3;
    if (
      segIntersectsTri(
        cB[p2],
        cB[p2 + 1],
        cB[p2 + 2],
        cB[q2] - cB[p2],
        cB[q2 + 1] - cB[p2 + 1],
        cB[q2 + 2] - cB[p2 + 2],
        cA,
        oA,
      )
    ) {
      return true;
    }
  }
  for (let i = 0; i < 3; i++) {
    const p = oA + i * 3;
    if (pointTriDistSq(cA[p], cA[p + 1], cA[p + 2], cB, oB) < gapSq) return true;
    const p2 = oB + i * 3;
    if (pointTriDistSq(cB[p2], cB[p2 + 1], cB[p2 + 2], cA, oA) < gapSq) return true;
  }
  for (let i = 0; i < 3; i++) {
    const p1 = oA + i * 3;
    const q1 = oA + ((i + 1) % 3) * 3;
    for (let j = 0; j < 3; j++) {
      const p2 = oB + j * 3;
      const q2 = oB + ((j + 1) % 3) * 3;
      if (
        segSegDistSq(
          cA[p1],
          cA[p1 + 1],
          cA[p1 + 2],
          cA[q1],
          cA[q1 + 1],
          cA[q1 + 2],
          cB[p2],
          cB[p2 + 1],
          cB[p2 + 2],
          cB[q2],
          cB[q2 + 1],
          cB[q2 + 2],
        ) < gapSq
      ) {
        return true;
      }
    }
  }
  return false;
}

function ensureTriBounds(island) {
  if (island.triBounds) return island.triBounds;
  const n = island.triCount;
  const coords = island.coords;
  const tb = new Float64Array(n * 6);
  for (let k = 0; k < n; k++) {
    const o = k * 9;
    const ax = coords[o];
    const ay = coords[o + 1];
    const az = coords[o + 2];
    const bx = coords[o + 3];
    const by = coords[o + 4];
    const bz = coords[o + 5];
    const cx = coords[o + 6];
    const cy = coords[o + 7];
    const cz = coords[o + 8];
    const bo = k * 6;
    tb[bo] = ax < bx ? (ax < cx ? ax : cx) : bx < cx ? bx : cx;
    tb[bo + 1] = ay < by ? (ay < cy ? ay : cy) : by < cy ? by : cy;
    tb[bo + 2] = az < bz ? (az < cz ? az : cz) : bz < cz ? bz : cz;
    tb[bo + 3] = ax > bx ? (ax > cx ? ax : cx) : bx > cx ? bx : cx;
    tb[bo + 4] = ay > by ? (ay > cy ? ay : cy) : by > cy ? by : cy;
    tb[bo + 5] = az > bz ? (az > cz ? az : cz) : bz > cz ? bz : cz;
  }
  island.triBounds = tb;
  return tb;
}

function buildBvh(island) {
  if (island.bvh) return island.bvh;
  const n = island.triCount;
  const tb = ensureTriBounds(island);
  const order = new Int32Array(n);
  for (let i = 0; i < n; i++) order[i] = i;
  const buildNode = (start, end) => {
    let minX = Infinity;
    let minY = Infinity;
    let minZ = Infinity;
    let maxX = -Infinity;
    let maxY = -Infinity;
    let maxZ = -Infinity;
    for (let i = start; i < end; i++) {
      const bo = order[i] * 6;
      if (tb[bo] < minX) minX = tb[bo];
      if (tb[bo + 1] < minY) minY = tb[bo + 1];
      if (tb[bo + 2] < minZ) minZ = tb[bo + 2];
      if (tb[bo + 3] > maxX) maxX = tb[bo + 3];
      if (tb[bo + 4] > maxY) maxY = tb[bo + 4];
      if (tb[bo + 5] > maxZ) maxZ = tb[bo + 5];
    }
    const count = end - start;
    if (count <= 8)
      return { box: [minX, minY, minZ, maxX, maxY, maxZ], start, end, left: null, right: null };
    const ex = maxX - minX;
    const ey = maxY - minY;
    const ez = maxZ - minZ;
    const axis = ex >= ey && ex >= ez ? 0 : ey >= ez ? 1 : 2;
    const midVal = (axis === 0 ? minX + maxX : axis === 1 ? minY + maxY : minZ + maxZ) * 0.5;
    let i = start;
    let j = end - 1;
    while (i <= j) {
      const bo = order[i] * 6;
      const c = (tb[bo + axis] + tb[bo + 3 + axis]) * 0.5;
      if (c < midVal) i++;
      else {
        const tmp = order[i];
        order[i] = order[j];
        order[j] = tmp;
        j--;
      }
    }
    const split = i > start && i < end ? i : (start + end) >> 1;
    return {
      box: [minX, minY, minZ, maxX, maxY, maxZ],
      start,
      end,
      left: buildNode(start, split),
      right: buildNode(split, end),
    };
  };
  island.bvh = { root: buildNode(0, n), order };
  return island.bvh;
}

function triBoxGapSq(tb, bo, box) {
  let dx = 0;
  if (tb[bo + 3] < box[0]) dx = box[0] - tb[bo + 3];
  else if (box[3] < tb[bo]) dx = tb[bo] - box[3];
  let dy = 0;
  if (tb[bo + 4] < box[1]) dy = box[1] - tb[bo + 4];
  else if (box[4] < tb[bo + 1]) dy = tb[bo + 1] - box[4];
  let dz = 0;
  if (tb[bo + 5] < box[2]) dz = box[2] - tb[bo + 5];
  else if (box[5] < tb[bo + 2]) dz = tb[bo + 2] - box[5];
  return dx * dx + dy * dy + dz * dz;
}

function islandsTouch(a, b) {
  if (boxGapSq(a.bbox, b.bbox) >= TOUCH_GAP_SQ) return false;
  const tbA = ensureTriBounds(a);
  const tbB = ensureTriBounds(b);
  if (a.triCount * b.triCount <= 64) {
    for (let i = 0; i < a.triCount; i++) {
      const boA = i * 6;
      if (triBoxGapSq(tbA, boA, b.bbox) >= TOUCH_GAP_SQ) continue;
      for (let j = 0; j < b.triCount; j++) {
        const boB = j * 6;
        let dx = 0;
        if (tbA[boA + 3] < tbB[boB]) dx = tbB[boB] - tbA[boA + 3];
        else if (tbB[boB + 3] < tbA[boA]) dx = tbA[boA] - tbB[boB + 3];
        let dy = 0;
        if (tbA[boA + 4] < tbB[boB + 1]) dy = tbB[boB + 1] - tbA[boA + 4];
        else if (tbB[boB + 4] < tbA[boA + 1]) dy = tbA[boA + 1] - tbB[boB + 4];
        let dz = 0;
        if (tbA[boA + 5] < tbB[boB + 2]) dz = tbB[boB + 2] - tbA[boA + 5];
        else if (tbB[boB + 5] < tbA[boA + 2]) dz = tbA[boA + 2] - tbB[boB + 5];
        if (dx * dx + dy * dy + dz * dz >= TOUCH_GAP_SQ) continue;
        if (trisWithinGap(a.coords, i * 9, b.coords, j * 9, TOUCH_GAP_SQ)) return true;
      }
    }
    return false;
  }
  const small = a.triCount <= b.triCount ? a : b;
  const large = small === a ? b : a;
  const bvh = buildBvh(large);
  const stack = [bvh.root];
  const tbS = ensureTriBounds(small);
  const tbL = ensureTriBounds(large);
  for (let i = 0; i < small.triCount; i++) {
    const boS = i * 6;
    if (triBoxGapSq(tbS, boS, large.bbox) >= TOUCH_GAP_SQ) continue;
    const oS = i * 9;
    stack.length = 1;
    stack[0] = bvh.root;
    while (stack.length > 0) {
      const node = stack.pop();
      if (triBoxGapSq(tbS, boS, node.box) >= TOUCH_GAP_SQ) continue;
      if (node.left) {
        stack.push(node.left);
        stack.push(node.right);
      } else {
        for (let k = node.start; k < node.end; k++) {
          const j = bvh.order[k];
          const boL = j * 6;
          let dx = 0;
          if (tbS[boS + 3] < tbL[boL]) dx = tbL[boL] - tbS[boS + 3];
          else if (tbL[boL + 3] < tbS[boS]) dx = tbS[boS] - tbL[boL + 3];
          let dy = 0;
          if (tbS[boS + 4] < tbL[boL + 1]) dy = tbL[boL + 1] - tbS[boS + 4];
          else if (tbL[boL + 4] < tbS[boS + 1]) dy = tbS[boS + 1] - tbL[boL + 4];
          let dz = 0;
          if (tbS[boS + 5] < tbL[boL + 2]) dz = tbL[boL + 2] - tbS[boS + 5];
          else if (tbL[boL + 5] < tbS[boS + 2]) dz = tbS[boS + 2] - tbL[boL + 5];
          if (dx * dx + dy * dy + dz * dz >= TOUCH_GAP_SQ) continue;
          if (trisWithinGap(small.coords, oS, large.coords, j * 9, TOUCH_GAP_SQ)) return true;
        }
      }
    }
  }
  return false;
}

function formatVol(v) {
  if (Math.abs(v) < 0.001 && v !== 0) return v.toExponential(2);
  return String(round3(v));
}

function round3(v) {
  return Math.round(v * 1000) / 1000;
}

function makeFinding(rule, file, island, detail) {
  return {
    rule,
    file,
    node: island.node,
    center: island.center.map(round3),
    size: island.size.map(round3),
    detail,
  };
}

function rayTriHit(ox, oy, oz, dx, dy, dz, coords, o) {
  const ax = coords[o],
    ay = coords[o + 1],
    az = coords[o + 2];
  const e1x = coords[o + 3] - ax,
    e1y = coords[o + 4] - ay,
    e1z = coords[o + 5] - az;
  const e2x = coords[o + 6] - ax,
    e2y = coords[o + 7] - ay,
    e2z = coords[o + 8] - az;
  const px = dy * e2z - dz * e2y;
  const py = dz * e2x - dx * e2z;
  const pz = dx * e2y - dy * e2x;
  const det = e1x * px + e1y * py + e1z * pz;
  if (det > -1e-9 && det < 1e-9) return null;
  const invDet = 1 / det;
  const tx = ox - ax,
    ty = oy - ay,
    tz = oz - az;
  const u = (tx * px + ty * py + tz * pz) * invDet;
  if (u < -1e-6 || u > 1 + 1e-6) return null;
  const qx = ty * e1z - tz * e1y;
  const qy = tz * e1x - tx * e1z;
  const qz = tx * e1y - ty * e1x;
  const v = (dx * qx + dy * qy + dz * qz) * invDet;
  if (v < -1e-6 || u + v > 1 + 1e-6) return null;
  const t = (e2x * qx + e2y * qy + e2z * qz) * invDet;
  if (t <= 1e-4) return null;
  const nx = e1y * e2z - e1z * e2y;
  const ny = e1z * e2x - e1x * e2z;
  const nz = e1x * e2y - e1y * e2x;
  return { t, dot: nx * dx + ny * dy + nz * dz };
}

export function analyzeGlb(
  bytes,
  relPath,
  { belowBodyCheck = true, grainMap = null, insidePoints = null } = {},
) {
  const { doc, bin } = parseGlb(bytes);
  const meshNodes = collectSceneMeshNodes(doc);
  const islands = [];
  for (const node of meshNodes) {
    islands.push(...extractNodeIslands(doc, bin, node));
  }
  const findings = [];
  const islandIndex = new Map();
  for (let i = 0; i < islands.length; i++) islandIndex.set(islands[i], i);
  const closedIslands = islands.filter((is) => is.closed);
  const insideDepth = new Map();
  const containPairs = [];
  for (let i = 0; i < closedIslands.length; i++) {
    const inner = closedIslands[i];
    const innerIdx = islandIndex.get(inner);
    const pt = islandSamplePoint(inner);
    let depth = 0;
    for (let j = 0; j < closedIslands.length; j++) {
      if (i === j) continue;
      const outer = closedIslands[j];
      if (!boxContains(outer.bbox, inner.bbox)) continue;
      if (rayInsideIsland(pt, outer)) {
        depth += 1;
        containPairs.push([innerIdx, islandIndex.get(outer)]);
      }
    }
    insideDepth.set(inner, depth);
  }
  for (const island of islands) {
    if (island.closed) {
      const depth = insideDepth.get(island) ?? 0;
      if (depth % 2 === 0 && island.signedVolume < -VOLUME_EPS) {
        findings.push(
          makeFinding(
            "L33",
            relPath,
            island,
            `closed island is inside out (signed volume ${formatVol(island.signedVolume)})`,
          ),
        );
      }
    }
    if (island.disagreeEdges > 0) {
      findings.push(
        makeFinding(
          "L34",
          relPath,
          island,
          `${island.disagreeEdges} shared edge(s) have disagreeing face winding`,
        ),
      );
    }
  }
  const skippedHanging = isChunkFile(relPath, meshNodes) || isDetailOverlayFile(relPath);
  if (!skippedHanging && islands.length > 1) {
    const uf = new UnionFind(islands.length);
    for (const [a, b] of containPairs) uf.union(a, b);
    const order = new Int32Array(islands.length);
    for (let i = 0; i < islands.length; i++) order[i] = i;
    order.sort((a, b) => islands[a].bbox[0] - islands[b].bbox[0]);
    for (let oi = 0; oi < order.length; oi++) {
      const i = order[oi];
      const a = islands[i];
      const maxXReach = a.bbox[3] + TOUCH_GAP_M;
      let ri = uf.find(i);
      for (let oj = oi + 1; oj < order.length; oj++) {
        const j = order[oj];
        const b = islands[j];
        if (b.bbox[0] >= maxXReach) break;
        const rj = uf.find(j);
        if (ri === rj) continue;
        if (islandsTouch(a, b)) {
          uf.union(ri, rj);
          ri = uf.find(i);
        }
      }
    }
    const groupMap = new Map();
    for (let i = 0; i < islands.length; i++) {
      const r = uf.find(i);
      let g = groupMap.get(r);
      if (!g) {
        g = {
          members: [],
          minX: Infinity,
          minY: Infinity,
          minZ: Infinity,
          maxX: -Infinity,
          maxY: -Infinity,
          maxZ: -Infinity,
          totalTris: 0,
          rep: null,
          repVol: -1,
          repTris: -1,
        };
        groupMap.set(r, g);
      }
      const isl = islands[i];
      const b = isl.bbox;
      g.members.push(i);
      if (b[0] < g.minX) g.minX = b[0];
      if (b[1] < g.minY) g.minY = b[1];
      if (b[2] < g.minZ) g.minZ = b[2];
      if (b[3] > g.maxX) g.maxX = b[3];
      if (b[4] > g.maxY) g.maxY = b[4];
      if (b[5] > g.maxZ) g.maxZ = b[5];
      g.totalTris += isl.triCount;
      const iVol = isl.size[0] * isl.size[1] * isl.size[2];
      if (iVol > g.repVol || (iVol === g.repVol && isl.triCount > g.repTris)) {
        g.rep = isl;
        g.repVol = iVol;
        g.repTris = isl.triCount;
      }
    }
    const groups = [...groupMap.values()];
    if (groups.length > 1) {
      let body = groups[0];
      let bodyVol = -1;
      let bodyArea = -1;
      for (const g of groups) {
        g.sizeX = g.maxX - g.minX;
        g.sizeY = g.maxY - g.minY;
        g.sizeZ = g.maxZ - g.minZ;
        const vol = g.sizeX * g.sizeY * g.sizeZ;
        const area = g.sizeX * g.sizeY + g.sizeY * g.sizeZ + g.sizeZ * g.sizeX;
        if (
          vol > bodyVol ||
          (vol === bodyVol && area > bodyArea) ||
          (vol === bodyVol && area === bodyArea && g.totalTris > body.totalTris)
        ) {
          body = g;
          bodyVol = vol;
          bodyArea = area;
        }
      }
      let groundY = body.minY;
      for (const g of groups) {
        const eligible =
          !belowBodyCheck ||
          g === body ||
          (g.sizeX >= body.sizeX * 0.1 && g.sizeZ >= body.sizeZ * 0.1);
        if (eligible && g.minY < groundY) groundY = g.minY;
      }
      for (const g of groups) {
        if (g === body) continue;
        if (Math.abs(g.minY - groundY) <= GROUND_TOL_M) continue;
        const suffix = g.members.length > 1 ? ` (group of ${g.members.length} pieces)` : "";
        const detail =
          g.minY < groundY - GROUND_TOL_M
            ? `island hangs ${round3(groundY - g.minY)}m below base with no surface within ${TOUCH_GAP_M}m${suffix}`
            : `island floats ${round3(g.minY - groundY)}m above file base with no surface within ${TOUCH_GAP_M}m${suffix}`;
        findings.push(makeFinding("L35", relPath, g.rep, detail));
      }
    }
  }
  if (grainMap) {
    const worldNum = /world_one\//i.test(relPath)
      ? 1
      : /world_two\//i.test(relPath)
        ? 2
        : /world_three\//i.test(relPath)
          ? 3
          : 0;
    const table = worldNum ? grainMap[worldNum] : null;
    if (table) {
      for (const isl of islands) {
        const grain = isl.matName ? table[isl.matName] : undefined;
        if (grain !== "vertical" && grain !== "horizontal") continue;
        const [sx, sy, sz] = isl.size;
        const sorted = [sx, sy, sz].sort((a, b) => b - a);
        if (sorted[0] < 2.5 * Math.max(sorted[1], 1e-4)) continue;
        const upright = sy >= sx && sy >= sz;
        if (grain === "vertical" && !upright) {
          findings.push(
            makeFinding(
              "L36",
              relPath,
              isl,
              `vertical-grain timber (${isl.matName}) runs horizontally (${sx.toFixed(2)}x${sy.toFixed(2)}x${sz.toFixed(2)})`,
            ),
          );
        } else if (grain === "horizontal" && upright) {
          findings.push(
            makeFinding(
              "L36",
              relPath,
              isl,
              `horizontal-grain timber (${isl.matName}) runs vertically (${sx.toFixed(2)}x${sy.toFixed(2)}x${sz.toFixed(2)})`,
            ),
          );
        }
      }
    }
  }
  if (Array.isArray(insidePoints) && insidePoints.length > 0) {
    for (const pt of insidePoints) {
      const [ox, oy, oz] = pt;
      let backCount = 0;
      let firstBack = null;
      for (const [dx, dy, dz] of INSIDE_RAY_DIRS) {
        let bestT = Infinity;
        let bestDot = 0;
        let bestIsl = null;
        for (const isl of islands) {
          const c = isl.coords;
          for (let i = 0; i < isl.triCount; i++) {
            const hit = rayTriHit(ox, oy, oz, dx, dy, dz, c, i * 9);
            if (!hit || hit.t >= bestT) continue;
            bestT = hit.t;
            bestDot = isl.mirrored ? -hit.dot : hit.dot;
            bestIsl = isl;
          }
        }
        if (bestIsl && bestDot > 1e-6) {
          backCount += 1;
          if (!firstBack) firstBack = bestIsl;
        }
      }
      if (backCount > 0 && firstBack) {
        findings.push(
          makeFinding(
            "L37",
            relPath,
            firstBack,
            `${backCount}/${INSIDE_RAY_DIRS.length} rays from inside point (${pt.join(",")}) hit backfaces`,
          ),
        );
      }
    }
  }
  return {
    findings,
    skippedHanging,
    stats: { nodes: meshNodes.length, islands: islands.length, closed: closedIslands.length },
  };
}

export function countByFileRule(findings) {
  const counts = {};
  for (const f of findings) {
    if (!counts[f.file]) counts[f.file] = {};
    counts[f.file][f.rule] = (counts[f.file][f.rule] ?? 0) + 1;
  }
  const sorted = {};
  for (const file of Object.keys(counts).sort()) {
    const rules = {};
    for (const rule of Object.keys(counts[file]).sort()) rules[rule] = counts[file][rule];
    sorted[file] = rules;
  }
  return sorted;
}

export function applyModelBaseline(findings, baselineFiles = {}) {
  const counts = countByFileRule(findings);
  const violations = [];
  const stale = [];
  const active = [];
  const byFileRule = new Map();
  for (const f of findings) {
    const k = `${f.file}\0${f.rule}`;
    let arr = byFileRule.get(k);
    if (!arr) {
      arr = [];
      byFileRule.set(k, arr);
    }
    arr.push(f);
  }
  for (const [file, rules] of Object.entries(counts)) {
    for (const [rule, count] of Object.entries(rules)) {
      const base = baselineFiles[file]?.[rule] ?? 0;
      if (count > base) {
        violations.push({
          rule,
          file,
          count,
          baseline: base,
          delta: count - base,
          samples: (byFileRule.get(`${file}\0${rule}`) ?? []).slice(0, 3),
        });
        active.push(...(byFileRule.get(`${file}\0${rule}`) ?? []));
      }
    }
  }
  for (const [file, rules] of Object.entries(baselineFiles).sort(([a], [b]) =>
    a.localeCompare(b),
  )) {
    for (const [rule, base] of Object.entries(rules).sort(([a], [b]) => a.localeCompare(b))) {
      const count = counts[file]?.[rule] ?? 0;
      if (count < base) {
        stale.push({
          rule,
          file,
          count,
          baseline: base,
          delta: count - base,
        });
      }
    }
  }
  return { counts, active, violations, stale };
}

function loadCache(cachePath, scriptHash) {
  if (!cachePath || !existsSync(cachePath)) return { files: {}, rebuilt: true };
  try {
    const parsed = JSON.parse(readFileSync(cachePath, "utf8"));
    if (
      !parsed ||
      typeof parsed !== "object" ||
      parsed.version !== CACHE_VERSION ||
      parsed.scriptHash !== scriptHash ||
      !parsed.files ||
      typeof parsed.files !== "object" ||
      Array.isArray(parsed.files)
    ) {
      return { files: {}, rebuilt: true };
    }
    return { files: parsed.files, rebuilt: false };
  } catch {
    return { files: {}, rebuilt: true };
  }
}

function prepareModelCheck({
  sketchDir = path.join(REPO_ROOT, "sketches", "core-loop"),
  modelsDir = path.join(REPO_ROOT, "sketches", "core-loop", "assets", "models"),
  baseDir = REPO_ROOT,
  cachePath = "",
  useCache = Boolean(cachePath),
  scriptHash = sha256File(SELF_PATH),
  grainMap = loadSurfaceGrainMap(sketchDir),
  insideMap = loadInsidePoints(sketchDir),
} = {}) {
  const effectiveHash = createHash("sha256")
    .update(scriptHash)
    .update("\0")
    .update(JSON.stringify(grainMap))
    .update("\0")
    .update(JSON.stringify(insideMap))
    .digest("hex");
  const files = walkFiles(modelsDir, { baseDir: modelsDir, extensions: new Set([".glb"]) }).sort(
    (a, b) => a.rel.localeCompare(b.rel),
  );
  const canCache = Boolean(useCache && cachePath);
  const loaded = canCache ? loadCache(cachePath, effectiveHash) : { files: {}, rebuilt: false };
  const cachedFiles = loaded.files;
  const slots = new Array(files.length);
  const misses = [];
  for (let i = 0; i < files.length; i++) {
    const entry = files[i];
    const rel = path.relative(baseDir, entry.full).split(path.sep).join("/");
    let st = null;
    if (canCache) {
      try {
        st = statSync(entry.full);
        const hit = cachedFiles[rel];
        if (
          hit &&
          hit.size === st.size &&
          hit.mtimeMs === st.mtimeMs &&
          Array.isArray(hit.findings) &&
          typeof hit.skippedHanging === "boolean" &&
          Number.isFinite(hit.islands)
        ) {
          slots[i] = { rel, hit };
          continue;
        }
      } catch {
        st = null;
      }
    }
    const missIndex = misses.length;
    misses.push({ full: entry.full, rel });
    slots[i] = { rel, full: entry.full, st, missIndex };
  }
  return {
    files,
    canCache,
    cachePath,
    effectiveHash,
    loaded,
    cachedFiles,
    grainMap,
    insideMap,
    slots,
    misses,
  };
}

function runMissesSync(misses, grainMap, insideMap) {
  const out = new Array(misses.length);
  for (let i = 0; i < misses.length; i++) {
    const { full, rel } = misses[i];
    try {
      const res = analyzeGlb(readFileSync(full), rel, {
        grainMap,
        insidePoints: insideMap[rel] ?? null,
      });
      out[i] = { ok: true, res };
    } catch (err) {
      out[i] = { ok: false, error: err instanceof Error ? err.message : String(err) };
    }
  }
  return out;
}

async function runMissesParallel(misses, grainMap, insideMap) {
  const workerCount = Math.min(4, Math.max(1, availableParallelism()));
  if (misses.length < 16 || workerCount <= 1) {
    return runMissesSync(misses, grainMap, insideMap);
  }
  const buckets = Array.from({ length: workerCount }, () => []);
  for (let i = 0; i < misses.length; i++) {
    buckets[i % workerCount].push({ idx: i, full: misses[i].full, rel: misses[i].rel });
  }
  const out = new Array(misses.length);
  await Promise.all(
    buckets.map(
      (entries) =>
        new Promise((resolve, reject) => {
          const worker = new Worker(new URL(import.meta.url), {
            workerData: { modelCheckWorker: true, grainMap, insideMap, entries },
          });
          let settled = false;
          worker.on("message", (items) => {
            for (const item of items) out[item.idx] = item;
            settled = true;
            resolve();
          });
          worker.on("error", (err) => {
            if (!settled) {
              settled = true;
              reject(err);
            }
          });
          worker.on("exit", (code) => {
            if (!settled) {
              settled = true;
              reject(new Error(`model-check worker exited with code ${code}`));
            }
          });
        }),
    ),
  );
  return out;
}

function finalizeModelCheck(plan, missResults) {
  const { files, canCache, cachePath, effectiveHash, loaded, cachedFiles, slots } = plan;
  const nextFiles = {};
  let dirty = loaded.rebuilt;
  let cacheHits = 0;
  let cacheMisses = 0;
  const findings = [];
  const errors = [];
  let skippedHangingFiles = 0;
  let totalIslands = 0;
  for (let i = 0; i < slots.length; i++) {
    const slot = slots[i];
    if (slot.hit) {
      cacheHits += 1;
      findings.push(...slot.hit.findings);
      if (slot.hit.skippedHanging) skippedHangingFiles += 1;
      totalIslands += slot.hit.islands;
      nextFiles[slot.rel] = slot.hit;
      continue;
    }
    const item = missResults[slot.missIndex];
    if (item.ok) {
      const res = item.res;
      findings.push(...res.findings);
      if (res.skippedHanging) skippedHangingFiles += 1;
      totalIslands += res.stats.islands;
      if (canCache) {
        cacheMisses += 1;
        dirty = true;
        const st = slot.st ?? statSync(slot.full);
        nextFiles[slot.rel] = {
          size: st.size,
          mtimeMs: st.mtimeMs,
          findings: res.findings,
          skippedHanging: res.skippedHanging,
          islands: res.stats.islands,
        };
      }
    } else {
      errors.push({ file: slot.rel, error: item.error });
      if (canCache) dirty = true;
    }
  }
  if (canCache) {
    if (Object.keys(cachedFiles).length !== Object.keys(nextFiles).length) dirty = true;
    if (dirty && errors.length === 0) {
      writeJsonAtomic(cachePath, {
        version: CACHE_VERSION,
        scriptHash: effectiveHash,
        files: nextFiles,
      });
    }
  }
  return {
    findings,
    errors,
    cache: {
      enabled: canCache,
      hits: cacheHits,
      misses: cacheMisses,
      rebuilt: loaded.rebuilt,
    },
    stats: {
      files: files.length,
      islands: totalIslands,
      skippedHangingFiles,
    },
  };
}

export function checkModels(options = {}) {
  const plan = prepareModelCheck(options);
  const missResults = runMissesSync(plan.misses, plan.grainMap, plan.insideMap);
  return finalizeModelCheck(plan, missResults);
}

async function checkModelsCli(options = {}) {
  const plan = prepareModelCheck(options);
  const missResults = await runMissesParallel(plan.misses, plan.grainMap, plan.insideMap);
  return finalizeModelCheck(plan, missResults);
}

function resolveModelCachePath(modelsDir, cachePath) {
  if (cachePath !== undefined) return cachePath;
  const defaultModelsDir = path.join(REPO_ROOT, "sketches", "core-loop", "assets", "models");
  return path.resolve(modelsDir) === path.resolve(defaultModelsDir) ? DEFAULT_CACHE_FILE : "";
}

function finishRunModelCheck(result, baselinePath) {
  const baselineFiles =
    baselinePath && existsSync(baselinePath)
      ? (JSON.parse(readFileSync(baselinePath, "utf8")).files ?? {})
      : {};
  const applied = applyModelBaseline(result.findings, baselineFiles);
  return {
    ...result,
    rawFindings: result.findings,
    ...applied,
  };
}

export function runModelCheck({
  sketchDir = path.join(REPO_ROOT, "sketches", "core-loop"),
  modelsDir = path.join(sketchDir, "assets", "models"),
  baselinePath = BASELINE_FILE,
  baseDir = REPO_ROOT,
  cachePath,
  useCache = true,
  scriptHash,
} = {}) {
  const resolvedCachePath = resolveModelCachePath(modelsDir, cachePath);
  const result = checkModels({
    sketchDir,
    modelsDir,
    baseDir,
    cachePath: resolvedCachePath,
    useCache,
    scriptHash,
  });
  return finishRunModelCheck(result, baselinePath);
}

export function formatModelFinding(item) {
  const c = item.center.map((v) => v.toFixed(3)).join(",");
  const s = item.size.map((v) => v.toFixed(3)).join(",");
  return `${item.rule} ${item.file} [${item.node}] center=(${c}) size=(${s}) ${item.detail}`;
}

function runModelCheckWorker() {
  const { grainMap, insideMap, entries } = workerData;
  const results = new Array(entries.length);
  for (let i = 0; i < entries.length; i++) {
    const { idx, full, rel } = entries[i];
    try {
      const res = analyzeGlb(readFileSync(full), rel, {
        grainMap,
        insidePoints: insideMap[rel] ?? null,
      });
      results[i] = { idx, ok: true, res };
    } catch (err) {
      results[i] = { idx, ok: false, error: err instanceof Error ? err.message : String(err) };
    }
  }
  // oxlint-disable-next-line unicorn/require-post-message-target-origin -- Node worker_threads MessagePort, not window.postMessage
  parentPort.postMessage(results);
}

async function main() {
  const started = Date.now();
  const args = parseCliArgs(process.argv.slice(2), {
    flags: ["write-baseline", "json", "no-baseline", "no-cache"],
    values: ["sketch-dir", "models-dir", "baseline", "cache", "top"],
  });
  const sketchDir = args.values["sketch-dir"]
    ? path.resolve(args.values["sketch-dir"])
    : path.join(REPO_ROOT, "sketches", "core-loop");
  const modelsDir = args.values["models-dir"]
    ? path.resolve(args.values["models-dir"])
    : path.join(sketchDir, "assets", "models");
  const baselinePath = args.values.baseline ? path.resolve(args.values.baseline) : BASELINE_FILE;
  const cachePath = args.values.cache ? path.resolve(args.values.cache) : undefined;
  const baseDir =
    args.values["models-dir"] && !args.values["sketch-dir"] ? path.dirname(modelsDir) : REPO_ROOT;

  if (args.values["write-baseline"]) {
    const res = await checkModelsCli({ modelsDir, baseDir, useCache: false });
    if (res.errors.length > 0) {
      for (const e of res.errors) console.error(`ERROR ${e.file}: ${e.error}`);
      process.exit(1);
    }
    const counts = countByFileRule(res.findings);
    writeJsonAtomic(baselinePath, { files: counts });
    console.log(
      `model-check: wrote baseline for ${Object.keys(counts).length} file(s), ${res.findings.length} finding(s) (${res.stats.files} GLBs, ${Date.now() - started}ms)`,
    );
    return;
  }

  const resolvedCachePath = resolveModelCachePath(modelsDir, cachePath);
  const rawResult = await checkModelsCli({
    sketchDir,
    modelsDir,
    baseDir,
    cachePath: resolvedCachePath,
    useCache: !args.values["no-cache"],
  });
  const res = finishRunModelCheck(rawResult, args.values["no-baseline"] ? "" : baselinePath);
  const elapsed = Date.now() - started;

  if (args.values.json) {
    console.log(JSON.stringify({ ...res, elapsedMs: elapsed }, null, 2));
    process.exit(
      res.errors.length === 0 && res.violations.length === 0 && res.stale.length === 0 ? 0 : 1,
    );
  }

  for (const e of res.errors) console.log(`ERROR ${e.file}: ${e.error}`);
  if (args.values["no-baseline"]) {
    const top = args.values.top ? Number(args.values.top) : res.rawFindings.length;
    for (const item of res.rawFindings.slice(0, top)) console.log(formatModelFinding(item));
  } else {
    for (const v of res.violations) {
      console.log(
        `${v.rule} ${v.file}: ${v.count} finding(s), baseline ${v.baseline} (+${v.delta})`,
      );
      for (const sample of v.samples) console.log(`  ${formatModelFinding(sample)}`);
    }
    for (const s of res.stale) {
      console.log(
        `BASELINE ${s.file}: ${s.rule} dropped from ${s.baseline} to ${s.count}; update scripts/model-check.baseline.json`,
      );
    }
  }
  const byRule = Object.keys(MODEL_RULES)
    .map((r) => `${r}=${res.rawFindings.filter((f) => f.rule === r).length}`)
    .join(" ");
  const ok = res.errors.length === 0 && res.violations.length === 0 && res.stale.length === 0;
  console.log(
    `model-check ${ok ? "pass" : "fail"}: ${res.violations.length} raised, ${res.stale.length} stale, ${res.errors.length} errors (${byRule}; ${res.stats.files} GLBs, ${res.stats.islands} islands, ${res.stats.skippedHangingFiles} chunk files skipped, ${elapsed}ms)`,
  );
  process.exit(ok ? 0 : 1);
}

if (!isMainThread && workerData?.modelCheckWorker) {
  runModelCheckWorker();
} else if (isMainThread && isMain(import.meta.url)) {
  await main();
}
