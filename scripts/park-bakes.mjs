import { spawn } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { buildGodotStateEnv, requireGodotBinary } from "./lib/godot-runtime.mjs";
import { measureLinings, offGround } from "./lib/linings.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

const HELP = `Keeps every park's baked maps in step with its layout file.

  node scripts/park-bakes.mjs            list the parks whose maps are out of date
  node scripts/park-bakes.mjs --write    rebuild those maps, and only those, then ask
                                         whether every place still has ground a ball can reach

  --map park_dam     look at one park only (repeatable)
  --sketch-dir DIR   the Godot project (default sketches/core-loop)

The drawn rock of the walls takes one to two minutes for a park.
Editing a park's layout file makes all of its maps out of date. Editing a
file named in a bake tool's TOOL_FILES makes that map out of date in every park.
A file in STAMP_FILES counts only for the parks that have a row with that stamp.`;

// quirk: only these parks split their squares along the better diagonal.
const CUT_PARKS = ["park_flume", "park_sinkhole"];

// quirk: these run in this order, because the graph and the region maps are made from the bake.
const STAGES = [
  { tool: "park_bake", meta: "bake.json", hashes: { park_sha256: "layout" } },
  {
    tool: "park_feet_bake",
    parks: ["park_sinkhole"],
    meta: "feet.json",
    hashes: { bake_json_sha256: "bake.json" },
  },
  {
    tool: "park_graph",
    meta: "graph.json",
    hashes: {
      park_sha256: "layout",
      bake_sha256: "bake.json",
      graph_sha256: "graph.bin",
    },
  },
  {
    tool: "park_region_bake",
    meta: "terrain3d_bake.json",
    hashes: { park_sha256: "layout", bake_json_sha256: "bake.json" },
  },
  {
    tool: "park_works",
    meta: "works.json",
    hashes: { park_sha256: "layout", bake_json_sha256: "bake.json" },
    needs: "works",
  },
  {
    tool: "park_split_bake",
    parks: CUT_PARKS,
    meta: "turned.json",
    hashes: { bake_json_sha256: "bake.json", lining_sha256: "lining_cover.bin" },
  },
  {
    tool: "park_cliff_bake",
    parks: ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"],
    meta: "cliffs.json",
    hashes: { park_sha256: "layout", bake_json_sha256: "bake.json", turned_sha256: "turned.bin" },
  },
  {
    tool: "park_flora_seat",
    parks: ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"],
    meta: "flora_seat.json",
    hashes: { park_sha256: "layout", cliffs_json_sha256: "cliffs.json" },
  },
];

// quirk: a park without turned.bin comes out of both tool versions the same to the byte, so its map stays good.
const SAME_UNCUT = {
  park_cliff_bake: [
    {
      was: "40a0aecfb8549481b60507a2637f3a6489d7908f53f008b2aa0c7186782443bd",
      now: "b4bda5ea827ea0591f715366792469a1edc98f4e212a20fb864e37613243359d",
    },
  ],
  // quirk: the second pair is the same change beside an older terrain.gd.
  park_flora_seat: [
    {
      was: "eef691c71283cb2c022b0df7a671bfaec56bf0158bb7744c772fad59f6affae7",
      now: "c8547fff5430111b7531f4c4bd4e688e497a1f0bf87dba053e704000ff26beef",
    },
    {
      was: "333fe87da0addaa493e0b8604739d1d72c749b1edc09208a139e85d3d964ed14",
      now: "ff397d40523fce2684b5bbe061bd9b6eefdf22b61246b33d9c53cf31a4e9b597",
    },
  ],
};

const PLACE_TESTS = [
  "park_schema_test",
  "park_sites_reachable_test",
  "park_ground_traps_test",
  "park_risk_sites_test",
  "ring_spots_test",
];

const sha256 = (...buffers) => {
  const hash = createHash("sha256");
  for (const buffer of buffers) hash.update(buffer);
  return hash.digest("hex");
};

const fileSha = (file) => (existsSync(file) ? sha256(readFileSync(file)) : "missing");

function toolFiles(sketchDir, tool) {
  const source = readFileSync(path.join(sketchDir, "tools", `${tool}.gd`), "utf8");
  const list = source.match(/^const TOOL_FILES := \[([\s\S]*?)\]/m);
  if (!list) throw new Error(`tools/${tool}.gd has no TOOL_FILES list`);
  const read = (file) => readFileSync(path.join(sketchDir, file));
  const byStamp = source.match(/^const STAMP_FILES := \{([\s\S]*?)\}/m)?.[1] ?? "";
  return {
    all: [...list[1].matchAll(/"res:\/\/([^"]+)"/g)].map((match) => read(match[1])),
    byStamp: [...byStamp.matchAll(/"(\w+)": "res:\/\/([^"]+)"/g)].map((match) => ({
      stamp: match[1],
      text: read(match[2]),
    })),
  };
}

function toolSha({ all, byStamp }, stamps) {
  return sha256(
    ...all,
    ...byStamp.filter(({ stamp }) => stamps.has(stamp)).map(({ text }) => text),
  );
}

// quirk: tools/park_feet_bake.gd keeps this width for a machine whose row names no size.
const MACHINE_M = 16;

// quirk: tools/park_feet_bake.gd works out the same sum over the places of a park's machines.
function standsSha(sketchDir, id, workMachineMaps = null) {
  const file = path.join(sketchDir, "src", "world", "park", "props", `${id}.json`);
  const props = existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : {};
  const { templates: _templates, litter: _litter, ...stands } = props;
  let machines;
  if (workMachineMaps !== null) {
    machines = workMachineMaps[id] ?? [];
  } else {
    const works = path.join(sketchDir, "src", "presentation", "work_machine_rows.json");
    machines = existsSync(works) ? (JSON.parse(readFileSync(works, "utf8")).maps[id] ?? []) : [];
  }
  stands.work_machines = machines.map(({ at }) => ({ at, size: [MACHINE_M, 0, MACHINE_M] }));
  const cm = [];
  const collect = (what) => {
    if (what === null || typeof what !== "object") return;
    if (Array.isArray(what.at))
      for (const value of [...what.at, ...(what.size ?? []), what.yaw_deg ?? 0])
        if (typeof value === "number") cm.push(Math.floor(value * 100 + 0.5));
    Object.values(what).forEach(collect);
  };
  collect(stands);
  return sha256(cm.join(","));
}

export function parkIds(sketchDir) {
  const layouts = path.join(sketchDir, "src", "world", "park");
  if (!existsSync(layouts)) return [];
  return readdirSync(layouts)
    .filter((name) => /^park_\w+\.json$/.test(name))
    .map((name) => name.slice(0, -".json".length))
    .sort();
}

export function staleMaps(sketchDir, ids = parkIds(sketchDir), sameUncut = SAME_UNCUT) {
  if (ids.length === 0) return [];
  const tools = {};
  const stale = [];
  const hashed = new Map();
  const shaOnce = (file) => {
    if (!hashed.has(file)) hashed.set(file, fileSha(file));
    return hashed.get(file);
  };
  let workMachineMaps = undefined;
  const getWorkMachineMaps = () => {
    if (workMachineMaps === undefined) {
      const works = path.join(sketchDir, "src", "presentation", "work_machine_rows.json");
      workMachineMaps = existsSync(works) ? JSON.parse(readFileSync(works, "utf8")).maps : {};
    }
    return workMachineMaps;
  };
  for (const id of ids) {
    const layout = path.join(sketchDir, "src", "world", "park", `${id}.json`);
    const dir = path.join(sketchDir, "assets", "park", id);
    const park = JSON.parse(readFileSync(layout, "utf8"));
    const stamps = new Set((park.park_rows ?? []).map((row) => row.stamp));
    const isUncut = !CUT_PARKS.includes(id) && !existsSync(path.join(dir, "turned.bin"));
    let rebuildRest = false;
    let rebuildFlora = false;
    let rebuildCliffs = false;
    for (const { tool, meta, hashes, needs, parks = [id] } of STAGES) {
      if (!parks.includes(id)) continue;
      if (needs && !(needs in park)) continue;
      tools[tool] ??= toolFiles(sketchDir, tool);
      const metaFile = path.join(dir, meta);
      const info = existsSync(metaFile) ? JSON.parse(readFileSync(metaFile, "utf8")) : null;
      const reasons = [];
      if (!info) reasons.push(`${meta} is missing`);
      else {
        const now = toolSha(tools[tool], stamps);
        const same = (sameUncut[tool] ?? []).some(
          (pair) => info.tool_sha256 === pair.was && now === pair.now,
        );
        const keepsOld = isUncut && same;
        for (const [key, name] of Object.entries(hashes)) {
          if (keepsOld && name === "turned.bin") continue;
          if (info[key] !== shaOnce(name === "layout" ? layout : path.join(dir, name)))
            reasons.push(`${name === "layout" ? `${id}.json` : name} changed`);
        }
        if (info.tool_sha256 !== now && !keepsOld)
          reasons.push(`tools/${tool}.gd or a file it uses changed`);
        if (
          tool === "park_feet_bake" &&
          info.stands_sha256 !== standsSha(sketchDir, id, getWorkMachineMaps())
        )
          reasons.push(`a machine of props/${id}.json or work_machine_rows.json moved`);
        for (const [name, want] of Object.entries(info.files ?? {})) {
          if (shaOnce(path.join(dir, name)) !== want)
            reasons.push(`${name} does not match ${meta}`);
        }
      }
      if (rebuildRest && reasons.length === 0) reasons.push("the bake before it is rebuilt");
      if (rebuildCliffs && tool === "park_cliff_bake" && reasons.length === 0)
        reasons.push("turned.bin is rebuilt");
      if (rebuildFlora && tool === "park_flora_seat" && reasons.length === 0)
        reasons.push("cliffs.json is rebuilt");
      if (reasons.length > 0) stale.push({ id, tool, meta, reasons });
      if (["park_bake", "park_feet_bake"].includes(tool) && reasons.length > 0) rebuildRest = true;
      if (tool === "park_split_bake" && reasons.length > 0) rebuildCliffs = true;
      if (tool === "park_cliff_bake" && reasons.length > 0) rebuildFlora = true;
    }
  }
  return stale;
}

function runScript(godot, sketchDir, script, args, env) {
  return new Promise((resolve) => {
    const log = [];
    const child = spawn(
      godot,
      [
        ...["--headless", "--audio-driver", "Dummy", "--path", sketchDir],
        ...["--script", `res://${script}.gd`, "--", ...args],
      ],
      { env, stdio: ["ignore", "pipe", "pipe"] },
    );
    child.stdout.on("data", (chunk) => log.push(chunk));
    child.stderr.on("data", (chunk) => log.push(chunk));
    child.on("error", (error) => resolve({ code: 1, log: String(error) }));
    child.on("close", (code) => resolve({ code: code ?? 1, log: Buffer.concat(log).toString() }));
  });
}

async function withGodot(run) {
  const godot = requireGodotBinary();
  const home = mkdtempSync(path.join(tmpdir(), "park-bakes-"));
  try {
    const env = buildGodotStateEnv(home, { baseEnv: process.env });
    return await run(async (label, sketchDir, script, args) => {
      const started = Date.now();
      const { code, log } = await runScript(godot, sketchDir, script, args, env);
      console.log(`${label} exit ${code}, ${((Date.now() - started) / 1000).toFixed(1)} s`);
      return { code, lines: log.trim().split("\n") };
    });
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
}

const rebuildPark = (sketchDir, id, tools) =>
  withGodot(async (run) => {
    for (const tool of tools) {
      const { code, lines } = await run(`${id} ${tool}`, sketchDir, `tools/${tool}`, [
        `--map=${id}`,
      ]);
      if (code !== 0) {
        console.error(lines.slice(-12).join("\n"));
        return false;
      }
    }
    return true;
  });

const checkPlaces = (sketchDir) =>
  withGodot(async (run) => {
    let ok = true;
    for (const name of PLACE_TESTS) {
      const { code, lines } = await run(name, sketchDir, `tests/${name}`, []);
      if (code === 0) continue;
      ok = false;
      console.error(
        lines
          .filter((line) => !line.includes("-> PASS"))
          .slice(-14)
          .join("\n"),
      );
    }
    return ok;
  });

export async function rebuild(sketchDir, ids, { jobs = 3 } = {}) {
  const toolsByPark = new Map();
  for (const { id, tool } of staleMaps(sketchDir, ids))
    toolsByPark.set(id, [...(toolsByPark.get(id) ?? []), tool]);
  const queue = [...toolsByPark];
  let ok = true;
  const worker = async () => {
    for (let next = queue.shift(); next; next = queue.shift()) {
      ok = (await rebuildPark(sketchDir, ...next)) && ok;
    }
  };
  await Promise.all(Array.from({ length: Math.min(jobs, queue.length) }, worker));
  return ok;
}

async function main() {
  const { values } = parseCliArgs(process.argv.slice(2), {
    flags: ["help", "write"],
    values: ["sketch-dir"],
    multi: ["map"],
  });
  if (values.help) {
    console.log(HELP);
    return;
  }
  const sketchDir = path.resolve(
    values["sketch-dir"] ?? path.join(REPO_ROOT, "sketches", "core-loop"),
  );
  const known = parkIds(sketchDir);
  const ids = values.map.length > 0 ? values.map : known;
  for (const id of ids)
    if (!known.includes(id)) throw new Error(`no park called ${id}; have ${known.join(", ")}`);
  if (values.write && staleMaps(sketchDir, ids).length > 0) {
    await enterQueue({
      cores: CORES.headless,
      kind: "headless",
      label: "bake",
    });
    if (!(await rebuild(sketchDir, ids)) || !(await checkPlaces(sketchDir))) process.exit(1);
  }
  const stale = staleMaps(sketchDir, ids);
  for (const { id, tool, reasons } of stale) console.log(`${id} ${tool}: ${reasons.join(", ")}`);
  console.log(
    stale.length === 0
      ? `park maps are up to date (${ids.length} parks)`
      : `${stale.length} park maps are out of date; run npm run park:bake`,
  );
  const hung = offGround(measureLinings(sketchDir, ids));
  for (const { park, id, high, low } of hung)
    console.log(
      `${park} lining ${id}: ${high.toFixed(1)} m over to ${(-low).toFixed(1)} m under the new ground; build it again (lint L60)`,
    );
  process.exit(stale.length + hung.length === 0 ? 0 : 1);
}

if (isMain(import.meta.url)) await main();
