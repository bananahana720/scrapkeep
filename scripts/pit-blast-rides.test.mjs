import assert from "node:assert/strict";
import test from "node:test";
import { PARTS, brokeHere, readRides, readTest } from "./pit-blast-rides.mjs";

const head =
  "Godot Engine v4.7.2\nstrips 5, one falls 1.50 s, gap 0.25 s\n| ride   ball   in   out\n";

test("only the lines the ride tool marks are rows", () => {
  const got = readRides(`${head}WARNING: a  wide  line\n| top crest   light   0   27\n`, 1);
  assert.equal(got.way, "strips 5, one falls 1.50 s, gap 0.25 s");
  assert.deepEqual(got.table, ["ride   ball   in   out", "top crest   light   0   27"]);
  assert.equal(got.ok, true);
});

test("planted fault: a part that stops early is not ok", () => {
  assert.equal(readRides(`${head}| top crest   light   0   27\n`, 2).ok, false);
  assert.equal(readRides("", 1).ok, false);
});

test("planted fault: a script error in the blast ends the run, one elsewhere is only listed", () => {
  const ours = "SCRIPT ERROR: Invalid call.\n   at: _ride (res://tools/pit_blast_rides.gd:99)\n";
  const other = "SCRIPT ERROR: Invalid call.\n   at: step (res://src/world/flood.gd:9)\n";
  assert.equal(brokeHere(ours), true);
  assert.equal(brokeHere(other), false);
  const got = readRides(`${head}${other}| top crest   light   0   27\n`, 1);
  assert.equal(got.ok, true);
  assert.equal(got.errors.length, 1);
});

test("planted fault: a red check or no checks at all fails the crank part", () => {
  assert.equal(readTest("[a]  -> PASS\n[b]  -> PASS\n").ok, true);
  const red = readTest("[a]  -> PASS\n[b] got 1 -> FAIL\n");
  assert.deepEqual([red.ok, red.done, red.table], [false, 1, ["[b] got 1 -> FAIL"]]);
  assert.equal(readTest("").ok, false);
});

test("every part has its own name", () => {
  assert.equal(new Set(PARTS.map((part) => part.id)).size, PARTS.length);
});
