import { existsSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs, runPool } from "./lib/cli.ts";
import { withGodotRun } from "./lib/godot-runner.ts";
import { requireGodotBinary } from "./lib/godot-runtime.ts";
import { staleMaps } from "./park-bakes.mjs";

const HELP = `Rides the Pit's blast with the real ball, headless, and prints every result as one report.

  node scripts/pit-blast-rides.mjs              all five parts
  node scripts/pit-blast-rides.mjs --part rail  one part only (crank, rides, rail, stay, plain; repeatable)

  The crank part needs no baked maps and takes the shortest.

  --trace       with the rail part: where the ball is and how fast, for 2 s after the crank
  --hz N        steps a second the game counts: 60, 90 or 120 (default 90)
  --slots N     how many Godot processes run at once (default 4)
  --stale-ok    ride even when the Pit's baked maps do not match its layout file

Exits 1 when a part stopped early or the engine reported an error in the blast's own scripts.`;

const SKETCH = path.join(REPO_ROOT, "sketches", "core-loop");
const TIME_LIMIT_MS = 60 * 60 * 1000;

export const PARTS = [
  { id: "crank", title: "Crank, siren and lamp rows, on a made-up slope", test: true, args: [] },
  { id: "rides", title: "Rides", args: [], rows: 26 },
  { id: "rail", title: "Off the end of the rail to the crank", args: ["--rail"], rows: 21 },
  { id: "stay", title: "Whoever stays", args: ["--stay"], rows: 14 },
  { id: "plain", title: "Nobody cranks", args: ["--plain"], rows: 8 },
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
  return withGodotRun(
    { label: "pit-blast", godotBin: godot, keep: false, cleanup: "always" },
    async (ctx) => {
      let seen = "";
      const res = await ctx.run(args, {
        timeoutMs: TIME_LIMIT_MS,
        killSignal: "SIGKILL",
        onOutput: (chunk) => {
          seen += chunk;
          if (brokeHere(seen)) return "kill";
        },
      });
      if (res.ok) return { code: 0, log: seen || res.stdout + res.stderr };
      const log = res.kind === "spawn_error" ? res.message : seen || res.stdout + res.stderr;
      return { code: res.kind === "exit" ? res.code : 1, log };
    },
  );
}

async function main() {
  if (process.argv.includes("--help")) return console.log(HELP);
  const { values } = parseCliArgs(process.argv.slice(2), {
    flags: ["stale-ok", "trace"],
    values: ["slots", "hz"],
    multi: ["part"],
  });
  const unknown = values.part.filter((id) => !PARTS.some((part) => part.id === id));
  if (unknown.length > 0) throw new Error(`no such part: ${unknown.join(", ")}`);
  const parts = PARTS.filter((part) => values.part.length === 0 || values.part.includes(part.id));
  const slots = Number(values.slots ?? 4);
  if (!Number.isInteger(slots) || slots < 1) throw new Error("--slots needs a whole number from 1");

  const hz = Number(values.hz ?? 90);
  if (![60, 90, 120].includes(hz)) throw new Error("--hz takes 60, 90 or 120");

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

  const railArgs = values.trace ? ["--trace"] : [];
  const godot = requireGodotBinary();
  const base = [
    "--headless",
    "--audio-driver",
    "Dummy",
    "--fixed-fps",
    String(hz),
    "--path",
    SKETCH,
  ];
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
        `--hz=${hz}`,
        ...part.args,
        ...(part.id === "rail" ? railArgs : []),
      ]);
      return { part, run, rides: part.test ? readTest(run.log) : readRides(run.log, part.rows) };
    }),
    slots,
  );
  for (const { part, run, rides } of results) {
    console.log(`\n== ${part.title} (${rides.done} of ${rides.rows ?? part.rows})`);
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
