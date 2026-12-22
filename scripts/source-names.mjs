#!/usr/bin/env node
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { gitExec } from "./lib/git.mjs";
import { walkEntries } from "./lib/fs-walk.mjs";

const HELP = `Finds names that Godot reads wrongly and that stop a script or a shader from loading.

  node scripts/source-names.mjs            every script and shader of the game
  node scripts/source-names.mjs --staged   only what the next commit touches, as it is staged

  --sketch-dir DIR   the Godot project (default sketches/core-loop)

L39  a shader function has a variable with the name of a uniform. Godot writes the uniform in its place, and the
     graphics card refuses the shader or draws the wrong value. An include counts for every shader that reads it.
     An argument may have the name of a uniform: Godot keeps the two apart.
L40  a script declares the same function twice, so it does not load.

Old L39 findings are counted in scripts/sketch-lint.baseline.json. What only a graphics card can tell is asked by scripts/shader-check.mjs.`;

const TYPE = "(?:float|u?int|bool|[biu]?vec[234]|mat[234]|sampler\\w+)";

// Comments and strings become blanks, so that every line keeps its number.
const blank = (text, pattern) => text.replace(pattern, (hit) => hit.replace(/[^\n]/g, " "));

export function twiceDeclared(text) {
  const seen = new Map();
  const out = [];
  const code = blank(text, /"""[\s\S]*?"""|'''[\s\S]*?'''/g);
  for (const [i, line] of code.split("\n").entries()) {
    const name = line.match(/^(?:static\s+)?func\s+(\w+)\s*\(/)?.[1];
    if (!name) continue;
    if (seen.has(name)) out.push({ line: i + 1, name, first: seen.get(name) });
    else seen.set(name, i + 1);
  }
  return out;
}

// What one file says itself: its uniforms, its includes, and the variables of its functions.
export function shaderNames(text) {
  const includes = [...text.matchAll(/^\s*#include\s+"([^"]+)"/gm)].map((match) => match[1]);
  const code = blank(text, /\/\*[\s\S]*?\*\/|\/\/[^\n]*/g);
  const uniforms = [...code.matchAll(/\buniform\s+(?:(?:lowp|mediump|highp)\s+)?\w+\s+(\w+)/g)].map(
    (match) => match[1],
  );
  const structs = [...code.matchAll(/\bstruct\s+(\w+)/g)].map((match) => match[1]);
  const locals = [];
  let depth = 0;
  let inStruct = false;
  for (const [i, line] of code.split("\n").entries()) {
    if (depth === 0 && /\bstruct\b/.test(line)) inStruct = true;
    const inner = depth > 0 ? line : line.slice(line.indexOf("{") + 1 || line.length);
    if (!inStruct) {
      const declared = inner.matchAll(
        /(?:^|[;{(])\s*(?:const\s+)?(\w+)\s+(\w+)\s*(?=[=;,[])([^;]*)/g,
      );
      for (const match of declared) {
        if (match[1] === "return" || match[1] === "else") continue;
        locals.push({ line: i + 1, name: match[2], type: match[1] });
      }
    }
    depth += (line.match(/\{/g) ?? []).length - (line.match(/\}/g) ?? []).length;
    if (depth === 0 && inStruct && line.includes("}")) inStruct = false;
  }
  const known = new RegExp(`^${TYPE}$`);
  return {
    includes,
    uniforms,
    structs,
    locals: locals.filter((item) => known.test(item.type) || /^[A-Z]/.test(item.type)),
  };
}

// `shaders` maps res:// paths to texts. Each finding names the file the variable stands in and the shader it breaks.
export function hiddenByUniform(shaders) {
  const names = new Map();
  const of = (file) => {
    if (!names.has(file))
      names.set(file, shaders.has(file) ? shaderNames(shaders.get(file)) : null);
    return names.get(file);
  };
  const found = new Map();
  for (const file of shaders.keys()) {
    if (!file.endsWith(".gdshader")) continue;
    const parts = new Set();
    const queue = [file];
    while (queue.length) {
      const next = queue.pop();
      if (parts.has(next) || !of(next)) continue;
      parts.add(next);
      for (const include of of(next).includes)
        queue.push(
          include.startsWith("res://")
            ? include
            : path.posix.join(path.posix.dirname(next), include),
        );
    }
    const uniforms = new Set([...parts].flatMap((part) => of(part).uniforms));
    for (const part of parts)
      for (const { line, name } of of(part).locals)
        if (uniforms.has(name)) {
          const key = `${part}:${line}:${name}`;
          if (!found.has(key)) found.set(key, { file: part, line, name, shader: file });
        }
  }
  return [...found.values()];
}

// `read(rel)` gives a file's text; `rels` are paths inside the Godot project.
export function lintNames(rels, read) {
  const shaders = new Map();
  const out = [];
  for (const rel of rels) {
    if (/\.gdshader(?:inc)?$/.test(rel)) shaders.set(`res://${rel}`, read(rel));
    else if (rel.endsWith(".gd"))
      for (const { line, name, first } of twiceDeclared(read(rel)))
        out.push({
          rule: "L40",
          rel,
          line,
          message: `${name}() already stands on line ${first}, so this script does not load`,
        });
  }
  for (const { file, line, name, shader } of hiddenByUniform(shaders))
    out.push({
      rule: "L39",
      rel: file.slice("res://".length),
      line,
      message: `${name} is also a uniform of ${shader}, and Godot writes the uniform here. Give one of them another name`,
    });
  return out;
}

export function sketchSources(sketchDir) {
  return ["assets", "src", "tools", "tests"].flatMap((folder) =>
    walkEntries(path.join(sketchDir, folder))
      .filter((entry) => !entry.dir && /\.(?:gd|gdshader|gdshaderinc)$/.test(entry.rel))
      .map((entry) => path.posix.join(folder, entry.rel.split(path.sep).join("/"))),
  );
}

function main(argv) {
  const { values } = parseCliArgs(argv, { flags: ["staged", "help"], values: ["sketch-dir"] });
  if (values.help) {
    console.log(HELP);
    return 0;
  }
  const sketch = values["sketch-dir"] ?? "sketches/core-loop";
  const full = path.resolve(REPO_ROOT, sketch);
  let rels = sketchSources(full);
  let read = (rel) => readFileSync(path.join(full, rel), "utf8");
  if (values.staged) {
    const staged = gitExec(
      ["diff", "--cached", "--name-only", "--diff-filter=ACMR", "--", sketch],
      { cwd: REPO_ROOT },
    )
      .split("\n")
      .filter((file) => /\.(?:gd|gdshader|gdshaderinc)$/.test(file))
      .map((file) => file.slice(sketch.length + 1));
    if (staged.length === 0) return 0;
    const fresh = new Set(staged);
    // A changed include or uniform can break a shader that was not touched, so every shader is read again.
    rels = [
      ...new Set([
        ...rels.filter(
          (rel) => !rel.endsWith(".gd") && staged.some((file) => !file.endsWith(".gd")),
        ),
        ...staged,
      ]),
    ];
    read = (rel) =>
      fresh.has(rel)
        ? gitExec(["show", `:${sketch}/${rel}`], { cwd: REPO_ROOT, trim: false })
        : readFileSync(path.join(full, rel), "utf8");
    rels = rels.filter((rel) => fresh.has(rel) || existsSync(path.join(full, rel)));
  }
  const known =
    JSON.parse(readFileSync(path.join(REPO_ROOT, "scripts/sketch-lint.baseline.json"), "utf8"))
      .L39 ?? {};
  const all = lintNames(rels, read);
  const count = (item) =>
    all.filter((other) => other.rule === "L39" && other.rel === item.rel).length;
  const findings = all.filter(
    (item) => item.rule !== "L39" || count(item) > (known[`${sketch}/${item.rel}`] ?? 0),
  );
  for (const item of findings)
    console.log(`${item.rule} ${sketch}/${item.rel}:${item.line} ${item.message}`);
  if (findings.length)
    console.error(`source-names: ${findings.length} findings in ${rels.length} files`);
  return findings.length ? 1 : 0;
}

if (isMain(import.meta.url)) process.exit(main(process.argv.slice(2)));
