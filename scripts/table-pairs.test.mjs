import assert from "node:assert/strict";
import test from "node:test";
import { judge, readGame, readSeeds } from "./table-pairs.mjs";

const LOG = `ROBOT plan gates err 0 seed 3: 180.0 s, 12.1 m/s, first try 5 of 6, shots 9, chains [5, 4] (2 long), phases ["mode@20", "peak@31", "end@61", "mode@80"], misses []
ROBOT dice 1, beaten 20, left 1, worth 300 + 200.5 from chains + 60.0 still open + 4.5 from throws, hurt 41, pieces ["ram_bumper"], 1 of them chosen`;

test("a finished game is read, and the open chain is no pay", () => {
  const game = readGame(LOG);
  assert.deepEqual([game.gates, game.modes, game.pay, game.hurt, game.chosen], [9, 2, 505, 41, 1]);
});

test("a game that broke off or had a script error counts for nothing", () => {
  assert.equal(readGame(LOG.split("\n")[0]), null);
  assert.equal(readGame(`SCRIPT ERROR: x\n${LOG}`), null);
});

test("ten of twelve pairs meet the limit, nine miss it", () => {
  const game = (pay) => ({ pay, gates: 1, hurt: 0, chosen: 0 });
  const pairs = (won) =>
    Array.from({ length: 12 }, (_, i) => ({
      aim: game(i < won ? 2 : 0),
      fight: game(1),
      miss: game(1),
    }));
  assert.equal(judge(pairs(10))[0].met, true);
  assert.equal(judge(pairs(9))[0].met, false);
});

test("seeds are read as a range", () => assert.deepEqual(readSeeds("3-5"), [3, 4, 5]));
