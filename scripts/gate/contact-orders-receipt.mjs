#!/usr/bin/env node
import { isMain, parseKeyValueFlags, writeReceiptOutput } from "../lib/cli.mjs";
import { cleanHead, root } from "./clean-head.mjs";
import { runAlone } from "./solo-run.mjs";

export const TESTS = ["contact_orders_all_test", "contact_orders_hazard_test"];
export const PINNED_ORDERS = 62;
export const PINNED_SETS = 5;
export const MODE = "block";
export const PLANT_ENV = { CONTACT_PLANT: "nosort" };
export const EXCLUDED =
  "not claimed: a pickup with any damage in the same tick ends in a state that depends on which lands first (the scrap armours the hull against any damage; the test tries a hazard); whether a same-tick pickup always lands first is a design call waiting on Andrew";

const jsonLines = (text, tag) => {
  const lines = text.split("\n").filter((l) => l.startsWith(`${tag} {`));
  try {
    return lines.map((l) => JSON.parse(l.slice(tag.length + 1)));
  } catch {
    return [];
  }
};
const total = (rows, key) => rows.reduce((n, r) => n + r[key], 0);
const verdictLine = (text, test) => text.split("\n").find((l) => l.startsWith(`${test}: `)) ?? "";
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
  const parts = jsonLines(mainLog, "SUMMARY");
  const orders = total(parts, "orders");
  const known =
    lines.find((l) => l.startsWith("[known dependence seen: pickup then hazard]")) ?? "";
  const counted =
    parts.length === TESTS.length &&
    orders === PINNED_ORDERS &&
    total(parts, "pinned") === PINNED_ORDERS &&
    rows.length === PINNED_SETS &&
    total(rows, "ran") === PINNED_ORDERS;
  const plantRows = sameRows(plant.log).filter((r) => r.mode === "planted no sort");
  const [plantLine] = jsonLines(plant.log, "PLANT");
  const caught =
    !plant.ok &&
    Boolean(plantLine) &&
    plantRows.some((r) => !r.ok && r.differ > 0) &&
    verdictLine(plant.log, TESTS[0]).includes("FAIL");
  const parted = rows.filter((r) => !r.ok);
  const pass =
    run.ok &&
    failed.length === 0 &&
    counted &&
    known.endsWith("-> ok") &&
    TESTS.every((test) => verdictLine(mainLog, test).endsWith("PASS")) &&
    caught;
  let measured;
  if (!parts.length || rows.length === 0)
    measured = "no SUMMARY or same-state lines: the test did not finish";
  else if (!counted)
    measured = `${orders} orders ran in ${rows.length} set checks, pinned ${PINNED_ORDERS} in ${PINNED_SETS}: too few orders were tried to judge`;
  else if (parted.length)
    measured = `order dependence: ${parted.map((r) => `${r.set} parts in ${r.differ} of ${r.ran} orders; ${r.detail.slice(0, 240)}`).join(" | ")}`;
  else if (failed.length) measured = `${failed.length} check(s) failed: ${failed[0].slice(0, 160)}`;
  else
    measured = `all ${orders} arrival orders of ${PINNED_SETS} contact sets (up to four same-tick contacts, each order a fresh game) end in one state; what is faked: the physics server, for one tick, with every contact new, the state read before the next tick, and calm on, so a hit lands its damage but not its knock`;
  measured += `; ${EXCLUDED}`;
  if (plantLine)
    measured += `; plant: with the contact sort bypassed (CONTACT_PLANT=nosort) ${plantLine.orders_differ} orders parted and the test ${plant.ok ? "still passed" : "failed"}`;
  else measured += "; plant: the planted run printed no PLANT line";
  return { head, pass, measured, plant_caught: caught };
}

export function produce({ cwd = root, run = runAlone } = {}) {
  const head = cleanHead(cwd);
  const runs = TESTS.map((test) => run(cwd, test));
  const mainRun = { ok: runs.every((r) => r.ok), log: runs.map((r) => r.log).join("\n") };
  const plant = run(cwd, TESTS[0], PLANT_ENV);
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
