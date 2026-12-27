#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { pixelSide } from "./asset-inspect.mjs";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";

const HELP = `Usage: npm run asset:preset -- <picture> ...

Sets how Godot imports a picture that goes on something in the world. Import once first, so that Godot has
written <picture>.import. Then import again, and commit the .import file with the picture.

  colour, roughness, masks   BPTC, with smaller steps for the distance
  bump maps                  RGTC: as good in the same memory, and packed in no time. The name says it is one:
                             _n, _normal
                             Not when its shader reads all three numbers itself (water_tube, hole_rock, dev_paint)
  measurements in a picture  leave them alone: heights, distances and edges that a shader reads as numbers bend

Before you export a model from Blender:
  1. Apply rotation and scale (Ctrl+A). A scaled part moves its hit shape and its detail steps.
  2. Stay under the limit of its class in assets/asset_budgets.json: triangles, vertices, draws.
  3. Join what always moves together. Every material on every part is one draw.
  4. Above 2,000 triangles, make smaller steps for the distance: _lod1 and _lod2.
  5. A hit shape is a part named <name>-col: a box or a few flat faces, at most 0.4 m from what is drawn.
     Never use the drawn mesh for it.
  6. Give a picture the size it needs: about 100 pixels a metre, 500 for what stands before the lens.
     Share one picture between models and link it. A picture packed into three files is loaded three times.
  7. Export .glb with +Y up and only what is selected, without cameras and lights.
  8. Add its row in assets/registry.d with the script that loads it, then run npm run sketch:lint.`;

const BUMP = /_(n|normal)\.\w+$/;

export const isBump = (file) => BUMP.test(file);

export function preset(file) {
  return {
    "compress/mode": "2",
    "compress/high_quality": String(!isBump(file)),
    "compress/normal_map": isBump(file) ? "1" : "2",
    "mipmaps/generate": "true",
    "detect_3d/compress_to": "0",
  };
}

export function withPreset(text, file) {
  let out = text;
  for (const [key, value] of Object.entries(preset(file))) {
    const line = new RegExp(`^${key}=.*$`, "m");
    if (!line.test(out)) throw new Error(`${file}.import has no ${key}. Is it a texture?`);
    out = out.replace(line, `${key}=${value}`);
  }
  return out;
}

export function sideOf(sidecar) {
  const picture = sidecar.replace(/\.import$/, "");
  return existsSync(picture) ? pixelSide(readFileSync(picture)) : 0;
}

function ignored(file) {
  try {
    execFileSync("git", ["check-ignore", "-q", file], { cwd: REPO_ROOT });
    return true;
  } catch {
    return false;
  }
}

function main() {
  const { positionals, values } = parseCliArgs(process.argv.slice(2), {
    flags: ["help"],
    allowPositionals: true,
  });
  if (values.help || !positionals.length) return console.log(HELP);
  for (const file of positionals) {
    const sidecar = `${path.resolve(file)}.import`;
    if (!existsSync(sidecar)) throw new Error(`${file}.import is not there: import once first`);
    writeFileSync(sidecar, withPreset(readFileSync(sidecar, "utf8"), file));
    console.log(`${file}: ${isBump(file) ? "bump map, RGTC" : "BPTC"}`);
    if (ignored(sidecar))
      console.log(
        `  git ignores ${file}.import. Add a line for it to sketches/core-loop/.gitignore`,
      );
  }
}

if (isMain(import.meta.url)) {
  try {
    main();
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
