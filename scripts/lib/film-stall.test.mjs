import assert from "node:assert/strict";
import { test } from "node:test";
import { STALL_SECONDS, stallWatch } from "./film-stall.mjs";

const line =
  "[gamescope] [\u001b[0;31mError\u001b[0m] \u001b[0;37mpipewire:\u001b[0m warning: out of buffers\n";

// Refused pictures a second, one entry for each half second. Returns when the watch speaks up.
function stallsAt(rates) {
  const stalled = stallWatch(60);
  let refused = 0;
  stalled(0, "");
  for (const [i, rate] of rates.entries()) {
    refused += rate / 2;
    if (stalled((i + 1) / 2, line.repeat(refused) + "self-play: beat\n"))
      return (i + 1) / 2;
  }
  return undefined;
}

test("a recorder that takes no picture is reported after five seconds", () => {
  assert.equal(
    stallsAt([...Array(8).fill(4), ...Array(40).fill(58)]),
    4 + STALL_SECONDS,
  );
});

test("a game that stands still for 20 s is not a stalled recorder", () => {
  assert.equal(stallsAt(Array(40).fill(0)), undefined);
});

test("a recorder that recovers within five seconds goes on", () => {
  const hiccup = [...Array(8).fill(60), 0];
  assert.equal(stallsAt([...hiccup, ...hiccup, ...hiccup]), undefined);
});
