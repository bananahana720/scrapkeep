#!/usr/bin/env node
import { once } from "node:events";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { launch } from "./lib/play-runtime.mjs";
import { renderErrors } from "./lib/render-errors.mjs";
import { settleState } from "./lib/run-state.mjs";
import { sketchSources } from "./source-names.mjs";

const HELP = `Has the graphics card compile shaders of the game, and fails when it refuses one.

  node scripts/shader-check.mjs                        every water shader: all that read an include named water
  node scripts/shader-check.mjs res://a.gdshader ...   these

It opens one small hidden picture for a few seconds, so run it through the drawing queue. sketch:lint finds the
commonest cause without a graphics card, see scripts/source-names.mjs.`;

const SKETCH = path.join(REPO_ROOT, "sketches/core-loop");

export function waterShaders(rels, read) {
  return rels
    .filter((rel) => rel.endsWith(".gdshader") && /#include\s+"[^"]*water[^"]*"/.test(read(rel)))
    .map((rel) => `res://${rel}`);
}

async function main(argv) {
  const { values, positionals } = parseCliArgs(argv, { flags: ["help"], allowPositionals: true });
  if (values.help) {
    console.log(HELP);
    return 0;
  }
  const paths = positionals.length
    ? positionals
    : waterShaders(sketchSources(SKETCH), (rel) => readFileSync(path.join(SKETCH, rel), "utf8"));
  const missing = paths.filter(
    (file) => !existsSync(path.join(SKETCH, file.replace("res://", ""))),
  );
  if (missing.length) throw new Error(`no such shader: ${missing.join(", ")}`);
  const out = path.join(REPO_ROOT, "artifacts/local/shader-check");
  const child = launch(out, {
    size: "640x360",
    engine: ["--script", "res://tools/shader_check.gd"],
    game: paths,
  });
  const stop = setTimeout(() => process.kill(-child.pid, "SIGTERM"), 120_000);
  const [code] = await once(child, "exit");
  clearTimeout(stop);
  const file = path.join(out, "play.log");
  const log = readFileSync(file, "utf8");
  let bad = 0;
  const parts = log.split(/^shader_check: (.*)$/m);
  for (const shader of paths) {
    const at = parts.indexOf(shader);
    const { errors, first } = renderErrors(at < 0 ? "" : parts[at - 1]);
    if (at >= 0 && errors === 0) continue;
    bad++;
    console.log(
      `${shader}: ${at < 0 ? "was never drawn" : (parts[at - 1].match(/^ERROR: \d+:\d+: .*$/m)?.[0] ?? first)}`,
    );
  }
  console.log(
    `shader-check: ${paths.length - bad} of ${paths.length} shaders compile${bad ? `, see ${file}` : ""}`,
  );
  settleState(path.join(out, "state"), { ok: code === 0 && !bad, logs: [file] });
  return bad ? 1 : 0;
}

if (isMain(import.meta.url)) process.exit(await main(process.argv.slice(2)));
