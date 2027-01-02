import assert from "node:assert/strict";
import { test } from "node:test";
import { gameFaults, playDifferences } from "./export-play-check.mjs";

const log = (hull) =>
  `SCRAPKEEP_MENU_READY ms=9\nself-play: stage 2 entered at 0.01 s\nself-play: carry stage=2 hp=${hull} cogs=286\nself-play: stage 3 entered at 80.20 s\n`;

test("the same play is the same, at whatever second it came", () => {
  assert.deepEqual(playDifferences(log(139), log(139).replace("80.20", "80.30")), []);
});

test("a save that lost something, a park that never began and an empty run are told", () => {
  assert.match(playDifferences(log(139), log(115))[0], /hp=139.*hp=115/);
  assert.match(
    playDifferences(log(139), log(139).replace(/.*stage 3.*\n/, ""))[0],
    /stage 3 entered.*nothing/,
  );
  assert.match(
    playDifferences(log(139), `${log(139)}self-play: stage 4 entered at 99.00 s\n`)[0],
    /nothing.*stage 4 entered/,
  );
  assert.deepEqual(playDifferences("", log(139)), ["the source played nothing"]);
});

test("an error line, a goal that was not reached and a bad end are told", () => {
  const goal = /^self-play: stage 3 entered/m;
  assert.deepEqual(gameFaults({ log: log(139), code: 0 }, goal), []);
  assert.match(
    gameFaults({ log: `${log(139)}ERROR: Failed loading resource\n`, code: 0 }, goal)[0],
    /ERROR: Failed loading/,
  );
  assert.equal(gameFaults({ log: "", code: 3 }, goal).length, 2);
});

test("the stand-in shaders a Mac frees too late are no fault of the game", () => {
  const left =
    "ERROR: 6 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.";
  const run = { log: `done\n${left}\n`, code: 0 };
  assert.deepEqual(gameFaults(run, /^done/, "darwin"), []);
  assert.deepEqual(gameFaults(run, /^done/, "linux"), [`says ${left}`]);
});
