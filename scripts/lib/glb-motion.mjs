import { readFileSync } from "node:fs";

// Reads a .glb and moves it without the engine: joints, clips and skinned surfaces.
// Lengths are in metres of the file, angles in degrees, quaternions are [x, y, z, w].

const READ = {
  5120: ["getInt8", 1, 127],
  5121: ["getUint8", 1, 255],
  5122: ["getInt16", 2, 32767],
  5123: ["getUint16", 2, 65535],
  5125: ["getUint32", 4, 1],
  5126: ["getFloat32", 4, 1],
};
const WIDTH = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };
const DEG = 180 / Math.PI;

export const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
export const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export const cross = (a, b) => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];
export const size = (a) => Math.hypot(a[0], a[1], a[2]);
export const unit = (a) => {
  const long = size(a) || 1;
  return [a[0] / long, a[1] / long, a[2] / long];
};

export function times(a, b) {
  return [
    a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
    a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
    a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
    a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
  ];
}
export const back = (q) => [-q[0], -q[1], -q[2], q[3]];
export function turned(q, v) {
  const t = cross(q, v).map((n) => 2 * n);
  const c = cross(q, t);
  return [v[0] + q[3] * t[0] + c[0], v[1] + q[3] * t[1] + c[1], v[2] + q[3] * t[2] + c[2]];
}
// The angle between two turns.
export function apart(a, b) {
  const d = times(back(a), b);
  return 2 * DEG * Math.atan2(Math.hypot(d[0], d[1], d[2]), Math.abs(d[3]));
}
// How far `q` turns about `axis`, from -180 to 180.
export function about(q, axis) {
  const s = q[3] < 0 ? -1 : 1;
  return 2 * DEG * Math.atan2(s * dot(q, axis), s * q[3]);
}

function slerp(a, b, t) {
  let c = a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3];
  const s = c < 0 ? -1 : 1;
  c = Math.min(1, c * s);
  const angle = Math.acos(c);
  const [u, v] =
    angle < 1e-4
      ? [1 - t, t * s]
      : [Math.sin((1 - t) * angle) / Math.sin(angle), (s * Math.sin(t * angle)) / Math.sin(angle)];
  const q = a.map((n, i) => n * u + b[i] * v);
  const long = Math.hypot(...q);
  return q.map((n) => n / long);
}

function matrix(t, q, s) {
  const [x, y, z, w] = q;
  return [
    (1 - 2 * (y * y + z * z)) * s[0],
    2 * (x * y + z * w) * s[0],
    2 * (x * z - y * w) * s[0],
    0,
    2 * (x * y - z * w) * s[1],
    (1 - 2 * (x * x + z * z)) * s[1],
    2 * (y * z + x * w) * s[1],
    0,
    2 * (x * z + y * w) * s[2],
    2 * (y * z - x * w) * s[2],
    (1 - 2 * (x * x + y * y)) * s[2],
    0,
    ...t,
    1,
  ];
}
function through(a, b) {
  const out = Array(16);
  for (let c = 0; c < 4; c++)
    for (let r = 0; r < 4; r++)
      out[c * 4 + r] =
        a[r] * b[c * 4] +
        a[4 + r] * b[c * 4 + 1] +
        a[8 + r] * b[c * 4 + 2] +
        a[12 + r] * b[c * 4 + 3];
  return out;
}
export const placed = (m, v) => [
  m[0] * v[0] + m[4] * v[1] + m[8] * v[2] + m[12],
  m[1] * v[0] + m[5] * v[1] + m[9] * v[2] + m[13],
  m[2] * v[0] + m[6] * v[1] + m[10] * v[2] + m[14],
];

export function readGlb(file) {
  return new Rig(readFileSync(file));
}

export class Rig {
  constructor(bytes) {
    if (bytes.toString("latin1", 0, 4) !== "glTF") throw new Error("not a .glb file");
    const head = bytes.readUInt32LE(12);
    this.gltf = JSON.parse(bytes.toString("utf8", 20, 20 + head));
    this.bin = new DataView(bytes.buffer, bytes.byteOffset + 28 + head);
    this.held = new Map();
    this.nodes = this.gltf.nodes.map((n, i) => ({
      name: n.name ?? `node ${i}`,
      parent: -1,
      children: n.children ?? [],
      t: n.translation ?? [0, 0, 0],
      q: n.rotation ?? [0, 0, 0, 1],
      s: n.scale ?? [1, 1, 1],
      mesh: n.mesh,
      skin: n.skin,
    }));
    if (this.gltf.nodes.some((n) => n.matrix)) throw new Error("nodes with a matrix are not read");
    this.nodes.forEach((n, i) => n.children.forEach((c) => (this.nodes[c].parent = i)));
    this.order = [];
    const visit = (i) => {
      this.order.push(i);
      this.nodes[i].children.forEach(visit);
    };
    this.nodes.forEach((n, i) => n.parent < 0 && visit(i));
    this.clips = new Map((this.gltf.animations ?? []).map((a) => [a.name, this.#clip(a)]));
  }

  node(name) {
    return this.nodes.findIndex((n) => n.name === name);
  }

  under(i, top) {
    for (; i >= 0; i = this.nodes[i].parent) if (i === top) return true;
    return false;
  }

  numbers(index) {
    if (this.held.has(index)) return this.held.get(index);
    const a = this.gltf.accessors[index];
    if (a.sparse || a.bufferView === undefined) throw new Error("sparse numbers are not read");
    const view = this.gltf.bufferViews[a.bufferView];
    const [read, bytes, most] = READ[a.componentType];
    const width = WIDTH[a.type];
    const stride = view.byteStride ?? width * bytes;
    const start = (view.byteOffset ?? 0) + (a.byteOffset ?? 0);
    const out = new Float64Array(a.count * width);
    for (let i = 0; i < a.count; i++)
      for (let k = 0; k < width; k++) {
        const n = this.bin[read](start + i * stride + k * bytes, true);
        out[i * width + k] = a.normalized ? Math.max(-1, n / most) : n;
      }
    this.held.set(index, out);
    return out;
  }

  #clip(a) {
    let length = 0;
    let step = Infinity;
    const tracks = [];
    for (const c of a.channels) {
      const s = a.samplers[c.sampler];
      if (s.interpolation === "CUBICSPLINE") throw new Error(`${a.name}: curved keys are not read`);
      if (c.target.node === undefined || c.target.path === "weights") continue;
      const at = this.numbers(s.input);
      length = Math.max(length, at.at(-1));
      for (let i = 1; i < at.length && at.length > 2; i++) step = Math.min(step, at[i] - at[i - 1]);
      tracks.push({
        node: c.target.node,
        path: c.target.path,
        at,
        values: this.numbers(s.output),
        steps: s.interpolation === "STEP",
      });
    }
    // Nobody keys faster than 60 a second: closer keys are two values at one moment.
    return { name: a.name, length, step: Math.max(1 / 60, Math.min(step, 1 / 20)), tracks };
  }

  // Every node's own place at `time`; without a clip, as the file rests.
  local(clip, time) {
    const pose = this.nodes.map((n) => ({ t: n.t, q: n.q, s: n.s }));
    for (const track of clip?.tracks ?? []) {
      const width = track.path === "rotation" ? 4 : 3;
      const get = (i) => [...track.values.subarray(i * width, i * width + width)];
      let k = track.at.findIndex((at) => at > time + 1e-6);
      let value;
      if (k === 0) value = get(0);
      else if (k < 0) value = get(track.at.length - 1);
      else {
        const share = (time - track.at[k - 1]) / (track.at[k] - track.at[k - 1]);
        const [a, b] = [get(k - 1), get(k)];
        if (track.steps) value = a;
        else if (width === 4) value = slerp(a, b, Math.max(0, share));
        else value = a.map((n, i) => n + (b[i] - n) * Math.max(0, share));
      }
      pose[track.node][{ rotation: "q", translation: "t", scale: "s" }[track.path]] = value;
    }
    return pose;
  }

  world(pose) {
    const out = Array(this.nodes.length);
    for (const i of this.order) {
      const own = matrix(pose[i].t, pose[i].q, pose[i].s);
      const parent = this.nodes[i].parent;
      out[i] = parent < 0 ? own : through(out[parent], own);
    }
    return out;
  }

  // The drawn surface: points held by up to four joints each, and triangles. `joint` is the one that holds a point most.
  get surface() {
    if (this.skin) return this.skin;
    const points = [];
    const holds = [];
    const shares = [];
    const joint = [];
    const triangles = [];
    this.nodes.forEach((n, i) => {
      if (n.mesh === undefined) return;
      const skin = n.skin === undefined ? null : this.gltf.skins[n.skin];
      const binds = skin && this.numbers(skin.inverseBindMatrices);
      for (const p of this.gltf.meshes[n.mesh].primitives) {
        if ((p.mode ?? 4) !== 4) continue;
        const first = joint.length;
        const place = this.numbers(p.attributes.POSITION);
        const j = skin && this.numbers(p.attributes.JOINTS_0);
        const w = skin && this.numbers(p.attributes.WEIGHTS_0);
        for (let v = 0; v < place.length / 3; v++) {
          const at = [place[v * 3], place[v * 3 + 1], place[v * 3 + 2]];
          let most = 0;
          for (let k = 0; k < 4; k++) {
            const share = skin ? w[v * 4 + k] : k ? 0 : 1;
            const slot = skin ? j[v * 4 + k] : 0;
            const local = skin ? placed(binds.subarray(slot * 16, slot * 16 + 16), at) : at;
            points.push(...local);
            holds.push(skin ? skin.joints[slot] : i);
            shares.push(share);
            if (share > shares[(first + v) * 4 + most]) most = k;
          }
          joint.push(holds[(first + v) * 4 + most]);
        }
        const list =
          p.indices === undefined ? [...Array(place.length / 3).keys()] : this.numbers(p.indices);
        for (const v of list) triangles.push(first + v);
      }
    });
    this.skin = {
      points: new Float64Array(points),
      holds: new Int32Array(holds),
      shares: new Float64Array(shares),
      joint: new Int32Array(joint),
      triangles: new Int32Array(triangles),
    };
    return this.skin;
  }

  // Where the points `which` of the surface are, one after the other.
  skinned(world, which) {
    const { points, holds, shares } = this.surface;
    const out = new Float64Array(which.length * 3);
    which.forEach((v, i) => {
      for (let k = v * 4; k < v * 4 + 4; k++) {
        const share = shares[k];
        if (!share) continue;
        const m = world[holds[k]];
        const [x, y, z] = [points[k * 3], points[k * 3 + 1], points[k * 3 + 2]];
        out[i * 3] += share * (m[0] * x + m[4] * y + m[8] * z + m[12]);
        out[i * 3 + 1] += share * (m[1] * x + m[5] * y + m[9] * z + m[13]);
        out[i * 3 + 2] += share * (m[2] * x + m[6] * y + m[10] * z + m[14]);
      }
    });
    return out;
  }
}

function nearest(p, a, b, c) {
  const ab = sub(b, a);
  const ac = sub(c, a);
  const n = cross(ab, ac);
  const area = dot(n, n);
  const ap = sub(p, a);
  if (area > 0) {
    const v = dot(cross(ap, ac), n) / area;
    const w = dot(cross(ab, ap), n) / area;
    if (v >= 0 && w >= 0 && v + w <= 1) return Math.abs(dot(ap, n)) / Math.sqrt(area);
  }
  const edge = (from, to) => {
    const d = sub(to, from);
    const f = sub(p, from);
    const t = Math.min(1, Math.max(0, dot(f, d) / (dot(d, d) || 1)));
    return Math.hypot(f[0] - t * d[0], f[1] - t * d[1], f[2] - t * d[2]);
  };
  return Math.min(edge(a, b), edge(b, c), edge(c, a));
}

// The body is many closed shells that overlap, with a few holes: the shells crossed on the way out of a point are counted
// along two lines, and both must say inside. `places` and `points` hold x, y, z one after the other.
export function insideOf(places, faces, points) {
  const count = points.length / 3;
  const crossed = [new Int32Array(count), new Int32Array(count)];
  const N = 32;
  for (const axis of [0, 1]) {
    const [u, v] = [(axis + 1) % 3, (axis + 2) % 3];
    const low = [Infinity, Infinity];
    const high = [-Infinity, -Infinity];
    for (let i = 0; i < count; i++)
      [u, v].forEach((d, k) => {
        low[k] = Math.min(low[k], points[i * 3 + d]);
        high[k] = Math.max(high[k], points[i * 3 + d]);
      });
    const wide = [(high[0] - low[0]) / N || 1, (high[1] - low[1]) / N || 1];
    const cells = Array.from({ length: N * N }, () => []);
    const cell = (k, n) => Math.min(N - 1, Math.max(0, Math.floor((n - low[k]) / wide[k])));
    for (let i = 0; i < count; i++)
      cells[cell(0, points[i * 3 + u]) * N + cell(1, points[i * 3 + v])].push(i);
    for (let t = 0; t < faces.length; t += 3) {
      const [a, b, c] = [faces[t] * 3, faces[t + 1] * 3, faces[t + 2] * 3];
      const [au, bu, cu] = [places[a + u], places[b + u], places[c + u]];
      const [av, bv, cv] = [places[a + v], places[b + v], places[c + v]];
      const u0 = Math.min(au, bu, cu);
      const u1 = Math.max(au, bu, cu);
      const v0 = Math.min(av, bv, cv);
      const v1 = Math.max(av, bv, cv);
      if (u1 < low[0] || u0 > high[0] || v1 < low[1] || v0 > high[1]) continue;
      const [x1, y1] = [cell(0, u1), cell(1, v1)];
      for (let x = cell(0, u0); x <= x1; x++)
        for (let y = cell(1, v0); y <= y1; y++)
          for (const i of cells[x * N + y]) {
            const pu = points[i * 3 + u];
            const pv = points[i * 3 + v];
            const p = (cu - bu) * (pv - bv) - (cv - bv) * (pu - bu);
            const q = (au - cu) * (pv - cv) - (av - cv) * (pu - cu);
            const r = (bu - au) * (pv - av) - (bv - av) * (pu - au);
            const area = p + q + r;
            if (!area || p > 0 !== area > 0 || q > 0 !== area > 0 || r > 0 !== area > 0) continue;
            const at = (p * places[a + axis] + q * places[b + axis] + r * places[c + axis]) / area;
            if (at > points[i * 3 + axis]) crossed[axis][i] += area > 0 ? 1 : -1;
          }
    }
  }
  return crossed[0].map((n, i) => (n > 0 && crossed[1][i] > 0 ? 1 : 0));
}

// How far the point `p` is from the surface, and the triangle that is nearest. Answers null as soon as a corner is
// nearer than `least`: then the point does not lie deeper than that.
export function depthOf(places, faces, p, least = 0) {
  for (let i = 0; i < places.length; i += 3)
    if (Math.hypot(places[i] - p[0], places[i + 1] - p[1], places[i + 2] - p[2]) < least)
      return null;
  let best = Infinity;
  let which = -1;
  const corner = (v) => [places[v * 3], places[v * 3 + 1], places[v * 3 + 2]];
  for (let t = 0; t < faces.length; t += 3) {
    let far = false;
    for (let d = 0; d < 3 && !far; d++) {
      const [a, b, c] = [0, 1, 2].map((k) => places[faces[t + k] * 3 + d] - p[d]);
      far = Math.min(a, b, c) > best || Math.max(a, b, c) < -best;
    }
    if (far) continue;
    const gap = nearest(p, corner(faces[t]), corner(faces[t + 1]), corner(faces[t + 2]));
    if (gap < best) [best, which] = [gap, t / 3];
    if (best < least) return null;
  }
  return { depth: best, triangle: which };
}
