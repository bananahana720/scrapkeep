import assert from "node:assert/strict";
import test from "node:test";
import { lastWhole, screenKind } from "./lib/hidden-screen.mjs";
import { follow, isEmptyPicture, STEPS } from "./player-start.mjs";

const drawn = (shift) => Array.from({ length: 64 }, (_, i) => (i * 40 + shift * 37) % 256);
const flat = Array(64).fill(20);
const SAID = {
  title: "SCRAPKEEP_TITLE_INTERACTIVE ms=1\n",
  menu: "SCRAPKEEP_MENU_READY ms=2 profile=default\n",
  park: "SCRAPKEEP_FIRST_CONTROL ms=3\n",
};

function game({ pictures = {}, deaf = [], says = "", dies, stirs = 0, ends = 4 } = {}) {
  let log = SAID.title + SAID.menu + says;
  let place = 1;
  let turns = 0;
  const kept = [];
  const hands = {
    look: () =>
      pictures[place] ?? drawn(place + (place === 4 ? turns * 3 : 0) + (turns % 2) * stirs),
    log: () => log,
    press: () => {
      if (deaf.includes(place)) return;
      place++;
      if (place === 3) log += SAID.park;
    },
    hold: () => {
      if (!deaf.includes(place)) place++;
    },
    alive: () => dies !== place,
    keep: (name) => {
      kept.push(name);
      if (kept.length === ends) log += "ERROR: late\n";
    },
    wait: () => {
      turns++;
    },
    deadline: () => turns > 400,
  };
  return { hands, kept };
}

test("a start that reaches the first park and answers the keys passes, with a picture of each step", async () => {
  const { hands, kept } = game({ ends: 9 });
  assert.equal(await follow(STEPS, hands), null);
  assert.deepEqual(kept, ["title", "menu", "pilot", "park", "driving"]);
});

test("a start fails at the step it does not reach, and says why", async () => {
  const fault = (broken) => follow(STEPS, game({ ends: 9, ...broken }).hands);
  assert.equal(await fault({ deaf: [1] }), "pilot: not reached in time");
  assert.equal(await fault({ deaf: [1], stirs: 0.3 }), "pilot: not reached in time");
  assert.equal(await fault({ deaf: [3] }), "driving: the key moves nothing");
  assert.equal(await fault({ deaf: [3], stirs: 0.3 }), "driving: the key moves nothing");
  assert.equal(await fault({ dies: 2 }), "pilot: the game ended before it got there");
  assert.equal(await fault({ dies: 4 }), "driving: the game ended before it got there");
  assert.equal(await fault({ pictures: { 3: flat } }), "park: the picture is empty");
  assert.equal(await fault({ says: "ERROR: no file\n" }), "title: the game says ERROR: no file");
  assert.equal(await fault({ ends: 4 }), "driving: the game says ERROR: late");
});

test("one color is no picture of a game", () => {
  assert.equal(isEmptyPicture(flat), true);
  assert.equal(isEmptyPicture(drawn(1)), false);
});

test("a computer with gamescope draws with its graphics card, another uses Xvfb, and a missing tool is named", () => {
  const has = (...names) => screenKind((name) => names.includes(name));
  const shared = ["python3", "convert", "import"];
  assert.deepEqual(has("gamescope", "gst-launch-1.0", ...shared), {
    kind: "gamescope",
    missing: null,
  });
  assert.equal(has("gamescope", "Xvfb", ...shared).missing, "gst-launch-1.0 not installed");
  assert.deepEqual(has("Xvfb", ...shared), { kind: "xvfb", missing: null });
  assert.equal(has(...shared).missing, "Xvfb not installed");
});

test("the picture that is still being written is not read", () => {
  assert.equal(lastWhole(["000002.png", "000001.png", "000003.png"]), "000002.png");
  assert.equal(lastWhole(["000001.png"]), null);
});
