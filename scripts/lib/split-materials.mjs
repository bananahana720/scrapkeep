import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, readdirSync, symlinkSync, writeFileSync } from "node:fs";
import path from "node:path";

export const LIST = "assets/generated/code_materials.tres";

// The list in the repository holds only what play alone shows. The engine adds every shader the code has today.
export function writeWholeList({ run, binary, project, env, out }) {
  const script = "res://tools/ship_shaders.gd";
  const made = run(
    binary,
    ["--headless", "--path", project, "--script", script, "--", `--out=${out}`],
    { env },
  );
  const text = `${made.stdout ?? ""}${made.stderr ?? ""}`;
  const count = Number(/^CODE_MATERIALS count=(\d+) error=0$/m.exec(text)?.[1] ?? 0);
  if (made.status !== 0 || !count || !existsSync(out) || /SCRIPT ERROR|SHADER ERROR/.test(text))
    throw new Error(`the list of shaders to ship was not made\n${text.slice(-2000)}`);
  return count;
}

export function materialFiles(text) {
  const blocks = text.split(/\n(?=\[(?:ext_resource|sub_resource|resource)\b)/).slice(1);
  const parts = new Map();
  for (const block of blocks) {
    const [, kind] = /^\[(\w+)/.exec(block);
    const id = / id="([^"]+)"/.exec(block.split("\n", 1)[0])?.[1];
    if (kind !== "resource") parts.set(`${kind === "ext_resource" ? "Ext" : "Sub"}:${id}`, block);
  }
  const list = blocks.at(-1);
  const wanted = (block) =>
    [...block.matchAll(/\b(Ext|Sub)Resource\("([^"]+)"\)/g)].map(([, kind, id]) => `${kind}:${id}`);
  const materials = wanted(/^materials = .*$/m.exec(list)?.[0] ?? "");
  if (materials.length === 0) throw new Error(`${LIST} lists no materials`);
  const files = new Map();
  for (const material of materials) {
    const used = new Set();
    const take = (key) => {
      if (used.has(key)) return;
      if (!parts.has(key)) throw new Error(`${LIST} names ${key}, which is not in it`);
      for (const next of wanted(parts.get(key))) take(next);
      used.add(key);
    };
    take(material);
    if (material.startsWith("Ext:")) continue;
    used.delete(material);
    const [head, ...body] = parts.get(material).trimEnd().split("\n");
    const names = new Map([...used].map((key, i) => [key, `${i + 1}`]));
    const rename = (block) =>
      block
        .replace(/\b(Ext|Sub)Resource\("([^"]+)"\)/g, (_, kind, id) => {
          return `${kind}Resource("${names.get(`${kind}:${id}`)}")`;
        })
        .trimEnd();
    const inner = [...used].map((key) =>
      rename(parts.get(key)).replace(/ id="[^"]+"/, ` id="${names.get(key)}"`),
    );
    const type = / type="([^"]+)"/.exec(head)[1];
    const file = [
      `[gd_resource type="${type}" format=4]`,
      ...inner,
      `[resource]\n${rename(body.join("\n"))}`,
    ].join("\n\n");
    const name = createHash("sha256").update(file).digest("hex").slice(0, 16);
    files.set(`${name}.tres`, `${file}\n`);
  }
  return files;
}

// quirk: Godot bakes every shader of a file again when one of them changed. The list holds hundreds, and all of them at once
// quirk: take 24 GB and more, so the export gets one file for each material, named after what is in it.
export function stageProject(project, staging, own, list = path.join(project, LIST)) {
  const parents = [];
  for (let dir = path.posix.dirname(LIST); dir !== "."; dir = path.posix.dirname(dir))
    parents.unshift(dir);
  for (const dir of ["", ...parents]) {
    mkdirSync(path.join(staging, dir), { recursive: true });
    for (const name of readdirSync(path.join(project, dir))) {
      const rel = path.posix.join(dir, name);
      if (own.includes(rel) || parents.includes(rel) || rel === LIST) continue;
      symlinkSync(path.join(project, rel), path.join(staging, rel));
    }
  }
  const folder = LIST.replace(/\.tres$/, "");
  mkdirSync(path.join(staging, folder));
  const made = new Map();
  for (const [name, text] of materialFiles(readFileSync(list, "utf8"))) {
    writeFileSync(path.join(staging, folder, name), text);
    made.set(`${folder}/${name}`, text);
  }
  return made;
}
