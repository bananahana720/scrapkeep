import assert from "node:assert/strict";
import { test } from "node:test";
import { Rig, turned } from "./lib/glb-motion.mjs";
import { against } from "./lib/motion-against.mjs";
import { check, keyOf, TABLE, withoutKnown } from "./motion-check.mjs";

const FPS = 24;
const JOINTS = [
  ["pelvis", -1, [0, 0.9, 0], [0, 0.1, 0], [0.3, 0.3, 0.2]],
  ["spine", 0, [0, 0.25, 0], [0, 0.15, 0], [0.34, 0.4, 0.22]],
  ["head", 1, [0, 0.45, 0], [0, 0.12, 0], [0.2, 0.24, 0.2]],
  ["upper_arm.L", 1, [-0.24, 0.3, 0], [0, -0.13, 0], [0.08, 0.26, 0.08]],
  ["lower_arm.L", 3, [0, -0.28, 0.02], [0, -0.1, 0.08], [0.07, 0.2, 0.07]],
  ["hand.L", 4, [0, -0.2, 0.16], [0, -0.03, 0.04], [0.06, 0.08, 0.06]],
  ["curl.L", 5, [0, -0.05, 0.04], [0, 0, 0], [0.03, 0.03, 0.03]],
  ["foot.L", 0, [-0.1, -0.86, 0], [0, 0, 0.04], [0.09, 0.08, 0.24]],
  ["foot.R", 0, [0.1, -0.86, 0], [0, 0, 0.04], [0.09, 0.08, 0.24]],
];
const SPEED = 0.8;

const turn = (axis, degrees) => {
  const half = (degrees * Math.PI) / 360;
  return [...[0, 1, 2].map((i) => (i === axis ? Math.sin(half) : 0)), Math.cos(half)];
};

function glb(clips) {
  const parts = [];
  const accessors = [];
  const bufferViews = [];
  let offset = 0;
  const put = (data, type, componentType) => {
    const bytes = Buffer.from(data.buffer);
    const pad = (4 - (bytes.length % 4)) % 4;
    bufferViews.push({ buffer: 0, byteOffset: offset, byteLength: bytes.length });
    const width = { SCALAR: 1, VEC3: 3, VEC4: 4, MAT4: 16 }[type];
    accessors.push({
      bufferView: bufferViews.length - 1,
      componentType,
      type,
      count: data.length / width,
    });
    parts.push(bytes, Buffer.alloc(pad));
    offset += bytes.length + pad;
    return accessors.length - 1;
  };
  const world = [];
  JOINTS.forEach(([, parent, at], i) => {
    world[i] = parent < 0 ? at : at.map((n, k) => n + world[parent][k]);
  });
  const [place, joints, weights, faces] = [[], [], [], []];
  JOINTS.forEach(([, , , middle, wide], j) => {
    const first = place.length / 3;
    for (let c = 0; c < 8; c++) {
      place.push(
        ...[0, 1, 2].map((k) => world[j][k] + middle[k] + (c & (1 << k) ? 0.5 : -0.5) * wide[k]),
      );
      joints.push(j, 0, 0, 0);
      weights.push(1, 0, 0, 0);
    }
    for (const [a, b, c, d] of [
      [0, 2, 3, 1],
      [4, 5, 7, 6],
      [0, 1, 5, 4],
      [2, 6, 7, 3],
      [0, 4, 6, 2],
      [1, 3, 7, 5],
    ])
      faces.push(...[a, b, c, a, c, d].map((v) => first + v));
  });
  const primitive = {
    attributes: {
      POSITION: put(new Float32Array(place), "VEC3", 5126),
      JOINTS_0: put(new Uint8Array(joints), "VEC4", 5121),
      WEIGHTS_0: put(new Float32Array(weights), "VEC4", 5126),
    },
    indices: put(new Uint16Array(faces), "SCALAR", 5123),
  };
  const binds = world.flatMap(([x, y, z]) => [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -x, -y, -z, 1]);
  const skin = put(new Float32Array(binds), "MAT4", 5126);
  const animations = Object.entries(clips).map(([name, { seconds, keys, moves }]) => {
    const count = keys ?? Math.round(seconds * FPS) + 1;
    const input = put(
      new Float32Array(Array.from({ length: count }, (_, i) => i / FPS)),
      "SCALAR",
      5126,
    );
    const samplers = [];
    const channels = Object.entries(moves).map(([joint, at]) => {
      const node = JOINTS.findIndex(([n]) => n === joint);
      const values = Array.from({ length: count }, (_, i) => at(i / (seconds * FPS), i));
      const places = Array.isArray(values[0]);
      const output = put(
        new Float32Array(values.flatMap((v) => (places ? v : turn(0, v)))),
        places ? "VEC3" : "VEC4",
        5126,
      );
      samplers.push({ input, output });
      return {
        sampler: samplers.length - 1,
        target: { node, path: places ? "translation" : "rotation" },
      };
    });
    return { name, samplers, channels };
  });
  const gltf = {
    asset: { version: "2.0" },
    scenes: [{ nodes: [0, JOINTS.length] }],
    nodes: [
      ...JOINTS.map(([name, , translation], i) => ({
        name,
        translation,
        children: JOINTS.flatMap(([, parent], c) => (parent === i ? [c] : [])),
      })),
      { name: "Body", mesh: 0, skin: 0 },
    ],
    meshes: [{ primitives: [primitive] }],
    skins: [{ joints: JOINTS.map((_, i) => i), inverseBindMatrices: skin }],
    animations,
    accessors,
    bufferViews,
    buffers: [{ byteLength: offset }],
  };
  const head = Buffer.from(JSON.stringify(gltf));
  const text = Buffer.concat([head, Buffer.alloc((4 - (head.length % 4)) % 4, " ")]);
  const bin = Buffer.concat(parts);
  const front = Buffer.alloc(20);
  front.write("glTF");
  [2, 28 + text.length + bin.length, text.length, 0x4e4f534a].forEach((n, i) =>
    front.writeUInt32LE(n, 4 + 4 * i),
  );
  const next = Buffer.alloc(8);
  next.writeUInt32LE(bin.length, 0);
  next.writeUInt32LE(0x004e4942, 4);
  return new Rig(Buffer.concat([front, text, next, bin]));
}

const wave = (share) => Math.sin(2 * Math.PI * share);
const smooth = (x) => x * x * (3 - 2 * x);
const step =
  (x, late, slip = () => 0) =>
  (share) => {
    const t = (share + late) % 1;
    const reach = 0.6 * SPEED;
    if (t <= 0.6 + 1e-9) return [x, -0.86, reach / 2 - t * SPEED + slip(t)];
    const swing = (t - 0.6) / 0.4;
    return [x, -0.86 + 0.12 * Math.sin(Math.PI * swing), -reach / 2 + reach * smooth(swing)];
  };
const breathe = {
  seconds: 2,
  moves: { spine: (s) => 2 * wave(s), "lower_arm.L": (s) => 6 * wave(s) },
};
const good = {
  idle_loop: breathe,
  wave: {
    seconds: 1,
    moves: {
      "upper_arm.L": (s) => -60 * smooth(Math.min(1, s * 2)),
      "lower_arm.L": (s) => -50 * smooth(Math.min(1, Math.max(0, s * 2 - 0.2))),
      "hand.L": (s) => 40 * smooth(Math.min(1, Math.max(0, s * 2 - 0.4))),
    },
  },
  walk: { seconds: 1, moves: { "foot.L": step(-0.1, 0), "foot.R": step(0.1, 0.5) } },
};
const found = (clips, table = TABLE, options = {}) =>
  check(glb(clips), { table, ...options }).clips.flatMap((c) =>
    c.faults.map((f) => keyOf(c.name, f)),
  );

test("a body that moves as it should has no finding", () => {
  const report = check(glb(good));
  assert.equal(report.family, "person");
  assert.deepEqual(
    report.clips.flatMap((c) => c.faults),
    [],
  );
  const { walk } = report.clips.find((c) => c.name === "walk");
  assert.ok(Math.abs(walk.speed - SPEED) < 0.02, `feet go ${walk.speed} m/s`);
  assert.equal(walk.cadence, 2);
  assert.ok(Math.abs(walk.stride - SPEED) < 0.02, `stride ${walk.stride}`);
  assert.ok(report.clips.find((c) => c.name === "wave").arms[0].follows);
});

test("an elbow that bends backwards is named with clip, joint and moment", () => {
  const clips = {
    unlock: { seconds: 1, moves: { "lower_arm.L": (s) => 80 * smooth(1 - Math.abs(2 * s - 1)) } },
  };
  const [fault] = check(glb(clips)).clips[0].faults;
  assert.equal(fault.kind, "limit");
  assert.equal(fault.joint, "lower_arm.L");
  assert.ok(Math.abs(fault.at - 0.5) < 0.05);
  assert.match(fault.text, /^bend -\d/);
});

test("a hinge keeps to its own axis, its angles and its speed", () => {
  const swing = (most) => ({ nod: { seconds: 1, moves: { head: (s) => most * smooth(s) } } });
  const hinged = (hinges, most) =>
    check(glb(swing(most)), {
      model: "gate",
      table: { families: {}, models: { gate: { hinges } } },
    }).clips[0].faults.map((f) => `${f.kind} ${f.joint} ${f.how ?? ""}`.trim());
  assert.deepEqual(hinged({ "hea*": { x: [0, 90], speed: 200 } }, 60), []);
  assert.deepEqual(hinged({ head: { x: [0, 90] } }, 100), ["limit head x above"]);
  assert.deepEqual(hinged({ head: { x: [0, 90] } }, -20), ["limit head x below"]);
  assert.deepEqual(hinged({ head: { z: [0, 90] } }, 60), ["limit head x above"]);
  assert.deepEqual(hinged({ head: { x: [0, 90], speed: 50 } }, 60), ["speed head"]);
  assert.throws(() => hinged({ lid: { x: [0, 90] } }, 60), /no such part/);
  assert.throws(() => hinged({ head: { x: [0, 9], y: [0, 9] } }, 60), /give one of/);
});

test("a joint that jumps for one key snaps, a fast blow over several keys does not", () => {
  const jump = { hit: { seconds: 1, moves: { "hand.L": (s) => (s > 0.5 ? 40 : 0) } } };
  assert.deepEqual(found(jump), ["hit snap hand.L turn"]);
  for (const at of [0, 0.5, 1]) {
    const off = { "hand.L": (s) => (Math.abs(s - at) < 0.5 / FPS ? 40 : 0) };
    assert.deepEqual(
      found({ hit: { seconds: 1, moves: off } }),
      ["hit snap hand.L turn"],
      `${at} s`,
    );
  }
  const blow = { hit: { seconds: 1, moves: { "hand.L": (s) => 60 * smooth(Math.min(1, s * 6)) } } };
  assert.deepEqual(found(blow), []);
});

test("a joint that is too fast is found, and a clip may allow more", () => {
  const clips = { smash: { seconds: 1, moves: { head: (s) => 70 * smooth(Math.min(1, s * 8)) } } };
  assert.deepEqual(found(clips), ["smash speed head"]);
  const table = structuredClone(TABLE);
  table.models.boxes = { clips: { smash: { joints: { head: { speed: 2000 } } } } };
  assert.deepEqual(found(clips, table, { model: "boxes" }), []);
});

test("the new start of a loop: doubled pose, jump and broken speed", () => {
  const count = 2 * FPS;
  const doubled = { ...breathe, keys: count + 2 };
  const twice = (move) => (_, i) => move(Math.min(i, count) / count);
  doubled.moves = { spine: twice((s) => 12 * wave(s)) };
  assert.deepEqual(found({ idle_loop: doubled }), ["idle_loop loop holds"]);
  const open = { seconds: 2, moves: { spine: (s) => 20 * smooth(s) } };
  assert.deepEqual(found({ idle_loop: open }), ["idle_loop loop jumps"]);
  const broken = { seconds: 2, moves: { spine: (s) => 60 * s * (1 - s) } };
  assert.deepEqual(found({ idle_loop: broken }), ["idle_loop loop spine"]);
  assert.deepEqual(found({ bow: open }), []);
});

test("a foot that slips while it stands", () => {
  const slip = (t) => 0.1 * smooth(Math.min(1, t / 0.6));
  const clips = {
    walk: { seconds: 1, moves: { ...good.walk.moves, "foot.L": step(-0.1, 0, slip) } },
  };
  assert.ok(found(clips).includes("walk slip foot.L"), found(clips).join());
});

test("a hand that leaves its grip", () => {
  const table = structuredClone(TABLE);
  const clips = { ride: { seconds: 1, moves: { "lower_arm.L": (s) => -20 * smooth(s) } } };
  const grip = (from, to) => {
    table.models.boxes = { clips: { ride: { grips: [{ joint: "hand.L", from, to }] } } };
    return found(clips, table, { model: "boxes" });
  };
  assert.deepEqual(grip(0, 1), ["ride grip hand.L"]);
  assert.deepEqual(grip(0, 0.05), []);
});

test("a hand has to be at its lever at the times that are written down", () => {
  const table = structuredClone(TABLE);
  const clips = { ride: { seconds: 1, moves: { "lower_arm.L": (s) => -20 * smooth(s) } } };
  const rig = glb(clips);
  const m = rig.world(rig.local(rig.clips.get("ride"), 0))[rig.node("hand.L")];
  const hold = (times, off = 0) => {
    const at = [m[12] + off, m[13], m[14]];
    table.models.boxes = { holds: { "hand.L": { at, most_m: 0.012, clips: { ride: times } } } };
    return found(clips, table, { model: "boxes" });
  };
  assert.deepEqual(hold("all"), ["ride grip hand.L"]);
  assert.deepEqual(hold([[0, 0.05]]), []);
  assert.deepEqual(hold([[1, 1]]), ["ride grip hand.L"]);
  assert.deepEqual(hold([[0, 0.05]], 0.02), ["ride grip hand.L"]);
  assert.deepEqual(hold([], 0.02), []);
  assert.throws(() => hold([[9, 10]]), /no picture from 9 to 10/);
  assert.throws(() => hold([[0.5, 0]]), /no picture/);
  table.models.boxes.holds["hand.L"].clips = {};
  assert.throws(() => found(clips, table, { model: "boxes" }), /same clips: ride/);
  table.models.boxes.holds["hand.L"].clips = { ride: "all", rdie: "all" };
  assert.throws(() => found(clips, table, { model: "boxes" }), /same clips: rdie/);
});

test("an arm that goes through the chest, but not one that rests on it", () => {
  const at = (x, z) => ({
    hug: { seconds: 1, moves: { "hand.L": (s) => [x * smooth(s), -0.2, 0.16 + z * smooth(s)] } },
  });
  assert.deepEqual(found(at(0.24, -0.16)), ["hug through hand.L"]);
  assert.deepEqual(found(at(0.24, 0.04)), []);
});

test("a known finding is left out by clip, kind and joint, until it gets worse or is gone", () => {
  const hit = (degrees, known) => {
    const clips = { hit: { seconds: 1, moves: { "hand.L": (s) => (s > 0.5 ? degrees : 0) } } };
    const { clips: left, gone } = withoutKnown(check(glb(clips), { model: "boxes" }), {
      boxes: known,
    });
    return [left[0].faults.length, gone];
  };
  const listed = { "hit snap hand.L turn": 40 };
  assert.deepEqual(hit(40, listed), [0, []]);
  assert.deepEqual(hit(50, listed), [1, []]);
  assert.deepEqual(hit(5, listed), [0, Object.keys(listed)]);
  assert.deepEqual(hit(40, { "hit snap hand.R turn": 40 }), [1, ["hit snap hand.R turn"]]);
});

test("a reference set: a sourced number can fail, an estimate only tells", () => {
  const rig = glb(good);
  const rows = against(
    rig,
    check(rig),
    {
      joints: {
        elbow: { axis: "bend", min_deg: 0, max_deg: 60, source: 1 },
        lid: { axis: "pitch", min_deg: 0, max_deg: 9, source: 1 },
      },
      moves: {
        walk: { source: "estimate", numbers: { stride_m: [0.7, 0.9], cadence_hz: [3, 4] } },
      },
    },
    TABLE,
  );
  const row = (text) => rows.find((r) => r.text.includes(text));
  assert.deepEqual([row("elbow").ok, row("elbow").sourced], [false, true]);
  assert.equal(row("lid").ok, null);
  assert.equal(row("stride_m").ok, true);
  assert.deepEqual([row("cadence_hz").ok, row("cadence_hz").sourced], [false, false]);
});

test("the walk of a reference finds a clip that walks under another name", () => {
  const rig = glb({ coal_walk: good.walk });
  const walk = { source: 1, numbers: { speed_m_s: [5, 6] } };
  const [row] = against(rig, check(rig), { moves: { walk } }, TABLE);
  assert.deepEqual([row.ok, row.sourced], [false, true], row.text);
});

test("a turn is applied the right way round", () => {
  const [x, y, z] = turned(turn(0, 90), [0, 1, 0]);
  assert.ok(Math.hypot(x, y, z - 1) < 1e-9);
});

test("the size of a model and where its lowest point lies", () => {
  const { box } = check(glb(good));
  assert.ok(Math.abs(box.size[1] - 1.8) < 0.1, `${box.size}`);
  assert.ok(Math.abs(box.lowest) < 0.05, `${box.lowest}`);
});
