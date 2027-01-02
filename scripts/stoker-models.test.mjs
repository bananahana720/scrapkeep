// quirk: What stoker_view.gd and crew_defs.gd take for granted about the four stoker models, for the next rebuild of them
// quirk: (tools/blender/world_four/build_stokers.py). Class limits are budget-audit's.
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { inflateSync } from "node:zlib";
import { REPO_ROOT } from "./lib/cli.mjs";
import { readGlb } from "./lib/glb-motion.mjs";

const SKETCH = path.join(REPO_ROOT, "sketches/core-loop");
const source = (file) => readFileSync(path.join(SKETCH, file), "utf8");
const found = (text, pattern) => {
  const hit = text.match(pattern);
  assert.ok(hit, `not found any more, so mend this test: ${pattern}`);
  return hit;
};

const elsewhere = process.env.MODELS_IN_OTHER_JOB;
const skip = elsewhere ? `no models in this checkout (MODELS_IN_OTHER_JOB=${elsewhere})` : false;

const BODY = "Stoker_Body";
const LIMBS = ["Thigh", "Shin", "Foot", "Upper", "Fore", "Hand"];

// quirk: Every corner of the skin as built (y up, in metres): what share of it hangs on which bone, and its column in the pictures.
function corners(rig) {
  const node = rig.nodes[rig.node(BODY)];
  const { attributes } = rig.gltf.meshes[node.mesh].primitives[0];
  const [at, uv, joints, weights] = ["POSITION", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0"].map((a) =>
    rig.numbers(attributes[a]),
  );
  const bones = rig.gltf.skins[node.skin].joints.map((i) => rig.nodes[i].name);
  return Array.from({ length: at.length / 3 }, (_, v) => {
    const shares = [0, 1, 2, 3].map((k) => weights[v * 4 + k]);
    return {
      at: [at[v * 3], at[v * 3 + 1], at[v * 3 + 2]],
      u: uv[v * 2],
      bone: bones[joints[v * 4 + shares.indexOf(Math.max(...shares))]],
      whole: shares.reduce((a, b) => a + b),
    };
  });
}

// quirk: Triangle sides under the belly, on the legs and the boots with no neighbour. The engine draws no back faces, so a
// quirk: figure open there is hollow when it is knocked over.
function openUnderneath(rig, primitive, below) {
  const at = rig.numbers(primitive.attributes.POSITION);
  const index = rig.numbers(primitive.indices);
  const spot = (v) => [0, 1, 2].map((k) => at[v * 3 + k].toFixed(4)).join();
  const sides = new Map();
  for (let i = 0; i < index.length; i++) {
    const [a, b] = [index[i], index[i % 3 === 2 ? i - 2 : i + 1]];
    if (at[a * 3 + 1] > below || at[b * 3 + 1] > below) continue;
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
function lit(rig, all) {
  const png = picture(rig, rig.gltf.materials[0].emissiveTexture);
  const data = [];
  for (let at = 8; at < png.length; at += 12 + png.readUInt32BE(at))
    if (png.toString("latin1", at + 4, at + 8) === "IDAT")
      data.push(png.subarray(at + 8, at + 8 + png.readUInt32BE(at)));
  const row = inflateSync(Buffer.concat(data));
  assert.equal(row[0], 0, "the glow picture is not written as one_draw.py writes it");
  const width = png.readUInt32BE(16);
  return all.filter(({ u }) => {
    const x = Math.floor(u * width);
    return row[1 + x * 3] + row[2 + x * 3] + row[3 + x * 3] > 0;
  });
}

// quirk: BODY in stoker_view.gd, as the places of the joints that follow from it.
function jointsOf(view) {
  const body = found(view, /const BODY := \{[\s\S]*?\}\n/)[0];
  const row = (name) =>
    found(body, new RegExp(`"${name}": (?:Vector[23]\\()?([-\\d., ]+)`))[1]
      .split(",")
      .filter((n) => n.trim())
      .map(Number);
  const [[hip, hips], [chest], [head]] = ["hip", "chest", "head"].map(row);
  const [[wide, high], [thigh], [shin]] = ["shoulder", "thigh", "shin"].map(row);
  const [[upper], [fore], lamp] = ["upper", "fore", "lamp"].map(row);
  const foot = hips + chest;
  const out = {
    Hips: [0, hips, 0],
    Chest: [0, foot, 0],
    Head: [0, foot + head, 0],
    Lamp: [lamp[0], foot + lamp[1], lamp[2]],
  };
  for (const [side, l] of [
    [-1, "L"],
    [1, "R"],
  ]) {
    out[`Thigh${l}`] = [side * hip, hips, 0];
    out[`Shin${l}`] = [side * hip, hips - thigh, 0];
    out[`Upper${l}`] = [side * wide, foot + high, 0];
    out[`Fore${l}`] = [side * wide, foot + high - upper, 0];
  }
  return { at: out, ankle: hips - thigh - shin, wrist: foot + high - upper - fore };
}

test("the four stoker models are what the view and the crew row take them for", { skip }, () => {
  const view = source("src/presentation/stoker_view.gd");
  const crew = source("src/presentation/crew_body.gd");
  const defs = source("src/world/crew_defs.gd");
  const stokers = found(defs, /const STOKERS := \{[\s\S]*?\n\}/)[0];
  const count = Number(found(stokers, /"count": (\d+)/)[1]);
  const who = Number(found(stokers, /"shovel": \{"who": (\d+)\}/)[1]);
  const paths = [
    ...found(view, /const STOKER_SCENES[^=]*= \[([\s\S]*?)\]\n/)[1].matchAll(/res:\/\/([^"]+)/g),
  ].map((m) => m[1]);
  assert.equal(paths.length, count, "one model for each of the crew");

  const set = [...crew.matchAll(/\blay\("(\w+)"( \+ SIDES)?/g)].flatMap(([, name, sides]) =>
    sides ? [`${name}L`, `${name}R`] : [name],
  );
  // quirk: The brush crew alone has a skirt.
  const bones = [...new Set(set)].filter((name) => name !== "Skirt");
  assert.equal(bones.length, 4 + LIMBS.length * 2, `what crew_body.gd sets: ${bones}`);
  const joints = jointsOf(view);
  const hangs = found(view, /const LAMP_IN := Vector3\(([^)]+)\)/)[1]
    .split(",")
    .map(Number);
  const halo = joints.at.Lamp.map((n, k) => n + hangs[k]);
  const ankle = found(crew, /const ANKLE := Vector3\(([^)]+)\)/)[1]
    .split(",")
    .map(Number);
  const wristM = Number(found(crew, /const WRIST_M := ([\d.]+)/)[1]);
  for (const l of ["L", "R"]) {
    const [hip, arm] = [joints.at[`Thigh${l}`][0], joints.at[`Upper${l}`][0]];
    joints.at[`Foot${l}`] = [hip, 0, -ankle[2]];
    joints.at[`Hand${l}`] = [arm, joints.wrist - wristM, 0];
  }

  const shapes = new Set();
  const colours = new Set();
  paths.forEach((file, i) => {
    const name = path.basename(file);
    assert.ok(existsSync(path.join(SKETCH, file)), `${name} is missing`);
    const rig = readGlb(path.join(SKETCH, file));
    const body = rig.nodes[rig.node(BODY)];
    assert.ok(body?.mesh !== undefined, `${name}: no ${BODY} mesh`);
    assert.ok(body.skin !== undefined, `${name}: ${BODY} hangs on no bones`);
    const { primitives } = rig.gltf.meshes[body.mesh];
    assert.equal(primitives.length, 1, `${name}: the body takes more than one draw`);
    assert.deepEqual(
      rig.nodes.filter((n) => n.mesh !== undefined).map((n) => n.name),
      [BODY, "Stoker_Load"],
      `${name}: the body is one draw, and what they throw is the only other piece`,
    );

    const all = corners(rig);
    const world = rig.world(rig.local(undefined, 0));
    for (const bone of bones) {
      const at = rig.node(bone);
      assert.ok(at >= 0, `${name}: no bone ${bone}, which crew_body.gd sets`);
      assert.ok(
        all.some((p) => p.bone === bone),
        `${name}: nothing hangs on ${bone}`,
      );
      const off = Math.hypot(...joints.at[bone].map((n, k) => n - world[at][12 + k]));
      assert.ok(
        off < 0.005,
        `${name}: ${bone} is ${off.toFixed(3)} m from where BODY in stoker_view.gd has it`,
      );
    }
    const torn = all.filter((p) => Math.abs(p.whole - 1) > 0.001).length;
    assert.equal(torn, 0, `${name}: the weights of ${torn} corners do not add up to 1`);

    // quirk: The shovel lies at its own bone until the view puts it into the hands.
    const ground = lowest(all.filter((p) => p.bone !== "Shovel"));
    assert.ok(ground > -0.02, `${name}: ${(-ground).toFixed(2)} m below the ground`);
    assert.ok(ground < 0.05, `${name}: floats ${ground.toFixed(2)} m over the ground`);
    assert.equal(
      all.some((p) => p.bone === "Shovel"),
      i === who,
      `${name}: number ${who} (0-based) carries the shovel in crew_defs.gd, and nobody else`,
    );

    const glow = lit(rig, all);
    assert.ok(glow.length > 0, `${name}: nothing glows, the lantern is dark`);
    assert.ok(
      glow.every((p) => p.bone === "Lamp"),
      `${name}: something glows that does not swing with the lamp`,
    );
    const middle = [0, 1, 2].map((k) => {
      const one = glow.map((p) => p.at[k]);
      return (Math.min(...one) + Math.max(...one)) / 2;
    });
    const off = Math.hypot(...middle.map((n, k) => n - halo[k]));
    assert.ok(
      off < 0.1,
      `${name}: what glows is at ${middle.map((n) => n.toFixed(2))}, stoker_view.gd hangs the halo at ${halo}`,
    );

    assert.equal(
      openUnderneath(rig, primitives[0], joints.at.Chest[1]),
      0,
      `${name}: open underneath, so it is hollow when it is knocked over`,
    );
    shapes.add(rig.numbers(primitives[0].attributes.POSITION).join());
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
