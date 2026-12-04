import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { checkLedger } from "../known-failing.mjs";
import { WEEKLY_FILE, gateLists } from "./shard.mjs";
import { gitOptional } from "../lib/git.mjs";
import { isMain } from "../lib/cli.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
const BOT_BLOCK = 5;

export function tallyRows(text, first = "shard") {
  const rows = [];
  let inTable = false;
  text.split("\n").forEach((line, index) => {
    const cells = line.trim().startsWith("|")
      ? line
          .trim()
          .replace(/^\||\|$/g, "")
          .split(/(?<!\\)\|/)
          .map((cell) => cell.trim())
      : null;
    if (!cells) {
      inTable = false;
      return;
    }
    if (
      cells.length === 2 &&
      cells[0].toLowerCase() === first.toLowerCase() &&
      /^verdict$/i.test(cells[1])
    ) {
      inTable = true;
      return;
    }
    if (!inTable || cells.every((cell) => /^:?-+:?$/.test(cell))) return;
    rows.push({ shard: cells[0], verdict: cells.slice(1).join(" | "), line: index + 1 });
  });
  return rows;
}

export function expectedShards(botCount) {
  const names = [];
  for (let block = 1; block <= Math.ceil(botCount / BOT_BLOCK); block++)
    names.push(`bots ${block}`);
  return [...names, "bands A", "bands B", "bands C", "red team"];
}

export const isPass = (verdict) =>
  /^(?:PASS|CLEAR)\b/.test(
    verdict
      .replace(/^[\s*_]+/, "")
      .replace(/^verdict:\s*/i, "")
      .replace(/^[\s*_]+/, ""),
  );
const hasReceipt = (verdict) => /\breceipts?\b|\blogs?\b/i.test(verdict);

export const SCOPED_SHARD = "scoped";
export const isDeferred = (verdict) => /^DEFERRED\b/.test(verdict.replace(/^[\s*_]+/, ""));
const isReleaseShard = (shard, botCount) =>
  expectedShards(botCount).some(
    (name) =>
      shard.toLowerCase() === name.toLowerCase() ||
      shard.toLowerCase().startsWith(name.toLowerCase() + " "),
  );

export function planHead(file) {
  return /(?:^|[/-])w\d+-([0-9a-f]{7,40})-gate-plan\.md$/.exec(file)?.[1] ?? null;
}

export const WEEKLY_SHARD = "weekly sweep";
export const WEEKLY_MAX_DAYS = 7;

export function checkWeeklySweep(rows, { weeklyCount = 0, today = new Date() } = {}) {
  if (weeklyCount === 0) return [];
  const sweep = `node scripts/gate/shard.mjs run --weekly --tests 1-N, then --weekly --bots 1-N`;
  const row = [...rows]
    .reverse()
    .find((candidate) => candidate.shard.toLowerCase() === WEEKLY_SHARD);
  if (!row)
    return [
      `no row for "${WEEKLY_SHARD}": ${weeklyCount} tests are on the weekly list and a promotion needs their last sweep (${sweep}; verdict "PASS YYYY-MM-DD ..." with its receipts)`,
    ];
  if (row.verdict === "") return [];
  const match = /\b(\d{4})-(\d{2})-(\d{2})\b/.exec(row.verdict);
  const ran = match ? Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3])) : NaN;
  if (!match || new Date(ran).toISOString().slice(0, 10) !== match[0])
    return [
      `line ${row.line}: "${row.shard}" gives no day the sweep ran; write it as YYYY-MM-DD in the verdict`,
    ];
  const age = Math.round(
    (Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), today.getUTCDate()) - ran) / 86_400_000,
  );
  if (age < 0)
    return [`line ${row.line}: "${row.shard}" is dated ${match[0]}, which is after today`];
  if (age > WEEKLY_MAX_DAYS)
    return [
      `line ${row.line}: the weekly sweep last ran on ${match[0]}, ${age} days ago; a promotion needs one within ${WEEKLY_MAX_DAYS} days (${sweep}), then a new row`,
    ];
  return [];
}

export const NODE_CHECK = "node tests";

export function checkNodeRow(text) {
  const row = tallyRows(text, "check")
    .reverse()
    .find((candidate) => candidate.shard.toLowerCase() === NODE_CHECK);
  if (!row)
    return [
      `no "${NODE_CHECK}" row in a "| Check | Verdict |" table; run the node suite on the gated head and record "PASS. N tests, 0 fail. Receipt node/summary.txt"`,
    ];
  const problems = [];
  const counts = [...row.verdict.matchAll(/\b(\d+) tests, (\d+) fail\b/g)];
  if (!isPass(row.verdict))
    problems.push(`line ${row.line}: "${row.shard}" does not open with PASS in its newest row`);
  if (
    counts.length === 0 ||
    counts.some(([, tests, fail]) => Number(tests) === 0 || Number(fail) !== 0)
  )
    problems.push(
      `line ${row.line}: "${row.shard}" does not read "N tests, 0 fail" with N above zero`,
    );
  if (!hasReceipt(row.verdict)) problems.push(`line ${row.line}: "${row.shard}" names no receipt`);
  return problems;
}

export function checkTally(
  rows,
  {
    testCount,
    botCount,
    planHead: gated = null,
    head = null,
    weeklyCount = 0,
    today = new Date(),
    scope = "release",
  },
) {
  const wave = scope === "wave";
  const problems = [];
  if (gated && head && !head.startsWith(gated) && !gated.startsWith(head))
    problems.push(
      `the plan gates ${gated} and this checkout is at ${head.slice(0, 8)}; the test and bot lists are counted here, so check out the gated head first`,
    );
  const latest = new Map();
  for (const row of rows) latest.set(row.shard.toLowerCase(), row);
  for (const row of rows) {
    if (row.verdict === "") problems.push(`line ${row.line}: "${row.shard}" has an empty verdict`);
  }
  for (const row of latest.values()) {
    if (row.verdict === "") continue;
    if (!hasReceipt(row.verdict))
      problems.push(`line ${row.line}: "${row.shard}" names no receipt`);
    if (wave && isDeferred(row.verdict) && isReleaseShard(row.shard, botCount)) continue;
    if (!isPass(row.verdict))
      problems.push(
        `line ${row.line}: "${row.shard}" does not open with PASS (CLEAR for the red team) in its newest row; fix the red or carry it on the ledger, then add a new row`,
      );
  }
  for (const name of wave ? [SCOPED_SHARD] : expectedShards(botCount)) {
    if (
      ![...latest.keys()].some(
        (key) => key === name.toLowerCase() || key.startsWith(name.toLowerCase() + " "),
      )
    )
      problems.push(`no row for "${name}"`);
  }
  const windows = [...latest.values()]
    .map((row) => /^tests (\d+)-(\d+)$/i.exec(row.shard))
    .filter(Boolean)
    .map((match) => [Number(match[1]), Number(match[2])])
    .sort((a, b) => a[0] - b[0]);
  let next = 1;
  for (const [first, last] of windows) {
    if (first > next) problems.push(`non-bot tests ${next} to ${first - 1} have no row`);
    next = Math.max(next, last + 1);
  }
  if (next <= testCount)
    problems.push(
      windows.length === 0
        ? 'no "tests FIRST-LAST" row'
        : `non-bot tests ${next} to ${testCount} have no row`,
    );
  problems.push(...checkWeeklySweep(rows, { weeklyCount, today }));
  return problems;
}

async function main() {
  const argv = process.argv.slice(2);
  const planAt = argv.indexOf("--plan");
  if (planAt < 0 || !argv[planAt + 1])
    throw new Error(
      "usage: node scripts/gate/tally.mjs [--wave] --plan <gate plan.md> [--today YYYY-MM-DD]",
    );
  const todayAt = argv.indexOf("--today");
  const day = todayAt < 0 ? new Date().toISOString().slice(0, 10) : argv[todayAt + 1];
  const time = new Date(day).getTime();
  if (Number.isNaN(time) || new Date(time).toISOString().slice(0, 10) !== day)
    throw new Error("--today takes a date written YYYY-MM-DD");
  const lists = gateLists(path.join(root, "sketches", "core-loop"));
  const text = readFileSync(argv[planAt + 1], "utf8");
  const rows = tallyRows(text);
  const gated = planHead(argv[planAt + 1]);
  const head = gitOptional(["rev-parse", "HEAD"], { cwd: root }) || null;
  if (!gated)
    console.log(
      "NOTE the plan's file name is not w<N>-<head>-gate-plan.md, so the head it gates was not checked against this checkout",
    );
  const weekly = lists.weekly.tests.length + lists.weekly.bots.length;
  const scope = argv.includes("--wave") ? "wave" : "release";
  const problems = checkTally(rows, {
    testCount: lists.tests.length,
    botCount: lists.bots.length,
    planHead: gated,
    head,
    weeklyCount: weekly,
    today: new Date(day),
    scope,
  });
  problems.push(...checkNodeRow(text));
  console.log(
    scope === "wave"
      ? `wave gate (ruling cy): every non-bot test and the "${SCOPED_SHARD}" row; bot blocks, bands and the red team wait for the release gate`
      : "release gate: every shard, nothing deferred",
  );
  const notRun = new Set([...lists.weekly.tests, ...lists.weekly.bots]);
  const ledger = (
    await checkLedger(root, { today: day, promotion: true, notRun, requireChecks: true })
  ).filter((finding) => finding.level === "failure");
  for (const finding of ledger) problems.push(`ledger line ${finding.line}: ${finding.message}`);
  for (const problem of problems) console.log("PROBLEM " + problem);
  if (weekly > 0)
    console.log(
      `weekly: ${weekly} tests not run this promotion (${WEEKLY_FILE}, ruling ca); they run on a change to their files and in the weekly sweep, which the "${WEEKLY_SHARD}" row dates`,
    );
  console.log(
    `gate tally: ${rows.length} rows, ${lists.tests.length} non-bot tests, ${lists.bots.length} bot tests. ${problems.length === 0 ? "Every row is filled; CLEAN may be written" : `Not clean: ${problems.length} problem${problems.length === 1 ? "" : "s"}`}.`,
  );
  return problems.length === 0 ? 0 : 1;
}

if (isMain(import.meta.url)) {
  try {
    process.exitCode = await main();
  } catch (error) {
    console.error("gate tally: " + (error?.message ?? error));
    process.exitCode = 2;
  }
}
