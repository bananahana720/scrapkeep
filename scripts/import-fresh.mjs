#!/usr/bin/env node
import { createHash } from "node:crypto";
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";
import { gitLines } from "./lib/git.mjs";
import { DEFAULT_SKETCH } from "./import-stamp.mjs";

export const DID_NOT_RUN = 75;
const IMPORTED =
  /\.(png|jpe?g|webp|svg|glb|gltf|fbx|blend|obj|wav|ogg|mp3|ttf|otf|exr|hdr|bmp|tga)$/i;
// quirk: these import what they need before they run, or load scripts with stand-ins for assets.
const LOOKS_AFTER_ITSELF =
  /--import\b|import-stamp\.mjs["']?\s+["']?import\b|sketch-(fast|smoke)\.mjs|sketch:(fast|smoke|gate|load|ready)|\b(load-check|ready|play)\.mjs/;

export function unimported(root, sketch = DEFAULT_SKETCH) {
  const base = path.join(root, sketch);
  const files = gitLines(["ls-files", "--", sketch], { cwd: root });
  const shut = files
    .filter((file) => file.endsWith("/.gdignore"))
    .map((file) => `${path.posix.dirname(file)}/`);
  const assets = files.filter(
    (file) =>
      IMPORTED.test(file) &&
      !shut.some((folder) => file.startsWith(folder)) &&
      existsSync(path.join(root, file)),
  );
  const store = path.join(base, ".godot", "imported");
  // quirk: Godot names an imported copy <file name>-<md5 of its res:// path>.<ending>.
  const copies = new Set(
    existsSync(store)
      ? readdirSync(store).flatMap((name) => /-([0-9a-f]{32})[.-]/.exec(name)?.[1] ?? [])
      : [],
  );
  return assets.filter((file) => {
    const res = `res://${file.slice(sketch.length + 1)}`;
    if (copies.has(createHash("md5").update(res).digest("hex"))) return false;
    const side = path.join(root, `${file}.import`);
    return !(existsSync(side) && /importer="(keep|skip)"/.test(readFileSync(side, "utf8")));
  });
}

export function looksAfterItself(command) {
  const scripts = command
    .filter((word) => word.endsWith(".sh") && existsSync(word) && statSync(word).isFile())
    .map((word) => readFileSync(word, "utf8"));
  return LOOKS_AFTER_ITSELF.test([command.join(" "), ...scripts].join("\n"));
}

export function refusal(root, command, sketch = DEFAULT_SKETCH) {
  if (!existsSync(path.join(root, sketch)) || looksAfterItself(command)) return null;
  const missing = unimported(root, sketch);
  if (!missing.length) return null;
  return [
    `DID NOT RUN: ${missing.length} models, textures or sounds here were never imported, so a test that loads them fails and proves nothing.`,
    `  first: ${missing[0]}`,
    "  Run: node scripts/import-stamp.mjs import    then queue this job again.",
  ].join("\n");
}

if (isMain(import.meta.url)) {
  const [root = ".", , ...command] = process.argv.slice(2);
  const said = refusal(path.resolve(root), command);
  if (said) {
    console.error(said);
    process.exit(DID_NOT_RUN);
  }
}
