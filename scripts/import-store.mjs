#!/usr/bin/env node
// quirk: Shares finished Godot imports between the checkouts of one computer. An import packs each texture, model and
// quirk: sound again although another checkout already holds the same result; a first import takes 17 minutes or more
// quirk: that way. `take` puts results that are already known into a checkout, `give` adds what a checkout holds. Files
// quirk: are cloned where the disk can do it (btrfs, APFS), so they take no space twice.
// quirk: A result is known by its path, its source's md5, its import settings and the Godot build. Godot itself compares
// quirk: the md5 of source and result at the next import, so a wrong result is imported again and never used.
import { createHash } from "node:crypto";
import {
  constants,
  copyFileSync,
  existsSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  renameSync,
  rmSync,
  statSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { pathToFileURL } from "node:url";

const KEEP_DAYS = 7;
const md5 = (data) => createHash("md5").update(data).digest("hex");
const text = (file) => {
  try {
    return readFileSync(file, "utf8");
  } catch {
    return null;
  }
};

export const storeRoot = (env = process.env) =>
  env.SCRAPKEEP_IMPORT_STORE ?? path.join(os.homedir(), ".cache", "scrapkeep", "import-store");

// quirk: What decides the result besides the source: the importer, its version and the settings.
export function settingsOf(sidecar) {
  const importer = /^importer="[^"]*"$/m.exec(sidecar)?.[0] ?? "";
  const version = /^importer_version=\d+$/m.exec(sidecar)?.[0] ?? "";
  const params = sidecar.split(/^\[params\]$/m)[1]?.trim() ?? "";
  return md5(`${importer}\n${version}\n${params}`);
}

export function resultsOf(sidecar) {
  if (/^valid=false$/m.test(sidecar)) return [];
  const list = /^dest_files=\[(.*)\]$/m.exec(sidecar)?.[1] ?? "";
  const files = [...list.matchAll(/"res:\/\/([^"]+)"/g)].map(([, file]) => file);
  return files.every((file) => /^\.godot\/imported\/[^/]+$/.test(file)) ? files : [];
}

const sums = (file) => {
  const found = text(file) ?? "";
  return {
    source: /^source_md5="(\w+)"$/m.exec(found)?.[1],
    dest: /^dest_md5="(\w+)"$/m.exec(found)?.[1],
  };
};

const markOf = (rel) => `.godot/imported/${path.basename(rel)}-${md5(`res://${rel}`)}.md5`;

function sources(sketch, dir = "") {
  return readdirSync(path.join(sketch, dir), { withFileTypes: true }).flatMap((entry) => {
    if (entry.name.startsWith(".") || entry.isSymbolicLink()) return [];
    const rel = dir ? `${dir}/${entry.name}` : entry.name;
    if (entry.isDirectory()) return sources(sketch, rel);
    return entry.name.endsWith(".import") ? [] : [rel];
  });
}

// quirk: Whole or not at all: another process may read the same file now.
function put(from, to) {
  const part = `${to}.part-${process.pid}`;
  copyFileSync(from, part, constants.COPYFILE_FICLONE);
  renameSync(part, to);
}

export function give(sketch, shelf) {
  let given = 0;
  for (const rel of sources(sketch)) {
    const sidecar = text(path.join(sketch, `${rel}.import`));
    if (!sidecar) continue;
    const results = resultsOf(sidecar);
    const mark = path.join(sketch, markOf(rel));
    const { source, dest } = sums(mark);
    if (!results.length || !source || !dest) continue;
    const entry = path.join(shelf, md5(rel), source, settingsOf(sidecar));
    if (existsSync(entry)) continue;
    const part = `${entry}.part-${process.pid}`;
    try {
      const whole = createHash("md5");
      for (const file of results) whole.update(readFileSync(path.join(sketch, file)));
      if (whole.digest("hex") !== dest || md5(readFileSync(path.join(sketch, rel))) !== source)
        continue;
      mkdirSync(part, { recursive: true });
      for (const file of [...results, markOf(rel)])
        copyFileSync(
          path.join(sketch, file),
          path.join(part, path.basename(file)),
          constants.COPYFILE_FICLONE,
        );
      writeFileSync(path.join(part, "sidecar"), sidecar);
      renameSync(part, entry);
      given += 1;
    } catch (error) {
      rmSync(part, { recursive: true, force: true });
      if (!["ENOENT", "EEXIST", "ENOTEMPTY"].includes(error.code)) throw error;
    }
  }
  return given;
}

// quirk: The newest result for this source; with settings given, only one made with the same.
function known(shelf, rel, source, settings) {
  const at = path.join(shelf, md5(rel), source);
  if (settings) return existsSync(path.join(at, settings)) ? path.join(at, settings) : null;
  if (!existsSync(at)) return null;
  const all = readdirSync(at)
    .filter((name) => !name.includes(".part-"))
    .map((name) => path.join(at, name));
  return all.sort((a, b) => statSync(b).mtimeMs - statSync(a).mtimeMs)[0] ?? null;
}

export function take(sketch, shelf, now = new Date()) {
  const counts = { taken: 0, unknown: 0 };
  if (!existsSync(shelf)) return counts;
  const shelves = new Set(readdirSync(shelf));
  mkdirSync(path.join(sketch, ".godot", "imported"), { recursive: true });
  for (const rel of sources(sketch)) {
    if (!shelves.has(md5(rel))) continue;
    const full = path.join(sketch, rel);
    const mark = path.join(sketch, markOf(rel));
    const sidecar = text(`${full}.import`);
    const results = sidecar ? resultsOf(sidecar) : [];
    const here = results.length > 0 && results.every((file) => existsSync(path.join(sketch, file)));
    const marked = existsSync(mark);
    if (here && marked && statSync(full).mtimeMs < statSync(mark).mtimeMs) continue;
    const source = md5(readFileSync(full));
    if (here && marked && sums(mark).source === source) continue;
    const entry = known(shelf, rel, source, sidecar && settingsOf(sidecar));
    if (!entry) {
      counts.unknown += 1;
      continue;
    }
    const stored = text(path.join(entry, "sidecar"));
    const files = resultsOf(stored);
    if (sidecar && files.join() !== results.join()) {
      counts.unknown += 1;
      continue;
    }
    for (const file of files) put(path.join(entry, path.basename(file)), path.join(sketch, file));
    put(path.join(entry, path.basename(mark)), mark);
    if (!sidecar) put(path.join(entry, "sidecar"), `${full}.import`);
    utimesSync(entry, now, now);
    counts.taken += 1;
  }
  return counts;
}

export function sweep(shelf, now = Date.now(), days = KEEP_DAYS) {
  let removed = 0;
  if (!existsSync(shelf)) return removed;
  for (const asset of readdirSync(shelf))
    for (const source of readdirSync(path.join(shelf, asset)))
      for (const name of readdirSync(path.join(shelf, asset, source))) {
        const entry = path.join(shelf, asset, source, name);
        if (now - statSync(entry).mtimeMs < days * 86400e3) continue;
        rmSync(entry, { recursive: true, force: true });
        removed += 1;
      }
  return removed;
}

export function shelfFor(godot, root = storeRoot()) {
  return path.join(root, `${path.basename(godot)}-${statSync(godot).size}`);
}

function main([verb, sketch = "sketches/core-loop", godot = "/usr/bin/godot"]) {
  if (!["take", "give", "sweep"].includes(verb)) {
    console.error("usage: node scripts/import-store.mjs take|give|sweep [sketch folder] [godot]");
    return 2;
  }
  const shelf = shelfFor(godot);
  if (verb === "take") {
    const { taken, unknown } = take(sketch, shelf);
    console.log(`import store: took ${taken} finished imports, ${unknown} not known yet`);
  } else {
    const added = verb === "give" ? give(sketch, shelf) : 0;
    console.log(
      `import store: added ${added}, removed ${sweep(shelf)} not used for ${KEEP_DAYS} days`,
    );
  }
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href)
  process.exitCode = main(process.argv.slice(2));
