import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, mkdirSync, readFileSync, rmSync, utimesSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { Worker } from "node:worker_threads";
import {
  analyzeGlb,
  applyModelBaseline,
  isChunkFile,
  isDetailOverlayFile,
  loadInsidePoints,
  runModelCheck,
} from "./model-check.mjs";

function makeGlb({ nodes, meshes }) {
  const bufParts = [];
  const bufferViews = [];
  const accessors = [];
  let offset = 0;

  const pushFloats = (arr, type) => {
    const data = Buffer.alloc(arr.length * 4);
    for (let i = 0; i < arr.length; i++) data.writeFloatLE(arr[i], i * 4);
    const min = [Infinity, Infinity, Infinity];
    const max = [-Infinity, -Infinity, -Infinity];
    for (let i = 0; i < arr.length; i += 3) {
      for (let c = 0; c < 3; c++) {
        if (arr[i + c] < min[c]) min[c] = arr[i + c];
        if (arr[i + c] > max[c]) max[c] = arr[i + c];
      }
    }
    const viewIndex = bufferViews.length;
    bufferViews.push({ buffer: 0, byteOffset: offset, byteLength: data.length });
    bufParts.push(data);
    offset += data.length;
    const accIndex = accessors.length;
    accessors.push({
      bufferView: viewIndex,
      componentType: 5126,
      count: arr.length / 3,
      type,
      min,
      max,
    });
    return accIndex;
  };

  const pushIndices = (arr) => {
    const data = Buffer.alloc(arr.length * 2);
    for (let i = 0; i < arr.length; i++) data.writeUInt16LE(arr[i], i * 2);
    const pad = (4 - (data.length % 4)) % 4;
    const padded = pad ? Buffer.concat([data, Buffer.alloc(pad)]) : data;
    const viewIndex = bufferViews.length;
    bufferViews.push({ buffer: 0, byteOffset: offset, byteLength: data.length });
    bufParts.push(padded);
    offset += padded.length;
    const accIndex = accessors.length;
    accessors.push({
      bufferView: viewIndex,
      componentType: 5123,
      count: arr.length,
      type: "SCALAR",
    });
    return accIndex;
  };

  const gltfMeshes = meshes.map((m) => ({
    name: m.name,
    primitives: [
      {
        attributes: { POSITION: pushFloats(m.positions, "VEC3") },
        indices: pushIndices(m.indices),
      },
    ],
  }));

  const doc = {
    asset: { version: "2.0" },
    scene: 0,
    scenes: [{ nodes: nodes.map((_, i) => i) }],
    nodes,
    meshes: gltfMeshes,
    bufferViews,
    accessors,
    buffers: [{ byteLength: offset }],
  };

  const jsonRaw = Buffer.from(JSON.stringify(doc), "utf8");
  const jsonPad = (4 - (jsonRaw.length % 4)) % 4;
  const jsonChunk = jsonPad ? Buffer.concat([jsonRaw, Buffer.alloc(jsonPad, 0x20)]) : jsonRaw;
  const binChunk = Buffer.concat(bufParts);
  const total = 12 + 8 + jsonChunk.length + 8 + binChunk.length;
  const out = Buffer.alloc(total);
  out.writeUInt32LE(0x46546c67, 0);
  out.writeUInt32LE(2, 4);
  out.writeUInt32LE(total, 8);
  out.writeUInt32LE(jsonChunk.length, 12);
  out.writeUInt32LE(0x4e4f534a, 16);
  jsonChunk.copy(out, 20);
  const binAt = 20 + jsonChunk.length;
  out.writeUInt32LE(binChunk.length, binAt);
  out.writeUInt32LE(0x004e4942, binAt + 4);
  binChunk.copy(out, binAt + 8);
  return out;
}

function makeBox(minX, minY, minZ, maxX, maxY, maxZ, { reverse = false, flipFace = -1 } = {}) {
  const positions = [
    minX,
    minY,
    minZ,
    maxX,
    minY,
    minZ,
    maxX,
    maxY,
    minZ,
    minX,
    maxY,
    minZ,
    minX,
    minY,
    maxZ,
    maxX,
    minY,
    maxZ,
    maxX,
    maxY,
    maxZ,
    minX,
    maxY,
    maxZ,
  ];
  const tris = [
    [0, 3, 2],
    [0, 2, 1],
    [4, 5, 6],
    [4, 6, 7],
    [0, 1, 5],
    [0, 5, 4],
    [2, 3, 7],
    [2, 7, 6],
    [0, 4, 7],
    [0, 7, 3],
    [1, 2, 6],
    [1, 6, 5],
  ];
  const indices = [];
  for (let i = 0; i < tris.length; i++) {
    const [a, b, c] = tris[i];
    const inv = reverse !== (i === flipFace);
    if (inv) indices.push(a, c, b);
    else indices.push(a, b, c);
  }
  return { positions, indices };
}

function mergeMeshes(parts) {
  const positions = [];
  const indices = [];
  let base = 0;
  for (const p of parts) {
    positions.push(...p.positions);
    for (const idx of p.indices) indices.push(base + idx);
    base += p.positions.length / 3;
  }
  return { positions, indices };
}

test("closed box passes all rules", () => {
  const glb = makeGlb({
    nodes: [{ name: "Box", mesh: 0 }],
    meshes: [{ name: "Box", ...makeBox(0, 0, 0, 1, 1, 1) }],
  });
  const res = analyzeGlb(glb, "box.glb");
  assert.deepEqual(res.findings, []);
});

test("closed box with reversed faces fails L33", () => {
  const glb = makeGlb({
    nodes: [{ name: "RevBox", mesh: 0 }],
    meshes: [{ name: "RevBox", ...makeBox(0, 0, 0, 1, 1, 1, { reverse: true }) }],
  });
  const res = analyzeGlb(glb, "rev.glb");
  assert.deepEqual(
    res.findings.map((f) => f.rule),
    ["L33"],
  );
  assert.equal(res.findings[0].node, "RevBox");
  assert.deepEqual(res.findings[0].center, [0.5, 0.5, 0.5]);
  assert.deepEqual(res.findings[0].size, [1, 1, 1]);
});

test("mirrored node on valid closed box passes, mirrored reversed box fails", () => {
  const validMirrored = makeGlb({
    nodes: [{ name: "MirrorOk", mesh: 0, scale: [-1, 1, 1] }],
    meshes: [{ name: "Box", ...makeBox(0, 0, 0, 1, 1, 1) }],
  });
  assert.deepEqual(analyzeGlb(validMirrored, "mirror_ok.glb").findings, []);

  const badMirrored = makeGlb({
    nodes: [{ name: "MirrorBad", mesh: 0, scale: [-1, 1, 1] }],
    meshes: [{ name: "Box", ...makeBox(0, 0, 0, 1, 1, 1, { reverse: true }) }],
  });
  assert.deepEqual(
    analyzeGlb(badMirrored, "mirror_bad.glb").findings.map((f) => f.rule),
    ["L33"],
  );
});

test("hollow box with inward inner wall passes", () => {
  const outer = makeBox(0, 0, 0, 2, 2, 2);
  const inner = makeBox(0.5, 0.5, 0.5, 1.5, 1.5, 1.5, { reverse: true });
  const glb = makeGlb({
    nodes: [{ name: "Shell", mesh: 0 }],
    meshes: [{ name: "Shell", ...mergeMeshes([outer, inner]) }],
  });
  const res = analyzeGlb(glb, "hollow.glb");
  assert.deepEqual(res.findings, []);
});

test("one face flipped fails L34", () => {
  const glb = makeGlb({
    nodes: [{ name: "BadFace", mesh: 0 }],
    meshes: [{ name: "BadFace", ...makeBox(0, 0, 0, 1, 1, 1, { flipFace: 0 }) }],
  });
  const res = analyzeGlb(glb, "flip.glb");
  assert.deepEqual(
    res.findings.map((f) => f.rule),
    ["L34"],
  );
});

test("crumb 10 cm from a body fails L35; touching crumb passes", () => {
  const body = makeBox(0, 0, 0, 1, 1, 1);
  const farCrumb = makeBox(0.4, 1.1, 0.4, 0.6, 1.2, 0.6);
  const farGlb = makeGlb({
    nodes: [
      { name: "Body", mesh: 0 },
      { name: "Crumb", mesh: 1 },
    ],
    meshes: [
      { name: "Body", ...body },
      { name: "Crumb", ...farCrumb },
    ],
  });
  const farRes = analyzeGlb(farGlb, "far.glb");
  assert.deepEqual(
    farRes.findings.map((f) => f.rule),
    ["L35"],
  );
  assert.equal(farRes.findings[0].node, "Crumb");

  const nearCrumb = makeBox(0.4, 1.0, 0.4, 0.6, 1.1, 0.6);
  const nearGlb = makeGlb({
    nodes: [
      { name: "Body", mesh: 0 },
      { name: "Crumb", mesh: 1 },
    ],
    meshes: [
      { name: "Body", ...body },
      { name: "Crumb", ...nearCrumb },
    ],
  });
  assert.deepEqual(analyzeGlb(nearGlb, "near.glb").findings, []);
});

test("two touching crumbs 10 cm from a body fail as one group-of-2 finding", () => {
  const body = makeBox(0, 0, 0, 1, 1, 1);
  const crumbA = makeBox(0.3, 1.1, 0.3, 0.5, 1.2, 0.5);
  const crumbB = makeBox(0.5, 1.1, 0.3, 0.7, 1.2, 0.5);
  const glb = makeGlb({
    nodes: [
      { name: "Body", mesh: 0 },
      { name: "CrumbA", mesh: 1 },
      { name: "CrumbB", mesh: 2 },
    ],
    meshes: [
      { name: "Body", ...body },
      { name: "CrumbA", ...crumbA },
      { name: "CrumbB", ...crumbB },
    ],
  });
  const res = analyzeGlb(glb, "pair_far.glb");
  assert.equal(res.findings.length, 1);
  assert.equal(res.findings[0].rule, "L35");
  assert.match(res.findings[0].detail, /group of 2 pieces/);
});

test("two touching crumbs ending on the body pass L35", () => {
  const body = makeBox(0, 0, 0, 1, 1, 1);
  const crumbA = makeBox(0.3, 1.0, 0.3, 0.5, 1.1, 0.5);
  const crumbB = makeBox(0.5, 1.0, 0.3, 0.7, 1.1, 0.5);
  const glb = makeGlb({
    nodes: [
      { name: "Body", mesh: 0 },
      { name: "CrumbA", mesh: 1 },
      { name: "CrumbB", mesh: 2 },
    ],
    meshes: [
      { name: "Body", ...body },
      { name: "CrumbA", ...crumbA },
      { name: "CrumbB", ...crumbB },
    ],
  });
  assert.deepEqual(analyzeGlb(glb, "pair_touch.glb").findings, []);
});

test("chain of three crumbs ending on the body passes L35", () => {
  const body = makeBox(0, 0, 0, 1, 1, 1);
  const c1 = makeBox(0.4, 1.0, 0.4, 0.6, 1.2, 0.6);
  const c2 = makeBox(0.4, 1.2, 0.4, 0.6, 1.4, 0.6);
  const c3 = makeBox(0.4, 1.4, 0.4, 0.6, 1.6, 0.6);
  const glb = makeGlb({
    nodes: [
      { name: "Body", mesh: 0 },
      { name: "C1", mesh: 1 },
      { name: "C2", mesh: 2 },
      { name: "C3", mesh: 3 },
    ],
    meshes: [
      { name: "Body", ...body },
      { name: "C1", ...c1 },
      { name: "C2", ...c2 },
      { name: "C3", ...c3 },
    ],
  });
  assert.deepEqual(analyzeGlb(glb, "chain.glb").findings, []);
});

test("small part hanging strictly below the body fails L35", () => {
  const body = makeBox(0, 0, 0, 2, 2, 2);
  const bolt = makeBox(0.95, -0.3, 0.95, 1.05, -0.2, 1.05);
  const glb = makeGlb({
    nodes: [
      { name: "Body", mesh: 0 },
      { name: "Bolt", mesh: 1 },
    ],
    meshes: [
      { name: "Body", ...body },
      { name: "Bolt", ...bolt },
    ],
  });
  const res = analyzeGlb(glb, "below.glb");
  assert.equal(res.findings.length, 1);
  assert.equal(res.findings[0].rule, "L35");
  assert.equal(res.findings[0].node, "Bolt");
  assert.match(res.findings[0].detail, /below base/);
});

test("two standing parts on the ground pass L35", () => {
  const left = makeBox(0, 0, 0, 1, 1, 1);
  const right = makeBox(5, 0.02, 0, 6, 1, 1);
  const glb = makeGlb({
    nodes: [
      { name: "LeftLeg", mesh: 0 },
      { name: "RightLeg", mesh: 1 },
    ],
    meshes: [
      { name: "LeftLeg", ...left },
      { name: "RightLeg", ...right },
    ],
  });
  assert.deepEqual(analyzeGlb(glb, "stand.glb").findings, []);
});

test("chunk and detail overlay files skip L35 but still report L33 and L34", () => {
  assert.equal(isChunkFile("chunks.glb", [{ name: "chunk_large_0" }]), true);
  assert.equal(
    isChunkFile("parts.glb", [{ name: "BrickChunk_01" }, { name: "BrickChunk_02" }]),
    true,
  );
  assert.equal(isDetailOverlayFile("park/liner_meander_detail2.glb"), true);
  assert.equal(isDetailOverlayFile("valve_wheel_detail1m.glb"), true);
  assert.equal(isDetailOverlayFile("world_one/valve_door.glb"), false);
  assert.equal(isDetailOverlayFile("models/machines/toller_parts.glb"), true);
  assert.equal(isDetailOverlayFile("models/machines/toller.glb"), false);

  const chunkGlb = makeGlb({
    nodes: [
      { name: "Shard_01", mesh: 0 },
      { name: "Shard_02", mesh: 1 },
    ],
    meshes: [
      { name: "S1", ...makeBox(0, 0, 0, 0.2, 0.2, 0.2) },
      { name: "S2", ...makeBox(2, 2, 2, 2.2, 2.2, 2.2, { reverse: true }) },
    ],
  });
  const chunkRes = analyzeGlb(chunkGlb, "glass_shards.glb");
  assert.equal(chunkRes.skippedHanging, true);
  assert.deepEqual(
    chunkRes.findings.map((f) => f.rule),
    ["L33"],
  );

  const detailGlb = makeGlb({
    nodes: [{ name: "Rivets", mesh: 0 }],
    meshes: [
      {
        name: "Rivets",
        ...mergeMeshes([makeBox(0, 0, 0, 0.1, 0.1, 0.1), makeBox(1, 1, 1, 1.1, 1.1, 1.1)]),
      },
    ],
  });
  const detailRes = analyzeGlb(detailGlb, "park/thing_detail1.glb");
  assert.equal(detailRes.skippedHanging, true);
  assert.deepEqual(detailRes.findings, []);
});

test("baseline ratchet rejects new/raised faults and flags stale entries", () => {
  const findings = [
    { rule: "L33", file: "a.glb", node: "A", center: [0, 0, 0], size: [1, 1, 1], detail: "x" },
    { rule: "L33", file: "a.glb", node: "B", center: [0, 0, 0], size: [1, 1, 1], detail: "y" },
  ];
  const ok = applyModelBaseline(findings, { "a.glb": { L33: 2 } });
  assert.equal(ok.violations.length, 0);
  assert.equal(ok.stale.length, 0);

  const raised = applyModelBaseline(findings, { "a.glb": { L33: 1 } });
  assert.equal(raised.violations.length, 1);
  assert.equal(raised.violations[0].delta, 1);

  const lowered = applyModelBaseline(findings, { "a.glb": { L33: 3 }, "b.glb": { L35: 1 } });
  assert.equal(lowered.violations.length, 0);
  assert.equal(lowered.stale.length, 2);
});

test("runModelCheck walks a temp directory cleanly", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "model-check-test-"));
  try {
    const modelsDir = path.join(tmp, "assets", "models");
    mkdirSync(modelsDir, { recursive: true });
    writeFileSync(path.join(tmp, "assets", "registry.json"), JSON.stringify({ assets: [] }));
    writeFileSync(
      path.join(modelsDir, "bad.glb"),
      makeGlb({
        nodes: [{ name: "Bad", mesh: 0 }],
        meshes: [{ name: "Bad", ...makeBox(0, 0, 0, 1, 1, 1, { reverse: true }) }],
      }),
    );
    const baselinePath = path.join(tmp, "baseline.json");
    writeFileSync(baselinePath, JSON.stringify({ files: { "assets/models/bad.glb": { L33: 1 } } }));
    const res = runModelCheck({ sketchDir: tmp, modelsDir, baselinePath, baseDir: tmp });
    assert.equal(res.errors.length, 0);
    assert.equal(res.violations.length, 0);
    assert.equal(res.stale.length, 0);
    assert.equal(res.stats.files, 1);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("result cache hits unchanged GLBs, re-analyses changed GLBs, and rebuilds on hash change or corruption", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "model-check-cache-"));
  try {
    const modelsDir = path.join(tmp, "assets", "models");
    mkdirSync(modelsDir, { recursive: true });
    writeFileSync(path.join(tmp, "assets", "registry.json"), JSON.stringify({ assets: [] }));
    const goodPath = path.join(modelsDir, "good.glb");
    const targetPath = path.join(modelsDir, "target.glb");
    const goodGlb = makeGlb({
      nodes: [{ name: "Good", mesh: 0 }],
      meshes: [{ name: "Good", ...makeBox(0, 0, 0, 1, 1, 1) }],
    });
    const badGlb = makeGlb({
      nodes: [{ name: "Target", mesh: 0 }],
      meshes: [{ name: "Target", ...makeBox(0, 0, 0, 1, 1, 1, { reverse: true }) }],
    });
    writeFileSync(goodPath, goodGlb);
    writeFileSync(targetPath, badGlb);
    const cachePath = path.join(tmp, "cache.json");

    const cold = runModelCheck({
      sketchDir: tmp,
      modelsDir,
      baselinePath: "",
      baseDir: tmp,
      cachePath,
      scriptHash: "hash-a",
    });
    assert.equal(cold.cache.rebuilt, true);
    assert.equal(cold.cache.hits, 0);
    assert.equal(cold.cache.misses, 2);
    assert.equal(cold.rawFindings.length, 1);

    const warm = runModelCheck({
      sketchDir: tmp,
      modelsDir,
      baselinePath: "",
      baseDir: tmp,
      cachePath,
      scriptHash: "hash-a",
    });
    assert.equal(warm.cache.rebuilt, false);
    assert.equal(warm.cache.hits, 2);
    assert.equal(warm.cache.misses, 0);
    assert.deepEqual(warm.rawFindings, cold.rawFindings);

    const noCache = runModelCheck({
      sketchDir: tmp,
      modelsDir,
      baselinePath: "",
      baseDir: tmp,
      cachePath,
      useCache: false,
      scriptHash: "hash-a",
    });
    assert.equal(noCache.cache.enabled, false);
    assert.deepEqual(warm.rawFindings, noCache.rawFindings);

    writeFileSync(targetPath, goodGlb);
    const bump = new Date(Date.now() + 5000);
    utimesSync(targetPath, bump, bump);
    const afterEdit = runModelCheck({
      sketchDir: tmp,
      modelsDir,
      baselinePath: "",
      baseDir: tmp,
      cachePath,
      scriptHash: "hash-a",
    });
    assert.equal(afterEdit.cache.hits, 1);
    assert.equal(afterEdit.cache.misses, 1);
    assert.equal(afterEdit.rawFindings.length, 0);

    const afterHash = runModelCheck({
      sketchDir: tmp,
      modelsDir,
      baselinePath: "",
      baseDir: tmp,
      cachePath,
      scriptHash: "hash-b",
    });
    assert.equal(afterHash.cache.rebuilt, true);
    assert.equal(afterHash.cache.hits, 0);
    assert.equal(afterHash.cache.misses, 2);

    writeFileSync(cachePath, "{not valid json");
    const afterCorrupt = runModelCheck({
      sketchDir: tmp,
      modelsDir,
      baselinePath: "",
      baseDir: tmp,
      cachePath,
      scriptHash: "hash-b",
    });
    assert.equal(afterCorrupt.cache.rebuilt, true);
    assert.equal(afterCorrupt.cache.hits, 0);
    assert.equal(afterCorrupt.cache.misses, 2);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

function makeGlbWithMaterials({ nodes, meshes, materials }) {
  const bufParts = [];
  const bufferViews = [];
  const accessors = [];
  let offset = 0;
  const pushFloats = (arr, type) => {
    const data = Buffer.alloc(arr.length * 4);
    for (let i = 0; i < arr.length; i++) data.writeFloatLE(arr[i], i * 4);
    const min = [Infinity, Infinity, Infinity];
    const max = [-Infinity, -Infinity, -Infinity];
    for (let i = 0; i < arr.length; i += 3) {
      for (let c = 0; c < 3; c++) {
        if (arr[i + c] < min[c]) min[c] = arr[i + c];
        if (arr[i + c] > max[c]) max[c] = arr[i + c];
      }
    }
    const viewIndex = bufferViews.length;
    bufferViews.push({ buffer: 0, byteOffset: offset, byteLength: data.length });
    bufParts.push(data);
    offset += data.length;
    const accIndex = accessors.length;
    accessors.push({
      bufferView: viewIndex,
      componentType: 5126,
      count: arr.length / 3,
      type,
      min,
      max,
    });
    return accIndex;
  };
  const pushIndices = (arr) => {
    const data = Buffer.alloc(arr.length * 2);
    for (let i = 0; i < arr.length; i++) data.writeUInt16LE(arr[i], i * 2);
    const pad = (4 - (data.length % 4)) % 4;
    const padded = pad ? Buffer.concat([data, Buffer.alloc(pad)]) : data;
    const viewIndex = bufferViews.length;
    bufferViews.push({ buffer: 0, byteOffset: offset, byteLength: data.length });
    bufParts.push(padded);
    offset += padded.length;
    const accIndex = accessors.length;
    accessors.push({
      bufferView: viewIndex,
      componentType: 5123,
      count: arr.length,
      type: "SCALAR",
    });
    return accIndex;
  };
  const gltfMeshes = meshes.map((m) => ({
    name: m.name,
    primitives: [
      {
        attributes: { POSITION: pushFloats(m.positions, "VEC3") },
        indices: pushIndices(m.indices),
        ...(m.material !== undefined ? { material: m.material } : {}),
      },
    ],
  }));
  const doc = {
    asset: { version: "2.0" },
    scene: 0,
    scenes: [{ nodes: nodes.map((_, i) => i) }],
    nodes,
    meshes: gltfMeshes,
    materials,
    bufferViews,
    accessors,
    buffers: [{ byteLength: offset }],
  };
  const jsonRaw = Buffer.from(JSON.stringify(doc), "utf8");
  const jsonPad = (4 - (jsonRaw.length % 4)) % 4;
  const jsonChunk = jsonPad ? Buffer.concat([jsonRaw, Buffer.alloc(jsonPad, 0x20)]) : jsonRaw;
  const binChunk = Buffer.concat(bufParts);
  const total = 12 + 8 + jsonChunk.length + 8 + binChunk.length;
  const out = Buffer.alloc(total);
  out.writeUInt32LE(0x46546c67, 0);
  out.writeUInt32LE(2, 4);
  out.writeUInt32LE(total, 8);
  out.writeUInt32LE(jsonChunk.length, 12);
  out.writeUInt32LE(0x4e4f534a, 16);
  jsonChunk.copy(out, 20);
  const binAt = 20 + jsonChunk.length;
  out.writeUInt32LE(binChunk.length, binAt);
  out.writeUInt32LE(0x004e4942, binAt + 4);
  binChunk.copy(out, binAt + 8);
  return out;
}

test("L36 catches wood grain running across an elongated post or beam", () => {
  const grainMap = {
    1: { timber: "vertical" },
    2: { timber_post: "vertical", timber_beam: "horizontal", timber: "horizontal" },
  };
  const badPost = makeGlbWithMaterials({
    nodes: [{ name: "Post", mesh: 0 }],
    meshes: [{ name: "Post", ...makeBox(0, 0, 0, 1, 4, 1), material: 0 }],
    materials: [{ name: "timber" }],
  });
  const badPostRes = analyzeGlb(badPost, "assets/models/world_two/bad_post.glb", { grainMap });
  assert.deepEqual(
    badPostRes.findings.map((f) => f.rule),
    ["L36"],
  );

  const badBeam = makeGlbWithMaterials({
    nodes: [{ name: "Beam", mesh: 0 }],
    meshes: [{ name: "Beam", ...makeBox(0, 0, 0, 4, 1, 1), material: 0 }],
    materials: [{ name: "timber" }],
  });
  const badBeamRes = analyzeGlb(badBeam, "assets/models/world_one/bad_beam.glb", { grainMap });
  assert.deepEqual(
    badBeamRes.findings.map((f) => f.rule),
    ["L36"],
  );

  const goodPost = makeGlbWithMaterials({
    nodes: [{ name: "GoodPost", mesh: 0 }],
    meshes: [{ name: "GoodPost", ...makeBox(0, 0, 0, 1, 4, 1), material: 0 }],
    materials: [{ name: "timber_post" }],
  });
  assert.deepEqual(
    analyzeGlb(goodPost, "assets/models/world_two/good_post.glb", { grainMap }).findings,
    [],
  );
  const goodBeam = makeGlbWithMaterials({
    nodes: [{ name: "GoodBeam", mesh: 0 }],
    meshes: [{ name: "GoodBeam", ...makeBox(0, 0, 0, 4, 1, 1), material: 0 }],
    materials: [{ name: "timber_beam" }],
  });
  assert.deepEqual(
    analyzeGlb(goodBeam, "assets/models/world_two/good_beam.glb", { grainMap }).findings,
    [],
  );

  const w3GrainMap = {
    ...grainMap,
    3: { ash_spar: "vertical", ash_beam: "horizontal" },
  };
  const badW3Post = makeGlbWithMaterials({
    nodes: [{ name: "WrongW3Post", mesh: 0 }],
    meshes: [{ name: "WrongW3Post", ...makeBox(0, 0, 0, 1, 4, 1), material: 0 }],
    materials: [{ name: "ash_beam" }],
  });
  assert.deepEqual(
    analyzeGlb(badW3Post, "assets/models/world_three/bad_post.glb", {
      grainMap: w3GrainMap,
    }).findings.map((f) => f.rule),
    ["L36"],
  );
  const goodW3Post = makeGlbWithMaterials({
    nodes: [{ name: "GoodW3Post", mesh: 0 }],
    meshes: [{ name: "GoodW3Post", ...makeBox(0, 0, 0, 1, 4, 1), material: 0 }],
    materials: [{ name: "ash_spar" }],
  });
  assert.deepEqual(
    analyzeGlb(goodW3Post, "assets/models/world_three/good_post.glb", {
      grainMap: w3GrainMap,
    }).findings,
    [],
  );
});

test("L37 catches backfaces seen from a registry inside point", () => {
  const outwardBox = makeGlb({
    nodes: [{ name: "Room", mesh: 0 }],
    meshes: [{ name: "Room", ...makeBox(-2, -2, -2, 2, 2, 2) }],
  });
  const badRes = analyzeGlb(outwardBox, "room.glb", { insidePoints: [[0, 0, 0]] });
  assert.deepEqual(
    badRes.findings.map((f) => f.rule),
    ["L37"],
  );

  const outer = makeBox(-3, -3, -3, 3, 3, 3);
  const inner = makeBox(-2, -2, -2, 2, 2, 2, { reverse: true });
  const goodShell = makeGlb({
    nodes: [{ name: "Hollow", mesh: 0 }],
    meshes: [{ name: "Hollow", ...mergeMeshes([outer, inner]) }],
  });
  const goodRes = analyzeGlb(goodShell, "hollow.glb", { insidePoints: [[0, 0, 0]] });
  assert.deepEqual(goodRes.findings, []);
});

test("loadInsidePoints fails loudly on missing, invalid JSON, or malformed inside registry", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "inside-reg-test-"));
  try {
    assert.throws(() => loadInsidePoints(tmp), /missing registry file/);
    mkdirSync(path.join(tmp, "assets"), { recursive: true });
    const regPath = path.join(tmp, "assets", "registry.json");
    writeFileSync(regPath, "{bad json");
    assert.throws(() => loadInsidePoints(tmp), /invalid JSON/);
    writeFileSync(
      regPath,
      JSON.stringify({
        assets: [{ id: "bad", path: "res://assets/models/a.glb", inside: [[0, 1]] }],
      }),
    );
    assert.throws(() => loadInsidePoints(tmp), /invalid coordinate/);
    writeFileSync(
      regPath,
      JSON.stringify({
        assets: [{ id: "ok", path: "res://assets/models/a.glb", inside: [[0, 1, 2]] }],
      }),
    );
    const loaded = loadInsidePoints(tmp);
    assert.equal(Object.values(loaded).length, 1);
    assert.deepEqual(Object.values(loaded)[0], [[0, 1, 2]]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

function makeCustomGlb({ nodes, meshes, useUint32Indices = false, posStride = 0 }) {
  const bufParts = [];
  const bufferViews = [];
  const accessors = [];
  let offset = 0;

  const pushPositions = (arr) => {
    const count = arr.length / 3;
    const stride = posStride > 12 ? posStride : 12;
    const data = Buffer.alloc(count * stride);
    for (let i = 0; i < count; i++) {
      const base = i * stride;
      data.writeFloatLE(arr[i * 3], base);
      data.writeFloatLE(arr[i * 3 + 1], base + 4);
      data.writeFloatLE(arr[i * 3 + 2], base + 8);
    }
    const viewIndex = bufferViews.length;
    const view = { buffer: 0, byteOffset: offset, byteLength: data.length };
    if (posStride > 12) view.byteStride = posStride;
    bufferViews.push(view);
    bufParts.push(data);
    offset += data.length;
    const accIndex = accessors.length;
    accessors.push({
      bufferView: viewIndex,
      componentType: 5126,
      count,
      type: "VEC3",
    });
    return accIndex;
  };

  const pushIndices = (arr) => {
    const cSize = useUint32Indices ? 4 : 2;
    const data = Buffer.alloc(arr.length * cSize);
    for (let i = 0; i < arr.length; i++) {
      if (useUint32Indices) data.writeUInt32LE(arr[i], i * 4);
      else data.writeUInt16LE(arr[i], i * 2);
    }
    const pad = (4 - (data.length % 4)) % 4;
    const padded = pad ? Buffer.concat([data, Buffer.alloc(pad)]) : data;
    const viewIndex = bufferViews.length;
    bufferViews.push({ buffer: 0, byteOffset: offset, byteLength: data.length });
    bufParts.push(padded);
    offset += padded.length;
    const accIndex = accessors.length;
    accessors.push({
      bufferView: viewIndex,
      componentType: useUint32Indices ? 5125 : 5123,
      count: arr.length,
      type: "SCALAR",
    });
    return accIndex;
  };

  const gltfMeshes = meshes.map((m) => ({
    name: m.name,
    primitives: [
      {
        attributes: { POSITION: pushPositions(m.positions) },
        indices: pushIndices(m.indices),
      },
    ],
  }));

  const doc = {
    asset: { version: "2.0" },
    scene: 0,
    scenes: [{ nodes: nodes.map((_, i) => i) }],
    nodes,
    meshes: gltfMeshes,
    bufferViews,
    accessors,
    buffers: [{ byteLength: offset }],
  };

  const jsonRaw = Buffer.from(JSON.stringify(doc), "utf8");
  const jsonPad = (4 - (jsonRaw.length % 4)) % 4;
  const jsonChunk = jsonPad ? Buffer.concat([jsonRaw, Buffer.alloc(jsonPad, 0x20)]) : jsonRaw;
  const binChunk = Buffer.concat(bufParts);
  const total = 12 + 8 + jsonChunk.length + 8 + binChunk.length;
  const out = Buffer.alloc(total);
  out.writeUInt32LE(0x46546c67, 0);
  out.writeUInt32LE(2, 4);
  out.writeUInt32LE(total, 8);
  out.writeUInt32LE(jsonChunk.length, 12);
  out.writeUInt32LE(0x4e4f534a, 16);
  jsonChunk.copy(out, 20);
  const binAt = 20 + jsonChunk.length;
  out.writeUInt32LE(binChunk.length, binAt);
  out.writeUInt32LE(0x004e4942, binAt + 4);
  binChunk.copy(out, binAt + 8);
  return out;
}

test("unaligned GLB buffer offsets (subarray(1)) and strided/uint32 accessors match aligned results", () => {
  const revGlb = makeGlb({
    nodes: [{ name: "Rev", mesh: 0 }],
    meshes: [{ name: "Rev", ...makeBox(0, 0, 0, 1, 1, 1, { reverse: true }) }],
  });
  const padded = Buffer.alloc(revGlb.length + 1);
  revGlb.copy(padded, 1);
  const unaligned = padded.subarray(1);
  assert.equal(unaligned.byteOffset % 4, 1);
  assert.deepEqual(analyzeGlb(unaligned, "unaligned.glb"), analyzeGlb(revGlb, "unaligned.glb"));

  const u32Glb = makeCustomGlb({
    nodes: [{ name: "U32", mesh: 0 }],
    meshes: [{ name: "U32", ...makeBox(0, 0, 0, 1, 1, 1, { flipFace: 0 }) }],
    useUint32Indices: true,
  });
  const u32Padded = Buffer.alloc(u32Glb.length + 1);
  u32Glb.copy(u32Padded, 1);
  const u32Unaligned = u32Padded.subarray(1);
  assert.deepEqual(analyzeGlb(u32Unaligned, "u32.glb"), analyzeGlb(u32Glb, "u32.glb"));
  assert.deepEqual(
    analyzeGlb(u32Glb, "u32.glb").findings.map((f) => f.rule),
    ["L34"],
  );

  const stridedGlb = makeCustomGlb({
    nodes: [{ name: "Strided", mesh: 0 }],
    meshes: [{ name: "Strided", ...makeBox(0, 0, 0, 1, 1, 1, { reverse: true }) }],
    posStride: 16,
  });
  assert.deepEqual(
    analyzeGlb(stridedGlb, "strided.glb").findings.map((f) => f.rule),
    ["L33"],
  );
});

test("non-manifold edge shared by 258 faces does not wrap count or direction counters", () => {
  const pages = 129;
  const positions = [0, 0, 0, 0, 1, 0];
  const indices = [];
  for (let k = 0; k < pages; k++) {
    const a0 = (k * 2 * Math.PI) / pages;
    const a1 = ((k + 0.4) * 2 * Math.PI) / pages;
    const b1 = positions.length / 3;
    positions.push(Math.cos(a0), 0, Math.sin(a0));
    const t1 = positions.length / 3;
    positions.push(Math.cos(a0), 1, Math.sin(a0));
    const b2 = positions.length / 3;
    positions.push(Math.cos(a1), 0, Math.sin(a1));
    const t2 = positions.length / 3;
    positions.push(Math.cos(a1), 1, Math.sin(a1));
    const tris = [
      [0, b1, b2],
      [1, t2, t1],
      [0, 1, t1],
      [0, t1, b1],
      [b1, t1, t2],
      [b1, t2, b2],
      [b2, t2, 1],
      [b2, 1, 0],
    ];
    for (const [a, b, c] of tris) indices.push(a, c, b);
  }
  const bookGlb = makeGlb({
    nodes: [{ name: "Book258", mesh: 0 }],
    meshes: [{ name: "Book258", positions, indices }],
  });
  const bookRes = analyzeGlb(bookGlb, "book258.glb");
  assert.equal(bookRes.stats.islands, 1);
  assert.equal(bookRes.stats.closed, 0);
  assert.deepEqual(bookRes.findings, []);

  const fanPos = [0, 0, 0, 0, 1, 0];
  const fanIdx = [];
  for (let k = 0; k < 258; k++) {
    const a = (k * 2 * Math.PI) / 258;
    const v = fanPos.length / 3;
    fanPos.push(Math.cos(a), 0.5, Math.sin(a));
    fanIdx.push(0, 1, v);
  }
  const fanGlb = makeGlb({
    nodes: [{ name: "Fan258", mesh: 0 }],
    meshes: [{ name: "Fan258", positions: fanPos, indices: fanIdx }],
  });
  const fanRes = analyzeGlb(fanGlb, "fan258.glb");
  assert.equal(fanRes.stats.islands, 1);
  assert.equal(fanRes.stats.closed, 0);
  assert.deepEqual(fanRes.findings, []);
});

test("disconnected triangle soup triggers edge table growth without losing islands", () => {
  const soupCount = 200;
  const positions = [];
  const indices = [];
  for (let i = 0; i < soupCount; i++) {
    const x = i * 2;
    const base = positions.length / 3;
    positions.push(x, 0, 0, x + 0.5, 0, 0, x, 0.5, 0);
    indices.push(base, base + 1, base + 2);
  }
  const revBox = makeBox(-5, 0, 0, -4, 1, 1, { reverse: true });
  const glb = makeGlb({
    nodes: [{ name: "Soup", mesh: 0 }],
    meshes: [{ name: "Soup", ...mergeMeshes([{ positions, indices }, revBox]) }],
  });
  const res = analyzeGlb(glb, "soup_chunks.glb");
  assert.equal(res.stats.islands, soupCount + 1);
  assert.equal(res.stats.closed, 1);
  assert.deepEqual(
    res.findings.map((f) => f.rule),
    ["L33"],
  );
});

test("huge coordinates, non-finite coordinates, and Math.round tie-breaking weld accurately", () => {
  const farA = makeBox(300000, 0, 0, 300002, 2, 2, { reverse: true });
  const farB = makeBox(729496, 0, 0, 729498, 2, 2);
  const hugeGlb = makeGlb({
    nodes: [{ name: "Huge", mesh: 0 }],
    meshes: [{ name: "Huge", ...mergeMeshes([farA, farB]) }],
  });
  const hugeRes = analyzeGlb(hugeGlb, "huge_chunks.glb");
  assert.equal(hugeRes.stats.islands, 2);
  assert.equal(hugeRes.stats.closed, 2);
  assert.deepEqual(
    hugeRes.findings.map((f) => f.rule),
    ["L33"],
  );

  const nonFiniteTri = {
    positions: [Infinity, 0, 0, -Infinity, 1, 0, Number.NaN, 0, 1],
    indices: [0, 1, 2],
  };
  const validRev = makeBox(10, 0, 0, 11, 1, 1, { reverse: true });
  const nfGlb = makeGlb({
    nodes: [{ name: "NonFinite", mesh: 0 }],
    meshes: [{ name: "NonFinite", ...mergeMeshes([nonFiniteTri, validRev]) }],
  });
  const nfRes = analyzeGlb(nfGlb, "nf_chunks.glb");
  assert.equal(nfRes.stats.islands, 2);
  assert.equal(nfRes.stats.closed, 1);
  assert.deepEqual(
    nfRes.findings.map((f) => f.rule),
    ["L33"],
  );

  const tiePos = [0, 0, 0, 1, 0, 0, 0, 1, 0, -0.00001, 0, 0, 0, 0, 1];
  const tieIdx = [0, 1, 2, 3, 2, 4];
  const tieGlb = makeGlb({
    nodes: [{ name: "Tie", mesh: 0, translation: [0.49999999999999994 / 10000, 0, 0] }],
    meshes: [{ name: "Tie", positions: tiePos, indices: tieIdx }],
  });
  const tieRes = analyzeGlb(tieGlb, "tie_chunks.glb");
  assert.equal(tieRes.stats.islands, 1);
});

test("CLI parallel worker pool matches synchronous runModelCheck and cache format, and foreign worker import is safe", async () => {
  const modelCheckPath = fileURLToPath(new URL("./model-check.mjs", import.meta.url));
  const tmp = mkdtempSync(path.join(os.tmpdir(), "model-check-cli-"));
  try {
    const modelsDir = path.join(tmp, "assets", "models");
    mkdirSync(modelsDir, { recursive: true });
    writeFileSync(path.join(tmp, "assets", "registry.json"), JSON.stringify({ assets: [] }));
    const goodGlb = makeGlb({
      nodes: [{ name: "Good", mesh: 0 }],
      meshes: [{ name: "Good", ...makeBox(0, 0, 0, 1, 1, 1) }],
    });
    const revGlb = makeGlb({
      nodes: [{ name: "Rev", mesh: 0 }],
      meshes: [{ name: "Rev", ...makeBox(0, 0, 0, 1, 1, 1, { reverse: true }) }],
    });
    const flipGlb = makeGlb({
      nodes: [{ name: "Flip", mesh: 0 }],
      meshes: [{ name: "Flip", ...makeBox(0, 0, 0, 1, 1, 1, { flipFace: 0 }) }],
    });
    for (let i = 0; i < 20; i++) {
      const name = `m_${String(i).padStart(2, "0")}.glb`;
      const payload = i % 5 === 0 ? revGlb : i % 7 === 0 ? flipGlb : goodGlb;
      writeFileSync(path.join(modelsDir, name), payload);
    }
    const syncCache = path.join(tmp, "sync-cache.json");
    const cliCache = path.join(tmp, "cli-cache.json");
    const syncRes = runModelCheck({
      sketchDir: tmp,
      modelsDir,
      baselinePath: "",
      cachePath: syncCache,
    });
    const proc = spawnSync(
      process.execPath,
      [
        modelCheckPath,
        "--sketch-dir",
        tmp,
        "--models-dir",
        modelsDir,
        "--no-baseline",
        "--cache",
        cliCache,
        "--json",
      ],
      { encoding: "utf8" },
    );
    assert.equal(proc.stderr, "");
    const cliRes = JSON.parse(proc.stdout);
    assert.deepEqual(cliRes.rawFindings, syncRes.rawFindings);
    assert.deepEqual(cliRes.stats, syncRes.stats);
    assert.deepEqual(cliRes.errors, syncRes.errors);
    assert.deepEqual(cliRes.counts, syncRes.counts);
    const syncCacheObj = JSON.parse(readFileSync(syncCache, "utf8"));
    const cliCacheObj = JSON.parse(readFileSync(cliCache, "utf8"));
    assert.deepEqual(cliCacheObj, syncCacheObj);
    assert.deepEqual(Object.keys(cliCacheObj.files), Object.keys(syncCacheObj.files));

    const workerResult = await new Promise((resolve, reject) => {
      const w = new Worker(
        `import { parentPort, workerData } from "node:worker_threads";
         import { analyzeGlb } from ${JSON.stringify(new URL("./model-check.mjs", import.meta.url).href)};
         const res = analyzeGlb(Buffer.from(workerData.bytes), "worker_box.glb");
         parentPort.postMessage(res.findings.map((f) => f.rule));`,
        { eval: true, workerData: { lintPart: "records", bytes: revGlb } },
      );
      w.on("message", resolve);
      w.on("error", reject);
    });
    assert.deepEqual(workerResult, ["L33"]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});
