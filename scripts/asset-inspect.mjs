import fs from "node:fs";
import path from "node:path";
import { profiles } from "./asset-profiles.mjs";
import { isMain } from "./lib/cli.mjs";
import { sha256Hex as hash } from "./lib/fs-walk.mjs";

const LITTLE_ENDIAN = new Uint8Array(new Uint16Array([1]).buffer)[0] === 1;
const UTF8_FATAL = new TextDecoder("utf-8", { fatal: true });
const NEG_ZERO_I32 = -2147483648;
const SCRATCH_TABLE_MAX = 262144;
const SCRATCH_HASHES_MAX = 131072;
const SCRATCH_BYTES_MAX = 4194304;
let scratchTable = new Int32Array(0);
let scratchHashes = new Int32Array(0);
let scratchBytes = new Uint8Array(0);

function weldTableBuffer(size) {
  let buf;
  if (size <= SCRATCH_TABLE_MAX) {
    if (scratchTable.length < size) scratchTable = new Int32Array(size);
    buf = scratchTable;
  } else {
    buf = new Int32Array(size);
  }
  buf.fill(-1, 0, size);
  return buf;
}

function weldHashesBuffer(size) {
  if (size <= SCRATCH_HASHES_MAX) {
    if (scratchHashes.length < size) scratchHashes = new Int32Array(size);
    return scratchHashes;
  }
  return new Int32Array(size);
}

function weldBytesBuffer(size) {
  if (size <= SCRATCH_BYTES_MAX) {
    if (scratchBytes.length < size) scratchBytes = new Uint8Array(size);
    return scratchBytes;
  }
  return new Uint8Array(size);
}

function countWeldedVertices(accessorsOf, bin, count) {
  const attrCount = accessorsOf.length;
  let keyBytes = 0;
  let canUseI32 = LITTLE_ENDIAN;
  for (let k = 0; k < attrCount; k++) {
    const a = accessorsOf[k];
    keyBytes += a.elementBytes;
    if (canUseI32) {
      if ((a.elementBytes & 3) !== 0 || a.sparseMap) {
        canUseI32 = false;
      } else if (a.hasBase && (((bin.byteOffset + a.offset) & 3) !== 0 || (a.stride & 3) !== 0)) {
        canUseI32 = false;
      }
    }
  }
  let tableSize = 16;
  while (tableSize < count * 2) tableSize *= 2;
  const mask = tableSize - 1;
  const table = weldTableBuffer(tableSize);

  if (canUseI32) {
    const hashes = weldHashesBuffer(count);
    const attrViews = new Array(attrCount);
    const attrSteps = new Int32Array(attrCount);
    const attrWords = new Int32Array(attrCount);
    const attrIsFloat = new Uint8Array(attrCount);
    for (let k = 0; k < attrCount; k++) {
      const a = accessorsOf[k];
      const words = a.elementBytes >> 2;
      attrWords[k] = words;
      attrIsFloat[k] = a.componentType === 5126 ? 1 : 0;
      if (a.hasBase) {
        const step = a.stride >> 2;
        attrSteps[k] = step;
        attrViews[k] = new Int32Array(
          bin.buffer,
          bin.byteOffset + a.offset,
          (count - 1) * step + words,
        );
      } else {
        attrViews[k] = null;
      }
    }
    for (let k = 0; k < attrCount; k++) {
      const view = attrViews[k];
      const words = attrWords[k];
      const first = k === 0;
      if (view === null) {
        for (let i = 0; i < count; i++) {
          let h = first ? 0x811c9dc5 | 0 : hashes[i];
          for (let j = 0; j < words; j++) h = Math.imul(h, 0x01000193);
          hashes[i] = h;
        }
        continue;
      }
      const step = attrSteps[k];
      if (attrIsFloat[k]) {
        if (words === 3) {
          for (let i = 0, o = 0; i < count; i++, o += step) {
            let h = first ? 0x811c9dc5 | 0 : hashes[i];
            let b0 = view[o];
            let b1 = view[o + 1];
            let b2 = view[o + 2];
            if (b0 === NEG_ZERO_I32) b0 = 0;
            else if ((b0 & 0x7fffffff) > 0x7f800000) b0 = 0x7fc00000;
            if (b1 === NEG_ZERO_I32) b1 = 0;
            else if ((b1 & 0x7fffffff) > 0x7f800000) b1 = 0x7fc00000;
            if (b2 === NEG_ZERO_I32) b2 = 0;
            else if ((b2 & 0x7fffffff) > 0x7f800000) b2 = 0x7fc00000;
            h = Math.imul(h ^ b0, 0x01000193);
            h = Math.imul(h ^ b1, 0x01000193);
            h = Math.imul(h ^ b2, 0x01000193);
            hashes[i] = h;
          }
        } else if (words === 2) {
          for (let i = 0, o = 0; i < count; i++, o += step) {
            let h = first ? 0x811c9dc5 | 0 : hashes[i];
            let b0 = view[o];
            let b1 = view[o + 1];
            if (b0 === NEG_ZERO_I32) b0 = 0;
            else if ((b0 & 0x7fffffff) > 0x7f800000) b0 = 0x7fc00000;
            if (b1 === NEG_ZERO_I32) b1 = 0;
            else if ((b1 & 0x7fffffff) > 0x7f800000) b1 = 0x7fc00000;
            h = Math.imul(h ^ b0, 0x01000193);
            h = Math.imul(h ^ b1, 0x01000193);
            hashes[i] = h;
          }
        } else if (words === 4) {
          for (let i = 0, o = 0; i < count; i++, o += step) {
            let h = first ? 0x811c9dc5 | 0 : hashes[i];
            let b0 = view[o];
            let b1 = view[o + 1];
            let b2 = view[o + 2];
            let b3 = view[o + 3];
            if (b0 === NEG_ZERO_I32) b0 = 0;
            else if ((b0 & 0x7fffffff) > 0x7f800000) b0 = 0x7fc00000;
            if (b1 === NEG_ZERO_I32) b1 = 0;
            else if ((b1 & 0x7fffffff) > 0x7f800000) b1 = 0x7fc00000;
            if (b2 === NEG_ZERO_I32) b2 = 0;
            else if ((b2 & 0x7fffffff) > 0x7f800000) b2 = 0x7fc00000;
            if (b3 === NEG_ZERO_I32) b3 = 0;
            else if ((b3 & 0x7fffffff) > 0x7f800000) b3 = 0x7fc00000;
            h = Math.imul(h ^ b0, 0x01000193);
            h = Math.imul(h ^ b1, 0x01000193);
            h = Math.imul(h ^ b2, 0x01000193);
            h = Math.imul(h ^ b3, 0x01000193);
            hashes[i] = h;
          }
        } else {
          for (let i = 0, o = 0; i < count; i++, o += step) {
            let h = first ? 0x811c9dc5 | 0 : hashes[i];
            for (let j = 0; j < words; j++) {
              let bits = view[o + j];
              if (bits === NEG_ZERO_I32) bits = 0;
              else if ((bits & 0x7fffffff) > 0x7f800000) bits = 0x7fc00000;
              h = Math.imul(h ^ bits, 0x01000193);
            }
            hashes[i] = h;
          }
        }
      } else {
        for (let i = 0, o = 0; i < count; i++, o += step) {
          let h = first ? 0x811c9dc5 | 0 : hashes[i];
          for (let j = 0; j < words; j++) h = Math.imul(h ^ view[o + j], 0x01000193);
          hashes[i] = h;
        }
      }
    }
    let unique = 0;
    for (let i = 0; i < count; i++) {
      let h = hashes[i];
      h ^= h >>> 16;
      h = Math.imul(h, 0x85ebca6b);
      h ^= h >>> 13;
      h = Math.imul(h, 0xc2b2ae35);
      h ^= h >>> 16;
      hashes[i] = h;
      let slot = h & mask;
      let matched = false;
      while (true) {
        const other = table[slot];
        if (other === -1) break;
        if (hashes[other] === h) {
          let eq = true;
          for (let k = 0; k < attrCount; k++) {
            const view = attrViews[k];
            if (view === null) continue;
            const words = attrWords[k];
            const step = attrSteps[k];
            const oa = other * step;
            const ob = i * step;
            if (attrIsFloat[k]) {
              for (let j = 0; j < words; j++) {
                let a = view[oa + j];
                let b = view[ob + j];
                if (a !== b) {
                  if (a === NEG_ZERO_I32) a = 0;
                  else if ((a & 0x7fffffff) > 0x7f800000) a = 0x7fc00000;
                  if (b === NEG_ZERO_I32) b = 0;
                  else if ((b & 0x7fffffff) > 0x7f800000) b = 0x7fc00000;
                  if (a !== b) {
                    eq = false;
                    break;
                  }
                }
              }
            } else {
              for (let j = 0; j < words; j++) {
                if (view[oa + j] !== view[ob + j]) {
                  eq = false;
                  break;
                }
              }
            }
            if (!eq) break;
          }
          if (eq) {
            matched = true;
            break;
          }
        }
        slot = (slot + 1) & mask;
      }
      if (!matched) {
        table[slot] = i;
        unique++;
      }
    }
    return unique;
  }

  const keys = weldBytesBuffer(count * keyBytes);
  let unique = 0;
  let base = 0;
  for (let i = 0; i < count; i++) {
    let dst = base;
    for (let k = 0; k < attrCount; k++) {
      const a = accessorsOf[k];
      const src = a.hasBase && !a.sparseMap ? a.offset + i * a.stride : a.elementOffset(i);
      if (src < 0) {
        keys.fill(0, dst, dst + a.elementBytes);
        dst += a.elementBytes;
      } else if (a.componentType === 5126) {
        for (let j = 0; j < a.width; j++) {
          let bits = bin.readUInt32LE(src + j * 4);
          if (bits === 0x80000000) bits = 0;
          else if ((bits & 0x7fffffff) > 0x7f800000) bits = 0x7fc00000;
          keys[dst] = bits & 0xff;
          keys[dst + 1] = (bits >>> 8) & 0xff;
          keys[dst + 2] = (bits >>> 16) & 0xff;
          keys[dst + 3] = (bits >>> 24) & 0xff;
          dst += 4;
        }
      } else {
        const eb = a.elementBytes;
        for (let b = 0; b < eb; b++) keys[dst + b] = bin[src + b];
        dst += eb;
      }
    }
    let h = 0x811c9dc5 | 0;
    for (let b = 0; b < keyBytes; b++) h = Math.imul(h ^ keys[base + b], 0x01000193);
    h ^= h >>> 16;
    h = Math.imul(h, 0x85ebca6b);
    h ^= h >>> 13;
    h = Math.imul(h, 0xc2b2ae35);
    h ^= h >>> 16;
    let slot = h & mask;
    let matched = false;
    while (true) {
      const entry = table[slot];
      if (entry === -1) break;
      const other = entry * keyBytes;
      let eq = true;
      for (let b = 0; b < keyBytes; b++) {
        if (keys[other + b] !== keys[base + b]) {
          eq = false;
          break;
        }
      }
      if (eq) {
        matched = true;
        break;
      }
      slot = (slot + 1) & mask;
    }
    if (!matched) {
      table[slot] = unique;
      unique++;
      base += keyBytes;
    }
  }
  return unique;
}

const fail = (message) => {
  throw new Error(message);
};
const check = (condition, message) => {
  if (!condition) fail(message);
};
const integer = (n, min = 0) => Number.isSafeInteger(n) && n >= min;
const list = (value, label) => {
  check(value === undefined || Array.isArray(value), `${label} must be an array`);
  return value ?? [];
};
const ref = (values, id, label) => {
  check(integer(id) && id < values.length, `Invalid ${label} reference ${id}`);
  return values[id];
};
const multiply = (a, b) =>
  Array.from({ length: 16 }, (_, i) => {
    const r = i % 4,
      c = Math.floor(i / 4);
    return (
      a[r] * b[c * 4] + a[r + 4] * b[c * 4 + 1] + a[r + 8] * b[c * 4 + 2] + a[r + 12] * b[c * 4 + 3]
    );
  });
function transform(node) {
  const vector = (v, length, name) => {
    check(
      Array.isArray(v) && v.length === length && v.every(Number.isFinite),
      `Invalid node ${name}`,
    );
    return v;
  };
  if (node.matrix !== undefined) {
    check(
      node.translation === undefined && node.rotation === undefined && node.scale === undefined,
      "Node matrix and TRS cannot coexist",
    );
    const m = vector(node.matrix, 16, "matrix");
    check(m[3] === 0 && m[7] === 0 && m[11] === 0 && m[15] === 1, "Node matrix must be affine");
    return m;
  }
  const [x, y, z, w] = vector(node.rotation ?? [0, 0, 0, 1], 4, "rotation");
  check(Math.abs(x * x + y * y + z * z + w * w - 1) < 1e-4, "Node quaternion must be normalized");
  const s = vector(node.scale ?? [1, 1, 1], 3, "scale"),
    t = vector(node.translation ?? [0, 0, 0], 3, "translation");
  return [
    (1 - 2 * y * y - 2 * z * z) * s[0],
    (2 * x * y + 2 * z * w) * s[0],
    (2 * x * z - 2 * y * w) * s[0],
    0,
    (2 * x * y - 2 * z * w) * s[1],
    (1 - 2 * x * x - 2 * z * z) * s[1],
    (2 * y * z + 2 * x * w) * s[1],
    0,
    (2 * x * z + 2 * y * w) * s[2],
    (2 * y * z - 2 * x * w) * s[2],
    (1 - 2 * x * x - 2 * y * y) * s[2],
    0,
    ...t,
    1,
  ];
}
const bounds = () => ({
  min: [Infinity, Infinity, Infinity],
  max: [-Infinity, -Infinity, -Infinity],
});
const irrelevant = new Set([
  "KHR_materials_unlit",
  "KHR_materials_clearcoat",
  "KHR_materials_transmission",
  "KHR_materials_ior",
  "KHR_materials_specular",
  "KHR_materials_sheen",
  "KHR_materials_volume",
  "KHR_materials_emissive_strength",
  "KHR_materials_iridescence",
  "KHR_materials_anisotropy",
  "KHR_texture_transform",
  "KHR_lights_punctual",
]);
const textureOnly = new Set(["EXT_texture_webp"]);
function extensions(value, location = "document", lenient = false) {
  if (!value || typeof value !== "object") return;
  if (Array.isArray(value)) {
    for (let i = 0; i < value.length; i++) {
      const item = value[i];
      if (item && typeof item === "object") extensions(item, `${location}.${i}`, lenient);
    }
    return;
  }
  if (value.extensions)
    for (const name of Object.keys(value.extensions))
      check(
        irrelevant.has(name) || (lenient && textureOnly.has(name)),
        `Unsupported extension ${name} at ${location}; export uncompressed core glTF geometry`,
      );
  for (const key in value) {
    if (key === "extras" || key === "extensions") continue;
    const item = value[key];
    if (item && typeof item === "object") extensions(item, `${location}.${key}`, lenient);
  }
}

function longestClip(animations, parsed) {
  let longest = 0;
  for (const clip of animations)
    for (const s of list(clip.samplers, "animation samplers")) {
      const input = ref(parsed, s.input, "sampler input accessor");
      check(
        input.type === "SCALAR" && input.componentType === 5126,
        "Animation sampler input must be float SCALAR",
      );
      for (let i = 0; i < input.count; i++) longest = Math.max(longest, input.read(i, 0));
    }
  return longest;
}
function imageSides(images, views, bin) {
  let side = 0;
  for (const image of images) {
    if (image.bufferView === undefined) {
      const m = /^data:[^;,]*;base64,(.*)$/s.exec(image.uri ?? "");
      if (m) side = Math.max(side, pixelSide(Buffer.from(m[1], "base64")));
      continue;
    }
    const v = views[image.bufferView],
      b = bin.subarray(v.byteOffset ?? 0, (v.byteOffset ?? 0) + v.byteLength);
    side = Math.max(side, pixelSide(b));
  }
  return side;
}
const webpSide = (b) => Math.max(...webpSize(b));
// quirk: Width and height, both zero for a file that is no WebP.
export function webpSize(b) {
  if (
    b.length < 30 ||
    b.toString("latin1", 0, 4) !== "RIFF" ||
    b.toString("latin1", 8, 12) !== "WEBP"
  )
    return [0, 0];
  const kind = b.toString("latin1", 12, 16);
  if (kind === "VP8X") return [b.readUIntLE(24, 3) + 1, b.readUIntLE(27, 3) + 1];
  if (kind === "VP8L") {
    const bits = b.readUInt32LE(21);
    return [(bits & 0x3fff) + 1, ((bits >> 14) & 0x3fff) + 1];
  }
  if (kind === "VP8 ") return [b.readUInt16LE(26) & 0x3fff, b.readUInt16LE(28) & 0x3fff];
  return [0, 0];
}
export function pixelSide(b) {
  const webp = webpSide(b);
  if (webp) return webp;
  if (b.length >= 24 && b.readUInt32BE(0) === 0x89504e47)
    return Math.max(b.readUInt32BE(16), b.readUInt32BE(20));
  if (b.length > 4 && b[0] === 0xff && b[1] === 0xd8)
    for (let i = 2; i + 9 < b.length;) {
      if (b[i] !== 0xff) return 0;
      const marker = b[i + 1];
      if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker))
        return Math.max(b.readUInt16BE(i + 5), b.readUInt16BE(i + 7));
      i += 2 + b.readUInt16BE(i + 2);
    }
  return 0;
}
export function inspectGlb(bytes, selection = {}) {
  check(bytes.length >= 20, "Truncated GLB header");
  check(
    bytes.readUInt32LE(0) === 0x46546c67 && bytes.readUInt32LE(4) === 2,
    "Expected GLB version 2",
  );
  check(bytes.readUInt32LE(8) === bytes.length, "GLB declared length differs from actual bytes");
  const chunks = [];
  for (let offset = 12; offset < bytes.length;) {
    check(offset + 8 <= bytes.length, "Truncated chunk header");
    const length = bytes.readUInt32LE(offset),
      type = bytes.readUInt32LE(offset + 4);
    offset += 8;
    check(
      length % 4 === 0 && offset + length <= bytes.length,
      "Invalid GLB chunk length/alignment",
    );
    chunks.push({ type, data: bytes.subarray(offset, offset + length) });
    offset += length;
  }
  check(
    chunks.length >= 1 &&
      chunks.length <= 2 &&
      chunks[0].type === 0x4e4f534a &&
      (chunks.length === 1 || chunks[1].type === 0x004e4942),
    "Expected JSON then optional BIN chunks only",
  );
  let doc;
  try {
    doc = JSON.parse(UTF8_FATAL.decode(chunks[0].data));
  } catch {
    fail("Invalid GLB JSON");
  }
  check(
    doc?.asset?.version === "2.0" && (!doc.asset.minVersion || doc.asset.minVersion === "2.0"),
    "Expected glTF asset version 2.0",
  );
  const lenient = selection.textureLenient === true;
  for (const name of list(doc.extensionsRequired, "extensionsRequired"))
    check(
      irrelevant.has(name) || (lenient && textureOnly.has(name)),
      `Unsupported required extension ${name}`,
    );
  for (const name of list(doc.extensionsUsed, "extensionsUsed"))
    check(
      irrelevant.has(name) || (lenient && textureOnly.has(name)),
      `Unsupported extension ${name}`,
    );
  extensions(doc, "document", lenient);
  const buffers = list(doc.buffers, "buffers"),
    bin = chunks[1]?.data ?? Buffer.alloc(0);
  check(buffers.length <= 1, "Only one embedded GLB buffer is supported");
  for (const buffer of buffers)
    check(
      buffer.uri === undefined &&
        integer(buffer.byteLength, 1) &&
        bin.length >= buffer.byteLength &&
        bin.length - buffer.byteLength <= 3,
      "Invalid embedded buffer length or external URI; use a self-contained GLB",
    );
  check(buffers.length || !bin.length, "BIN chunk without buffer declaration");
  const views = list(doc.bufferViews, "bufferViews"),
    accessors = list(doc.accessors, "accessors");
  for (const v of views) {
    check(
      v.buffer === 0 &&
        buffers.length &&
        integer(v.byteOffset ?? 0) &&
        integer(v.byteLength, 1) &&
        (v.byteOffset ?? 0) + v.byteLength <= buffers[0].byteLength,
      "Invalid bufferView range",
    );
    if (v.byteStride !== undefined)
      check(
        integer(v.byteStride, 4) && v.byteStride <= 252 && v.byteStride % 4 === 0,
        "Invalid bufferView stride",
      );
  }
  const component = {
    5120: [1, "readInt8"],
    5121: [1, "readUInt8"],
    5122: [2, "readInt16LE"],
    5123: [2, "readUInt16LE"],
    5125: [4, "readUInt32LE"],
    5126: [4, "readFloatLE"],
  };
  const widths = {
    SCALAR: 1,
    VEC2: 2,
    VEC3: 3,
    VEC4: 4,
    MAT2: 4,
    MAT3: 9,
    MAT4: 16,
  };
  const parsed = accessors.map((a, id) => {
    const c = component[a.componentType],
      width = widths[a.type];
    check(c && width && integer(a.count, 1), `Invalid accessor ${id} type/count`);
    check(!a.type.startsWith("MAT") || c[0] === 4, `Packed matrix accessor ${id} is unsupported`);
    check(
      a.normalized === undefined || typeof a.normalized === "boolean",
      `Invalid accessor ${id} normalized flag`,
    );
    const hasBase = a.bufferView !== undefined;
    let stride = c[0] * width,
      baseOffset = 0;
    if (hasBase) {
      const v = ref(views, a.bufferView, "bufferView"),
        offset = a.byteOffset ?? 0;
      stride = v.byteStride ?? c[0] * width;
      check(
        integer(offset) &&
          offset % c[0] === 0 &&
          ((v.byteOffset ?? 0) + offset) % c[0] === 0 &&
          stride >= c[0] * width &&
          offset + (a.count - 1) * stride + c[0] * width <= v.byteLength,
        `Invalid accessor ${id} binary range/alignment`,
      );
      baseOffset = (v.byteOffset ?? 0) + offset;
    } else {
      check(a.byteOffset === undefined, `Invalid accessor ${id} byteOffset without bufferView`);
    }
    let sparseMap = null;
    if (a.sparse !== undefined) {
      const sp = a.sparse;
      check(
        sp &&
          typeof sp === "object" &&
          !Array.isArray(sp) &&
          integer(sp.count, 1) &&
          sp.count <= a.count,
        `Invalid sparse accessor ${id} count`,
      );
      check(
        sp.indices && typeof sp.indices === "object" && !Array.isArray(sp.indices),
        `Invalid sparse accessor ${id} indices`,
      );
      check(
        sp.values && typeof sp.values === "object" && !Array.isArray(sp.values),
        `Invalid sparse accessor ${id} values`,
      );
      const idxComp = component[sp.indices.componentType];
      check(
        idxComp && [5121, 5123, 5125].includes(sp.indices.componentType),
        `Invalid sparse accessor ${id} indices componentType`,
      );
      const idxView = ref(views, sp.indices.bufferView, "sparse indices bufferView"),
        idxOff = sp.indices.byteOffset ?? 0,
        idxSize = idxComp[0];
      check(idxView.byteStride === undefined, `Sparse indices bufferView cannot have a stride`);
      check(
        integer(idxOff) &&
          idxOff % idxSize === 0 &&
          ((idxView.byteOffset ?? 0) + idxOff) % idxSize === 0 &&
          idxOff + sp.count * idxSize <= idxView.byteLength,
        `Invalid sparse accessor ${id} indices binary range/alignment`,
      );
      const valView = ref(views, sp.values.bufferView, "sparse values bufferView"),
        valOff = sp.values.byteOffset ?? 0,
        elemBytes = c[0] * width;
      check(valView.byteStride === undefined, `Sparse values bufferView cannot have a stride`);
      check(
        integer(valOff) &&
          valOff % c[0] === 0 &&
          ((valView.byteOffset ?? 0) + valOff) % c[0] === 0 &&
          valOff + sp.count * elemBytes <= valView.byteLength,
        `Invalid sparse accessor ${id} values binary range/alignment`,
      );
      const idxBase = (idxView.byteOffset ?? 0) + idxOff;
      const valBase = (valView.byteOffset ?? 0) + valOff;
      sparseMap = new Map();
      let prevIdx = -1;
      for (let k = 0; k < sp.count; k++) {
        const idx = bin[idxComp[1]](idxBase + k * idxSize);
        check(idx > prevIdx && idx < a.count, `Invalid sparse accessor ${id} index order or range`);
        prevIdx = idx;
        sparseMap.set(idx, valBase + k * elemBytes);
      }
    }
    const elementOffset = (i) => {
      if (sparseMap) {
        const so = sparseMap.get(i);
        if (so !== undefined) return so;
      }
      return hasBase ? baseOffset + i * stride : -1;
    };
    const read = (i, j = 0) => {
      const eo = elementOffset(i);
      return eo >= 0 ? bin[c[1]](eo + j * c[0]) : 0;
    };
    return {
      ...a,
      width,
      compSize: c[0],
      elementBytes: c[0] * width,
      stride,
      offset: baseOffset,
      hasBase,
      sparseMap,
      elementOffset,
      read,
    };
  });
  const materials = list(doc.materials, "materials"),
    textures = list(doc.textures, "textures"),
    images = list(doc.images, "images"),
    skins = list(doc.skins, "skins"),
    animations = list(doc.animations, "animations");
  for (const image of images) {
    if (lenient && image.uri !== undefined) continue;
    check(
      image.uri === undefined,
      "External/data image URIs unsupported; embed images in bufferViews",
    );
    ref(views, image.bufferView, "image bufferView");
  }
  const meshes = list(doc.meshes, "meshes").map((mesh, id) => {
    const primitives = list(mesh.primitives, "primitives");
    check(primitives.length > 0, `Mesh ${id} has no primitives`);
    const box = bounds();
    let triangles = 0,
      vertices = 0,
      welded = 0;
    const geometry = primitives.map((p) => {
      check((p.mode ?? 4) === 4, "Unsupported primitive mode; export TRIANGLES");
      check(
        p.attributes && typeof p.attributes === "object" && !Array.isArray(p.attributes),
        "Missing primitive attributes",
      );
      const pos = ref(parsed, p.attributes.POSITION, "POSITION accessor");
      check(
        pos.type === "VEC3" && pos.componentType === 5126 && !pos.normalized,
        "POSITION must be float VEC3",
      );
      check(pos.offset % 4 === 0 && pos.stride % 4 === 0, "POSITION must be four-byte aligned");
      for (const a of Object.values(p.attributes))
        check(
          ref(parsed, a, "attribute accessor").count === pos.count,
          "Attribute counts must match POSITION",
        );
      for (const target of list(p.targets, "morph targets"))
        for (const a of Object.values(target))
          check(
            ref(parsed, a, "morph accessor").count === pos.count,
            "Morph counts must match POSITION",
          );
      if (p.material !== undefined) ref(materials, p.material, "material");
      let count = pos.count;
      if (p.indices !== undefined) {
        const index = ref(parsed, p.indices, "index accessor");
        check(
          index.type === "SCALAR" &&
            [5121, 5123, 5125].includes(index.componentType) &&
            !index.normalized,
          "Indices must be unsigned scalar",
        );
        check(
          !index.hasBase || views[index.bufferView].byteStride === undefined,
          "Index bufferView cannot have a stride",
        );
        count = index.count;
        const posCount = pos.count;
        const restartIndex = { 5121: 255, 5123: 65535, 5125: 4294967295 }[index.componentType];
        const idxOff = index.offset;
        if (!index.hasBase || index.sparseMap) {
          for (let i = 0; i < count; i++) {
            const value = index.read(i, 0);
            if (value === restartIndex) fail("Reserved primitive-restart index value");
            if (!(value < posCount)) fail("Index value outside POSITION range");
          }
        } else if (index.componentType === 5121) {
          const maxValid = posCount < 255 ? posCount : 255;
          for (let i = 0; i < count; i++) {
            const value = bin[idxOff + i];
            if (value >= maxValid) {
              if (value === 255) fail("Reserved primitive-restart index value");
              fail("Index value outside POSITION range");
            }
          }
        } else if (index.componentType === 5123) {
          const maxValid = posCount < 65535 ? posCount : 65535;
          if (LITTLE_ENDIAN && ((bin.byteOffset + idxOff) & 1) === 0) {
            const view = new Uint16Array(bin.buffer, bin.byteOffset + idxOff, count);
            for (let i = 0; i < count; i++) {
              const value = view[i];
              if (value >= maxValid) {
                if (value === 65535) fail("Reserved primitive-restart index value");
                fail("Index value outside POSITION range");
              }
            }
          } else {
            for (let i = 0; i < count; i++) {
              const value = bin.readUInt16LE(idxOff + i * 2);
              if (value >= maxValid) {
                if (value === 65535) fail("Reserved primitive-restart index value");
                fail("Index value outside POSITION range");
              }
            }
          }
        } else {
          const maxValid = posCount < 4294967295 ? posCount : 4294967295;
          if (LITTLE_ENDIAN && ((bin.byteOffset + idxOff) & 3) === 0) {
            const view = new Uint32Array(bin.buffer, bin.byteOffset + idxOff, count);
            for (let i = 0; i < count; i++) {
              const value = view[i];
              if (value >= maxValid) {
                if (value === 4294967295) fail("Reserved primitive-restart index value");
                fail("Index value outside POSITION range");
              }
            }
          } else {
            for (let i = 0; i < count; i++) {
              const value = bin.readUInt32LE(idxOff + i * 4);
              if (value >= maxValid) {
                if (value === 4294967295) fail("Reserved primitive-restart index value");
                fail("Index value outside POSITION range");
              }
            }
          }
        }
      }
      check(count % 3 === 0, "TRIANGLES element count must be divisible by three");
      const posFast = pos.hasBase && !pos.sparseMap;
      const posOff = pos.offset;
      const posStride = pos.stride;
      let minX = box.min[0],
        minY = box.min[1],
        minZ = box.min[2],
        maxX = box.max[0],
        maxY = box.max[1],
        maxZ = box.max[2];
      if (posFast && LITTLE_ENDIAN && ((bin.byteOffset + posOff) & 3) === 0) {
        const f32Step = posStride >> 2;
        const f32 = new Float32Array(
          bin.buffer,
          bin.byteOffset + posOff,
          (pos.count - 1) * f32Step + 3,
        );
        for (let i = 0, o = 0; i < pos.count; i++, o += f32Step) {
          const x = f32[o],
            y = f32[o + 1],
            z = f32[o + 2];
          if (!Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(z))
            fail("Non-finite position or transformed bounds");
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
          if (z < minZ) minZ = z;
          if (z > maxZ) maxZ = z;
        }
      } else if (posFast) {
        for (let i = 0; i < pos.count; i++) {
          const o = posOff + i * posStride;
          const x = bin.readFloatLE(o),
            y = bin.readFloatLE(o + 4),
            z = bin.readFloatLE(o + 8);
          if (!Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(z))
            fail("Non-finite position or transformed bounds");
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
          if (z < minZ) minZ = z;
          if (z > maxZ) maxZ = z;
        }
      } else {
        for (let i = 0; i < pos.count; i++) {
          const x = pos.read(i, 0),
            y = pos.read(i, 1),
            z = pos.read(i, 2);
          if (!Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(z))
            fail("Non-finite position or transformed bounds");
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
          if (z < minZ) minZ = z;
          if (z > maxZ) maxZ = z;
        }
      }
      box.min[0] = minX;
      box.min[1] = minY;
      box.min[2] = minZ;
      box.max[0] = maxX;
      box.max[1] = maxY;
      box.max[2] = maxZ;
      triangles += count / 3;
      vertices += pos.count;
      const accessorsOf = Object.values(p.attributes).map((a) => parsed[a]);
      welded += countWeldedVertices(accessorsOf, bin, pos.count);
      return { pos, morph: !!p.targets?.length };
    });
    return {
      id,
      name: mesh.name ?? null,
      triangles,
      vertices,
      welded_vertices: welded,
      primitives: primitives.length,
      local_static_bounds: box,
      geometry,
    };
  });
  const nodes = list(doc.nodes, "nodes"),
    scenes = list(doc.scenes, "scenes"),
    parents = Array(nodes.length).fill(null),
    matrices = nodes.map(transform);
  for (let i = 0; i < nodes.length; i++) {
    const n = nodes[i];
    if (n.mesh !== undefined) ref(meshes, n.mesh, "mesh");
    if (n.skin !== undefined) ref(skins, n.skin, "skin");
    for (const child of list(n.children, "node children")) {
      ref(nodes, child, "node");
      check(parents[child] === null, "Duplicate child or multi-parent node");
      parents[child] = i;
    }
  }
  const visited = new Set(),
    active = new Set();
  function visit(id) {
    check(!active.has(id), "Cycle in node graph");
    if (visited.has(id)) return;
    active.add(id);
    for (const child of nodes[id].children ?? []) visit(child);
    active.delete(id);
    visited.add(id);
  }
  for (let i = 0; i < nodes.length; i++) visit(i);
  for (const scene of scenes) {
    const seen = new Set();
    for (const id of list(scene.nodes, "scene nodes")) {
      ref(nodes, id, "scene node");
      check(
        !seen.has(id) && parents[id] === null,
        "Duplicate scene root or scene root has a parent",
      );
      seen.add(id);
    }
  }
  if (doc.scene !== undefined) ref(scenes, doc.scene, "default scene");
  let roots,
    sceneId = null;
  if (selection.nodes !== undefined) {
    check(Array.isArray(selection.nodes) && selection.nodes.length > 0, "Node selection is empty");
    roots = selection.nodes;
  } else {
    sceneId = selection.scene ?? doc.scene ?? (scenes.length === 1 ? 0 : null);
    check(sceneId !== null, "Scene selection is ambiguous or missing; use --scene or --nodes");
    roots = ref(scenes, sceneId, "selected scene").nodes ?? [];
  }
  check(roots.length > 0, "Selected assembly is empty");
  const skipWorldBounds = selection.skipWorldBounds === true;
  const selected = new Set(),
    parts = [],
    worldBounds = bounds();
  let triangles = 0,
    primitiveCount = 0,
    draws = 0,
    collisionNodes = 0,
    instances = 0,
    unknownBounds = animations.length > 0;
  const worldCache = new Map();
  function world(id) {
    if (!worldCache.has(id))
      worldCache.set(
        id,
        parents[id] === null ? matrices[id] : multiply(world(parents[id]), matrices[id]),
      );
    return worldCache.get(id);
  }
  function collect(id) {
    const n = ref(nodes, id, "selected node");
    check(!selected.has(id), "Overlapping selected subtrees or duplicate roots");
    selected.add(id);
    if (n.mesh !== undefined) {
      const mesh = meshes[n.mesh];
      triangles += mesh.triangles;
      primitiveCount += mesh.primitives;
      const collision = typeof n.name === "string" && n.name.endsWith("-col");
      if (collision) collisionNodes++;
      else draws += mesh.primitives;
      parts.push({
        name: n.name ?? "",
        tris: mesh.triangles,
        verts: mesh.welded_vertices,
        draws: collision ? 0 : mesh.primitives,
      });
      instances++;
      unknownBounds ||= n.skin !== undefined || mesh.geometry.some((p) => p.morph);
      const m = world(id);
      const m0 = m[0],
        m1 = m[1],
        m2 = m[2],
        m4 = m[4],
        m5 = m[5],
        m6 = m[6],
        m8 = m[8],
        m9 = m[9],
        m10 = m[10],
        m12 = m[12],
        m13 = m[13],
        m14 = m[14];
      if (skipWorldBounds) {
        const bmin = mesh.local_static_bounds.min,
          bmax = mesh.local_static_bounds.max;
        for (let c = 0; c < 8; c++) {
          const x = c & 1 ? bmax[0] : bmin[0];
          const y = c & 2 ? bmax[1] : bmin[1];
          const z = c & 4 ? bmax[2] : bmin[2];
          const wx = m0 * x + m4 * y + m8 * z + m12;
          const wy = m1 * x + m5 * y + m9 * z + m13;
          const wz = m2 * x + m6 * y + m10 * z + m14;
          if (!Number.isFinite(wx) || !Number.isFinite(wy) || !Number.isFinite(wz))
            fail("Non-finite position or transformed bounds");
        }
      } else {
        let minX = worldBounds.min[0],
          minY = worldBounds.min[1],
          minZ = worldBounds.min[2],
          maxX = worldBounds.max[0],
          maxY = worldBounds.max[1],
          maxZ = worldBounds.max[2];
        for (const { pos } of mesh.geometry) {
          const posFast = pos.hasBase && !pos.sparseMap;
          const posOff = pos.offset;
          const posStride = pos.stride;
          if (posFast && LITTLE_ENDIAN && ((bin.byteOffset + posOff) & 3) === 0) {
            const f32Step = posStride >> 2;
            const f32 = new Float32Array(
              bin.buffer,
              bin.byteOffset + posOff,
              (pos.count - 1) * f32Step + 3,
            );
            for (let i = 0, o = 0; i < pos.count; i++, o += f32Step) {
              const x = f32[o],
                y = f32[o + 1],
                z = f32[o + 2];
              const wx = m0 * x + m4 * y + m8 * z + m12;
              const wy = m1 * x + m5 * y + m9 * z + m13;
              const wz = m2 * x + m6 * y + m10 * z + m14;
              if (!Number.isFinite(wx) || !Number.isFinite(wy) || !Number.isFinite(wz))
                fail("Non-finite position or transformed bounds");
              if (wx < minX) minX = wx;
              if (wx > maxX) maxX = wx;
              if (wy < minY) minY = wy;
              if (wy > maxY) maxY = wy;
              if (wz < minZ) minZ = wz;
              if (wz > maxZ) maxZ = wz;
            }
          } else {
            for (let i = 0; i < pos.count; i++) {
              let x, y, z;
              if (posFast) {
                const o = posOff + i * posStride;
                x = bin.readFloatLE(o);
                y = bin.readFloatLE(o + 4);
                z = bin.readFloatLE(o + 8);
              } else {
                x = pos.read(i, 0);
                y = pos.read(i, 1);
                z = pos.read(i, 2);
              }
              const wx = m0 * x + m4 * y + m8 * z + m12;
              const wy = m1 * x + m5 * y + m9 * z + m13;
              const wz = m2 * x + m6 * y + m10 * z + m14;
              if (!Number.isFinite(wx) || !Number.isFinite(wy) || !Number.isFinite(wz))
                fail("Non-finite position or transformed bounds");
              if (wx < minX) minX = wx;
              if (wx > maxX) maxX = wx;
              if (wy < minY) minY = wy;
              if (wy > maxY) maxY = wy;
              if (wz < minZ) minZ = wz;
              if (wz > maxZ) maxZ = wz;
            }
          }
        }
        worldBounds.min[0] = minX;
        worldBounds.min[1] = minY;
        worldBounds.min[2] = minZ;
        worldBounds.max[0] = maxX;
        worldBounds.max[1] = maxY;
        worldBounds.max[2] = maxZ;
      }
    }
    for (const child of n.children ?? []) collect(child);
  }
  roots.forEach(collect);
  check(
    instances > 0 || (selection.allowClipOnly && animations.length > 0),
    "Selected assembly contains no mesh instances",
  );
  return {
    inventory: {
      meshes: meshes.length,
      triangles: meshes.reduce((n, m) => n + m.triangles, 0),
      vertices: meshes.reduce((n, m) => n + m.vertices, 0),
      welded_vertices: meshes.reduce((n, m) => n + m.welded_vertices, 0),
      primitives: meshes.reduce((n, m) => n + m.primitives, 0),
      materials: materials.length,
      textures: textures.length,
      images: images.length,
      skins: skins.length,
      animations: animations.length,
      bones: new Set(skins.flatMap((k) => list(k.joints, "skin joints"))).size,
      clips: animations.length,
      longest_clip_s: longestClip(animations, parsed),
      texture_max_side: imageSides(images, views, bin),
    },
    meshes: meshes.map((entry) => {
      const m = { ...entry };
      delete m.geometry;
      return m;
    }),
    parts,
    selection: {
      scene: sceneId,
      roots: [...roots],
      mesh_instances: instances,
      triangles,
      primitives: primitiveCount,
      draws,
      collision_nodes: collisionNodes,
      static_world_bounds: skipWorldBounds || unknownBounds ? null : worldBounds,
      bounds_status: skipWorldBounds
        ? "skipped_world_bounds"
        : unknownBounds
          ? "unknown_deformed_or_animated"
          : "static",
    },
  };
}

const help = `Usage: npm run asset:inspect -- [options] file.glb ...
  --profile generic-30k | --max-tris N   Explicit selected-assembly budget
  --nodes 0,2                          Numeric subtree roots (one file)
  --scene N                            Scene index (one file)
  --manifest assembly.json             Local version-1 assembly manifest
  --json                               JSON stdout instead of summary
  --output report.json                 Save JSON without overwriting inputs
  --help                               Show usage
Exit: 0 inventory or budget pass; 2 over budget; 1 invalid/unsupported/usage.
Inventory is not approval. Engine import and performance are not measured.`;
function options(args) {
  const o = { files: [] };
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (["--json", "--help"].includes(a)) o[a.slice(2)] = true;
    else if (
      ["--profile", "--max-tris", "--nodes", "--scene", "--manifest", "--output"].includes(a)
    ) {
      check(o[a.slice(2)] === undefined, `Duplicate option ${a}`);
      check(args[i + 1] !== undefined && !args[i + 1].startsWith("--"), `Missing value for ${a}`);
      o[a.slice(2)] = args[++i];
    } else {
      check(!a.startsWith("-"), `Unknown option ${a}`);
      o.files.push(a);
    }
  }
  const numeric = (s, label) => {
    check(/^\d+$/.test(s), `${label} must be a nonnegative integer`);
    const n = Number(s);
    check(integer(n), `${label} out of range`);
    return n;
  };
  if (o["max-tris"] !== undefined) o.max = numeric(o["max-tris"], "max-tris");
  if (o.profile !== undefined) {
    check(Object.hasOwn(profiles, o.profile), "Unknown budget profile");
    check(o.max === undefined, "Choose profile or max-tris, not both");
    o.max = profiles[o.profile].max_triangles;
  }
  if (o.scene !== undefined) o.scene = numeric(o.scene, "scene");
  if (o.nodes !== undefined) o.nodes = o.nodes.split(",").map((n) => numeric(n, "node"));
  check(!(o.nodes && o.scene !== undefined), "Choose nodes or scene, not both");
  return o;
}
function capture(file) {
  const absolute = path.resolve(file),
    real = fs.realpathSync(absolute),
    stat = fs.statSync(real);
  check(stat.isFile(), `Input is not a file: ${file}`);
  const bytes = fs.readFileSync(real);
  return {
    path: absolute,
    real,
    dev: stat.dev,
    ino: stat.ino,
    bytes,
    sha256: hash(bytes),
  };
}
function safeOutput(output, inputs) {
  const absolute = path.resolve(output);
  let real = absolute,
    stat;
  try {
    real = fs.realpathSync(absolute);
    stat = fs.statSync(absolute);
  } catch (e) {
    if (e.code !== "ENOENT") throw e;
    check(!fs.lstatSync(absolute, { throwIfNoEntry: false }), "Output is a dangling symlink");
    real = path.join(fs.realpathSync(path.dirname(absolute)), path.basename(absolute));
  }
  check(
    !inputs.some(
      (i) =>
        i.path === absolute ||
        i.real === real ||
        (stat && i.dev === stat.dev && i.ino === stat.ino),
    ),
    "Output aliases an input; refusing to overwrite",
  );
  return absolute;
}
function manifestEntries(doc) {
  check(
    doc &&
      doc.version === 1 &&
      typeof doc.name === "string" &&
      doc.name.trim() &&
      Array.isArray(doc.parts) &&
      doc.parts.length,
    "Manifest needs version:1, name and nonempty parts",
  );
  check(
    Object.keys(doc).every((k) => ["version", "name", "parts"].includes(k)),
    "Unknown manifest field",
  );
  return doc.parts.map((p) => {
    check(
      p && Object.keys(p).every((k) => ["file", "nodes", "lod"].includes(k)),
      "Unknown manifest part field",
    );
    check(
      typeof p.file === "string" &&
        p.file.length &&
        !path.isAbsolute(p.file) &&
        !/^\w+:/.test(p.file),
      "Manifest file must be a local relative path",
    );
    check(
      Array.isArray(p.nodes) && p.nodes.length && p.nodes.every((n) => integer(n)),
      "Manifest part needs numeric node roots",
    );
    check(
      p.lod === undefined || (typeof p.lod === "string" && p.lod.trim()),
      "LOD label must be a nonempty string",
    );
    return p;
  });
}
export function run(args) {
  let o, output;
  const report = {
    schema_version: 1,
    status: "invalid",
    engine_import: "not_run",
    visual_acceptance: "not_measured",
    performance: "not_measured",
    texture_memory_bytes: null,
    gpu_memory_bytes: null,
    scope: "Static triangle geometry inspection; not full glTF conformance or engine qualification",
    files: [],
    errors: [],
  };
  try {
    o = options(args);
    if (o.help) {
      console.log(help);
      return 0;
    }
    check(
      !(o.manifest && (o.files.length || o.nodes || o.scene !== undefined)),
      "Manifest cannot be combined with positional files or node/scene options",
    );
    check(o.manifest || o.files.length, "Supply GLB files or a manifest");
    check(
      !(o.files.length > 1 && (o.nodes || o.scene !== undefined)),
      "Node/scene selection requires one file",
    );
    const inputs = [],
      entries = [];
    if (o.manifest) {
      const source = capture(o.manifest);
      inputs.push(source);
      let doc;
      try {
        doc = JSON.parse(source.bytes.toString("utf8"));
      } catch {
        fail("Invalid manifest JSON");
      }
      report.manifest = {
        path: source.path,
        sha256: source.sha256,
        name: doc.name,
      };
      for (const part of manifestEntries(doc))
        entries.push({
          file: path.resolve(path.dirname(source.path), part.file),
          nodes: part.nodes,
          lod: part.lod ?? null,
        });
    } else for (const file of o.files) entries.push({ file, nodes: o.nodes, scene: o.scene });
    for (const entry of entries) {
      check(path.extname(entry.file).toLowerCase() === ".glb", "Only .glb inputs are supported");
      entry.source = capture(entry.file);
      inputs.push(entry.source);
    }
    if (o.output) output = safeOutput(o.output, inputs);
    for (const entry of entries) {
      const source = entry.source;
      try {
        report.files.push({
          path: source.path,
          sha256: source.sha256,
          bytes: source.bytes.length,
          lod: entry.lod ?? null,
          ...inspectGlb(source.bytes, entry),
        });
      } catch (e) {
        report.errors.push(`${source.path}: ${e.message}`);
      }
    }
    report.budget =
      o.max === undefined ? null : { profile: o.profile ?? null, max_triangles: o.max };
    if (!report.errors.length) {
      const triangles = report.files.reduce((n, f) => n + f.selection.triangles, 0);
      report.assembly = {
        name: report.manifest?.name ?? null,
        triangles,
        mesh_instances: report.files.reduce((n, f) => n + f.selection.mesh_instances, 0),
        static_world_bounds:
          o.manifest || report.files.length > 1
            ? null
            : report.files[0].selection.static_world_bounds,
        bounds_status:
          o.manifest || report.files.length > 1
            ? "unknown_no_shared_placement"
            : report.files[0].selection.bounds_status,
      };
      report.status =
        o.max === undefined ? "inventory" : triangles <= o.max ? "pass" : "over_budget";
    }
  } catch (e) {
    report.errors.push(e.message);
  }
  const json = JSON.stringify(report, null, 2) + "\n";
  if (output) {
    try {
      fs.writeFileSync(output, json);
    } catch (e) {
      report.status = "invalid";
      report.errors.push(`Cannot write report: ${e.message}`);
    }
  }
  if (o?.json || args.includes("--json")) console.log(JSON.stringify(report, null, 2));
  else {
    console.log(`Asset inspection: ${report.status}`);
    for (const f of report.files)
      console.log(
        `${f.path}: inventory ${f.inventory.triangles} triangles; selected ${f.selection.triangles} triangles in ${f.selection.mesh_instances} instances`,
      );
    if (report.assembly)
      console.log(
        `Assembly: ${report.assembly.triangles} triangles; budget ${report.budget?.max_triangles ?? "none (inventory only)"}`,
      );
    for (const error of report.errors) console.error(error);
    console.log(
      "Engine import: not_run; GPU/texture memory, visual acceptance and performance: not measured.",
    );
  }
  return report.status === "invalid" ? 1 : report.status === "over_budget" ? 2 : 0;
}
if (isMain(import.meta.url)) process.exitCode = run(process.argv.slice(2));
