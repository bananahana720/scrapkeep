import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { bestWay, rowsOf, table, WAYS } from "./swap-table.mjs";

const row = (more = {}) => ({
  pilot: "tarn",
  way: "ram",
  seed: 1,
  kills: 10,
  hurt: 100,
  speed: 20,
  air: 0.2,
  close: 0.4,
  ...more,
});

test("rowsOf takes the rows and nothing else the engine prints", () => {
  const log = [
    "Godot Engine v4.7.2",
    `swap | ${JSON.stringify(row())}`,
    `  swap | ${JSON.stringify(row({ seed: 8 }))}`,
    "swap | no row",
    `swap | ${JSON.stringify(row({ seed: 2 }))}`,
    "swap done",
  ].join("\n");
  assert.deepEqual(rowsOf(log), [row(), row({ seed: 2 })]);
  assert.deepEqual(rowsOf("swap done\n"), []);
});

test("table puts the seeds of a pilot and way in one cell, as machines a minute", () => {
  const cells = table(
    [
      row(),
      row({ seed: 2, kills: 20, hurt: 200, speed: 30, air: 0.4, close: 0.8 }),
      row({ way: "dive", kills: 6 }),
      row({ pilot: "kest", kills: 4 }),
    ],
    40,
  );
  assert.deepEqual(Object.keys(cells), ["tarn", "kest"]);
  assert.deepEqual(Object.keys(cells.tarn), ["ram", "dive"]);
  const { air, close, ...ram } = cells.tarn.ram;
  assert.deepEqual(ram, { perMinute: 22.5, spread: 15, hurtEach: 10, speed: 25, seeds: 2 });
  assert.ok(Math.abs(air - 0.3) < 1e-9 && Math.abs(close - 0.6) < 1e-9);
  assert.equal(cells.tarn.dive.perMinute, 9);
  assert.equal(cells.tarn.dive.spread, 0);
  assert.equal(cells.kest.ram.perMinute, 6);
});

test("a way that beat nobody costs all its health and divides by no zero", () => {
  const cell = table([row({ kills: 0, hurt: 70 })], 60).tarn.ram;
  assert.equal(cell.hurtEach, 70);
  assert.equal(cell.perMinute, 0);
});

test("bestWay names the way that beats the most, wherever it stands", () => {
  assert.equal(
    bestWay({ ram: { perMinute: 9 }, dive: { perMinute: 12 }, kite: { perMinute: 3 } }),
    "dive",
  );
  assert.equal(bestWay({ kite: { perMinute: 9.5 }, ram: { perMinute: 9 } }), "kite");
});

test("the script and the game know the same ways", () => {
  const game = readFileSync(path.join(REPO_ROOT, "sketches/core-loop/tools/swap_table.gd"), "utf8");
  const listed = game.match(/^const WAYS := (\[.*\])$/m);
  assert.ok(listed, "swap_table.gd has no WAYS list");
  assert.deepEqual(WAYS, JSON.parse(listed[1]));
});
