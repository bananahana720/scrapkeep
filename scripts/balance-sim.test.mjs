import assert from "node:assert/strict";
import { test } from "node:test";
import {
  SIZES,
  compare,
  coveringGroups,
  mostOf,
  parseArgs,
  percentile,
  planRows,
  random,
  readPairs,
  playShard,
  readSolo,
  silentGuns,
} from "./balance-sim.mjs";

const item = (extra = {}) => ({
  rarity: "common",
  trigger: "",
  effect: {},
  element: "",
  most: 3,
  offered_to: ["first", "second"],
  ...extra,
});
const catalogue = {
  pilots: ["first", "second"],
  playable: [true, true],
  items: {
    plain: item(),
    burst: item({ trigger: "on_hit", effect: { do: "burst" } }),
    free: item({ most: -1, trigger: "on_kill", offered_to: ["second"] }),
    retired: item({ offered_to: [] }),
  },
};
const row = (id, single, extra = {}) => ({
  id,
  pilot: 0,
  single,
  crowd: single,
  ram: 10,
  ehp: 100,
  procs: {},
  mods: {},
  ...extra,
});

test("arguments are checked", () => {
  assert.equal(parseArgs(["--size=full", "--seed=7"]).seed, 7);
  assert.throws(() => parseArgs(["--size=huge"]), /unknown argument/);
});

test("the same seed plans the same fights, another seed others", () => {
  const plan = (seed) => JSON.stringify(planRows(catalogue, SIZES.quick, seed));
  assert.equal(plan(1), plan(1));
  assert.notEqual(plan(1), plan(2));
});

test("only items on offer to the pilot are played, at one, five, fifteen and the most", () => {
  const ids = planRows(catalogue, SIZES.quick, 1).map((r) => r.id);
  for (const count of [1, 3, 5, 15]) assert.ok(ids.includes(`solo|plain|${count}`));
  assert.ok(!ids.some((id) => id.includes("retired")));
  assert.equal(mostOf(catalogue.items.free), 15);
});

test("every pair of items meets in a group", () => {
  const ids = Array.from({ length: 23 }, (_, i) => `i${i}`);
  const groups = coveringGroups(ids, 6, random(3));
  for (const a of ids)
    for (const b of ids) assert.ok(groups.some((group) => group.includes(a) && group.includes(b)));
});

test("an item reads against its own pilot's bare row, and one that does nothing is called silent", () => {
  const rows = [row("bare", 100), row("solo|plain|3", 100), row("solo|burst|3", 150)];
  const solo = readSolo(rows, catalogue.items);
  assert.equal(solo.find((s) => s.id === "plain").silent, true);
  assert.equal(solo.find((s) => s.id === "burst").stacks[3].single, 1.5);
  assert.equal(solo.find((s) => s.id === "burst").silent, false);
});

test("a pilot whose gun never fires is named", () => {
  const rows = [
    { ...row("bare", 100), pilot: 0, shots: 3 },
    { ...row("bare", 100), pilot: 5, shots: 0 },
    { ...row("solo|plain|1", 100), pilot: 0, shots: 0 },
  ];
  assert.deepEqual(silentGuns(rows), [5]);
});

test("a build that never comes back is named, and the rows after it are still played", async () => {
  const shard = { pilot: 5, rows: ["a", "b", "c", "d"].map((id) => ({ id, parts: [id] })) };
  const play = async ({ rows }) => {
    const at = rows.findIndex((r) => r.id === "b");
    return at < 0
      ? { got: rows, error: null }
      : {
          got: rows.slice(0, at),
          error: Object.assign(new Error("x"), { runaway: true, reason: "memory" }),
        };
  };
  const done = await playShard(play, shard);
  assert.deepEqual(
    done.rows.map((r) => r.id),
    ["a", "c", "d"],
  );
  assert.deepEqual(done.runaways, [{ pilot: 5, id: "b", parts: ["b"], reason: "memory" }]);
  await assert.rejects(
    playShard(async () => ({ got: [], error: new Error("script") }), shard),
    /script/,
  );
});

test("a pair's lift is what it does beyond both items on their own", () => {
  const rows = [
    row("bare", 100),
    row("solo|plain|1", 200),
    row("solo|burst|1", 150),
    row("pair|plain|burst", 600),
  ];
  assert.equal(
    readPairs(
      rows,
      readSolo(
        rows.map((r) => ({ ...r, id: r.id.replace("|1", "|3") })),
        catalogue.items,
      ),
    )[0].lift_single,
    2,
  );
});

test("percentiles stay inside the list", () => {
  assert.equal(percentile([1, 2, 3], 1), 3);
});

test("the rolling check compares a build with the same drive without it", () => {
  const still = [
    { parts: [], single: 100, crowd: 100 },
    { parts: ["burst"], single: 200, crowd: 200 },
  ];
  const drive = (parts, seed, dps) => ({ parts, seed, dps });
  const rolling = [
    drive([], 1, 10),
    drive([], 2, 1000),
    drive(["burst"], 1, 20),
    drive(["burst"], 2, 2000),
  ];
  const [compared] = compare(still, rolling);
  assert.ok(Math.abs(compared.off_pct) < 1e-9);
});
