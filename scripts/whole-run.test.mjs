import assert from "node:assert/strict";
import { test } from "node:test";
import { faultOf, goalOf, stagesIn } from "./whole-run.mjs";

const began = (n) =>
  `SCRAPKEEP_MENU_READY ms=9 profile=default pilots=1/3 stages=8\nself-play: stage ${n} entered at 0.01 s\n`;
const crossed = `${began(2)}self-play: stage 2 exit taken at 80.00 s\nself-play: stage 3 entered at 99.00 s\nself-play: done at 100.00 s\n`;
const won = `${began(8)}self-play: run won at 200.00 s\nself-play: back at the title at 230.00 s\n`;

test("each leg ends one park on, and the last one at the title", () => {
  assert.equal(stagesIn(began(1)), 8);
  assert.deepEqual(
    [1, 7, 8].map((leg) => goalOf(leg, 8)),
    ["2", "8", "title"],
  );
  assert.equal(faultOf(crossed, 0, 2, 8), "");
  assert.equal(faultOf(won, 0, 8, 8), "");
});

test("a run that stops anywhere is told, and where", () => {
  assert.match(faultOf(crossed, 0, 3, 8), /began in park 2, not in park 3/);
  assert.match(
    faultOf("self-play: no Continue offered at 0.01 s\n", 1, 2, 8),
    /no Continue offered/,
  );
  assert.match(faultOf(began(2), 0, 2, 8), /park 3 never began/);
  assert.match(
    faultOf(`${began(2)}self-play: stalled at stage 2 exit at 9 s\n`, 3, 2, 8),
    /stalled at stage 2/,
  );
  assert.match(faultOf(won.replace(/.*back at.*/, ""), 0, 8, 8), /the end was not reached/);
  assert.match(faultOf(crossed, 139, 2, 8), /ended with 139/);
});

test("an error line is a fault even when the run goes on", () => {
  assert.match(
    faultOf(`${crossed}SCRIPT ERROR: Invalid call\n`, 0, 2, 8),
    /^SCRIPT ERROR: Invalid call/,
  );
  assert.match(
    faultOf(`${won}ERROR: 5 resources still in use at exit.\n`, 0, 8, 8),
    /still in use/,
  );
});

test("what the ball held must come back with Continue", () => {
  const carry = (n, held) =>
    `self-play: carry stage=${n} hp=90.00 mass=12.00 cogs=40 parts=${held}\n`;
  const first = `${began(1)}${carry(1, "")}self-play: stage 2 entered at 80 s\n${carry(2, "a+b")}`;
  assert.equal(faultOf(crossed + carry(2, "a+b") + carry(3, "c"), 0, 2, 8, first), "");
  assert.match(faultOf(crossed + carry(2, ""), 0, 2, 8, first), /Continue lost something: .*a\+b/);
  assert.match(faultOf(crossed, 0, 2, 8, first), /became "undefined"/);
});
