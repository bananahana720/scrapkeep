import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  existsSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { gameArgs, missing, parse, report, survey, watch } from "./speed-survey.mjs";

const HEAD =
  "t_s,ms,stage,kind,x,z,machines,physics_ms,script_ms,render_cpu_ms,gpu_ms,draws,pipelines";
const row = (ms, { stage = 1, kind = "play", x = 0, z = 0 } = {}) =>
  `1.0,${ms},${stage},${kind},${x},${z},5,1,2,3,4,900,0`;
const table = (...rows) => parse(["# adapter=x", HEAD, ...rows].join("\n"));

test("a slow Warden fight does not hide in the numbers of its park", () => {
  const play = Array.from({ length: 990 }, () => row(5));
  const fight = Array.from({ length: 10 }, () => row(30, { kind: "warden" }));
  const { parks } = survey(table(...play, ...fight));
  assert.deepEqual(
    parks.map((one) => [one.kind, one.p99]),
    [
      ["play", 5],
      ["warden", 30],
    ],
  );
});

test("the slowest place is the one that costs most time, not the one with the longest picture", () => {
  const yard = Array.from({ length: 100 }, () => row(20, { x: 100 }));
  const { places, stops } = survey(
    table(...yard, row(200, { x: -100 }), row(300, { kind: "menu" })),
  );
  assert.equal(places[0].x, 100);
  assert.deepEqual(
    stops.map((one) => one.ms),
    [200],
  );
});

test("a park without enough of its Warden is still missing", () => {
  const long = (given) => Array.from({ length: 25 }, () => row(1000, given));
  const rows = table(
    ...long({ stage: 1 }),
    ...long({ stage: 1, kind: "warden" }),
    ...long({ stage: 2 }),
  );
  assert.deepEqual(missing(rows, 3), [2, 3]);
});

test("half a last line is left out", () => {
  assert.equal(table(row(5), "2.0,7,1,pl").length, 1);
});

test("the report says whether each part is within the limit", () => {
  const text = report(
    survey(table(row(12.5), row(12.6, { stage: 2 }), row(12, { stage: 3 }), row(17, { stage: 3 }))),
  );
  assert.deepEqual(
    [...text.matchAll(/^\| (\d) .*? \| (yes|no) \|/gm)].map((m) => m[1] + m[2]),
    ["1yes", "2no", "3no"],
  );
});

test("a single park is entered from its save when there is one", () => {
  const given = { csv: "/x.csv", seconds: 60.7, seed: 1, stage: 4 };
  assert.ok(gameArgs({ ...given, saved: true }).includes("--self-play-continue=1"));
  assert.ok(gameArgs({ ...given, saved: false }).includes("--self-play-from=4"));
  assert.ok(gameArgs(given).includes("--self-play-until=exit4"));
});

test("a part just over the limit is not rounded into it", () => {
  const over = survey(table(...Array.from({ length: 300 }, () => row(12.54))));
  assert.equal(over.parks[0].within, false);
  const long = survey(table(...Array.from({ length: 300 }, () => row(5)), row(16.74)));
  assert.equal(long.parks[0].within, false);
  assert.match(report(long), /\| no \|/);
});

async function inBox(work) {
  const box = mkdtempSync(path.join(os.tmpdir(), "speed-"));
  try {
    return await work(box);
  } finally {
    rmSync(box, { recursive: true, force: true });
  }
}

test("a program that is not there ends the job at once", () =>
  inBox(async (box) => {
    const log = path.join(box, "log");
    const before = process.listenerCount("SIGTERM");
    await assert.rejects(watch("/no/such/program", [], { log, seconds: 600 }), /ENOENT/);
    assert.equal(process.listenerCount("SIGTERM"), before);
  }));

test("a stop is a stop, even when the game then ends well; the clock is not one", () =>
  inBox(async (box) => {
    const log = path.join(box, "log");
    const polite = ["-c", "trap 'exit 0' TERM; echo up; while :; do sleep 0.05; done"];
    const asked = watch("sh", polite, {
      log,
      seconds: 60,
      started: () => setTimeout(() => process.emit("SIGTERM"), 400),
    });
    assert.equal((await asked).stopped, true);
    const hung = await watch("sh", polite, { log, seconds: 0.4 });
    assert.deepEqual([hung.stopped, hung.failed], [false, true]);
  }));

test("games that all fail end the job with 1", { skip: process.platform !== "linux" }, () =>
  inBox((box) => {
    const fake = path.join(box, "gamescope");
    writeFileSync(fake, '#!/bin/sh\necho "layer off: $DISABLE_GAMESCOPE_WSI, $*"\nexit 1\n');
    chmodSync(fake, 0o755);
    const out = path.join(box, "out");
    const script = path.join(import.meta.dirname, "speed-survey.mjs");
    const ran = spawnSync(
      process.execPath,
      [script, "run", out, "--exe=" + fake, "--stages=1", "--minutes=5", "--no-sound"],
      { encoding: "utf8", env: { ...process.env, PATH: box + ":" + process.env.PATH, HOME: box } },
    );
    assert.equal(ran.status, 1, ran.stdout + ran.stderr);
    assert.match(ran.stdout, /Did not end well: game-1, game-2, park-1/);
    assert.ok(existsSync(path.join(out, "survey.md")) && readdirSync(out).includes("game-2"));
    const log = readFileSync(path.join(out, "game-1", "play.log"), "utf8");
    assert.match(log, /layer off: 1,.* -r 1000 --immediate-flips -- .*--disable-vsync/);
  }),
);

test(
  "a game whose picture limiter stayed on counts as failed",
  { skip: process.platform !== "linux" },
  () =>
    inBox((box) => {
      const fake = path.join(box, "gamescope");
      writeFileSync(
        fake,
        "#!/bin/sh\necho 'WARNING: mode Disabled is not available. Falling back to V-Sync mode Enabled.'\n",
      );
      chmodSync(fake, 0o755);
      const script = path.join(import.meta.dirname, "speed-survey.mjs");
      const ran = spawnSync(
        process.execPath,
        [
          script,
          "run",
          path.join(box, "out"),
          "--exe=" + fake,
          "--stages=1",
          "--minutes=5",
          "--no-sound",
        ],
        {
          encoding: "utf8",
          env: { ...process.env, PATH: box + ":" + process.env.PATH, HOME: box },
        },
      );
      assert.equal(ran.status, 1, ran.stdout + ran.stderr);
      assert.match(ran.stdout, /the picture limiter stayed on/);
    }),
);
