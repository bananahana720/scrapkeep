// node same-fault.mjs <checkout> <folder> series [starts per engine=300]: usual starts, nothing late on purpose. For a Mac whose
// card is late by itself, in the first park and in the pit by turns. Started again with the same folder it goes on where it
// stopped. At the end every start whose picture or speed is unlike the others is named, with what it lost.
// node same-fault.mjs <checkout> <new folder> [late starts per place and engine=5]
// Asks one question: does a late card damage the start of the real game with Godot as it is, and not with the mended one?
// The checkout is 6fe5bae2ec, where damaged starts were seen, before the game got a way round them. In each start the card is
// late at one place, in the same picture as everything sent there. The game then reads every model and picture back from the
// card. What is the same in all starts without a late card is the yardstick; whatever differs from it in a late start is lost.
import { spawn } from "node:child_process";
import {
  appendFileSync,
  closeSync,
  existsSync,
  mkdirSync,
  openSync,
  readFileSync,
  rmSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";

// What at least nine in ten of the starts hold, and how often: sum of the content -> [times, name].
export function yardstick(starts) {
  const rows = new Map();
  for (const held of starts) {
    const sums = new Map();
    for (const [kind, sum, name] of held) {
      const row = sums.get(sum) ?? [0, `${kind} ${name}`];
      row[0] += 1;
      sums.set(sum, row);
    }
    for (const [sum, [times, name]] of sums) {
      const row = rows.get(sum) ?? { times: [], name };
      row.times.push(times);
      rows.set(sum, row);
    }
  }
  const same = new Map();
  for (const [sum, { times, name }] of rows)
    if (times.length >= starts.length * 0.9) {
      times.sort((a, b) => a - b);
      same.set(sum, [times[Math.floor((times.length - 1) * 0.1)], name]);
    }
  return same;
}

// Spoiled: the thing is there, but with content that no other start gave it. Absent: nothing of that name has other content, so
// it was perhaps never made in this start. Only the first is a loss.
export function lost(same, held) {
  const has = new Map();
  const odd = new Set();
  for (const [kind, sum, name] of held) {
    has.set(sum, (has.get(sum) ?? 0) + 1);
    if (!same.has(sum)) odd.add(`${kind} ${name}`);
  }
  const spoiled = [];
  const absent = [];
  for (const [sum, [times, name]] of same)
    for (let i = has.get(sum) ?? 0; i < times; i++) (odd.has(name) ? spoiled : absent).push(name);
  return { spoiled, absent };
}

// Where in the game each wait ran out: the first line of the game's own code below the error.
export function waitPlaces(text) {
  return text
    .split("timeout waiting for fence")
    .slice(1)
    .map((after) => {
      const head = after.slice(0, 1500).split("\nERROR")[0];
      return /\[0\] (\S+ \(\S+\))/.exec(head)?.[1] ?? "outside the game's code";
    });
}

const middle = (list) => list.toSorted((a, b) => a - b)[Math.floor(list.length / 2)];

// What is unlike the middle of all starts of the same park: speed, light, black part, and the work the card was given.
export function unlike(run, peers) {
  const at = (pick) => middle(peers.map(pick).filter((value) => value !== undefined));
  const out = [];
  const frame = at((one) => one.frame);
  if (run.frame < frame * 0.75 || run.frame > frame * 1.5)
    out.push(`frame_ms ${run.frame} for ${frame}`);
  for (const name of ["start", "start-again", "start-unlit"]) {
    const look = run.looks[name];
    if (!look) continue;
    const light = at((one) => one.looks[name]?.[0]);
    const black = at((one) => one.looks[name]?.[1]);
    const triangles = at((one) => one.looks[name]?.[3]);
    if (Math.abs(look[0] - light) > light * 0.2) out.push(`${name} light ${look[0]} for ${light}`);
    if (Math.abs(look[1] - black) > 0.1) out.push(`${name} black ${look[1]} for ${black}`);
    if (Math.abs(look[3] - triangles) > triangles * 0.2)
      out.push(`${name} triangles ${look[3]} for ${triangles}`);
  }
  return out;
}

async function main() {
  const series = process.argv[4] === "series";
  const [treeArg, outArg, timesArg = series ? "300" : "5"] = process.argv
    .slice(2)
    .filter((word) => word !== "series");
  if (!treeArg || !outArg)
    throw new Error(
      "node same-fault.mjs <checkout> <new folder> [late starts per place and engine]",
    );
  if (process.platform !== "darwin") throw new Error("this command is for a Mac");
  const tree = path.resolve(treeArg);
  const out = path.resolve(outArg);
  const here = import.meta.dirname;
  const use = (file) => import(path.join(tree, "scripts", file));
  const { buildGodotLaunchSpec } = await use("dev-console.mjs");
  const { buildGodotStateEnv, ensureGodotStateDirs } = await use("lib/godot-runtime.mjs");
  const { claimState } = await use("lib/run-state.mjs");
  const { shareShaders } = await use("lib/play-runtime.mjs");
  mkdirSync(out, { recursive: series });
  const engines = path.join(os.homedir(), ".cache/scrapkeep-engine/mac");
  const ENGINES = { asitis: "godot-as-it-is", mended: "godot-mended" };
  const say = (line) => {
    console.log(line);
    appendFileSync(path.join(out, "results.txt"), line + "\n");
  };
  for (const sig of ["SIGINT", "SIGTERM"]) process.on(sig, () => process.exit(143));

  async function start(name, driver, late, stage = 1) {
    const dir = path.join(out, name);
    if (series) {
      if (existsSync(path.join(dir, "held.json"))) return answer(name, driver, late, 0, false);
      rmSync(dir, { recursive: true, force: true });
    }
    mkdirSync(dir);
    claimState(path.join(dir, "state"));
    const env = buildGodotStateEnv(path.join(dir, "state"));
    ensureGodotStateDirs(env);
    shareShaders(dir, env, path.join(out, `shaders-${driver}`));
    env.LATE_CARD = path.join(here, "../proof/late_card.gd");
    const spec = buildGodotLaunchSpec({
      godotBin: path.join(engines, ENGINES[driver]),
      sketchDir: path.join(tree, "sketches/core-loop"),
      mode: "drawn",
      size: "1280x720",
      engineArgs: ["--disable-vsync", "--script", path.join(here, "same_fault.gd")],
      userArgs: [
        `--stage=${stage}`,
        "--every=100000",
        "--turns=0",
        "--size=1280x720",
        `--out=${dir}`,
        `--late=${late}`,
      ],
    });
    const file = path.join(dir, "play.log");
    const log = openSync(file, "w");
    const child = spawn(spec.command, spec.args, {
      env,
      detached: true,
      cwd: tree,
      stdio: ["ignore", log, log],
    });
    closeSync(log);
    const stop = () => {
      try {
        process.kill(-child.pid, "SIGKILL");
      } catch {}
    };
    process.once("exit", stop);
    let hung = false;
    const end = setTimeout(() => {
      hung = true;
      stop();
    }, 300000);
    const code = await new Promise((done) => child.on("exit", done));
    clearTimeout(end);
    process.off("exit", stop);
    rmSync(path.join(dir, "state"), { recursive: true, force: true });
    return answer(name, driver, late, code, hung);
  }

  function answer(name, driver, late, code, hung) {
    const dir = path.join(out, name);
    const text = readFileSync(path.join(dir, "play.log"), "utf8");
    const held = path.join(dir, "held.json");
    return {
      name,
      driver,
      late,
      code,
      hung,
      held: existsSync(held) ? JSON.parse(readFileSync(held, "utf8")) : null,
      waits: (text.match(/timeout waiting for fence/g) ?? []).length,
      times: +(/LATE (\d+) times/.exec(text)?.[1] ?? 0),
      frame: +(/FRAME_MS ([\d.]+)/.exec(text)?.[1] ?? 0),
      misread: +(/MISREAD (\d+)/.exec(text)?.[1] ?? 0),
      looks: Object.fromEntries(
        [...text.matchAll(/^LOOK (\S+) light=(\S+) black=(\S+) draws=(\d+) triangles=(\d+)/gm)].map(
          (m) => [m[1], m.slice(2).map(Number)],
        ),
      ),
      places: waitPlaces(text),
      unsteady: /MISREAD \d+ (.*)/.exec(text)?.[1] ?? "",
      failed: (text.match(/Metal command buffer failed/g) ?? []).length,
    };
  }

  function judge(run, same, sums) {
    const row = (sums[`${run.stage ? `stage ${run.stage}` : run.late} ${run.driver}`] ??= {
      starts: 0,
      damaged: 0,
      absent: 0,
      without: 0,
      waited: 0,
    });
    if (!run.held || run.failed > 0 || (run.late !== "none" && run.times === 0)) {
      row.without++;
      say(
        `NO ANSWER ${run.name} exit=${run.code} hung=${run.hung} late=${run.times} card_failed=${run.failed}`,
      );
      return;
    }
    const gone = lost(same, run.held);
    row.starts++;
    row.waited += run.waits > 0;
    row.damaged += gone.spoiled.length > 0;
    row.absent += gone.absent.length > 0;
    say(
      `START ${run.name} spoiled=${gone.spoiled.length} absent=${gone.absent.length} waits=${run.waits} misread=${run.misread} frame_ms=${run.frame} late=${run.times}${gone.spoiled.length ? ": " + gone.spoiled.slice(0, 12).join(", ") : ""}${gone.absent.length ? "; absent: " + gone.absent.slice(0, 4).join(", ") : ""}`,
    );
  }

  function total(sums) {
    for (const [name, row] of Object.entries(sums))
      say(
        `SUM ${name}: ${row.damaged} of ${row.starts} starts with something spoiled, ${row.absent} with something absent, ${row.waited} where a wait ran out, ${row.without} without an answer`,
      );
  }

  if (series) {
    const runs = [];
    for (let i = 1; i <= +timesArg; i++)
      for (const driver of i % 4 < 2 ? ["asitis", "mended"] : ["mended", "asitis"]) {
        const stage = i % 2 ? 1 : 3;
        const run = await start(
          `${driver}-${String(i).padStart(3, "0")}-stage${stage}`,
          driver,
          "none",
          stage,
        );
        run.stage = stage;
        say(
          `DONE ${run.name} held=${run.held?.length ?? "no answer"} waits=${run.waits} frame_ms=${run.frame} misread=${run.misread}`,
        );
        runs.push(run);
      }
    const sums = {};
    for (const stage of [1, 3]) {
      const here = runs.filter((run) => run.stage === stage);
      const good = here.filter((run) => run.held);
      if (good.length === 0) continue;
      const same = yardstick(good.map((run) => run.held));
      say(`YARDSTICK stage ${stage}: ${same.size} different contents`);
      for (const run of here) {
        judge(run, same, sums);
        const odd = run.held ? unlike(run, good) : [];
        const gone = run.held ? lost(same, run.held) : { spoiled: [], absent: [] };
        if (odd.length || gone.spoiled.length)
          say(
            `ODD ${run.name} lost ${gone.spoiled.length + gone.absent.length}; unlike the others: ${odd.join(", ") || "nothing"}; waits ran out at: ${run.places.join(", ") || "no place"}`,
          );
      }
    }
    total(sums);
    const places = {};
    for (const run of runs)
      for (const place of run.places)
        places[`${run.driver} ${place}`] = (places[`${run.driver} ${place}`] ?? 0) + 1;
    for (const [place, times] of Object.entries(places).toSorted((a, b) => b[1] - a[1]))
      say(`WAIT ${times} times: ${place}`);
    const live = new Set(runs.flatMap((run) => run.unsteady.split(", ").filter(Boolean)));
    say(`CHANGES BY ITSELF: ${[...live].slice(0, 20).join(", ") || "nothing"}`);
    return;
  }

  const plain = [];
  for (let i = 1; i <= 3; i++)
    for (const driver of ["asitis", "mended"]) {
      const run = await start(`usual-${driver}-${i}`, driver, "none");
      say(
        `USUAL ${run.name} held=${run.held?.length ?? "no answer"} waits=${run.waits} frame_ms=${run.frame}`,
      );
      // With the engine as it is, a start where a wait ran out by itself may be spoiled, so it is no yardstick.
      if (run.held && (driver === "mended" || run.waits === 0)) plain.push(run.held);
    }
  if (plain.length < 2)
    throw new Error("fewer than two usual starts to compare with, see their play.log");
  const same = yardstick(plain);
  say(`YARDSTICK ${same.size} different contents are the same in ${plain.length} usual starts`);
  const sums = {};
  for (let i = 1; i <= +timesArg; i++)
    for (const late of ["ground", "scene", "pilot"])
      for (const driver of i % 2 ? ["asitis", "mended"] : ["mended", "asitis"]) {
        const run = await start(`${late}-${driver}-${i}`, driver, late);
        judge(run, same, sums);
      }
  total(sums);
}

if (process.argv[1] && path.resolve(process.argv[1]) === import.meta.filename) await main();
