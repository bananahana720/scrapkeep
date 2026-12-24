import assert from "node:assert/strict";
import test from "node:test";
import { wavFile } from "./play-movie.mjs";

test("a wav file carries its own length and format, and the sound unchanged", () => {
  const pcm = Buffer.from([1, 0, 2, 0, 3, 0, 4, 0]);
  const wav = wavFile(pcm);
  assert.equal(wav.toString("ascii", 0, 4) + wav.toString("ascii", 8, 16), "RIFFWAVEfmt ");
  assert.equal(wav.readUInt32LE(4), wav.length - 8);
  assert.deepEqual(
    [wav.readUInt16LE(22), wav.readUInt32LE(24), wav.readUInt32LE(28), wav.readUInt16LE(34)],
    [2, 48000, 192000, 16],
  );
  assert.equal(wav.readUInt32LE(40), pcm.length);
  assert.deepEqual(wav.subarray(44), pcm);
});
