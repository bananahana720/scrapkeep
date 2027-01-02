#!/usr/bin/env node
import { once } from "node:events";
import { existsSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { setTimeout as pause } from "node:timers/promises";
import { parseArgs } from "node:util";

import { isMain } from "./lib/cli.mjs";
import { launch } from "./lib/play-runtime.mjs";
import { settleState } from "./lib/run-state.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

const usage = `node scripts/look-walk.mjs <new folder> --stage=1..6|--camp [--every=90] [--at="x,z;x,z,heading"] [--turns=0,115] [--jitter=4] [--travel=4] [--hud] [--size=2560x1440] [--stay=600] [--tour="home 7; snap"] [--pilot=pylon_engineer] [--ball-look=forged]
node scripts/look-walk.mjs <same folder> --do="reload res://a.gdshaderinc; snap 0 3"
A walk that ended well removes <new folder>/state; --keep-state, an error or a script error keeps it.
Draws the park through the chase camera at stops along the road to its Warden. --at names the places instead. --jitter=4 draws fractional shifts every fourth stop. --travel=4 adds millimetre probes and a 30 m pass every fourth stop. Use scripts/flicker.py to measure.
--census=4 counts at each stop, in that many directions, what is drawn and what of it leaves no pixel (census.json); --overdraw adds the overdraw view, --cover compares with what stands behind rock left out.
--tour gives the orders up front, for a machine that cannot be talked to: in Camp they run on the way, elsewhere after the stops. A ride runs on a clock of 60 pictures a second.
--stay keeps the game open until no order came for that many seconds. Orders: reload <res path>, dress <script path ...>, global <name> <value>, image <name> <file>, at <x> <z> [heading], snap [stop ...], view <x> <metres above ground> <z> <heading> <pitch> [fov] [frames in a row], break <door or kicker id> <speed x> <y> <z> <view numbers>, run <script> [word ...], what <x> <y> [probe id] [half-metre step], cost <node name>..., hide <node name>..., show <node name>..., lens, roll <x> <z> <heading> [1 wall on the left, -1 on the right] [frames], ride <name> <seconds> <speed> <x> <z>... [at=<second>:<console line>], console <line>, wait <seconds>, quit.`;

export function toolArgs(argv) {
  const { values, positionals } = parseArgs({
    args: argv,
    allowPositionals: true,
    options: {
      stage: { type: "string" },
      every: { type: "string" },
      at: { type: "string" },
      turns: { type: "string" },
      jitter: { type: "string" },
      travel: { type: "string" },
      hud: { type: "boolean" },
      size: { type: "string", default: "2560x1440" },
      stay: { type: "string" },
      pilot: { type: "string" },
      "ball-look": { type: "string" },
      do: { type: "string" },
      camp: { type: "boolean" },
      census: { type: "string" },
      overdraw: { type: "boolean" },
      cover: { type: "boolean" },
      tour: { type: "string" },
      "keep-state": { type: "boolean" },
    },
  });
  delete values["keep-state"];
  if (positionals.length !== 1) throw new Error(usage);
  const out = path.resolve(positionals[0]);
  if (values.do) return { out, orders: values.do.split(/[;\n]/).map((line) => line.trim()) };
  if (!values.camp && !/^[1-6]$/.test(values.stage ?? "")) throw new Error(usage);
  const game = Object.entries(values).map(([key, value]) =>
    value === true ? `--${key}` : `--${key}=${value}`,
  );
  const clock = /(^|;)\s*ride /.test(values.tour ?? "") ? ["--fixed-fps", "60"] : [];
  const tool = values.camp ? "camp_look" : values.census ? "unseen_census" : "look_walk";
  const engine = [...clock, "--script", `res://tools/${tool}.gd`];
  return { out, size: values.size, engine, game: [...game, `--out=${out}`] };
}

async function hand(out, orders) {
  const answer = path.join(out, "done.txt");
  rmSync(answer, { force: true });
  writeFileSync(path.join(out, "do.txt.part"), `${orders.filter(Boolean).join("\n")}\n`);
  renameSync(path.join(out, "do.txt.part"), path.join(out, "do.txt"));
  for (let waited = 0; !existsSync(answer); waited += 0.2) {
    if (waited > 240) throw new Error(`no game answers in ${out}, start one with --stay`);
    await pause(200);
  }
  const text = readFileSync(answer, "utf8");
  console.log(text.trim());
  return /^failed/m.test(text) ? 1 : 0;
}

async function main(argv) {
  const { out, size, engine, game, orders } = toolArgs(argv);
  if (orders) return hand(out, orders);
  await enterQueue({ cores: CORES.drawn, kind: "drawn", label: "look-walk" });
  let child;
  const stop = () => {
    try {
      process.kill(-child.pid, "SIGTERM");
    } catch {}
    process.exit(143);
  };
  process.on("SIGTERM", stop);
  process.on("SIGINT", stop);
  process.on("SIGHUP", stop);
  child = launch(out, { size, engine, game });
  if (child.spawnargs.includes("opengl3"))
    console.warn(
      "OpenGL picture: good for shapes and places, not for brightness, colour, soft edges or contact shadows.",
    );
  const [code] = await once(child, "exit");
  const log = readFileSync(path.join(out, "play.log"), "utf8");
  const done = log.split("\n").filter((line) => /look_walk|SCRIPT ERROR/.test(line));
  console.log(done.slice(-6).join("\n"));
  const walked = /look_walk: \d+ stops/.test(log);
  settleState(path.join(out, "state"), { ok: walked && code === 0, text: log });
  return walked ? 0 : 1;
}

if (isMain(import.meta.url)) process.exit(await main(process.argv.slice(2)));
