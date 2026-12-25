import assert from "node:assert/strict";
import { test } from "node:test";
import {
  clippedRuns,
  FPS,
  readSound,
  silences,
  stops,
} from "./lib/world2-ride.mjs";

const rate = 1000;
const tone = (seconds, level) =>
  Array.from({ length: seconds * rate }, (_, i) => (i % 2 ? level : -level));
const sound = (...parts) => ({
  samples: Int16Array.from(parts.flat()),
  channels: 1,
  rate,
});

test("a gap in the sound is found with its place, a quiet tone is none", () => {
  const [gap, ...more] = silences(
    sound(tone(2, 8000), tone(4, 10), tone(1, 8000)),
  );
  assert.equal(more.length, 0);
  assert.ok(Math.abs(gap.from - 2) < 0.06 && Math.abs(gap.to - 6) < 0.06);
  assert.deepEqual(silences(sound(tone(3, 400))), []);
});

test("clipping needs three full samples in a row", () => {
  assert.deepEqual(clippedRuns(sound([0, 32767, 32767, 0, 0])), []);
  assert.equal(clippedRuns(sound([0, 32767, 32767, 32767, 0])).length, 1);
});

test("the sound data is found behind other chunks", () => {
  const wav = Buffer.alloc(12 + 8 + 16 + 8 + 2 + 8 + 4);
  wav.write("fmt ", 12, "latin1");
  wav.writeUInt32LE(16, 16);
  wav.writeUInt16LE(2, 22);
  wav.writeUInt32LE(48000, 24);
  wav.write("LIST", 36, "latin1");
  wav.writeUInt32LE(2, 40);
  wav.write("data", 46, "latin1");
  wav.writeUInt32LE(4, 50);
  wav.writeInt16LE(-7, 54);
  assert.deepEqual(readSound(wav), {
    samples: Int16Array.from([-7, 0]),
    channels: 2,
    rate: 48000,
  });
});

test("a ball that shakes on the spot stands, one that rolls does not", () => {
  const row = (x, more) => ({
    at: [x, 0, 0],
    held: false,
    mounted: false,
    goal: "",
    ...more,
  });
  const roll = Array.from({ length: 2 * FPS }, (_, i) => row(i * 0.3));
  const shake = Array.from({ length: 4 * FPS }, (_, i) => row(200 + (i % 2)));
  const found = stops([...roll, ...shake]);
  assert.equal(found.length, 1);
  assert.ok(Math.abs(found[0].seconds - 4) < 0.1);
  assert.equal(found[0].held, 0);
  assert.ok(stops(shake.map((r) => ({ ...r, mounted: true })))[0].held > 3.9);
});
