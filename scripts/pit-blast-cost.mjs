import { existsSync, mkdirSync, readFileSync } from "node:fs";
import { once } from "node:events";
import path from "node:path";
import { isMain, parseCliArgs, REPO_ROOT } from "./lib/cli.mjs";
import { launch } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { brokeHere } from "./pit-blast-rides.mjs";

const ROWS = 13;
const TIME_LIMIT_MS = 20 * 60 * 1000;
const HELP = `Measures what the Pit's blast costs per frame at 1600x900, in real time and without vsync.

  node scripts/pit-blast-cost.mjs [--name NAME] [--cold]

Prints the frames of the fall with the dust and without it, and what the first
red lane, the first rock and the first dust took and had the graphics card make.
Let nothing else draw meanwhile. The log goes to artifacts/local/pit-blast/<name> (default: cost).
--cold starts with no compiled shaders, as a player's first start does; it needs a new NAME.`;

async function main() {
  if (process.argv.includes("--help")) return console.log(HELP);
  const { values } = parseCliArgs(process.argv.slice(2), {
    flags: ["cold"],
    values: ["name"],
    multi: [],
  });
  const name = values.name ?? "cost";
  if (!/^[\w-]+$/.test(name)) throw new Error("--name takes letters, digits, - and _");
  const home = path.join(REPO_ROOT, "artifacts", "local", "pit-blast", name);
  const shaders = values.cold ? path.join(home, "shaders") : undefined;
  if (shaders && existsSync(shaders)) throw new Error("--cold needs a new --name");
  await enterQueue({ cores: CORES.timing, kind: "timing", label: "pit-blast-cost" });
  mkdirSync(home, { recursive: true });
  const child = launch(home, {
    size: "1600x900",
    engine: ["--disable-vsync", "--script", "res://tools/pit_blast_cost.gd"],
    game: [],
    shaders,
  });
  const read = () => readFileSync(path.join(home, "play.log"), "utf8");
  const until = Date.now() + TIME_LIMIT_MS;
  const watch = setInterval(() => {
    if (Date.now() > until || brokeHere(read())) child.kill("SIGKILL");
  }, 2000);
  const [code] = await once(child, "exit");
  clearInterval(watch);
  const rows = read()
    .split("\n")
    .filter((line) => line.startsWith("| "));
  for (const line of rows) console.log(line.slice(2));
  if (code !== 0 || rows.length !== ROWS) {
    console.log(read().trimEnd().split("\n").slice(-20).join("\n"));
    throw new Error(`stopped early, exit ${code}`);
  }
}

if (isMain(import.meta.url)) {
  main().catch((error) => {
    console.error(`pit-blast-cost: ${error.message}`);
    process.exit(1);
  });
}
