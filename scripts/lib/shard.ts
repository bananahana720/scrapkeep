export { runPool } from "./cli.ts";

export interface ShardSpec {
  readonly index: number;
  readonly total: number;
}

export type ShardParseResult =
  | { readonly ok: true; readonly spec: ShardSpec }
  | {
      readonly ok: false;
      readonly kind: "format" | "range";
      readonly raw: string;
      readonly message: string;
    };

export interface WeightedItem<T> {
  readonly item: T;
  readonly weight: number;
  readonly key?: string;
}

export interface WeightedShard<T> {
  readonly index: number;
  readonly totalWeight: number;
  readonly items: T[];
}

export interface WeightedPartitionOptions<T> {
  readonly tieBreak?: "input-order" | "key";
  readonly pinToFirst?: (item: T) => boolean;
}

export interface ShardStats {
  readonly shardCount: number;
  readonly totalItems: number;
  readonly totalWeight: number;
  readonly minWeight: number;
  readonly maxWeight: number;
  readonly avgWeight: number;
  readonly imbalanceRatio: number;
}

interface RankedWeightedItem<T> {
  readonly item: T;
  readonly weight: number;
  readonly key: string;
  readonly order: number;
}

function compareCodePoint(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

export function tryParseShardSpec(raw: string, example: string = "1/2"): ShardParseResult {
  if (!/^\d+\/\d+$/.test(raw)) {
    return {
      ok: false,
      kind: "format",
      raw,
      message: `--shard must be INDEX/TOTAL (for example ${example}); got "${raw}"`,
    };
  }
  const [indexText, totalText] = raw.split("/");
  const index = Number(indexText);
  const total = Number(totalText);
  if (
    !Number.isSafeInteger(index) ||
    !Number.isSafeInteger(total) ||
    index < 1 ||
    total < 1 ||
    index > total
  ) {
    return { ok: false, kind: "range", raw, message: `--shard ${raw} out of range` };
  }
  return { ok: true, spec: { index, total } };
}

export function parseShardSpec(raw: string, example: string = "1/2"): ShardSpec {
  const parsed = tryParseShardSpec(raw, example);
  if (!parsed.ok) throw new Error(parsed.message);
  return parsed.spec;
}

export function assertShardSpec(spec: ShardSpec): ShardSpec {
  const { index, total } = spec;
  if (
    !Number.isSafeInteger(total) ||
    total < 1 ||
    !Number.isSafeInteger(index) ||
    index < 1 ||
    index > total
  ) {
    throw new Error(`--shard ${index}/${total} out of range`);
  }
  return spec;
}

export function createPrng(seed: number): () => number {
  let state = seed >>> 0;
  return (): number => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function shuffleWith<T>(items: readonly T[], next: () => number): T[] {
  const copy = [...items];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(next() * (i + 1));
    const current = copy[i];
    const swap = copy[j];
    if (current !== undefined && swap !== undefined) {
      copy[i] = swap;
      copy[j] = current;
    }
  }
  return copy;
}

export function shuffleDeterministic<T>(items: readonly T[], seed: number): T[] {
  return shuffleWith(items, createPrng(seed));
}

export function deriveShardSeed(seed: number, index: number): number {
  return ((seed >>> 0) ^ Math.imul(index, 0x9e3779b1)) >>> 0;
}

function findLightestShard<T>(shards: readonly WeightedShard<T>[]): WeightedShard<T> {
  const first = shards[0];
  if (!first) throw new Error("shards must be non-empty");
  let lightest = first;
  for (let i = 1; i < shards.length; i++) {
    const candidate = shards[i];
    if (candidate && candidate.totalWeight < lightest.totalWeight) lightest = candidate;
  }
  return lightest;
}

export function partitionWeighted<T>(
  items: readonly WeightedItem<T>[],
  total: number,
  options: WeightedPartitionOptions<T> = {},
): WeightedShard<T>[] {
  if (!Number.isInteger(total) || total < 1) {
    throw new Error(`shardCount must be a positive integer; got ${total}`);
  }
  const tieBreak = options.tieBreak ?? "input-order";
  const shards: { readonly index: number; totalWeight: number; readonly items: T[] }[] = Array.from(
    { length: total },
    (_, i) => ({ index: i + 1, totalWeight: 0, items: [] }),
  );
  const ranked: RankedWeightedItem<T>[] = items
    .map((entry, order) => ({
      item: entry.item,
      weight: entry.weight,
      key: entry.key ?? String(entry.item),
      order,
    }))
    .toSorted(
      (a, b) =>
        b.weight - a.weight ||
        (tieBreak === "key" ? compareCodePoint(a.key, b.key) : a.order - b.order),
    );
  const firstShard = shards[0];
  const unpinned: RankedWeightedItem<T>[] = [];
  for (const entry of ranked) {
    if (firstShard && options.pinToFirst?.(entry.item)) {
      firstShard.items.push(entry.item);
      firstShard.totalWeight += entry.weight;
    } else {
      unpinned.push(entry);
    }
  }
  for (const entry of unpinned) {
    const target = findLightestShard(shards) as {
      readonly index: number;
      totalWeight: number;
      readonly items: T[];
    };
    target.items.push(entry.item);
    target.totalWeight += entry.weight;
  }
  return shards;
}

export function computeShardStats<T>(shards: readonly WeightedShard<T>[]): ShardStats {
  const totals = shards.map((s) => s.totalWeight);
  const totalWeight = totals.reduce((a, b) => a + b, 0);
  const maxWeight = totals.length > 0 ? Math.max(...totals) : 0;
  const minWeight = totals.length > 0 ? Math.min(...totals) : 0;
  const avg = shards.length > 0 ? totalWeight / shards.length : 0;
  return {
    shardCount: shards.length,
    totalItems: shards.reduce((sum, s) => sum + s.items.length, 0),
    totalWeight,
    minWeight,
    maxWeight,
    avgWeight: Math.round(avg),
    imbalanceRatio: avg > 0 ? Number((maxWeight / avg).toFixed(3)) : 1,
  };
}

export function partitionRoundRobin<T>(items: readonly T[], spec: ShardSpec): T[] {
  const { index, total } = assertShardSpec(spec);
  return items.filter((_, k) => k % total === index - 1);
}

export function partitionContiguous<T>(items: readonly T[], chunkSize: number): T[][] {
  if (!Number.isInteger(chunkSize) || chunkSize < 1) {
    throw new Error(`chunkSize must be a positive integer; got ${chunkSize}`);
  }
  const chunks: T[][] = [];
  for (let i = 0; i < items.length; i += chunkSize) {
    chunks.push(items.slice(i, i + chunkSize));
  }
  return chunks;
}
