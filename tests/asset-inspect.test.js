import test, { describe } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFile } from "node:child_process";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { inspectGlb } from "../scripts/asset-inspect.mjs";

const execFileAsync = promisify(execFile);
const CONCURRENCY = Math.max(2, Math.min(os.availableParallelism(), 8));

const cli = fileURLToPath(new URL("../scripts/asset-inspect.mjs", import.meta.url));
function fixture({
  triangles = 1,
  indexed = true,
  stride = 12,
  vertexCount,
  indexComponent = 5125,
  indexValues,
  edit = () => {},
} = {}) {
  const vertices = vertexCount ?? (indexed ? 3 : triangles * 3);
  const positions = Buffer.alloc(vertices * stride);
  for (let i = 0; i < vertices; i++) {
    positions.writeFloatLE(i % 3 === 1 ? 1 : 0, i * stride);
    positions.writeFloatLE(i % 3 === 2 ? 1 : 0, i * stride + 4);
  }
  const [indexBytes, writeIndex] = {
    5121: [1, "writeUInt8"],
    5123: [2, "writeUInt16LE"],
    5125: [4, "writeUInt32LE"],
  }[indexComponent];
  const indices = Buffer.alloc(indexed ? triangles * 3 * indexBytes : 0);
  if (indexed) {
    for (let i = 0; i < triangles * 3; i++)
      indices[writeIndex](indexValues?.[i] ?? i % 3, i * indexBytes);
  }
  const bin = Buffer.concat([positions, indices]);
  const doc = {
    asset: { version: "2.0" },
    buffers: [{ byteLength: bin.length }],
    bufferViews: [
      {
        buffer: 0,
        byteLength: positions.length,
        ...(stride === 12 ? {} : { byteStride: stride }),
      },
    ],
    accessors: [{ bufferView: 0, componentType: 5126, count: vertices, type: "VEC3" }],
    meshes: [
      {
        primitives: [{ attributes: { POSITION: 0 }, ...(indexed ? { indices: 1 } : {}) }],
      },
    ],
    nodes: [{ mesh: 0 }],
    scenes: [{ nodes: [0] }],
    scene: 0,
  };
  if (indexed) {
    doc.bufferViews.push({
      buffer: 0,
      byteOffset: positions.length,
      byteLength: indices.length,
    });
    doc.accessors.push({
      bufferView: 1,
      componentType: indexComponent,
      count: triangles * 3,
      type: "SCALAR",
    });
  }
  edit(doc, bin);
  return pack(doc, bin);
}
function pack(doc, bin) {
  const raw = Buffer.from(JSON.stringify(doc)),
    json = Buffer.alloc(Math.ceil(raw.length / 4) * 4, 0x20);
  raw.copy(json);
  const body = Buffer.alloc(Math.ceil(bin.length / 4) * 4);
  bin.copy(body);
  const header = Buffer.alloc(20);
  header.writeUInt32LE(0x46546c67);
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(28 + json.length + body.length, 8);
  header.writeUInt32LE(json.length, 12);
  header.writeUInt32LE(0x4e4f534a, 16);
  const bh = Buffer.alloc(8);
  bh.writeUInt32LE(body.length);
  bh.writeUInt32LE(0x004e4942, 4);
  return Buffer.concat([header, json, bh, body]);
}
async function withWorkspace(fn) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "asset-inspect-"));
  try {
    return await fn(dir);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}
async function execute(args, options = {}) {
  try {
    const { stdout, stderr } = await execFileAsync(process.execPath, [cli, "--json", ...args], {
      encoding: "utf8",
      ...options,
    });
    return {
      code: 0,
      report: JSON.parse(stdout),
      stderr,
    };
  } catch (error) {
    assert.equal(error.signal, null);
    return {
      code: error.code,
      report: JSON.parse(error.stdout),
      stderr: error.stderr,
    };
  }
}
function save(dir, name, bytes) {
  const file = path.join(dir, name);
  fs.writeFileSync(file, bytes);
  return file;
}

test("indexed and non-indexed triangles, actual bounds and interleaved positions", () => {
  for (const indexed of [true, false])
    for (const stride of [12, 24]) {
      const r = inspectGlb(fixture({ triangles: 2, indexed, stride }));
      assert.equal(r.inventory.triangles, 2);
      assert.deepEqual(r.selection.static_world_bounds, {
        min: [0, 0, 0],
        max: [1, 1, 0],
      });
    }
});
test("unique geometry differs from reused nodes and unused alternate LOD", () => {
  const bytes = fixture({
    edit: (d) => {
      d.meshes.push({
        primitives: [
          { attributes: { POSITION: 0 }, indices: 1 },
          { attributes: { POSITION: 0 }, indices: 1 },
        ],
      });
      d.nodes = [
        { children: [1, 2] },
        { mesh: 0, translation: [2, 0, 0] },
        { mesh: 0 },
        { mesh: 1 },
      ];
      d.scenes = [{ nodes: [0, 3] }];
    },
  });
  const r = inspectGlb(bytes, { nodes: [0] });
  assert.equal(r.inventory.triangles, 3);
  assert.equal(r.selection.triangles, 2);
  assert.equal(r.selection.mesh_instances, 2);
  assert.equal(r.inventory.primitives, 3);
  assert.equal(inspectGlb(bytes, { nodes: [3] }).selection.triangles, 2);
  assert.deepEqual(r.selection.static_world_bounds.max, [3, 1, 0]);
});
test("subtree world bounds retain ancestor TRS and matrix transforms", () => {
  const bytes = fixture({
    edit: (d) => {
      d.nodes = [
        { translation: [10, 0, 0], children: [1] },
        { mesh: 0, scale: [2, 3, 1] },
      ];
    },
  });
  assert.deepEqual(inspectGlb(bytes, { nodes: [1] }).selection.static_world_bounds, {
    min: [10, 0, 0],
    max: [12, 3, 0],
  });
  const matrix = fixture({
    edit: (d) => {
      d.nodes[0].matrix = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 4, 5, 6, 1];
    },
  });
  assert.deepEqual(inspectGlb(matrix).selection.static_world_bounds.min, [4, 5, 6]);
});
test("animation, skin or morph keeps deformed bounds explicitly unknown", () => {
  for (const edit of [
    (d) => {
      d.animations = [{}];
    },
    (d) => {
      d.skins = [{}];
      d.nodes[0].skin = 0;
    },
    (d) => {
      d.meshes[0].primitives[0].targets = [{ POSITION: 0 }];
    },
  ]) {
    const r = inspectGlb(fixture({ edit }));
    assert.equal(r.selection.static_world_bounds, null);
    assert.equal(r.selection.bounds_status, "unknown_deformed_or_animated");
  }
});
test("ambiguous scenes require explicit choice", () => {
  const bytes = fixture({
    edit: (d) => {
      delete d.scene;
      d.scenes.push({ nodes: [0] });
    },
  });
  assert.throws(() => inspectGlb(bytes), /ambiguous/);
  assert.equal(inspectGlb(bytes, { scene: 1 }).selection.triangles, 1);
});
const malformed = [
  ["index out of range", (d, b) => b.writeUInt32LE(3, 36), /Index value/],
  [
    "fake index count",
    (d) => {
      d.accessors[1].count = 9000000;
    },
    /binary range/,
  ],
  [
    "missing vertex storage",
    (d) => {
      d.accessors[0].count = 999;
    },
    /binary range/,
  ],
  [
    "buffer too short",
    (d) => {
      d.buffers[0].byteLength = 1;
    },
    /buffer length/,
  ],
  [
    "bufferView too long",
    (d) => {
      d.bufferViews[0].byteLength = 999;
    },
    /bufferView range/,
  ],
  [
    "negative offset",
    (d) => {
      d.accessors[0].byteOffset = -4;
    },
    /binary range/,
  ],
  ["non-finite position", (d, b) => b.writeFloatLE(NaN, 0), /Non-finite/],
  [
    "attribute mismatch",
    (d) => {
      d.accessors.push({ ...d.accessors[0], count: 2 });
      d.meshes[0].primitives[0].attributes.NORMAL = 2;
    },
    /counts/,
  ],
  [
    "wrong index component",
    (d) => {
      d.accessors[1].componentType = 5126;
    },
    /unsigned scalar/,
  ],
  [
    "unsupported primitive",
    (d) => {
      d.meshes[0].primitives[0].mode = 5;
    },
    /primitive mode/,
  ],
  [
    "malformed sparse accessor",
    (d) => {
      d.accessors[0].sparse = {};
    },
    /Invalid sparse accessor/,
  ],
  [
    "draco geometry",
    (d) => {
      d.meshes[0].primitives[0].extensions = { KHR_draco_mesh_compression: {} };
    },
    /Unsupported extension/,
  ],
  [
    "meshopt geometry",
    (d) => {
      d.bufferViews[0].extensions = { EXT_meshopt_compression: {} };
    },
    /Unsupported extension/,
  ],
  [
    "GPU instances",
    (d) => {
      d.nodes[0].extensions = { EXT_mesh_gpu_instancing: {} };
    },
    /Unsupported extension/,
  ],
  [
    "extension LOD",
    (d) => {
      d.nodes[0].extensions = { MSFT_lod: { ids: [1] } };
    },
    /Unsupported extension/,
  ],
  [
    "unknown required extension",
    (d) => {
      d.extensionsRequired = ["vendor_geometry"];
    },
    /Unsupported required/,
  ],
  [
    "external buffer",
    (d) => {
      d.buffers[0].uri = "https://invalid.example/a.bin";
    },
    /external URI/,
  ],
  [
    "external image",
    (d) => {
      d.images = [{ uri: "https://invalid.example/image.png" }];
    },
    /image URIs/,
  ],
  [
    "cycle",
    (d) => {
      d.nodes[0].children = [0];
    },
    /Cycle/,
  ],
  [
    "multiple parents",
    (d) => {
      d.nodes = [{ children: [2] }, { children: [2] }, { mesh: 0 }];
    },
    /multi-parent/,
  ],
  [
    "duplicate roots",
    (d) => {
      d.scenes[0].nodes = [0, 0];
    },
    /Duplicate scene/,
  ],
  [
    "invalid child",
    (d) => {
      d.nodes[0].children = [7];
    },
    /node reference/,
  ],
  [
    "invalid mesh",
    (d) => {
      d.nodes[0].mesh = 2;
    },
    /mesh reference/,
  ],
  [
    "invalid default scene",
    (d) => {
      d.scene = 3;
    },
    /default scene/,
  ],
  [
    "empty assembly",
    (d) => {
      d.nodes[0] = {};
    },
    /no mesh/,
  ],
];
for (const [name, edit, message] of malformed)
  test(`rejects ${name}`, () => assert.throws(() => inspectGlb(fixture({ edit })), message));
test("overlapping subtrees and invalid explicit roots fail", () => {
  const bytes = fixture({
    edit: (d) => {
      d.nodes = [{ children: [1] }, { mesh: 0 }];
    },
  });
  for (const nodes of [[0, 1], [1, 1], [9], []]) assert.throws(() => inspectGlb(bytes, { nodes }));
});
test("invalid GLB lengths, alignment, chunk order and header fail", () => {
  const valid = fixture();
  for (const mutate of [
    (b) => b.writeUInt32LE(0, 0),
    (b) => b.writeUInt32LE(1, 4),
    (b) => b.writeUInt32LE(b.length + 4, 8),
    (b) => b.writeUInt32LE(3, 12),
    (b) => b.writeUInt32LE(0x004e4942, 16),
  ]) {
    const b = Buffer.from(valid);
    mutate(b);
    assert.throws(() => inspectGlb(b));
  }
  assert.throws(() => inspectGlb(valid.subarray(0, 10)), /Truncated/);
});
test("optional material metadata does not block core geometry", () => {
  assert.equal(
    inspectGlb(
      fixture({
        edit: (d) => {
          d.extensionsUsed = ["KHR_materials_specular"];
          d.materials = [{ extensions: { KHR_materials_specular: { specularFactor: 0.5 } } }];
        },
      }),
    ).inventory.triangles,
    1,
  );
});
describe("asset-inspect CLI", { concurrency: CONCURRENCY }, () => {
  test("CLI inventory is not approval; exact ceiling passes and above fails", async () => {
    await withWorkspace(async (dir) => {
      const f30000 = save(dir, "30000.glb", fixture({ triangles: 30000 }));
      const f30001 = save(dir, "30001.glb", fixture({ triangles: 30001 }));
      const [pass30k, over30k, inv] = await Promise.all([
        execute([f30000, "--profile", "generic-30k"]),
        execute([f30001, "--profile", "generic-30k"]),
        execute([f30000]),
      ]);
      for (const [r, count, status, code] of [
        [pass30k, 30000, "pass", 0],
        [over30k, 30001, "over_budget", 2],
      ]) {
        assert.equal(r.code, code);
        assert.equal(r.report.status, status);
        assert.equal(r.report.assembly.triangles, count);
      }
      assert.equal(inv.report.status, "inventory");
      assert.equal(inv.report.budget, null);
      assert.equal(inv.report.engine_import, "not_run");
      assert.equal(inv.report.gpu_memory_bytes, null);
    });
  });
  test("three million triangles have real binary index storage and fail 30k", async () => {
    await withWorkspace(async (dir) => {
      const bytes = fixture({ triangles: 3000000 });
      assert.ok(bytes.length > 36000000);
      const file = save(dir, "large.glb", bytes),
        r = await execute([file, "--max-tris", "30000"]);
      assert.equal(r.code, 2);
      assert.equal(r.report.files[0].inventory.triangles, 3000000);
    });
  });
  test("manifest totals intentional instances; combined placement remains unknown", async () => {
    await withWorkspace(async (dir) => {
      save(dir, "part.glb", fixture());
      const manifest = save(
        dir,
        "assembly.json",
        JSON.stringify({
          version: 1,
          name: "pair",
          parts: [
            { file: "part.glb", nodes: [0], lod: "high" },
            { file: "part.glb", nodes: [0], lod: "high" },
          ],
        }),
      );
      const r = await execute(["--manifest", manifest, "--max-tris", "2"]);
      assert.equal(r.code, 0);
      assert.equal(r.report.assembly.triangles, 2);
      assert.equal(r.report.assembly.static_world_bounds, null);
      assert.equal(r.report.assembly.bounds_status, "unknown_no_shared_placement");
      assert.equal(r.report.files[0].lod, "high");
    });
  });
  test("manifest fields and unsafe paths are rejected", async () => {
    await withWorkspace(async (dir) => {
      const parts = [
        { file: "https://example.com/a.glb", nodes: [0] },
        { file: "/absolute.glb", nodes: [0] },
        { file: "part.glb", nodes: ["0"] },
        { file: "part.glb", nodes: [0], unexpected: true },
      ];
      const results = await Promise.all(
        parts.map((part, i) => {
          const manifest = save(
            dir,
            `bad-${i}.json`,
            JSON.stringify({ version: 1, name: "bad", parts: [part] }),
          );
          return execute(["--manifest", manifest]);
        }),
      );
      for (const r of results) assert.equal(r.code, 1);
    });
  });
  test("output cannot overwrite direct, symlink, hardlink or manifest inputs", async () => {
    await withWorkspace(async (dir) => {
      const bytes = fixture(),
        file = save(dir, "part.glb", bytes),
        sym = path.join(dir, "symlink.json"),
        hard = path.join(dir, "hardlink.json");
      fs.symlinkSync(file, sym);
      fs.linkSync(file, hard);
      const manifest = save(
          dir,
          "assembly.json",
          JSON.stringify({
            version: 1,
            name: "part",
            parts: [{ file: "part.glb", nodes: [0] }],
          }),
        ),
        original = fs.readFileSync(manifest);
      const output = path.join(dir, "receipt.json");
      const [directRes, symRes, hardRes, manifestRes, okRes] = await Promise.all([
        execute([file, "--output", file]),
        execute([file, "--output", sym]),
        execute([file, "--output", hard]),
        execute(["--manifest", manifest, "--output", manifest]),
        execute([file, "--output", output]),
      ]);
      for (const r of [directRes, symRes, hardRes]) {
        assert.equal(r.code, 1);
        assert.match(r.report.errors.join(" "), /aliases/);
      }
      assert.equal(manifestRes.code, 1);
      assert.deepEqual(fs.readFileSync(manifest), original);
      assert.equal(okRes.code, 0);
      assert.equal(JSON.parse(fs.readFileSync(output)).status, "inventory");
      assert.deepEqual(fs.readFileSync(file), bytes);
    });
  });
  test("failed inspection writes explicitly invalid receipt safely", async () => {
    await withWorkspace(async (dir) => {
      const file = save(
          dir,
          "bad.glb",
          fixture({
            edit: (d) => {
              d.meshes[0].primitives[0].mode = 1;
            },
          }),
        ),
        output = path.join(dir, "failed.json");
      assert.equal((await execute([file, "--output", output, "--profile", "generic-30k"])).code, 1);
      assert.equal(JSON.parse(fs.readFileSync(output)).status, "invalid");
    });
  });
  test("batch totals selected instances and does not claim shared bounds", async () => {
    await withWorkspace(async (dir) => {
      const a = save(dir, "a.glb", fixture()),
        b = save(dir, "b.glb", fixture({ triangles: 2 }));
      const r = await execute([a, b, "--max-tris", "2"]);
      assert.equal(r.code, 2);
      assert.equal(r.report.assembly.triangles, 3);
      assert.equal(r.report.assembly.static_world_bounds, null);
    });
  });
  test("CLI usage rejects conflicting or malformed options with bounded diagnostics", async () => {
    const results = await Promise.all(
      [
        [],
        ["--max-tris", "-1"],
        ["--profile", "missing"],
        ["--nodes", "a"],
        ["--nodes", "0", "--scene", "0"],
        ["--wat"],
      ].map((args) => execute(args)),
    );
    for (const r of results) {
      assert.equal(r.code, 1);
      assert.ok(r.report.errors.length);
      assert.doesNotMatch(r.stderr, /at file:/);
    }
  });

  test("an option cannot consume the next option as its missing value", async () => {
    await withWorkspace(async (dir) => {
      const file = save(dir, "valid.glb", fixture());
      const results = await Promise.all(
        ["--output", "--manifest", "--nodes", "--scene", "--profile", "--max-tris"].map((option) =>
          execFileAsync(process.execPath, [cli, file, option, "--json"], {
            cwd: dir,
            encoding: "utf8",
          }).then(
            (res) => ({ status: 0, stdout: res.stdout }),
            (err) => ({ status: err.code, stdout: err.stdout }),
          ),
        ),
      );
      for (const result of results) {
        assert.equal(result.status, 1);
        const report = JSON.parse(result.stdout);
        assert.equal(report.status, "invalid");
        assert.match(report.errors.join(" "), /Missing value/);
        assert.equal(fs.existsSync(path.join(dir, "--json")), false);
      }
    });
  });
});

for (const [indexComponent, sentinel] of [
  [5121, 255],
  [5123, 65535],
]) {
  test(`rejects reserved ${indexComponent} index despite sufficient POSITION storage`, () => {
    const options = { indexComponent, vertexCount: sentinel + 1 };
    assert.throws(
      () => inspectGlb(fixture({ ...options, indexValues: [0, 1, sentinel] })),
      /Reserved primitive-restart index value/,
    );
    const valid = inspectGlb(fixture({ ...options, indexValues: [0, 1, sentinel - 1] }));
    assert.equal(valid.selection.triangles, 1);
    assert.equal(valid.inventory.vertices, sentinel + 1);
  });
}
test("rejects reserved U32 index explicitly before POSITION range validation", () => {
  assert.throws(
    () => inspectGlb(fixture({ indexValues: [0, 1, 4294967295] })),
    /Reserved primitive-restart index value/,
  );
  assert.equal(inspectGlb(fixture({ indexValues: [0, 1, 2] })).selection.triangles, 1);
});
test("a -col node counts under collision_nodes, not draws", () => {
  const r = inspectGlb(
    fixture({
      edit: (d) => {
        d.nodes = [
          { children: [1, 2] },
          { name: "piece", mesh: 0 },
          { name: "piece-col", mesh: 0 },
        ];
      },
    }),
  );
  assert.equal(r.selection.primitives, 2);
  assert.equal(r.selection.draws, 1);
  assert.equal(r.selection.collision_nodes, 1);
  assert.equal(r.selection.triangles, 2);
  const plain = inspectGlb(fixture());
  assert.equal(plain.selection.draws, 1);
  assert.equal(plain.selection.collision_nodes, 0);
});
test("a park recipe base GLB draws once and carries one -col node", () => {
  const glb = fileURLToPath(
    new URL("../sketches/core-loop/assets/models/park/half_pipe_concrete.glb", import.meta.url),
  );
  const r = inspectGlb(fs.readFileSync(glb));
  assert.equal(r.selection.primitives, 2);
  assert.equal(r.selection.draws, 1);
  assert.equal(r.selection.collision_nodes, 1);
});

test("a motionless surface can share a morph with no stored deltas", () => {
  const still = (overrides = {}) =>
    fixture({
      edit(doc) {
        doc.meshes[0].primitives[0].targets = [{ POSITION: doc.accessors.length }];
        doc.accessors.push({
          type: "VEC3",
          count: 3,
          componentType: 5126,
          min: [0, 0, 0],
          max: [0, 0, 0],
          ...overrides,
        });
      },
    });
  const result = inspectGlb(still());
  assert.equal(result.inventory.triangles, 1);
  assert.equal(result.selection.bounds_status, "unknown_deformed_or_animated");
  assert.throws(() => inspectGlb(still({ byteOffset: 0 })), /byteOffset without bufferView/);
  assert.throws(() => inspectGlb(still({ bufferView: 123 })), /bufferView reference/);
  assert.throws(() => inspectGlb(still({ count: 4 })), /Morph counts must match/);
});

test("supports valid glTF 2.0 sparse morph and base-present accessors while enforcing bounds", () => {
  const spIdx = Buffer.from([1, 0, 2, 0]);
  const spVal = Buffer.alloc(24);
  spVal.writeFloatLE(0.5, 0);
  spVal.writeFloatLE(-0.25, 12);
  const positions = Buffer.alloc(36);
  positions.writeFloatLE(1, 12);
  positions.writeFloatLE(1, 28);
  const indices = Buffer.alloc(12);
  indices.writeUInt32LE(0, 0);
  indices.writeUInt32LE(1, 4);
  indices.writeUInt32LE(2, 8);
  const fullBin = Buffer.concat([positions, indices, spIdx, spVal]);
  const makeSparseDoc = (overrideSparse, overrideBin = fullBin) => ({
    bytes: pack(
      {
        asset: { version: "2.0" },
        buffers: [{ byteLength: overrideBin.length }],
        bufferViews: [
          { buffer: 0, byteLength: positions.length },
          { buffer: 0, byteOffset: positions.length, byteLength: indices.length },
          { buffer: 0, byteOffset: positions.length + indices.length, byteLength: spIdx.length },
          {
            buffer: 0,
            byteOffset: positions.length + indices.length + spIdx.length,
            byteLength: spVal.length,
          },
        ],
        accessors: [
          { bufferView: 0, componentType: 5126, count: 3, type: "VEC3" },
          { bufferView: 1, componentType: 5125, count: 3, type: "SCALAR" },
          {
            componentType: 5126,
            count: 3,
            type: "VEC3",
            sparse: overrideSparse ?? {
              count: 2,
              indices: { bufferView: 2, componentType: 5123 },
              values: { bufferView: 3 },
            },
          },
        ],
        meshes: [
          { primitives: [{ attributes: { POSITION: 0 }, indices: 1, targets: [{ POSITION: 2 }] }] },
        ],
        nodes: [{ mesh: 0 }],
        scenes: [{ nodes: [0] }],
        scene: 0,
      },
      overrideBin,
    ),
  });
  const rMorph = inspectGlb(makeSparseDoc().bytes);
  assert.equal(rMorph.inventory.triangles, 1);
  assert.equal(rMorph.selection.bounds_status, "unknown_deformed_or_animated");

  const posSparseDoc = {
    asset: { version: "2.0" },
    buffers: [{ byteLength: fullBin.length }],
    bufferViews: [
      { buffer: 0, byteLength: positions.length },
      { buffer: 0, byteOffset: positions.length, byteLength: indices.length },
      { buffer: 0, byteOffset: positions.length + indices.length, byteLength: spIdx.length },
      {
        buffer: 0,
        byteOffset: positions.length + indices.length + spIdx.length,
        byteLength: spVal.length,
      },
    ],
    accessors: [
      {
        bufferView: 0,
        componentType: 5126,
        count: 3,
        type: "VEC3",
        sparse: {
          count: 2,
          indices: { bufferView: 2, componentType: 5123 },
          values: { bufferView: 3 },
        },
      },
      { bufferView: 1, componentType: 5125, count: 3, type: "SCALAR" },
    ],
    meshes: [{ primitives: [{ attributes: { POSITION: 0 }, indices: 1 }] }],
    nodes: [{ mesh: 0 }],
    scenes: [{ nodes: [0] }],
    scene: 0,
  };
  const rPos = inspectGlb(pack(posSparseDoc, fullBin));
  assert.deepEqual(rPos.selection.static_world_bounds, { min: [-0.25, 0, 0], max: [0.5, 0, 0] });

  assert.throws(
    () =>
      inspectGlb(
        makeSparseDoc({
          count: 4,
          indices: { bufferView: 2, componentType: 5123 },
          values: { bufferView: 3 },
        }).bytes,
      ),
    /Invalid sparse accessor/,
  );
  assert.throws(
    () =>
      inspectGlb(
        makeSparseDoc({
          count: 2,
          indices: { bufferView: 2, componentType: 5126 },
          values: { bufferView: 3 },
        }).bytes,
      ),
    /componentType/,
  );
  const badIdxBin = Buffer.from(fullBin);
  badIdxBin.writeUInt16LE(99, positions.length + indices.length);
  assert.throws(
    () => inspectGlb(makeSparseDoc(undefined, badIdxBin).bytes),
    /index order or range/,
  );
});

test("vertex welding canonicalizes -0.0, +0.0, and NaN payloads on aligned and fallback paths", () => {
  const build = ({ extraByte = false, noBase = false } = {}) => {
    const pos = Buffer.alloc(6 * 12);
    const uv = Buffer.alloc(6 * 8);
    const writePos = (i, x, y, z) => {
      pos.writeUInt32LE(x, i * 12);
      pos.writeUInt32LE(y, i * 12 + 4);
      pos.writeUInt32LE(z, i * 12 + 8);
    };
    const writeUv = (i, u, v) => {
      uv.writeUInt32LE(u, i * 8);
      uv.writeUInt32LE(v, i * 8 + 4);
    };
    writePos(0, 0x00000000, 0x00000000, 0x00000000);
    writePos(1, 0x80000000, 0x80000000, 0x80000000);
    writePos(2, 0x00000000, 0x80000000, 0x00000000);
    writePos(3, 0x00000000, 0x00000000, 0x00000000);
    writePos(4, 0x00000000, 0x00000000, 0x00000000);
    writePos(5, 0x3f800000, 0x00000000, 0x00000000);
    writeUv(0, 0x7fc00000, 0x00000000);
    writeUv(1, 0x7f800001, 0x80000000);
    writeUv(2, 0xffc00123, 0x80000000);
    writeUv(3, 0x7f800000, 0x00000000);
    writeUv(4, 0xff800000, 0x00000000);
    writeUv(5, 0x00000000, 0x00000000);
    const parts = [pos, uv];
    const bufferViews = [
      { buffer: 0, byteOffset: 0, byteLength: pos.length },
      { buffer: 0, byteOffset: pos.length, byteLength: uv.length },
    ];
    const accessors = [
      { bufferView: 0, componentType: 5126, count: 6, type: "VEC3" },
      { bufferView: 1, componentType: 5126, count: 6, type: "VEC2" },
    ];
    const attributes = { POSITION: 0, TEXCOORD_0: 1 };
    if (extraByte) {
      const tags = Buffer.alloc(6, 7);
      bufferViews.push({ buffer: 0, byteOffset: pos.length + uv.length, byteLength: tags.length });
      accessors.push({ bufferView: 2, componentType: 5121, count: 6, type: "SCALAR" });
      attributes.TAG = accessors.length - 1;
      parts.push(tags);
    }
    if (noBase) {
      accessors.push({ componentType: 5126, count: 6, type: "VEC2" });
      attributes.TEXCOORD_1 = accessors.length - 1;
    }
    const bin = Buffer.concat(parts);
    return pack(
      {
        asset: { version: "2.0" },
        buffers: [{ byteLength: bin.length }],
        bufferViews,
        accessors,
        meshes: [{ primitives: [{ attributes }] }],
        nodes: [{ mesh: 0 }],
        scenes: [{ nodes: [0] }],
        scene: 0,
      },
      bin,
    );
  };
  for (const opts of [
    {},
    { extraByte: true },
    { noBase: true },
    { extraByte: true, noBase: true },
  ]) {
    const glb = build(opts);
    const aligned = inspectGlb(glb);
    assert.equal(aligned.inventory.vertices, 6);
    assert.equal(aligned.inventory.welded_vertices, 4);
    const unaligned = inspectGlb(Buffer.concat([Buffer.from([0]), glb]).subarray(1));
    assert.equal(unaligned.inventory.welded_vertices, 4);
  }
});

test("vertex welding preserves distinct vertices under real 32-bit hash collisions", () => {
  const f32 = new Float32Array(1);
  const i32 = new Int32Array(f32.buffer);
  const f2i = (v) => {
    f32[0] = v;
    return i32[0];
  };
  const i2f = (bits) => {
    i32[0] = bits;
    return f32[0];
  };
  const fmix32 = (h) => {
    h ^= h >>> 16;
    h = Math.imul(h, 0x85ebca6b);
    h ^= h >>> 13;
    h = Math.imul(h, 0xc2b2ae35);
    h ^= h >>> 16;
    return h >>> 0;
  };
  const wordHash = (words) => {
    let h = 0x811c9dc5 | 0;
    for (const w of words) h = Math.imul(h ^ w, 0x01000193);
    return fmix32(h);
  };
  const byteHash = (buf) => {
    let h = 0x811c9dc5 | 0;
    for (const b of buf) h = Math.imul(h ^ b, 0x01000193);
    return fmix32(h);
  };

  const w0 = f2i(1.0);
  const w1 = f2i(2.0);
  const w2 = f2i(3.0);
  const w0b = f2i(4.0);
  const h0 = Math.imul((0x811c9dc5 | 0) ^ w0, 0x01000193);
  const h0b = Math.imul((0x811c9dc5 | 0) ^ w0b, 0x01000193);
  const w1b = h0 ^ w1 ^ h0b;
  assert.ok(Number.isFinite(i2f(w1b)));
  assert.notEqual(w0, w0b);
  assert.equal(wordHash([w0, w1, w2]), wordHash([w0b, w1b, w2]));

  const wordPos = Buffer.alloc(4 * 12);
  const wordVerts = [
    [i2f(w0), i2f(w1), i2f(w2)],
    [i2f(w0b), i2f(w1b), i2f(w2)],
    [0, 0, 0],
    [i2f(w0), i2f(w1), i2f(w2)],
  ];
  for (let i = 0; i < wordVerts.length; i++) {
    wordPos.writeFloatLE(wordVerts[i][0], i * 12);
    wordPos.writeFloatLE(wordVerts[i][1], i * 12 + 4);
    wordPos.writeFloatLE(wordVerts[i][2], i * 12 + 8);
  }
  const wordIdx = Buffer.alloc(6 * 4);
  for (const [i, v] of [0, 1, 2, 3, 1, 2].entries()) wordIdx.writeUInt32LE(v, i * 4);
  const wordBin = Buffer.concat([wordPos, wordIdx]);
  const wordGlb = pack(
    {
      asset: { version: "2.0" },
      buffers: [{ byteLength: wordBin.length }],
      bufferViews: [
        { buffer: 0, byteOffset: 0, byteLength: wordPos.length },
        { buffer: 0, byteOffset: wordPos.length, byteLength: wordIdx.length },
      ],
      accessors: [
        { bufferView: 0, componentType: 5126, count: 4, type: "VEC3" },
        { bufferView: 1, componentType: 5125, count: 6, type: "SCALAR" },
      ],
      meshes: [{ primitives: [{ attributes: { POSITION: 0 }, indices: 1 }] }],
      nodes: [{ mesh: 0 }],
      scenes: [{ nodes: [0] }],
      scene: 0,
    },
    wordBin,
  );
  const wordRes = inspectGlb(wordGlb);
  assert.equal(wordRes.inventory.vertices, 4);
  assert.equal(wordRes.inventory.welded_vertices, 3);

  const byteV0 = [121.46, 512.41, 295.56];
  const byteV1 = [502.45, 268.48, 344.95];
  const key0 = Buffer.alloc(13);
  const key1 = Buffer.alloc(13);
  for (let j = 0; j < 3; j++) {
    key0.writeFloatLE(byteV0[j], j * 4);
    key1.writeFloatLE(byteV1[j], j * 4);
  }
  assert.equal(key0.equals(key1), false);
  assert.equal(byteHash(key0), byteHash(key1));

  const bytePos = Buffer.alloc(4 * 12);
  const byteVerts = [byteV0, byteV1, [0, 0, 0], byteV0];
  for (let i = 0; i < byteVerts.length; i++) {
    bytePos.writeFloatLE(byteVerts[i][0], i * 12);
    bytePos.writeFloatLE(byteVerts[i][1], i * 12 + 4);
    bytePos.writeFloatLE(byteVerts[i][2], i * 12 + 8);
  }
  const byteTags = Buffer.alloc(4, 0);
  const byteBin = Buffer.concat([bytePos, wordIdx, byteTags]);
  const byteGlb = pack(
    {
      asset: { version: "2.0" },
      buffers: [{ byteLength: byteBin.length }],
      bufferViews: [
        { buffer: 0, byteOffset: 0, byteLength: bytePos.length },
        { buffer: 0, byteOffset: bytePos.length, byteLength: wordIdx.length },
        { buffer: 0, byteOffset: bytePos.length + wordIdx.length, byteLength: byteTags.length },
      ],
      accessors: [
        { bufferView: 0, componentType: 5126, count: 4, type: "VEC3" },
        { bufferView: 1, componentType: 5125, count: 6, type: "SCALAR" },
        { bufferView: 2, componentType: 5121, count: 4, type: "SCALAR" },
      ],
      meshes: [{ primitives: [{ attributes: { POSITION: 0, TAG: 2 }, indices: 1 }] }],
      nodes: [{ mesh: 0 }],
      scenes: [{ nodes: [0] }],
      scene: 0,
    },
    byteBin,
  );
  const byteRes = inspectGlb(byteGlb);
  assert.equal(byteRes.inventory.vertices, 4);
  assert.equal(byteRes.inventory.welded_vertices, 3);
});

test("interleaved stride welding and tight bufferView bounds work on aligned and unaligned buffers", () => {
  const interleaved = Buffer.alloc(4 * 24);
  const rows = [
    [0, 0, 0, 0, 0, 1],
    [1, 0, 0, 0, 0, 1],
    [0, 0, 0, 0, 1, 0],
    [0, 0, 0, 0, 0, 1],
  ];
  for (let i = 0; i < rows.length; i++)
    for (let j = 0; j < 6; j++) interleaved.writeFloatLE(rows[i][j], i * 24 + j * 4);
  const idx = Buffer.alloc(6 * 2);
  for (const [i, v] of [0, 1, 2, 3, 1, 2].entries()) idx.writeUInt16LE(v, i * 2);
  const bin = Buffer.concat([interleaved, idx]);
  const glb = pack(
    {
      asset: { version: "2.0" },
      buffers: [{ byteLength: bin.length }],
      bufferViews: [
        { buffer: 0, byteOffset: 0, byteLength: interleaved.length, byteStride: 24 },
        { buffer: 0, byteOffset: interleaved.length, byteLength: idx.length },
      ],
      accessors: [
        { bufferView: 0, byteOffset: 0, componentType: 5126, count: 4, type: "VEC3" },
        { bufferView: 0, byteOffset: 12, componentType: 5126, count: 4, type: "VEC3" },
        { bufferView: 1, componentType: 5123, count: 6, type: "SCALAR" },
      ],
      meshes: [{ primitives: [{ attributes: { POSITION: 0, NORMAL: 1 }, indices: 2 }] }],
      nodes: [{ mesh: 0 }],
      scenes: [{ nodes: [0] }],
      scene: 0,
    },
    bin,
  );
  const aligned = inspectGlb(glb);
  assert.equal(aligned.inventory.vertices, 4);
  assert.equal(aligned.inventory.welded_vertices, 3);
  assert.deepEqual(aligned.selection.static_world_bounds, { min: [0, 0, 0], max: [1, 0, 0] });
  const unaligned = inspectGlb(Buffer.concat([Buffer.from([0]), glb]).subarray(1));
  assert.deepEqual(unaligned, aligned);

  const tight = interleaved.subarray(0, 3 * 24 + 12);
  const tightBin = Buffer.concat([tight, idx]);
  const tightGlb = pack(
    {
      asset: { version: "2.0" },
      buffers: [{ byteLength: tightBin.length }],
      bufferViews: [
        { buffer: 0, byteOffset: 0, byteLength: tight.length, byteStride: 24 },
        { buffer: 0, byteOffset: tight.length, byteLength: idx.length },
      ],
      accessors: [
        { bufferView: 0, byteOffset: 0, componentType: 5126, count: 4, type: "VEC3" },
        { bufferView: 1, componentType: 5123, count: 6, type: "SCALAR" },
      ],
      meshes: [{ primitives: [{ attributes: { POSITION: 0 }, indices: 1 }] }],
      nodes: [{ mesh: 0 }],
      scenes: [{ nodes: [0] }],
      scene: 0,
    },
    tightBin,
  );
  const tightRes = inspectGlb(tightGlb);
  assert.equal(tightRes.inventory.welded_vertices, 2);
  assert.deepEqual(tightRes.selection.static_world_bounds, { min: [0, 0, 0], max: [1, 0, 0] });
});

test("skipWorldBounds preserves inventory, parts, and validation including transformed finiteness", () => {
  const bytes = fixture({
    triangles: 2,
    vertexCount: 4,
    indexValues: [0, 1, 2, 3, 1, 2],
    edit: (d) => {
      d.nodes = [
        { translation: [5, 0, 0], children: [1, 2, 3] },
        { name: "lod0", mesh: 0, scale: [2, 3, 4] },
        { name: "lod1", mesh: 0 },
        { name: "rail-col", mesh: 0 },
      ];
    },
  });
  const full = inspectGlb(bytes);
  const skipped = inspectGlb(bytes, { skipWorldBounds: true });
  assert.deepEqual(skipped.inventory, full.inventory);
  assert.deepEqual(skipped.meshes, full.meshes);
  assert.deepEqual(skipped.parts, full.parts);
  assert.equal(skipped.parts.length, 3);
  assert.equal(skipped.parts[0].verts, full.meshes[0].welded_vertices);
  assert.equal(skipped.selection.static_world_bounds, null);
  assert.equal(skipped.selection.bounds_status, "skipped_world_bounds");
  const { static_world_bounds: _fa, bounds_status: _fb, ...fullSel } = full.selection;
  const { static_world_bounds: _sa, bounds_status: _sb, ...skipSel } = skipped.selection;
  assert.deepEqual(skipSel, fullSel);

  assert.throws(
    () => inspectGlb(bytes, { nodes: [0, 1], skipWorldBounds: true }),
    /Overlapping selected subtrees/,
  );
  const empty = fixture({
    edit: (d) => {
      d.nodes[0] = {};
    },
  });
  assert.throws(() => inspectGlb(empty, { skipWorldBounds: true }), /no mesh/);
  const cyclic = fixture({
    edit: (d) => {
      d.nodes[0].children = [0];
    },
  });
  assert.throws(() => inspectGlb(cyclic, { skipWorldBounds: true }), /Cycle/);
  const overflow = fixture({
    edit: (d, b) => {
      b.writeFloatLE(1e38, 0);
      d.nodes[0].scale = [1e300, 1, 1];
    },
  });
  assert.throws(() => inspectGlb(overflow, { skipWorldBounds: true }), /Non-finite/);
});
