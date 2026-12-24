import test from "node:test";
import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { takePlace } from "./push-places.mjs";

const MODULE = path.join(import.meta.dirname, "push-places.mjs");
const withFolder = async (body) => {
  const folder = mkdtempSync(path.join(os.tmpdir(), "push-places-"));
  try {
    await body(folder);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
};

test("eight pushes at once: never more than three hold a place, and all get through", async () => {
  await withFolder(async (folder) => {
    const book = path.join(folder, "book");
    writeFileSync(book, "");
    const child = `
      import { appendFileSync } from "node:fs";
      import { takePlace } from ${JSON.stringify(MODULE)};
      const held = takePlace(${JSON.stringify(folder)}, { log: () => {}, sleep: () => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 20) });
      appendFileSync(${JSON.stringify(book)}, "+");
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 120);
      appendFileSync(${JSON.stringify(book)}, "-");
      held.release();`;
    const ends = Array.from(
      { length: 8 },
      () =>
        new Promise((resolve) => {
          spawn(process.execPath, ["--input-type=module", "-e", child], {
            stdio: "inherit",
          }).on("exit", resolve);
        }),
    );
    assert.deepEqual(await Promise.all(ends), Array(8).fill(0));
    let inside = 0;
    let most = 0;
    const marks = readFileSync(book, "utf8");
    for (const mark of marks) {
      inside += mark === "+" ? 1 : -1;
      most = Math.max(most, inside);
    }
    assert.equal(marks.length, 16);
    assert.ok(most <= 3 && most >= 2, `${most} at once`);
    assert.deepEqual(readdirSync(folder), ["book"]);
  });
});

test("the waiting push says how many are ahead, and a dead holder gives its place back", async () => {
  await withFolder((folder) => {
    const dead = spawnSync(process.execPath, ["-e", ""]).pid;
    const first = takePlace(folder, { places: 1 });
    const said = [];
    let looks = 0;
    const second = takePlace(folder, {
      places: 1,
      log: (line) => said.push(line),
      sleep: () => {
        if (++looks === 2) writeFileSync(path.join(folder, "place-1"), String(dead));
        assert.ok(looks < 5);
      },
    });
    assert.deepEqual(said, ["pre-push: waiting for a place, 0 ahead, 1 running"]);
    assert.ok(second.place);
    first.release();
    second.release();
    assert.deepEqual(readdirSync(folder), []);
  });
});

test("after half an hour a push goes on without a place", async () => {
  await withFolder((folder) => {
    const first = takePlace(folder, { places: 1 });
    let clock = 0;
    const second = takePlace(folder, {
      places: 1,
      log: () => {},
      now: () => clock,
      sleep: () => (clock += 60_000),
    });
    assert.equal(second.place, null);
    assert.equal(second.waitedMs, 30 * 60_000);
    second.release();
    assert.ok(first.place && readdirSync(folder).includes("place-1"));
    first.release();
  });
});
