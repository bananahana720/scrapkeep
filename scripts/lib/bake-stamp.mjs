import { createHash } from "node:crypto";
import { existsSync, lstatSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";

const SHADER = /\.gdshader(?:inc)?$/;
const TEXT = /\.(?:tres|tscn)$/;
const BINARY = /\.(?:res|scn|material)$/;
const digest = (text) => createHash("sha256").update(text).digest("hex");

function filesOf(project, wanted) {
  const found = [];
  const walk = (dir) => {
    for (const entry of readdirSync(path.join(project, dir), { withFileTypes: true })) {
      const rel = path.posix.join(dir, entry.name);
      if (entry.name.startsWith(".") || entry.isSymbolicLink()) continue;
      if (entry.isDirectory()) walk(rel);
      else if (wanted.test(entry.name)) found.push(rel);
    }
  };
  walk("");
  return found.sort();
}

export function bakeKey(project, { presetText, godot }) {
  const text = (rel) => readFileSync(path.join(project, rel));
  return JSON.stringify({
    settings: digest(JSON.stringify([presetText, godot, digest(text("project.godot"))])),
    shaders: Object.fromEntries(filesOf(project, SHADER).map((rel) => [rel, digest(text(rel))])),
  });
}

const stampOf = (project) => path.join(project, ".godot", "scrapkeep-bake");

function parsed(stamp) {
  try {
    const { settings, shaders } = JSON.parse(readFileSync(stamp, "utf8"));
    return settings && shaders ? { settings, shaders } : null;
  } catch {
    return null;
  }
}

function usersOf(project, changed, made) {
  const read = (rel) => readFileSync(path.join(project, rel), "utf8");
  const sources = filesOf(project, SHADER).map((rel) => [rel, read(rel)]);
  const reached = new Set(changed);
  for (let before = -1; before !== reached.size;) {
    before = reached.size;
    for (const [rel, text] of sources)
      for (const [, name] of text.matchAll(/^\s*#include\s+"([^"]+)"/gm)) {
        const target = name.startsWith("res://")
          ? name.slice(6)
          : path.posix.join(path.posix.dirname(rel), name);
        if (reached.has(target)) reached.add(rel);
      }
  }
  const marks = [...reached].flatMap((rel) => {
    const uid = path.join(project, `${rel}.uid`);
    return [
      `"res://${rel}"`,
      ...(existsSync(uid) ? [`"${readFileSync(uid, "utf8").trim()}"`] : []),
    ];
  });
  const texts = [...filesOf(project, TEXT).map((rel) => [rel, read(rel)]), ...made];
  return new Set(
    texts
      .filter(([, text]) => {
        // quirk: a shader written inside a material has its quotes escaped.
        const plain = text.replaceAll('\\"', '"');
        return marks.some((mark) => plain.includes(mark));
      })
      .map(([rel]) => `res://${rel}`),
  );
}

// quirk: Godot does not open an unchanged material again, so a second export packs a changed shader without its baked
// quirk: files and reports nothing. Taking a material's line out of file_cache makes Godot open it and bake that one;
// quirk: baking all of them at once takes 35 GB. The stamp is gone while an export runs, so one that breaks off leaves none.
export function clearStaleBakes(project, key, made = new Map()) {
  const stamp = stampOf(project);
  if (lstatSync(path.dirname(stamp), { throwIfNoEntry: false })?.isSymbolicLink())
    throw new Error(".godot is a link, so its shaders belong to another checkout");
  const last = parsed(stamp);
  const now = JSON.parse(key);
  rmSync(stamp, { force: true });
  const drop = (names) => {
    for (const name of names)
      rmSync(path.join(project, ".godot", name), { recursive: true, force: true });
  };
  if (!last) {
    drop(["exported", "shader_cache"]);
    return "no finished export before";
  }
  if (last.settings !== now.settings) {
    drop(["exported"]);
    return "a setting changed";
  }
  const names = new Set([...Object.keys(last.shaders), ...Object.keys(now.shaders)]);
  const changed = [...names].filter((rel) => last.shaders[rel] !== now.shaders[rel]);
  if (changed.length === 0) return "kept";
  const users = usersOf(project, changed, made);
  const exported = path.join(project, ".godot", "exported");
  for (const folder of existsSync(exported) ? readdirSync(exported) : []) {
    const list = path.join(exported, folder, "file_cache");
    if (!existsSync(list)) continue;
    const kept = readFileSync(list, "utf8")
      .split("\n")
      .filter((line) => {
        const [file] = line.split("::");
        return !users.has(file) && !BINARY.test(file);
      });
    writeFileSync(list, kept.join("\n"));
  }
  return `kept but for ${changed.length} changed shader files, used by ${users.size} materials and scenes`;
}

// quirk: a shader edited while the export ran and put back later would match the old key, so the key is taken again.
export function keepBakes(project, key, inputs) {
  if (bakeKey(project, inputs) === key) writeFileSync(stampOf(project), key);
}
