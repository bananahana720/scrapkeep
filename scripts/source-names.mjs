#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { gitExec } from "./lib/git.mjs";
import { walkEntries } from "./lib/fs-walk.mjs";

const HELP = `Finds names that Godot reads wrongly and that stop a script or a shader from loading.

  node scripts/source-names.mjs            every script and shader of the game
  node scripts/source-names.mjs --staged   only what the next commit touches, as it is staged

  --sketch-dir DIR   the Godot project (default sketches/core-loop)

L41  a shader function has a variable with the name of a uniform. Godot writes the uniform in its place, and the
     graphics card refuses the shader or draws the wrong value. An include counts for every shader that reads it.
     An argument may have the name of a uniform: Godot keeps the two apart.
L40b a script declares the same name twice at its top level (func, var, const, signal, enum, class), so it does not load.

Old L41 findings are counted in scripts/sketch-lint.baseline.json.`;

const TYPE = "(?:float|u?int|bool|[biu]?vec[234]|mat[234]|sampler\\w+)";

const blank = (text, pattern) => text.replace(pattern, (hit) => hit.replace(/[^\n]/g, " "));

const TOP_LEVEL =
  /^(?:@\w+(?:\([^)\n]*\))?[^\S\n]+)*(?:static[^\S\n]+)?(?:func|var|const|signal|enum|class)[^\S\n]+(\w+)/;

export function twiceDeclared(text) {
  const code =
    text.includes('"""') || text.includes("'''")
      ? blank(text, /"""[\s\S]*?"""|'''[\s\S]*?'''/g)
      : text;
  const seen = new Map();
  const out = [];
  const len = code.length;
  let pos = 0;
  let lineNo = 1;
  while (pos < len) {
    const c0 = code.charCodeAt(pos);
    const nl = code.indexOf("\n", pos);
    const lineEnd = nl < 0 ? len : nl;
    if (c0 === 64 || c0 === 102 || c0 === 118 || c0 === 99 || c0 === 115 || c0 === 101) {
      const m = TOP_LEVEL.exec(code.slice(pos, lineEnd));
      if (m) {
        const name = m[1];
        if (seen.has(name)) out.push({ line: lineNo, name, first: seen.get(name) });
        else seen.set(name, lineNo);
      }
    }
    if (nl < 0) break;
    pos = nl + 1;
    lineNo += 1;
  }
  return out;
}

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

export function lintNames(rels, read) {
  const shaders = new Map();
  const out = [];
  for (const rel of rels) {
    if (/\.gdshader(?:inc)?$/.test(rel)) shaders.set(`res://${rel}`, read(rel));
    else if (rel.endsWith(".gd"))
      for (const { line, name, first } of twiceDeclared(read(rel)))
        out.push({
          rule: "L40b",
          rel,
          line,
          message: `${name} already stands on line ${first}, so this script does not load`,
        });
  }
  for (const { file, line, name, shader } of hiddenByUniform(shaders))
    out.push({
      rule: "L41",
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

export function stagedBlobs(root, specs) {
  if (!specs.length) return new Map();
  const ran = spawnSync("git", ["cat-file", "--batch"], {
    cwd: root,
    input: `${specs.join("\n")}\n`,
    maxBuffer: 512 * 1024 * 1024,
  });
  if (ran.error || ran.status !== 0) {
    const detail = ran.error?.message || ran.stderr?.toString("utf8").trim() || "";
    throw new Error(`git cat-file failed: ${detail}`.trim());
  }
  const stdout = ran.stdout;
  const texts = new Map();
  let at = 0;
  for (const spec of specs) {
    const end = stdout.indexOf(10, at);
    if (end < 0) throw new Error(`git cat-file truncated output for ${spec}`);
    const header = stdout.toString("utf8", at, end);
    at = end + 1;
    const parts = header.split(" ");
    if (header.endsWith(" missing") || parts.length !== 3 || parts[1] !== "blob") {
      throw new Error(`git cat-file missing staged blob for ${spec}: ${header}`);
    }
    const size = Number(parts[2]);
    if (!Number.isInteger(size) || size < 0 || at + size > stdout.length) {
      throw new Error(`git cat-file invalid blob size for ${spec}: ${header}`);
    }
    texts.set(spec, stdout.toString("utf8", at, at + size));
    at += size + 1;
  }
  return texts;
}

export function checkSourceNames({
  root = REPO_ROOT,
  sketch = "sketches/core-loop",
  staged = false,
  walk = sketchSources,
} = {}) {
  const sketchRel = sketch.replace(/\/+$/, "");
  const prefix = sketchRel && sketchRel !== "." ? `${sketchRel}/` : "";
  const full = path.resolve(root, sketchRel);
  let rels;
  let read;
  if (staged) {
    const stagedFiles = gitExec(
      ["diff", "--cached", "--name-only", "--diff-filter=ACMR", "--", sketchRel],
      { cwd: root },
    )
      .split("\n")
      .filter((file) => /\.(?:gd|gdshader|gdshaderinc)$/.test(file))
      .map((file) => (file.startsWith(prefix) ? file.slice(prefix.length) : file));
    if (stagedFiles.length === 0) return { findings: [], rels: [] };
    const fresh = new Set(stagedFiles);
    // quirk: shader includes can collide with uniforms in unstaged shaders, so only non-.gd staged files need a sketch walk.
    const shaders = stagedFiles.some((file) => !file.endsWith(".gd"))
      ? walk(full).filter((rel) => !rel.endsWith(".gd"))
      : [];
    rels = [...new Set([...shaders, ...stagedFiles])].filter(
      (rel) => fresh.has(rel) || existsSync(path.join(full, rel)),
    );
    const loaded = stagedBlobs(
      root,
      [...fresh].map((rel) => `:${prefix}${rel}`),
    );
    read = (rel) => {
      if (!fresh.has(rel)) return readFileSync(path.join(full, rel), "utf8");
      const spec = `:${prefix}${rel}`;
      if (!loaded.has(spec)) throw new Error(`missing staged blob for ${spec}`);
      return loaded.get(spec);
    };
  } else {
    rels = walk(full);
    read = (rel) => readFileSync(path.join(full, rel), "utf8");
  }
  const all = lintNames(rels, read);
  let findings = all;
  // quirk: baseline JSON only holds L41 counts; skip reading it unless L41 fired.
  if (all.some((item) => item.rule === "L41")) {
    const known =
      JSON.parse(readFileSync(path.join(root, "scripts/sketch-lint.baseline.json"), "utf8")).L41 ??
      {};
    const l41Counts = new Map();
    for (const item of all) {
      if (item.rule === "L41") l41Counts.set(item.rel, (l41Counts.get(item.rel) ?? 0) + 1);
    }
    findings = all.filter(
      (item) =>
        item.rule !== "L41" || l41Counts.get(item.rel) > (known[`${prefix}${item.rel}`] ?? 0),
    );
  }
  return { findings, rels };
}

function main(argv) {
  const { values } = parseCliArgs(argv, { flags: ["staged", "help"], values: ["sketch-dir"] });
  if (values.help) {
    console.log(HELP);
    return 0;
  }
  const sketch = (values["sketch-dir"] ?? "sketches/core-loop").replace(/\/+$/, "");
  const prefix = sketch && sketch !== "." ? `${sketch}/` : "";
  const { findings, rels } = checkSourceNames({ sketch, staged: values.staged });
  for (const item of findings)
    console.log(`${item.rule} ${prefix}${item.rel}:${item.line} ${item.message}`);
  if (findings.length)
    console.error(`source-names: ${findings.length} findings in ${rels.length} files`);
  return findings.length ? 1 : 0;
}

if (isMain(import.meta.url)) process.exit(main(process.argv.slice(2)));
