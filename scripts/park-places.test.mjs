import assert from "node:assert/strict";
import { test } from "node:test";
import { zstdCompressSync } from "node:zlib";
import { movedPlaces, readGround } from "./park-places.mjs";

const PARK = "park_test";
const SIDE = 101;
const BLOCK = 4096;

// A baked ground 200 m wide, flat but for one square hill, packed the way the game packs it.
function ground({ hillAt, hillM = 0 } = {}) {
  const raw = Buffer.alloc(SIDE * SIDE * 4);
  if (hillAt) {
    for (let row = 0; row < SIDE; row++) {
      for (let column = 0; column < SIDE; column++) {
        const [x, z] = [column * 2 - 100, row * 2 - 100];
        if (Math.max(Math.abs(x - hillAt[0]), Math.abs(z - hillAt[1])) > 10) continue;
        raw.writeFloatLE(hillM, (row * SIDE + column) * 4);
      }
    }
  }
  const blocks = [];
  for (let at = 0; at <= raw.length; at += BLOCK) {
    blocks.push(zstdCompressSync(raw.subarray(at, at + BLOCK)));
  }
  const head = Buffer.alloc(16 + 4 * blocks.length);
  head.write("GCPF", 0, "latin1");
  head.writeUInt32LE(2, 4);
  head.writeUInt32LE(BLOCK, 8);
  head.writeUInt32LE(raw.length, 12);
  blocks.forEach((block, i) => head.writeUInt32LE(block.length, 16 + 4 * i));
  return readGround(Buffer.concat([head, ...blocks]));
}

const SITES = `{
  "park_other": {"camps": [{"at": [40, -30]}]},
  "park_test": {
    "camps": [
      {"at": [40, -30]},
      {"at": [-60, 70]}
    ]
  }
}`;

function moved(after, name = "data/sites.json", text = SITES) {
  return movedPlaces({ name, text, park: PARK, before: ground(), after });
}

test("reads heights at the right place", () => {
  const hill = ground({ hillAt: [40, -30], hillM: 12 });
  assert.equal(hill.half, 100);
  assert.equal(hill.height(40, -30), 12);
  assert.equal(hill.height(-30, 40), 0);
  assert.equal(hill.height(-100, -100), 0);
});

test("a place the new ground buries is listed with its file and line", () => {
  const places = moved(ground({ hillAt: [40, -30], hillM: 12 }));
  assert.deepEqual(
    places.map(({ line, x, z, was, is }) => ({ line, x, z, was, is })),
    [{ line: 5, x: 40, z: -30, was: 0, is: 12 }],
  );
});

test("a place left in the air is listed too", () => {
  assert.equal(moved(ground({ hillAt: [-60, 70], hillM: -9 })).length, 1);
});

test("ground that stays, or moves away from every place, lists nothing", () => {
  assert.deepEqual(moved(ground()), []);
  assert.deepEqual(moved(ground({ hillAt: [0, 0], hillM: 40 })), []);
  assert.deepEqual(moved(ground({ hillAt: [40, -30], hillM: 2.5 })), []);
});

test("code names its park on the line, points with a height count by x and z", () => {
  const code = [
    'const HOME := {"park_test": Vector3(40, 3.5, -30)}',
    "const ELSEWHERE := Vector3(40, 3.5, -30)",
  ].join("\n");
  const places = moved(ground({ hillAt: [40, -30], hillM: 12 }), "src/home.gd", code);
  assert.deepEqual(places.map(({ line, x, z }) => [line, x, z]), [[1, 40, -30]]);
});

test("a size is not a place", () => {
  const rows = '{"rows": [{"size": [40, -30], "at": [0, 0]}]}';
  const file = `assets/park/${PARK}/lines.json`;
  assert.deepEqual(moved(ground({ hillAt: [40, -30], hillM: 12 }), file, rows), []);
});
