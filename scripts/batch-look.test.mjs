import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { gamesAtATime, nothingFilmed, pack } from "./batch-look.mjs";
import { answers, paired, sameMoment, verdicts } from "./lib/look-pairs.mjs";

function inFolder(use) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "batch-look-"));
  try {
    use(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function picture(dir, name, colour) {
  const file = path.join(dir, `${name}.jpg`);
  const made = spawnSync(
    "ffmpeg",
    `-v error -y -f lavfi -i color=${colour}:s=960x540 -frames:v 1 ${file}`.split(" "),
  );
  assert.equal(made.status, 0, String(made.stderr));
  return { file, ball: [0, 0, 0] };
}

const moment = (id, pictures, facts = {}) => ({ id, pictures, facts });
const part = (...moments) => [{ id: "stage1", moments }];

test("two sides that do not show the same moment are never paired", () => {
  const here = moment("ram0", [{ ball: [0, 0, 0] }], { broke: true });
  assert.equal(sameMoment(here, here), "");
  assert.match(sameMoment(here, moment("ram0", [{ ball: [5, 0, 0] }], { broke: true })), /5\.0 m/);
  assert.match(sameMoment(here, moment("ram0", [{ ball: [0, 0, 0] }], { broke: false })), /broke/);
  assert.match(sameMoment(here, undefined), /new version has no/);
  const still = moment("ram0", [{ ball: [0, 0, 0] }], { moved: false });
  assert.match(sameMoment(still, still), /stood still on both sides/);
  assert.match(sameMoment(moment("ram0", []), moment("ram0", [])), /no pictures/);
});

test("an unchanged moment is left out, a changed one becomes a blind pair", () =>
  inFolder((dir) => {
    const grey = picture(dir, "grey", "gray");
    const dark = picture(dir, "dark", "black");
    const old = part(moment("road0", [grey]), moment("road1", [grey]), moment("high0", [grey]));
    const now = part(moment("road0", [grey]), moment("road1", [dark]));
    const out = path.join(dir, "out");
    const { key, apart, lines } = pack(paired(old, now), out, { flip: () => false });
    assert.deepEqual(
      key.map(({ pair, name, left }) => ({ pair, name, left })),
      [{ pair: "001", name: "stage1 road1", left: "now" }],
    );
    assert.ok(existsSync(path.join(out, "pairs/001a.jpg")));
    assert.equal(apart.length, 1);
    assert.deepEqual(
      lines.map((line) => line.split(" ")[0]),
      ["same", "look", "apart"],
    );
    assert.doesNotMatch(
      readFileSync(path.join(out, "pairs/ASK.md"), "utf8"),
      /\b(old|new) version\b/,
    );
  }));

test("the key turns left and right back into old and new", () =>
  inFolder((dir) => {
    const key = [
      { pair: "001", name: "a", left: "now" },
      { pair: "002", name: "b", left: "old" },
      { pair: "003", name: "c", left: "old" },
      { pair: "004", name: "d", left: "old" },
      { pair: "005", name: "e", left: "old" },
    ];
    const file = path.join(dir, "answers.txt");
    writeFileSync(
      file,
      "001 | left | black floor\n002 | left | too bright\n003 | same |\n005 | differs | the chips are blue on the left\n",
    );
    const rows = verdicts(key, answers(readFileSync(file, "utf8")));
    assert.deepEqual(
      rows.map((row) => row.verdict),
      ["worse", "better", "same", "missing", "differs"],
    );
  }));

test("a call that films nothing is a failure, not a clean result", () => {
  const filmed = [{ name: "stage1 ram0" }, { name: "stage1 road0" }];
  assert.equal(nothingFilmed(filmed, "ram,road"), "");
  assert.equal(nothingFilmed(filmed), "");
  assert.match(nothingFilmed([]), /no moment/);
  assert.match(nothingFilmed(filmed, "ram,rma"), /starts with rma/);
  assert.equal(gamesAtATime("2"), 2);
  for (const wrong of ["two", "0", "1.5"]) assert.throws(() => gamesAtATime(wrong), /--games/);
});
