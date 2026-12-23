import assert from "node:assert/strict";
import { test } from "node:test";
import { botFinished, STALL_SECONDS, stallWatch } from "./film-stall.mjs";

const line =
  "[gamescope] [\u001b[0;31mError\u001b[0m] \u001b[0;37mpipewire:\u001b[0m warning: out of buffers\n";

function secondsUntilStall(refusedPerSecondEachHalfSecond) {
  const stalled = stallWatch(60);
  let refused = 0;
  stalled(0, "");
  for (const [i, rate] of refusedPerSecondEachHalfSecond.entries()) {
    refused += rate / 2;
    if (stalled((i + 1) / 2, line.repeat(refused) + "self-play: beat\n")) return (i + 1) / 2;
  }
  return undefined;
}

test("a recorder that takes no picture is reported after five seconds", () => {
  assert.equal(secondsUntilStall([...Array(8).fill(4), ...Array(40).fill(58)]), 4 + STALL_SECONDS);
});

test("a game that stands still for 20 s is not a stalled recorder", () => {
  assert.equal(secondsUntilStall(Array(40).fill(0)), undefined);
});

test("a recorder that recovers within five seconds goes on", () => {
  const hiccup = [...Array(8).fill(60), 0];
  assert.equal(secondsUntilStall([...hiccup, ...hiccup, ...hiccup]), undefined);
});

test("a film asked to go on to the title does not end with the win", () => {
  const won = "self-play: run won at 357.58 s\n";
  const toTitle = ["--self-play", "--self-play-until=title"];
  assert.equal(botFinished(won, ["--self-play", "--self-play-until=win"]), true);
  assert.equal(botFinished(won, toTitle), false);
  assert.equal(botFinished(won + "self-play: back at the title at 512.00 s\n", toTitle), true);
  assert.equal(
    botFinished(won + "self-play: ending stalled in 'lap' at 657.00 s\n", toTitle),
    true,
  );
  assert.equal(botFinished("self-play: beat 3.0 s stage 1\n", toTitle), false);
});
