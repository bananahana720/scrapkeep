import { spawn } from "node:child_process";
import { existsSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs, runPool } from "./lib/cli.mjs";
import {
  buildGodotStateEnv,
  ensureGodotStateDirs,
  requireGodotBinary,
} from "./lib/godot-runtime.mjs";
import { staleMaps } from "./park-bakes.mjs";

const HELP = `Rides the Pit's blast with the real ball, headless, and prints every result as one report.

  node scripts/pit-blast-rides.mjs              all four parts
  node scripts/pit-blast-rides.mjs --part rail  one part only (crank, rides, rail, stay; repeatable)

  The crank part needs no baked maps and takes the shortest.

  --trace       with the rail part: where the ball is and how fast, for 2 s after the crank
  --post X,Z    with the rail part: stand the crank there instead of at the park row's place
  --slots N     how many Godot processes run at once (default 4)
  --stale-ok    ride even when the Pit's baked maps do not match its layout file

Exits 1 when a part stopped early or the engine reported an error in the blast's own scripts.`;

const SKETCH = path.join(REPO_ROOT, "sketches", "core-loop");
const TIME_LIMIT_MS = 60 * 60 * 1000;

export const PARTS = [
  { id: "crank", title: "Crank, siren and lamp rows, on a made-up slope", test: true, args: [] },
  { id: "rides", title: "Rides", args: [], rows: 26 },
  { id: "rail", title: "Off the end of the rail to the crank", args: ["--rail"], rows: 4 },
  { id: "stay", title: "Whoever stays", args: ["--stay"], rows: 14 },
];

const ERROR_LINE = /^\s*(SCRIPT ERROR|ERROR|Parse Error|USER ERROR)\b/;

export function readRides(log, rows) {
  const lines = log.split("\n").map((line) => line.trimEnd());
  const errors = lines.flatMap((line, i) =>
    ERROR_LINE.test(line) ? [`${line.trim()} ${(lines[i + 1] ?? "").trim()}`.trim()] : [],
  );
  const table = lines.filter((line) => line.startsWith("| ")).map((line) => line.slice(2));
  const done = Math.max(0, table.length - 1);
  return {
    table,
    done,
    errors: [...new Set(errors)],
    ok: done === rows && !brokeHere(log),
  };
}

export function readTest(log) {
  const checks = log.split("\n").filter((line) => /-> (PASS|FAIL)$/.test(line.trimEnd()));
  const table = checks.filter((line) => line.trimEnd().endsWith("FAIL"));
  const ok = checks.length > 0 && table.length === 0 && !brokeHere(log);
  return {
    table,
    done: checks.length - table.length,
    rows: checks.length,
    errors: [],
    ok,
  };
}

// quirk: a script error ends the tool's own loop but not the engine, which would then run on for ever.
export const brokeHere = (log) =>
  /(SCRIPT ERROR|Parse Error)[^\n]*\n(?:[^\n]*\n){0,2}?[^\n]*pit_blast/.test(log);

function runGodot(godot, args) {
  const home = mkdtempSync(path.join(tmpdir(), "pit-blast-"));
  const env = buildGodotStateEnv(home, { baseEnv: process.env });
  ensureGodotStateDirs(env);
  return new Promise((resolve) => {
    const log = [];
    const child = spawn(godot, args, { env, stdio: ["ignore", "pipe", "pipe"] });
    const limit = setTimeout(() => child.kill("SIGKILL"), TIME_LIMIT_MS);
    const finish = (code) => {
      clearTimeout(limit);
      rmSync(home, { recursive: true, force: true });
      resolve({ code, log: Buffer.concat(log).toString() });
    };
    const read = (chunk) => {
      log.push(chunk);
      if (brokeHere(Buffer.concat(log).toString())) child.kill("SIGKILL");
    };
    child.stdout.on("data", read);
    child.stderr.on("data", read);
    child.on("error", (error) => {
      log.push(Buffer.from(String(error)));
      finish(1);
    });
    child.on("close", (code) => finish(code ?? 1));
  });
}

async function main() {
  if (process.argv.includes("--help")) return console.log(HELP);
  const { values } = parseCliArgs(process.argv.slice(2), {
    flags: ["stale-ok", "trace"],
    values: ["slots", "post"],
    multi: ["part"],
  });
  const unknown = values.part.filter((id) => !PARTS.some((part) => part.id === id));
  if (unknown.length > 0) throw new Error(`no such part: ${unknown.join(", ")}`);
  const parts = PARTS.filter((part) => values.part.length === 0 || values.part.includes(part.id));
  const slots = Number(values.slots ?? 4);
  if (!Number.isInteger(slots) || slots < 1) throw new Error("--slots needs a whole number from 1");

  if (!existsSync(path.join(SKETCH, ".godot", "imported")))
    throw new Error(
      "the project is not imported yet: run node scripts/import-stamp.mjs import first",
    );
  const stale = parts.some((part) => !part.test) ? staleMaps(SKETCH, ["park_pit"]) : [];
  if (stale.length > 0) {
    for (const { tool, reasons } of stale) console.log(`stale: ${tool}: ${reasons.join(", ")}`);
    if (!values["stale-ok"])
      throw new Error("the Pit's maps do not match its layout file, so the slope is not in them");
  }

  if (values.post && !/^-?\d+(\.\d+)?,-?\d+(\.\d+)?$/.test(values.post))
    throw new Error("--post needs two numbers, as in --post=-262,74");
  const railArgs = [
    ...(values.trace ? ["--trace"] : []),
    ...(values.post ? [`--post=${values.post}`] : []),
  ];
  const godot = requireGodotBinary();
  const base = ["--headless", "--audio-driver", "Dummy", "--fixed-fps", "90", "--path", SKETCH];
  const script = (part) =>
    `res://${part.test ? "tests/pit_blast_test" : "tools/pit_blast_rides"}.gd`;
  const started = Date.now();
  let failed = false;
  const results = await runPool(
    parts.map((part) => async () => {
      const run = await runGodot(godot, [
        ...base,
        "--script",
        script(part),
        "--",
        ...part.args,
        ...(part.id === "rail" ? railArgs : []),
      ]);
      return { part, run, rides: part.test ? readTest(run.log) : readRides(run.log, part.rows) };
    }),
    slots,
  );
  for (const { part, run, rides } of results) {
    console.log(`\n== ${part.title} (${rides.done} of ${rides.rows ?? part.rows})`);
    // Each ride's trace comes before its row.
    const lines =
      values.trace && part.id === "rail"
        ? run.log.split("\n").filter((line) => /^(\| | {3}after the rail)/.test(line))
        : rides.table;
    for (const line of lines) console.log(line);
    if (rides.ok && run.code === 0) continue;
    failed = true;
    console.log(`FAILED, exit ${run.code}. The last lines:`);
    console.log(run.log.trimEnd().split("\n").slice(-15).join("\n"));
  }
  const errors = results.flatMap(({ part, rides }) =>
    rides.errors.map((line) => `${part.id}: ${line}`),
  );
  if (errors.length > 0) {
    console.log(`\n== Engine errors (${errors.length})`);
    for (const line of errors.slice(0, 40)) console.log(line);
  }
  console.log(
    `\n${failed ? "FAILED" : "all parts ran"}, ${((Date.now() - started) / 1000).toFixed(0)} s`,
  );
  if (failed) process.exitCode = 1;
}

if (isMain(import.meta.url)) {
  main().catch((error) => {
    console.error(`pit-blast-rides: ${error.message}`);
    process.exit(1);
  });
}
