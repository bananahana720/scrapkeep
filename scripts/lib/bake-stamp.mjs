import { createHash } from "node:crypto";
import { existsSync, lstatSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";

const SHADER = /\.gdshader(?:inc)?$/;

export function bakeKey(project, { presetText, godot }) {
  const hash = createHash("sha256").update(JSON.stringify([presetText, godot]));
  const walk = (dir) => {
    for (const entry of readdirSync(path.join(project, dir), { withFileTypes: true })) {
      const rel = path.join(dir, entry.name);
      if (entry.name.startsWith(".") || entry.isSymbolicLink()) continue;
      if (entry.isDirectory()) walk(rel);
      else if (SHADER.test(entry.name) || rel === "project.godot") files.push(rel);
    }
  };
  const files = [];
  walk("");
  for (const rel of files.sort())
    hash.update(`\n${rel}\n`).update(readFileSync(path.join(project, rel)));
  return hash.digest("hex");
}

const stampOf = (project) => path.join(project, ".godot", "scrapkeep-bake");

// quirk: Godot does not open an unchanged material again, so a second export packs a changed shader without its baked
// quirk: files and reports nothing. The stamp is gone while an export runs, so one that breaks off leaves none.
export function clearStaleBakes(project, key) {
  const stamp = stampOf(project);
  if (lstatSync(path.dirname(stamp), { throwIfNoEntry: false })?.isSymbolicLink())
    throw new Error(".godot is a link, so its shaders belong to another checkout");
  const last = existsSync(stamp) ? readFileSync(stamp, "utf8") : null;
  rmSync(stamp, { force: true });
  if (last === key) return "kept";
  const stale = last === null ? ["exported", "shader_cache"] : ["exported"];
  for (const name of stale)
    rmSync(path.join(project, ".godot", name), { recursive: true, force: true });
  return last === null ? "no finished export before" : "a shader or setting changed";
}

// quirk: a shader edited while the export ran and put back later would match the old key, so the key is taken again.
export function keepBakes(project, key, inputs) {
  if (bakeKey(project, inputs) === key) writeFileSync(stampOf(project), key);
}
