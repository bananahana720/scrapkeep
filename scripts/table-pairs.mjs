// quirk: Plays tools/table_robot.gd in pairs: the same dice for a robot that only fights, one that aims and fights, and one that
// quirk: aims but misses. It prints one table per park and holds it against LIMITS. It judges the park, no test judges by it.
// quirk:   node scripts/table-pairs.mjs --stages 2,3,4 --seeds 1-12 --out artifacts/local/table-pairs/<name> [--jobs 4] [--plans fight,aim,miss]
// quirk: A game whose log is complete in --out is not played again, so a run that was stopped goes on.
import { spawn } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { requireGodotBinary, userDataEnv } from "./lib/godot-runtime.mjs";
import { claimState, settleState } from "./lib/run-state.mjs";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
export const PLANS = {
  fight: { PLAN: "fight", ERR: "0" },
  aim: { PLAN: "gates", ERR: "0" },
  miss: { PLAN: "gates", ERR: "25" },
};
const NUMBER = "(-?[\\d.]+)";

// quirk: Written down before the first game was played. Shares are of the pairs, so they hold for any number of seeds.
export const LIMITS = [
  { id: "pay over fighter, pairs", share: 10 / 12, won: (r) => r.aim.pay > r.fight.pay },
  { id: "pay over misser, pairs", share: 10 / 12, won: (r) => r.aim.pay > r.miss.pay },
  { id: "gates over misser, pairs", share: 10 / 12, won: (r) => r.aim.gates > r.miss.gates },
  {
    id: "no more health lost than fighter, pairs",
    share: 8 / 12,
    won: (r) => r.aim.hurt <= r.fight.hurt,
  },
  { id: "chosen pieces, mean over fighter", least: 1, mean: (r) => r.aim.chosen - r.fight.chosen },
];

// quirk: What a game printed at its end, or null when it did not get there or a script failed on the way.
export function readGame(log) {
  if (log.includes("SCRIPT ERROR")) return null;
  const first = new RegExp(
    `ROBOT plan \\w+ err \\S+ seed \\d+: ${NUMBER} s, .*?shots (\\d+), .*phases \\[(.*?)\\]`,
  ).exec(log);
  const last = new RegExp(
    `worth ${NUMBER} \\+ ${NUMBER} from chains \\+ ${NUMBER} still open \\+ ${NUMBER} from throws, hurt ${NUMBER}, pieces .*, (\\d+) of them chosen`,
  ).exec(log);
  if (!first || !last) return null;
  const [worth, chains, open, threw, hurt, chosen] = last.slice(1).map(Number);
  return {
    seconds: Number(first[1]),
    gates: Number(first[2]),
    modes: (first[3].match(/mode@/g) ?? []).length,
    worth,
    chains,
    open,
    hurt,
    chosen,
    // quirk: The chain that is still open at the end is left out: it was not paid.
    pay: worth + chains + threw,
  };
}

const mean = (numbers) => numbers.reduce((sum, n) => sum + n, 0) / numbers.length;

export function judge(pairs) {
  return LIMITS.map((limit) => {
    if (limit.mean) {
      const got = mean(pairs.map(limit.mean));
      return {
        id: limit.id,
        got: got.toFixed(1),
        asked: `${limit.least}`,
        met: got >= limit.least,
      };
    }
    const won = pairs.filter(limit.won).length;
    const asked = Math.ceil(pairs.length * limit.share - 1e-9);
    return { id: limit.id, got: `${won} of ${pairs.length}`, asked: `${asked}`, met: won >= asked };
  });
}

export function table(pairs, plans = Object.keys(PLANS)) {
  const rows = ["worth", "chains", "open", "pay", "chosen", "gates", "modes", "hurt"];
  const lines = [
    `| mean of ${pairs.length} | ${plans.join(" | ")} |`,
    `|---|${plans.map(() => "---|").join("")}`,
  ];
  for (const key of rows)
    lines.push(
      `| ${key} | ${plans.map((plan) => mean(pairs.map((r) => r[plan][key])).toFixed(1)).join(" | ")} |`,
    );
  return lines.join("\n");
}

export function readSeeds(text) {
  const [from, to = from] = text.split("-").map(Number);
  return Array.from({ length: to - from + 1 }, (_, i) => from + i);
}

function play(game, godot, seconds) {
  const save = `${game.log}.save`;
  claimState(save);
  return new Promise((resolve) => {
    let out = "";
    const child = spawn(
      godot,
      [
        "--headless",
        "--fixed-fps",
        "60",
        "--path",
        path.join(ROOT, "sketches/core-loop"),
        "--script",
        "res://tools/table_robot.gd",
        "--",
        "--table=park",
      ],
      {
        env: {
          ...process.env,
          ...userDataEnv(save),
          ...PLANS[game.plan],
          SEED: `${game.seed}`,
          STAGE: `${game.stage}`,
          SECONDS: seconds,
        },
      },
    );
    for (const stream of [child.stdout, child.stderr]) stream.on("data", (data) => (out += data));
    child.on("close", (code) => {
      writeFileSync(game.log, out);
      const good = code === 0 && readGame(out) !== null;
      settleState(save, { ok: good, text: out });
      console.log(`${good ? "played" : "FAILED"} ${path.basename(game.log)}`);
      resolve(good);
    });
  });
}

async function main() {
  const { values } = parseArgs({
    options: {
      stages: { type: "string", default: "2,3,4" },
      seeds: { type: "string", default: "1-12" },
      plans: { type: "string", default: Object.keys(PLANS).join(",") },
      seconds: { type: "string", default: "180" },
      jobs: { type: "string", default: "4" },
      out: { type: "string" },
    },
  });
  if (!values.out) throw new Error("--out <folder> is missing");
  const out = path.resolve(values.out);
  mkdirSync(out, { recursive: true });
  const stages = values.stages.split(",");
  const plans = values.plans.split(",");
  const seeds = readSeeds(values.seeds);
  const games = [];
  for (const seed of seeds)
    for (const stage of stages)
      for (const plan of plans)
        games.push({ seed, stage, plan, log: path.join(out, `p${stage}-${plan}-${seed}.log`) });
  const read = (game) => (existsSync(game.log) ? readGame(readFileSync(game.log, "utf8")) : null);
  const open = games.filter((game) => !read(game));
  const godot = open.length ? requireGodotBinary() : "";
  await Promise.all(
    Array.from({ length: Number(values.jobs) }, async () => {
      for (let game = open.shift(); game; game = open.shift())
        await play(game, godot, values.seconds);
    }),
  );
  let whole = true;
  for (const stage of stages) {
    const pairs = [];
    for (const seed of seeds) {
      const pair = Object.fromEntries(
        plans.map((plan) => [
          plan,
          read(games.find((g) => g.seed === seed && g.stage === stage && g.plan === plan)),
        ]),
      );
      if (Object.values(pair).every(Boolean)) pairs.push(pair);
    }
    whole &&= pairs.length === seeds.length;
    console.log(`\nPark ${stage}: ${pairs.length} of ${seeds.length} pairs are complete\n`);
    if (!pairs.length) continue;
    console.log(table(pairs, plans));
    if (plans.length === Object.keys(PLANS).length)
      for (const row of judge(pairs))
        console.log(`${row.met ? "met   " : "MISSED"} ${row.id}: ${row.got}, asked ${row.asked}`);
  }
  process.exitCode = whole ? 0 : 1;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  await main();
