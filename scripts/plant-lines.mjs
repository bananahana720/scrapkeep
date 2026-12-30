#!/usr/bin/env node
import { readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { walkFiles } from "./lib/fs-walk.mjs";

const HELP = `Reads and runs the planted faults that a test names in its comments.

  node scripts/plant-lines.mjs                       names every line nobody can read
  node scripts/plant-lines.mjs --run NAME [NAME...]  runs these tests without a plant, then with each of their plants
                                                     (it starts games: send it through macrun, or cpuq on the PC)
  --jobs N   how many games at once (default 1)

  # PLANT --plant-late -> [the run ends inside 9 s]
  # PLANT --case=won --plant-held -> [the first check], [the second check]: a remark

With the words before the arrow as its arguments the test has to go red, and every check named after it has to
fail. Without an arrow any red check will do. One line holds one plant.`;

const LINE = /^\s*#\s*PLANT\b(.*)$/;
const ARGUMENTS = /^\s+(--[\w-]+(?:=\S+)?(?:\s+--[\w-]+(?:=\S+)?)*)\s*(.*)$/;
const NAME = /^[\s,]*\[([^[\]]+)\]/;

function readLine(body) {
  const head = ARGUMENTS.exec(body);
  if (!head) return { problem: "no plant flag behind PLANT" };
  const args = head[1].split(/\s+/);
  if (!head[2]) return { args, checks: [] };
  if (!head[2].startsWith("->")) return { problem: "neither an arrow nor the end behind the flag" };
  let rest = head[2].slice(2);
  const checks = [];
  for (let name = NAME.exec(rest); name; name = NAME.exec(rest)) {
    checks.push(name[1]);
    rest = rest.slice(name[0].length);
  }
  if (!checks.length) return { problem: "no [name of a check] behind the arrow" };
  if (/->|--[\w-]/.test(rest)) return { problem: "two plants on one line, give each its own" };
  if (/[[\]]/.test(rest)) return { problem: "a bracket behind the names is not a name of its own" };
  return { args, checks };
}

export function parsePlantDirectives(source) {
  return String(source ?? "")
    .split("\n")
    .flatMap((raw, index) => {
      const match = LINE.exec(raw.replace(/\r$/, ""));
      return match ? [{ line: index + 1, ...readLine(match[1]) }] : [];
    });
}

export const unreadPlant = ({ problem }) =>
  `this PLANT line cannot be read, so its planted fault never runs: ${problem}. Write # PLANT --plant-flag -> [name of a check], [another]: remark`;

// quirk: a check that runs per park or tick rate fails as "120 Hz: <the check>" or "<the check> at 60 Hz"; the line names the check.
const isNamed = (check, name) => name === check || (check.includes(" ") && name.includes(check));

export function judgePlantRun(run, checks = []) {
  const not = (reason) => ({ caught: false, reason: `uncaught plant: ${reason}` });
  if (run.timedOut) return not("timed out");
  if (run.ok || run.exit !== 1) return not(`expected exit 1, got ok=${run.ok} exit=${run.exit}`);
  if (run.scriptErrors > 0) return not("script error");
  const failed = run.checks ?? [];
  const green = checks.filter((check) => !failed.some((name) => isNamed(check, name)));
  if (green.length)
    return not(
      `expected failing check ${green.map((check) => `[${check}]`).join(" ")}, got ${JSON.stringify(failed)}`,
    );
  return { caught: true, reason: null };
}

async function runPlants(names, jobs) {
  const { runGodot } = await import("./sketch-fast.mjs");
  const { failingLines, testTimeoutMs } = await import("./sketch-smoke.mjs");
  const sketchDir = path.join(REPO_ROOT, "sketches", "core-loop");
  const rows = names.flatMap((name) => {
    const test = `tests/${path.basename(name, ".gd")}.gd`;
    const source = readFileSync(path.join(sketchDir, test), "utf8");
    const limit = testTimeoutMs(source, 1, undefined, { SMOKE_LONG_LIMITS: "1" });
    return [{ args: [], checks: [] }, ...parsePlantDirectives(source)].map((row) => ({
      ...row,
      test,
      limit,
    }));
  });
  let bad = 0;
  const next = async () => {
    for (let row = rows.shift(); row; row = rows.shift()) {
      const { test, args, checks, limit, problem, line } = row;
      if (problem) {
        bad += 1;
        console.log(`UNREAD ${test}:${line} ${problem}`);
        continue;
      }
      const run = await runGodot(sketchDir, test, limit, undefined, undefined, args);
      const verdict = args.length
        ? judgePlantRun(run, checks)
        : {
            caught: run.ok,
            reason: run.ok
              ? null
              : `red without a plant: ${run.reason} ${failingLines(run.output).join(" / ")}`,
          };
      if (!verdict.caught) bad += 1;
      const word = args.length ? (verdict.caught ? "CAUGHT" : "NOT CAUGHT") : "PLAIN";
      console.log(
        `${word} ${test} ${args.join(" ")} exit=${run.exit} ${(run.ms / 1000).toFixed(0)}s ${verdict.reason ?? "ok"} | red: ${JSON.stringify(run.checks)}`,
      );
    }
  };
  await Promise.all(Array.from({ length: jobs }, next));
  return bad ? 1 : 0;
}

export function unreadPlants(testsDir) {
  return walkFiles(testsDir, { extensions: new Set([".gd"]) }).flatMap(({ rel, full }) =>
    parsePlantDirectives(readFileSync(full, "utf8"))
      .filter((row) => row.problem)
      .map((row) => ({ rel, line: row.line, message: unreadPlant(row) })),
  );
}

async function main(argv) {
  const { values, positionals } = parseCliArgs(argv, {
    flags: ["help", "run"],
    values: ["jobs"],
    allowPositionals: true,
  });
  if (values.help) {
    console.log(HELP);
    return 0;
  }
  if (values.run) return runPlants(positionals, Number(values.jobs ?? 1));
  const unread = unreadPlants(path.join(REPO_ROOT, "sketches", "core-loop", "tests"));
  for (const { rel, line, message } of unread) console.log(`tests/${rel}:${line} ${message}`);
  return unread.length ? 1 : 0;
}

// quirk: no await here. sketch-fast.mjs reads this file too, and each would wait for the other for ever.
if (isMain(import.meta.url)) main(process.argv.slice(2)).then((code) => process.exit(code));
