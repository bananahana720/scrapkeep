import assert from "node:assert/strict";
import test from "node:test";
import {
  assertShardSpec,
  computeShardStats,
  createPrng,
  deriveShardSeed,
  parseShardSpec,
  partitionContiguous,
  partitionRoundRobin,
  partitionWeighted,
  runPool,
  shuffleDeterministic,
  tryParseShardSpec,
} from "./shard.ts";

test("tryParseShardSpec, parseShardSpec, and assertShardSpec validate formats and bounds", (): void => {
  assert.deepEqual(tryParseShardSpec("2/4"), { ok: true, spec: { index: 2, total: 4 } });
  const badFmt = tryParseShardSpec("bad", "1/4");
  assert.equal(badFmt.ok, false);
  if (!badFmt.ok) {
    assert.equal(badFmt.kind, "format");
    assert.match(badFmt.message, /INDEX\/TOTAL.*1\/4/);
  }
  const badRange = tryParseShardSpec("0/3");
  assert.equal(badRange.ok, false);
  if (!badRange.ok) assert.equal(badRange.kind, "range");

  assert.deepEqual(parseShardSpec("1/2"), { index: 1, total: 2 });
  assert.throws(() => parseShardSpec("3/2"), /out of range/);
  assert.throws(() => parseShardSpec("1/0"), /out of range/);
  assert.throws(() => parseShardSpec("-1/2"), /INDEX\/TOTAL/);
  assert.throws(() => assertShardSpec({ index: 0, total: 2 }), /out of range/);
  assert.deepEqual(assertShardSpec({ index: 2, total: 2 }), { index: 2, total: 2 });
});

test("createPrng, shuffleDeterministic, and deriveShardSeed are deterministic permutations", (): void => {
  const a = createPrng(42);
  const b = createPrng(42);
  assert.deepEqual([a(), a(), a()], [b(), b(), b()]);
  const items = ["a", "b", "c", "d", "e", "f"];
  const s1 = shuffleDeterministic(items, 123);
  const s2 = shuffleDeterministic(items, 123);
  assert.deepEqual(s1, s2);
  assert.deepEqual([...s1].sort(), items);
  assert.notEqual(deriveShardSeed(7, 1), deriveShardSeed(7, 2));
});

test("partitionWeighted balances weights, pins shard 0, and supports key invariance", (): void => {
  const entries = [
    { item: "big", weight: 100, key: "big" },
    { item: "med1", weight: 60, key: "med1" },
    { item: "med2", weight: 60, key: "med2" },
    { item: "pin", weight: 20, key: "pin" },
    { item: "small", weight: 20, key: "small" },
  ];
  const shards = partitionWeighted(entries, 2, {
    tieBreak: "key",
    pinToFirst: (item) => item === "pin",
  });
  assert.equal(shards.length, 2);
  assert.ok(shards[0]?.items.includes("pin"));
  assert.deepEqual(shards.flatMap((s) => s.items).sort(), ["big", "med1", "med2", "pin", "small"]);

  const reversed = partitionWeighted([...entries].reverse(), 2, {
    tieBreak: "key",
    pinToFirst: (item) => item === "pin",
  });
  assert.deepEqual(shards, reversed);

  const stats = computeShardStats(shards);
  assert.equal(stats.shardCount, 2);
  assert.equal(stats.totalItems, 5);
  assert.equal(stats.totalWeight, 260);
  assert.ok(stats.imbalanceRatio <= 1.2);
  assert.throws(() => partitionWeighted(entries, 0), /positive integer/);
});

test("partitionRoundRobin, partitionContiguous, and runPool split and execute deterministically", async (): Promise<void> => {
  const nums = [1, 2, 3, 4, 5, 6, 7];
  const rr1 = partitionRoundRobin(nums, { index: 1, total: 3 });
  const rr2 = partitionRoundRobin(nums, { index: 2, total: 3 });
  const rr3 = partitionRoundRobin(nums, { index: 3, total: 3 });
  assert.deepEqual(rr1, [1, 4, 7]);
  assert.deepEqual(rr2, [2, 5]);
  assert.deepEqual(rr3, [3, 6]);
  assert.throws(() => partitionRoundRobin(nums, { index: 4, total: 3 }), /out of range/);

  assert.deepEqual(partitionContiguous(nums, 3), [[1, 2, 3], [4, 5, 6], [7]]);
  assert.throws(() => partitionContiguous(nums, 0), /positive integer/);

  const res = await runPool(
    [async (): Promise<string> => "x", async (): Promise<string> => "y"],
    2,
  );
  assert.deepEqual(res, ["x", "y"]);
});
