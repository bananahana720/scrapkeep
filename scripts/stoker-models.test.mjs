// quirk: What stoker_view.gd and crew_defs.gd take for granted about the four stoker models, for the next rebuild of them
// quirk: (tools/blender/world_four/build_stokers.py). Class limits are budget-audit's.
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { inflateSync } from "node:zlib";
import { REPO_ROOT } from "./lib/cli.mjs";
import { placed, readGlb } from "./lib/glb-motion.mjs";

const SKETCH = path.join(REPO_ROOT, "sketches/core-loop");
const source = (file) => readFileSync(path.join(SKETCH, file), "utf8");
const found = (text, pattern) => {
  const hit = text.match(pattern);
  assert.ok(hit, `not found any more, so mend this test: ${pattern}`);
  return hit;
};

const elsewhere = process.env.MODELS_IN_OTHER_JOB;
const skip = elsewhere ? `no models in this checkout (MODELS_IN_OTHER_JOB=${elsewhere})` : false;

// quirk: Every corner of the mesh nodes at or under `top`, in the model's own metres (y up, as the view has it).
function corners(rig, top) {
  const world = rig.world(rig.local(undefined, 0));
  const out = [];
  rig.nodes.forEach((node, i) => {
    if (node.mesh === undefined || (top !== undefined && !rig.under(i, top))) return;
    for (const { attributes } of rig.gltf.meshes[node.mesh].primitives) {
      const at = rig.numbers(attributes.POSITION);
      const uv = rig.numbers(attributes.TEXCOORD_0);
      for (let v = 0; v < at.length / 3; v++)
        out.push({
          at: placed(world[i], [at[v * 3], at[v * 3 + 1], at[v * 3 + 2]]),
          u: uv[v * 2],
        });
    }
  });
  return out;
}

// quirk: Triangle sides at the ground with no neighbour. The engine draws no back faces, so a figure open there is hollow
// quirk: when it is knocked over.
function openAtGround(rig, primitive) {
  const at = rig.numbers(primitive.attributes.POSITION);
  const index = rig.numbers(primitive.indices);
  const spot = (v) => [0, 1, 2].map((k) => at[v * 3 + k].toFixed(4)).join();
  const sides = new Map();
  for (let i = 0; i < index.length; i++) {
    const [a, b] = [index[i], index[i % 3 === 2 ? i - 2 : i + 1]];
    if (at[a * 3 + 1] > 0.05 || at[b * 3 + 1] > 0.05) continue;
    const side = [spot(a), spot(b)].sort().join(" ");
    sides.set(side, (sides.get(side) ?? 0) + 1);
  }
  return [...sides.values()].filter((n) => n === 1).length;
}
const lowest = (points) => Math.min(...points.map((p) => p.at[1]));

function picture(rig, texture) {
  const image = rig.gltf.images[rig.gltf.textures[texture.index].source];
  const view = rig.gltf.bufferViews[image.bufferView];
  return Buffer.from(rig.bin.buffer, rig.bin.byteOffset + (view.byteOffset ?? 0), view.byteLength);
}

// quirk: The corners painted with a colour that glows. one_draw.py's picture: one column a colour, rows all alike.
function lit(rig) {
  const png = picture(rig, rig.gltf.materials[0].emissiveTexture);
  const data = [];
  for (let at = 8; at < png.length; at += 12 + png.readUInt32BE(at))
    if (png.toString("latin1", at + 4, at + 8) === "IDAT")
      data.push(png.subarray(at + 8, at + 8 + png.readUInt32BE(at)));
  const row = inflateSync(Buffer.concat(data));
  assert.equal(row[0], 0, "the glow picture is not written as one_draw.py writes it");
  const width = png.readUInt32BE(16);
  return corners(rig).filter(({ u }) => {
    const x = Math.floor(u * width);
    return row[1 + x * 3] + row[2 + x * 3] + row[3 + x * 3] > 0;
  });
}

test("the four stoker models are what the view and the crew row take them for", { skip }, () => {
  const view = source("src/presentation/stoker_view.gd");
  const defs = source("src/world/crew_defs.gd");
  const stokers = found(defs, /const STOKERS := \{[\s\S]*?\n\}/)[0];
  const count = Number(found(stokers, /"count": (\d+)/)[1]);
  const who = Number(found(stokers, /"shovel": \{"who": (\d+)\}/)[1]);
  const paths = [
    ...found(view, /const STOKER_SCENES[^=]*= \[([\s\S]*?)\]\n/)[1].matchAll(/res:\/\/([^"]+)/g),
  ].map((m) => m[1]);
  const pivots = [...view.matchAll(/find_child\("([^"]+)"/g)].map((m) => m[1]);
  const halo = found(view, /body\.add_child\(lamp_halo\(Vector3\(([^)]+)\)/)[1]
    .split(",")
    .map(Number);
  assert.equal(paths.length, count, "one model for each of the crew");
  assert.equal(pivots.length, 2, "the view looks up the two arm pivots");

  const shapes = new Set();
  const colours = new Set();
  paths.forEach((file, i) => {
    const name = path.basename(file);
    assert.ok(existsSync(path.join(SKETCH, file)), `${name} is missing`);
    const rig = readGlb(path.join(SKETCH, file));

    for (const pivot of pivots) {
      const at = rig.node(pivot);
      assert.ok(at >= 0, `${name}: no node ${pivot}, which stoker_view.gd looks up`);
      assert.ok(
        corners(rig, at).length > 0,
        `${name}: nothing hangs under ${pivot}, so no arm moves`,
      );
    }

    const ground = lowest(corners(rig));
    assert.ok(ground > -0.02, `${name}: ${(-ground).toFixed(2)} m below the ground`);
    assert.ok(ground < 0.05, `${name}: floats ${ground.toFixed(2)} m over the ground`);

    // quirk: The shovel reaches from the left shoulder down to the ground, a bare hand nowhere near.
    const left = rig.node("Stoker_LeftPivot");
    const shoulder = rig.world(rig.local(undefined, 0))[left][13];
    const reach = lowest(corners(rig, left));
    if (i === who)
      assert.ok(
        reach < shoulder / 4,
        `${name}: number ${i} (0-based) carries the shovel in crew_defs.gd, but its left arm ends ${reach.toFixed(2)} m up`,
      );
    else
      assert.ok(
        reach > shoulder / 2,
        `${name}: number ${i} (0-based) has no shovel in crew_defs.gd, but its left arm reaches down to ${reach.toFixed(2)} m`,
      );

    const glow = lit(rig);
    assert.ok(glow.length > 0, `${name}: nothing glows, the lantern is dark`);
    const middle = [0, 1, 2].map((k) => {
      const all = glow.map((p) => p.at[k]);
      return (Math.min(...all) + Math.max(...all)) / 2;
    });
    const off = Math.hypot(...middle.map((n, k) => n - halo[k]));
    assert.ok(
      off < 0.1,
      `${name}: what glows is at ${middle.map((n) => n.toFixed(2))}, stoker_view.gd hangs the halo at ${halo}`,
    );

    const body = rig.nodes[rig.node("Stoker_Body")];
    assert.ok(body?.mesh !== undefined, `${name}: no Stoker_Body mesh`);
    assert.equal(
      openAtGround(rig, rig.gltf.meshes[body.mesh].primitives[0]),
      0,
      `${name}: open underneath, so it is hollow when it is knocked over`,
    );
    const { POSITION } = rig.gltf.meshes[body.mesh].primitives[0].attributes;
    shapes.add(rig.numbers(POSITION).join());
    colours.add(
      picture(rig, rig.gltf.materials[0].pbrMetallicRoughness.baseColorTexture).toString("base64"),
    );
  });
  assert.equal(shapes.size, count, "two of the crew have the same body");
  assert.equal(
    colours.size,
    count,
    "two of the crew wear the same colours (each has a blanket of their own)",
  );
});
