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

It opens one small hidden picture, so run it through the drawing queue. The time limit grows with the number of
shaders; a shader it did not get to is reported as stopped by the limit. sketch:lint finds the
commonest cause without a graphics card, see scripts/source-names.mjs.`;

const SKETCH = path.join(REPO_ROOT, "sketches/core-loop");

export function waterShaders(rels, read) {
  return rels
    .filter(
      (rel) =>
        rel.endsWith(".gdshader") &&
        /#include\s+"[^"]*water[^"]*"/.test(read(rel)),
    )
    .map((rel) => `res://${rel}`);
}

export const timeLimitSeconds = (count) => 120 + 6 * count;

export function judge(log, paths, stoppedAt) {
  const parts = log.split(/^shader_check: (.*)$/m);
  const refused = [];
  const unreached = [];
  for (const shader of paths) {
    const at = parts.indexOf(shader);
    if (at < 0) {
      unreached.push(
        `${shader}: ${stoppedAt ? `not reached, stopped by the time limit of ${stoppedAt} s` : "was never drawn"}`,
      );
      continue;
    }
    const { errors, first } = renderErrors(parts[at - 1]);
    if (errors)
      refused.push(
        `${shader}: ${parts[at - 1].match(/^ERROR: \d+:\d+: .*$/m)?.[0] ?? first}`,
      );
  }
  return [...refused, ...unreached];
}

async function main(argv) {
  const { values, positionals } = parseCliArgs(argv, {
    flags: ["help"],
    allowPositionals: true,
  });
  if (values.help) {
    console.log(HELP);
    return 0;
  }
  const paths = positionals.length
    ? positionals
    : waterShaders(sketchSources(SKETCH), (rel) =>
        readFileSync(path.join(SKETCH, rel), "utf8"),
      );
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
  const limit = timeLimitSeconds(paths.length);
  let stopped = false;
  const stop = setTimeout(() => {
    stopped = true;
    process.kill(-child.pid, "SIGTERM");
  }, limit * 1000);
  const [code] = await once(child, "exit");
  clearTimeout(stop);
  const file = path.join(out, "play.log");
  const lines = judge(
    readFileSync(file, "utf8"),
    paths,
    stopped ? limit : null,
  );
  const bad = lines.length;
  for (const line of lines) console.log(line);
  console.log(
    `shader-check: ${paths.length - bad} of ${paths.length} shaders compile${bad ? `, see ${file}` : ""}`,
  );
  settleState(path.join(out, "state"), {
    ok: code === 0 && !bad,
    logs: [file],
  });
  return bad ? 1 : 0;
}

if (isMain(import.meta.url)) process.exit(await main(process.argv.slice(2)));
