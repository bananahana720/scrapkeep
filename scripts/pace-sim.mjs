#!/usr/bin/env node
// How a whole run is paced: dead air, crowds, kill times, income against prices, waits between upgrades.
//   npm run sketch:pace-sim                                   50 runs for each player and luck, then the report
//   npm run sketch:pace-sim -- --label=credit --director=credit   the same with a change (see tools/pace_sim.gd)
//   npm run sketch:pace-sim -- --log --seeds=1,2 --out=<dir>  real runs of the computer players, slow
//   npm run sketch:pace-sim -- --fit=<dir>[,<dir>]            the player model anew from real runs
//   npm run sketch:pace-sim -- --check=<dir>[,<dir>]          the model against real runs, with its error
import { spawn } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { godotStateEnv, requireGodotBinary } from "./lib/godot-runtime.mjs";

const SKETCH = path.join(REPO_ROOT, "sketches/core-loop");
export const PLAYERS = path.join(SKETCH, "design-v3/pacing/pace-players.json");
const POLICIES = ["skipper", "completionist"];
const LUCKS = ["low", "average", "high"];
const PILOTS = ["runner_gunner", "pylon_engineer", "tarn", "remembered_cannon"];
const STAGES = [1, 2, 3, 4, 5, 6];
const PASSED_ON = ["director", "job-pay", "price", "tune"];

export function quantile(values, q) {
  if (values.length === 0) return null;
  const s = [...values].sort((a, b) => a - b);
  const at = (s.length - 1) * q;
  const low = Math.floor(at);
  return s[low] + (s[Math.min(low + 1, s.length - 1)] - s[low]) * (at - low);
}
export const median = (values) => quantile(values, 0.5);
const mean = (values) => (values.length ? values.reduce((a, b) => a + b, 0) / values.length : 0);
const spread = (values) => {
  const m = mean(values);
  return values.length > 1 ? Math.sqrt(mean(values.map((v) => (v - m) ** 2))) : 0;
};
const round = (v, n = 3) => (v === null ? null : Number(v.toFixed(n)));

export function parseCsv(text) {
  const [head, ...lines] = text.trim().split("\n");
  const keys = head.split(",");
  return lines.map((line) => {
    const cells = line.split(",");
    return Object.fromEntries(
      keys.map((k, i) => [k, Number.isNaN(Number(cells[i])) ? cells[i] : Number(cells[i])]),
    );
  });
}

function logFiles(dir) {
  const out = [];
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...logFiles(full));
    else if (/^pace-\d+\.ndjson$/.test(entry.name)) out.push(full);
  }
  return out;
}

// One real run, cut into parks and each park into the way to the Warden, the fight and the way out.
export function readRun(text) {
  const rows = text
    .split("\n")
    .filter(Boolean)
    .map((line) => JSON.parse(line));
  const head = rows.find((r) => r.k === "run");
  const stages = {};
  const of = (stage) =>
    (stages[stage] ??= {
      stage,
      from: null,
      met: null,
      beaten: null,
      left: null,
      boss_s: 0,
      beacon_s: 0,
      ticks: { seek: [], fight: [], out: [] },
      kills: [],
      jobs: 0,
      parts: 0,
      gate_parts: 0,
      picked: 0,
      others: [],
      job_cogs: 0,
      earned: 0,
    });
  let phase = "seek";
  let open = 0;
  for (const r of rows) {
    if (r.k === "run" || !STAGES.includes(r.stage)) continue;
    const s = of(r.stage);
    if (r.stage !== open) {
      if (open && stages[open].left === null) stages[open].left = r.t;
      open = r.stage;
      phase = "seek";
      s.from ??= r.t;
    }
    if (r.k === "beat" && r.of === "warden_engaged" && s.met === null) {
      s.met = r.t;
      phase = "fight";
    } else if (r.k === "beat" && r.of === "warden_beaten" && s.beaten === null) {
      s.beaten = r.t;
      phase = "out";
    } else if (r.k === "tick") {
      if (r.state === "boss") s.boss_s += 1;
      else if (["stage", "beacon", "gates", "launch"].includes(r.state)) {
        s.ticks[phase].push(r);
        if (r.state === "beacon") s.beacon_s += 1;
      }
    } else if (r.k === "kill" && r.state !== "boss") s.kills.push({ ...r, phase });
    else if (r.k === "job") s.jobs += 1;
    else if (r.k === "part") {
      s.parts += 1;
      if (r.source === "gate") s.gate_parts += 1;
    } else if (r.k === "cogs") {
      s.earned += r.amount;
      if (r.of === "job") s.job_cogs += r.amount;
      if (r.of === "pickup") s.picked += r.amount;
    }
  }
  // Machines the director did not send, by the share of the way and the fight at which they came.
  for (const r of rows) {
    if ((r.k !== "kill" && r.k !== "left") || r.pack >= 0 || r.kind === "warden") continue;
    const s = Object.values(stages).findLast((p) => p.from <= r.spawned_t + 1 && p.beaten);
    if (s && r.spawned_t < s.beaten)
      s.others.push([
        round(Math.max(0, r.spawned_t - s.from) / (s.beaten - s.from)),
        round(r.hp, 1),
        r.worth,
      ]);
  }
  for (const s of Object.values(stages)) s.others.sort((a, b) => a[0] - b[0]);
  const last = rows.at(-1);
  if (open && stages[open].left === null) stages[open].left = last?.t ?? null;
  return {
    head,
    stages,
    rows,
    whole: rows.some((r) => r.k === "end" && r.outcome === "stages_done"),
  };
}

const PHASES = ["seek", "fight", "out"];
const seconds = (s, phase) =>
  phase === "seek"
    ? s.met - s.from
    : phase === "fight"
      ? s.beaten - s.met
      : Math.max(1, s.left - s.beaten - s.boss_s);
const log = (values) => {
  const logs = values.filter((v) => v > 0).map(Math.log);
  return logs.length ? [round(Math.exp(median(logs)), 1), round(spread(logs))] : [0, 0];
};
const field = (ticks, key) => ticks.map((t) => t[key]);

export function fit(runs) {
  const policies = {};
  for (const policy of new Set(runs.map((r) => r.head.policy))) {
    const mine = runs.filter((r) => r.head.policy === policy);
    const stages = {};
    const slope = [];
    const powers = [];
    const hefts = [];
    const pays = [];
    for (const stage of STAGES) {
      const parks = mine.map((r) => r.stages[stage]).filter((s) => s?.beaten);
      if (parks.length === 0) continue;
      const kills = parks.flatMap((p) => p.kills.filter((k) => k.near_t >= 0 && k.hp > 0));
      const ref = median(kills.map((k) => k.hp)) ?? 40;
      for (const k of kills)
        slope.push([Math.log(k.hp / ref), Math.log(Math.max(0.1, k.t - k.near_t))]);
      const rate = {};
      for (const phase of PHASES) {
        const near = parks.reduce(
          (sum, p) => sum + field(p.ticks[phase], "close").reduce((a, b) => a + b, 0),
          0,
        );
        const fell = kills.filter((k) => k.phase === phase).length;
        rate[phase] = near > 0 ? round(fell / near, 4) : 0;
      }
      const heft = parks.map((p) => median(field(p.ticks.seek, "heft")));
      const own = parks.map((p) => {
        const close = PHASES.flatMap((f) => field(p.ticks[f], "close")).reduce((a, b) => a + b, 0);
        return p.kills.length / Math.max(1, close);
      });
      hefts.push(...heft.map((h) => h / median(heft)));
      powers.push(...own.map((o) => o / Math.max(1e-6, median(own))));
      const took = parks.map((p) => p.picked / Math.max(1, killWorth(p)));
      pays.push(...took);
      stages[stage] = {
        n: parks.length,
        seek_s: log(parks.map((p) => seconds(p, "seek"))),
        fight_s: log(parks.map((p) => seconds(p, "fight"))),
        out_s: log(parks.map((p) => seconds(p, "out"))),
        boss_s: log(parks.map((p) => p.boss_s)),
        beacon_s: median(parks.map((p) => p.beacon_s)),
        jobs: [
          round(mean(parks.map((p) => p.jobs)), 2),
          round(spread(parks.map((p) => p.jobs)), 2),
        ],
        gate_parts: round(median(parks.map((p) => p.gate_parts)), 1),
        heft: round(median(heft), 2),
        hp_ref: round(ref, 1),
        rate,
        others: parks.map((p) => p.others),
        warden_cogs: round(
          median(
            parks.map((p) =>
              p.kills.filter((k) => k.kind === "warden").reduce((a, k) => a + k.worth, 0),
            ),
          ),
          0,
        ),
      };
    }
    const mx = mean(slope.map((p) => p[0]));
    const my = mean(slope.map((p) => p[1]));
    const over = slope.reduce((a, [x, y]) => a + (x - mx) * (y - my), 0);
    const under = slope.reduce((a, [x]) => a + (x - mx) ** 2, 0);
    const pay = median(pays);
    const at = (list, q) => round(quantile(list, q) / median(list), 2);
    policies[policy] = {
      runs: mine.length,
      hp_power: round(under > 0 ? Math.min(1, Math.max(0, over / under)) : 0),
      picked_up: round(pay),
      buys_most: policy === "skipper" ? 0 : 2,
      luck: {
        low: { heft: at(hefts, 0.1), power: at(powers, 0.1), pay: at(pays, 0.1) },
        average: { heft: 1, power: 1, pay: 1 },
        high: { heft: at(hefts, 0.9), power: at(powers, 0.9), pay: at(pays, 0.9) },
      },
      stages,
    };
  }
  return { schema: 1, policies };
}

const killWorth = (p) =>
  p.kills.filter((k) => k.kind !== "warden").reduce((a, k) => a + k.worth, 0);

// What a real run and a modelled one are compared by.
export function realStage(p, stage) {
  const ticks = [...p.ticks.seek, ...p.ticks.fight];
  const close = field(ticks, "close");
  let still = 0;
  let longest = 0;
  for (const c of close) {
    still = c === 0 ? still + 1 : 0;
    longest = Math.max(longest, still);
  }
  const met = p.kills.filter((k) => k.near_t >= 0);
  const all = [...ticks, ...p.ticks.out];
  return {
    stage,
    seconds: seconds(p, "seek") + seconds(p, "fight") + seconds(p, "out"),
    arrived: all.length ? all.at(-1).arrived - all[0].arrived : 0,
    kills: p.kills.length,
    kill_s: mean(met.map((k) => k.t - k.near_t)),
    alive_mean: mean(field(all, "alive")),
    close_mean: mean(field(all, "close")),
    still_share: close.filter((c) => c === 0).length / Math.max(1, close.length),
    longest_still_s: longest,
    cap_full_share:
      ticks.filter((t) => t.near + t.coming >= t.cap).length / Math.max(1, ticks.length),
    earned: p.earned,
  };
}

const COMPARED = [
  "seconds",
  "arrived",
  "kills",
  "kill_s",
  "alive_mean",
  "close_mean",
  "still_share",
  "longest_still_s",
  "cap_full_share",
  "earned",
];

function modelStage(row) {
  const ticks = row.seek_s + row.fight_s;
  return {
    ...row,
    seconds: row.seconds - row.boss_s,
    still_share: row.still_s / ticks,
    cap_full_share: row.cap_full_s / (ticks + row.out_s),
  };
}

export function compare(real, model) {
  const lines = [
    "| Player | Park | Measure | Real runs | Model | Off by |",
    "|---|---|---|---|---|---|",
  ];
  const errors = {};
  for (const policy of Object.keys(real))
    for (const stage of STAGES)
      for (const key of COMPARED) {
        const seen = real[policy].filter((r) => r.stage === stage).map((r) => r[key]);
        const made = (model[policy] ?? []).filter((r) => r.stage === stage).map((r) => r[key]);
        if (!seen.length || !made.length) continue;
        const [a, b] = [median(seen), median(made)];
        const share = key.endsWith("_share");
        const off = share ? b - a : a > 0 ? b / a - 1 : null;
        if (off !== null) (errors[`${policy} ${key}`] ??= []).push(Math.abs(off));
        lines.push(
          `| ${policy} | ${stage} | ${key} | ${round(a, 2)} | ${round(b, 2)} | ${off === null ? "" : `${Math.round(off * 100)} ${share ? "points" : "%"}`} |`,
        );
      }
  const middle = Object.entries(errors).map(
    ([k, v]) => `| ${k} | ${Math.round(median(v) * 100)} | ${Math.round(Math.max(...v) * 100)} |`,
  );
  return [
    "# The model against real runs",
    "",
    "Middle and largest error over the six parks, in per cent (shares in points).",
    "",
    "| Player and measure | Middle | Largest |",
    "|---|---|---|",
    ...middle,
    "",
    ...lines,
    "",
  ].join("\n");
}

function start(args, name, out) {
  const state = path.join(out, `state-${name}`);
  mkdirSync(state, { recursive: true });
  return new Promise((done, fail) => {
    const child = spawn(requireGodotBinary(), ["--headless", ...args], {
      env: { ...process.env, ...godotStateEnv(state) },
      stdio: ["ignore", "pipe", "pipe"],
    });
    let text = "";
    child.stdout.on("data", (d) => (text += d));
    child.stderr.on("data", (d) => (text += d));
    child.on("close", (code) => {
      writeFileSync(path.join(out, `${name}.log`), text);
      const broken = text.split("\n").find((l) => l.startsWith("SCRIPT ERROR"));
      if (code !== 0 || broken)
        fail(new Error(`${name}: exit ${code} ${broken ?? ""}, see ${name}.log`));
      else done(text);
    });
  });
}

async function pool(jobs, width) {
  const waiting = [...jobs];
  const failed = [];
  await Promise.all(
    Array.from({ length: width }, async () => {
      while (waiting.length) {
        const job = waiting.shift();
        await job().catch((e) => failed.push(e.message));
      }
    }),
  );
  return failed;
}

const DEAD_AIR_S = 15;
const FULL_SHARE = 0.25;
const WAIT_S = 120;

// The numbers a week is compared by, and the places where a park leaves its bounds.
export function report(sets, minutes) {
  const lines = [
    "| Player | Luck | Park | Seconds | Way there | Fight | First machine near | Longest still | Still | Near ball, mean | Most | Fall after | Crowd limit reached | Elite groups' machines | Earned | Part costs | Bought | Longest wait for a part |",
    `|${"---|".repeat(18)}`,
  ];
  const marks = [];
  for (const [name, rows] of Object.entries(sets)) {
    const [policy, luck] = name.split("-");
    for (const stage of STAGES) {
      const park = rows.filter((r) => r.stage === stage);
      if (!park.length) continue;
      const m = (key) => median(park.map((r) => r[key]));
      const still = median(park.map((r) => r.still_s / (r.seek_s + r.fight_s)));
      const full = median(park.map((r) => r.cap_full_s / (r.seek_s + r.fight_s)));
      lines.push(
        `| ${policy} | ${luck} | ${stage} | ${Math.round(m("seconds"))} | ${Math.round(m("seek_s"))} | ${Math.round(m("fight_s"))} | ${Math.round(m("first_near_s"))} | ${Math.round(m("longest_still_s"))} | ${Math.round(still * 100)} % | ${round(m("close_mean"), 1)} | ${m("close_most")} | ${round(m("kill_s"), 1)} | ${Math.round(full * 100)} % | ${round(mean(park.map((r) => r.elites)), 1)} | ${Math.round(m("earned"))} | ${m("price")} | ${round(mean(park.map((r) => r.bought)), 1)} | ${Math.round(m("longest_wait_s"))} |`,
      );
      if (m("longest_still_s") > DEAD_AIR_S)
        marks.push(
          `${policy}, ${luck} luck, park ${stage}: ${Math.round(m("longest_still_s"))} s with no machine within 40 m`,
        );
      if (full > FULL_SHARE)
        marks.push(
          `${policy}, ${luck} luck, park ${stage}: the crowd limit holds groups back ${Math.round(full * 100)} % of the time`,
        );
      if (m("longest_wait_s") > WAIT_S)
        marks.push(
          `${policy}, ${luck} luck, park ${stage}: ${Math.round(m("longest_wait_s"))} s without a new part`,
        );
    }
  }
  const sum = Object.entries(sets).map(([name, rows]) => {
    const whole = STAGES.length
      ? rows.reduce((a, r) => ((a[r.seed] = (a[r.seed] ?? 0) + r.seconds), a), {})
      : {};
    const lasts = Object.values(whole).map((s) => s / 60);
    return `| ${name} | ${lasts.length} | ${round(median(lasts), 1)} | ${round(quantile(lasts, 0.1), 1)} to ${round(quantile(lasts, 0.9), 1)} |`;
  });
  return [
    "# Run pacing",
    "",
    "| Player and luck | Runs | Minutes, middle | One in ten below, above |",
    "|---|---|---|---|",
    ...sum,
    "",
    "## Out of bounds",
    "",
    `Bounds: ${DEAD_AIR_S} s still, ${FULL_SHARE * 100} % at the crowd limit, ${WAIT_S} s without a new part.`,
    "",
    ...(marks.length ? marks.map((l) => `- ${l}`) : ["- none"]),
    "",
    "## Every park, middle of all runs",
    "",
    ...lines,
    "",
    `${minutes} rows by the minute are in minutes-*.csv.`,
    "",
  ].join("\n");
}

function readSets(dir) {
  const sets = {};
  let minutes = 0;
  for (const file of readdirSync(dir)
    .filter((f) => f.endsWith(".csv"))
    .sort()) {
    const rows = parseCsv(readFileSync(path.join(dir, file), "utf8"));
    if (file.startsWith("stages-")) sets[file.slice(7, -4)] = rows;
    else if (file.startsWith("minutes-")) minutes += rows.length;
  }
  return { sets, minutes };
}

async function simulate(args, out) {
  const jobs = [];
  for (const policy of POLICIES)
    for (const luck of LUCKS)
      jobs.push(() =>
        start(
          [
            "--path",
            SKETCH,
            "--script",
            "res://tools/pace_sim.gd",
            "--",
            `--players=${path.resolve(args.players ?? PLAYERS)}`,
            `--policy=${policy}`,
            `--luck=${luck}`,
            `--seeds=1-${args.runs ?? 50}`,
            `--out=${out}`,
            ...PASSED_ON.filter((k) => args[k]).map((k) => `--${k}=${args[k]}`),
          ],
          `sim-${policy}-${luck}`,
          out,
        ),
      );
  const failed = await pool(jobs, Number(args.jobs ?? 4));
  if (failed.length) throw new Error(failed.join("\n"));
  return readSets(out);
}

async function logRuns(args, out) {
  const jobs = [];
  for (const seed of (args.seeds ?? "1,2,3,4").split(",").map(Number))
    for (const policy of args.policies?.split(",") ?? POLICIES) {
      const name = `${policy}-${seed}`;
      const pilot = args.pilot ?? PILOTS[(seed - 1) % PILOTS.length];
      jobs.push(() =>
        start(
          [
            "--fixed-fps",
            "90",
            "--path",
            SKETCH,
            "--script",
            "res://tools/pace_log.gd",
            "--",
            `--out=${path.join(out, name)}`,
            `--policy=${policy}`,
            `--seeds=${seed}`,
            `--pilot=${pilot}`,
            "--gate=1",
            "--warm-band=1",
            "--stage-limit=700",
            ...(policy === "completionist" ? ["--explore-by=300"] : []),
            ...PASSED_ON.filter((k) => args[k]).map((k) => `--${k}=${args[k]}`),
          ],
          name,
          out,
        ),
      );
    }
  const failed = await pool(jobs, Number(args.jobs ?? 4));
  for (const line of failed) console.error(line);
}

async function main(argv) {
  const args = Object.fromEntries(
    argv.map((a) => {
      const [key, ...value] = a.replace(/^--/, "").split("=");
      return [key, value.length ? value.join("=") : "1"];
    }),
  );
  const out = path.resolve(
    args.out ?? path.join(REPO_ROOT, "artifacts/local/pace", args.label ?? "week"),
  );
  mkdirSync(out, { recursive: true });
  if (args.log) return logRuns(args, out);
  const from = (dirs) =>
    dirs
      .split(",")
      .flatMap(logFiles)
      .map((f) => readRun(readFileSync(f, "utf8")));
  if (args.fit) {
    const file = path.resolve(args.players ?? PLAYERS);
    writeFileSync(file, `${JSON.stringify(fit(from(args.fit)), null, 2)}\n`);
    console.log(`pace-sim: wrote ${file}`);
    return undefined;
  }
  if (!existsSync(args.players ?? PLAYERS))
    throw new Error("no player model yet: --log, then --fit");
  const { sets, minutes } = await simulate(args, out);
  const text = report(sets, minutes);
  writeFileSync(path.join(out, "report.md"), text);
  console.log(text);
  if (args.check) {
    const real = {};
    for (const run of from(args.check))
      for (const s of Object.values(run.stages))
        if (s.beaten) (real[run.head.policy] ??= []).push(realStage(s, s.stage));
    const model = Object.fromEntries(
      POLICIES.map((p) => [p, (sets[`${p}-average`] ?? []).map(modelStage)]),
    );
    const checked = compare(real, model);
    writeFileSync(path.join(out, "check.md"), checked);
    console.log(checked);
  }
  return undefined;
}

if (isMain(import.meta.url))
  main(process.argv.slice(2)).catch((e) => {
    console.error(`pace-sim: ${e.message}`);
    process.exitCode = 1;
  });
