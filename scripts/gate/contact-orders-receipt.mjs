#!/usr/bin/env node
import { isMain, parseKeyValueFlags, writeReceiptOutput } from "../lib/cli.mjs";
import { cleanHead, root } from "./clean-head.mjs";
import { runAlone } from "./solo-run.mjs";

export const TEST = "contact_orders_all_test";
// The 62 orders are shared out over three tests, because each needs a fresh game in the real park.
export const TESTS = [TEST, "contact_orders_hit_test", "contact_orders_hazard_test"];
export const PINNED_ORDERS = 62;
export const PINNED_SETS = 5;
export const MODE = "block";
export const PLANT_ENV = { CONTACT_PLANT: "nosort" };
export const EXCLUDED =
  "not claimed: a pickup with any damage in the same tick ends in a state that depends on which lands first (the scrap armours the hull against any damage; the test tries a hazard); a machine's hit told before the crash slides off the ball's speed, so those orders are compared among themselves, and the test proves on real physics that the game tells the crash first; whether a same-tick pickup always lands first is a design call waiting on Andrew";

const jsonLine = (text, tag) => {
  const line = text.split("\n").find((l) => l.startsWith(`${tag} {`));
  try {
    return line ? JSON.parse(line.slice(tag.length + 1)) : null;
  } catch {
    return null;
  }
};
const summed = (text) => {
  const parts = text
    .split("\n")
    .map((l) => jsonLine(l, "SUMMARY"))
    .filter(Boolean);
  if (parts.length === 0) return null;
  const sum = (key) => parts.reduce((n, part) => n + part[key], 0);
  return { orders: sum("orders"), pinned: sum("pinned") };
};
const verdictLine = (text) => text.split("\n").find((l) => l.startsWith(`${TEST}: `)) ?? "";
const SAME =
  /^\[same state (\S+(?: \S+)*?): ([^\]]+)\] (\d+) orders ran, (\d+) differ from the first(.*) -> (ok|FAIL)$/;
const sameRows = (text) =>
  text
    .split("\n")
    .map((l) => l.match(SAME))
    .filter(Boolean)
    .map((m) => ({
      mode: m[1],
      set: m[2],
      ran: Number(m[3]),
      differ: Number(m[4]),
      detail: m[5].replace(/^; /, ""),
      ok: m[6] === "ok",
    }));

export function buildReceipt(run, plant, head) {
  const mainLog = run.log;
  const lines = mainLog.split("\n");
  const failed = lines.filter((l) => l.endsWith("-> FAIL"));
  const rows = sameRows(mainLog).filter((r) => r.mode === MODE);
  const summary = summed(mainLog);
  const known =
    lines.find((l) => l.startsWith("[known dependence seen: pickup then hazard]")) ?? "";
  const counted =
    Boolean(summary) &&
    summary.orders === PINNED_ORDERS &&
    summary.pinned === PINNED_ORDERS &&
    rows.length === PINNED_SETS &&
    rows.reduce((n, r) => n + r.ran, 0) === PINNED_ORDERS;
  const plantRows = sameRows(plant.log).filter((r) => r.mode === "planted no sort");
  const plantLine = jsonLine(plant.log, "PLANT");
  const caught =
    !plant.ok &&
    Boolean(plantLine) &&
    plantRows.some((r) => !r.ok && r.differ > 0) &&
    verdictLine(plant.log).includes("FAIL");
  const parted = rows.filter((r) => !r.ok);
  const pass =
    run.ok &&
    failed.length === 0 &&
    counted &&
    known.endsWith("-> ok") &&
    verdictLine(mainLog).endsWith("PASS") &&
    caught;
  let measured;
  if (!summary || rows.length === 0)
    measured = "no SUMMARY or same-state lines: the test did not finish";
  else if (!counted)
    measured = `${summary.orders} orders ran in ${rows.length} set checks, pinned ${PINNED_ORDERS} in ${PINNED_SETS}: too few orders were tried to judge`;
  else if (parted.length)
    measured = `order dependence: ${parted.map((r) => `${r.set} parts in ${r.differ} of ${r.ran} orders; ${r.detail.slice(0, 240)}`).join(" | ")}`;
  else if (failed.length) measured = `${failed.length} check(s) failed: ${failed[0].slice(0, 160)}`;
  else
    measured = `all ${summary.orders} arrival orders of ${PINNED_SETS} contact sets (up to four same-tick contacts, each order a fresh game) end in one state; what is faked: the physics server, for one tick, with every contact new, the state read before the next tick, and calm on, so a hit lands its damage but not its knock`;
  measured += `; ${EXCLUDED}`;
  if (plantLine)
    measured += `; plant: with the contact sort bypassed (CONTACT_PLANT=nosort) ${plantLine.orders_differ} orders parted and the test ${plant.ok ? "still passed" : "failed"}`;
  else measured += "; plant: the planted run printed no PLANT line";
  return { head, pass, measured, plant_caught: caught };
}

export function produce({ cwd = root, run = runAlone } = {}) {
  const head = cleanHead(cwd);
  const parts = TESTS.map((test) => run(cwd, test));
  const mainRun = {
    ok: parts.every((part) => part.ok),
    log: parts.map((part) => part.log).join("\n"),
  };
  const plant = run(cwd, TEST, PLANT_ENV);
  return buildReceipt(mainRun, plant, head);
}

function main(argv) {
  let args;
  let receipt;
  try {
    args = parseKeyValueFlags(argv);
    receipt = produce();
  } catch (e) {
    console.error(String(e.message ?? e));
    return 2;
  }
  return writeReceiptOutput(receipt, args.out);
}

if (isMain(import.meta.url)) process.exit(main(process.argv.slice(2)));
