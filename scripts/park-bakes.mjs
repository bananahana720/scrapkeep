import { spawn } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";

const HELP = `Keeps every park's baked maps in step with its layout file.

  node scripts/park-bakes.mjs            list the parks whose maps are out of date
  node scripts/park-bakes.mjs --write    rebuild those maps, and only those

  --map park_dam     look at one park only (repeatable)
  --sketch-dir DIR   the Godot project (default sketches/core-loop)

Editing a park's layout file makes all three of its maps out of date. Editing a
file named in a bake tool's TOOL_FILES makes that map out of date in every park.`;

// In the order they must run: the graph and the region maps are both made from the bake.
const STAGES = [
  { tool: "park_bake", meta: "bake.json", hashes: { park_sha256: "layout" } },
  {
    tool: "park_graph",
    meta: "graph.json",
    hashes: { park_sha256: "layout", bake_sha256: "bake.json", graph_sha256: "graph.bin" },
  },
  {
    tool: "park_region_bake",
    meta: "terrain3d_bake.json",
    hashes: { park_sha256: "layout", bake_json_sha256: "bake.json" },
  },
];

const sha256 = (...buffers) => {
  const hash = createHash("sha256");
  for (const buffer of buffers) hash.update(buffer);
  return hash.digest("hex");
};

const fileSha = (file) => (existsSync(file) ? sha256(readFileSync(file)) : "missing");

function toolSha(sketchDir, tool) {
  const source = readFileSync(path.join(sketchDir, "tools", `${tool}.gd`), "utf8");
  const list = source.match(/^const TOOL_FILES := \[([\s\S]*?)\]/m);
  if (!list) throw new Error(`tools/${tool}.gd has no TOOL_FILES list`);
  const files = [...list[1].matchAll(/"res:\/\/([^"]+)"/g)].map((match) => match[1]);
  return sha256(...files.map((file) => readFileSync(path.join(sketchDir, file))));
}

export function parkIds(sketchDir) {
  const layouts = path.join(sketchDir, "src", "world", "park");
  if (!existsSync(layouts)) return [];
  return readdirSync(layouts)
    .filter((name) => /^park_\w+\.json$/.test(name))
    .map((name) => name.slice(0, -".json".length))
    .sort();
}

export function staleMaps(sketchDir, ids = parkIds(sketchDir)) {
  if (ids.length === 0) return [];
  const tools = Object.fromEntries(STAGES.map(({ tool }) => [tool, toolSha(sketchDir, tool)]));
  const stale = [];
  for (const id of ids) {
    const layout = path.join(sketchDir, "src", "world", "park", `${id}.json`);
    const dir = path.join(sketchDir, "assets", "park", id);
    let rebuildRest = false;
    for (const { tool, meta, hashes } of STAGES) {
      const metaFile = path.join(dir, meta);
      const info = existsSync(metaFile) ? JSON.parse(readFileSync(metaFile, "utf8")) : null;
      const reasons = [];
      if (!info) reasons.push(`${meta} is missing`);
      else {
        for (const [key, name] of Object.entries(hashes)) {
          if (info[key] !== fileSha(name === "layout" ? layout : path.join(dir, name)))
            reasons.push(`${name === "layout" ? `${id}.json` : name} changed`);
        }
        if (info.tool_sha256 !== tools[tool])
          reasons.push(`tools/${tool}.gd or a file it uses changed`);
        for (const [name, want] of Object.entries(info.files ?? {})) {
          if (fileSha(path.join(dir, name)) !== want)
            reasons.push(`${name} does not match ${meta}`);
        }
      }
      if (rebuildRest && reasons.length === 0) reasons.push("the bake before it is rebuilt");
      if (reasons.length > 0) stale.push({ id, tool, meta, reasons });
      if (tool === "park_bake" && reasons.length > 0) rebuildRest = true;
    }
  }
  return stale;
}

function runTool(sketchDir, tool, id, home) {
  const env = { ...process.env };
  for (const name of ["DATA", "CONFIG", "CACHE"])
    env[`XDG_${name}_HOME`] = path.join(home, name.toLowerCase());
  return new Promise((resolve) => {
    const log = [];
    const child = spawn(
      process.env.GODOT ?? "godot",
      [
        "--headless",
        "--audio-driver",
        "Dummy",
        "--path",
        sketchDir,
        "--script",
        `res://tools/${tool}.gd`,
      ].concat(["--", `--map=${id}`]),
      { env, stdio: ["ignore", "pipe", "pipe"] },
    );
    child.stdout.on("data", (chunk) => log.push(chunk));
    child.stderr.on("data", (chunk) => log.push(chunk));
    child.on("error", (error) => resolve({ code: 1, log: String(error) }));
    child.on("close", (code) => resolve({ code: code ?? 1, log: Buffer.concat(log).toString() }));
  });
}

async function rebuildPark(sketchDir, id, tools) {
  const home = mkdtempSync(path.join(tmpdir(), "park-bakes-"));
  try {
    for (const tool of tools) {
      const started = Date.now();
      const { code, log } = await runTool(sketchDir, tool, id, home);
      console.log(`${id} ${tool} exit ${code}, ${((Date.now() - started) / 1000).toFixed(1)} s`);
      if (code !== 0) {
        console.error(log.trim().split("\n").slice(-12).join("\n"));
        return false;
      }
    }
    return true;
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
}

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
  if (values.write && !(await rebuild(sketchDir, ids))) process.exit(1);
  const stale = staleMaps(sketchDir, ids);
  for (const { id, tool, reasons } of stale) console.log(`${id} ${tool}: ${reasons.join(", ")}`);
  console.log(
    stale.length === 0
      ? `park maps are up to date (${ids.length} parks)`
      : `${stale.length} park maps are out of date; run npm run park:bake`,
  );
  process.exit(stale.length === 0 ? 0 : 1);
}

if (isMain(import.meta.url)) await main();
