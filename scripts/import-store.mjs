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
  closeSync,
  existsSync,
  mkdirSync,
  openSync,
  readFileSync,
  readSync,
  readdirSync,
  realpathSync,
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
const PICTURED = "-pictures";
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

function scanSketch(sketch) {
  const glbs = [];
  const others = [];
  const imports = new Set();
  const walk = (dir, abs) => {
    for (const entry of readdirSync(abs, { withFileTypes: true })) {
      if (entry.name.startsWith(".") || entry.isSymbolicLink()) continue;
      const rel = dir ? `${dir}/${entry.name}` : entry.name;
      if (entry.isDirectory()) {
        walk(rel, path.join(abs, entry.name));
      } else if (entry.name.endsWith(".import")) {
        imports.add(rel);
      } else if (entry.name.endsWith(".glb")) {
        glbs.push(rel);
      } else {
        others.push(rel);
      }
    }
  };
  walk("", sketch);
  return { glbs, others, imports };
}

function glbHead(file) {
  const handle = openSync(file, "r");
  try {
    const start = Buffer.alloc(20);
    readSync(handle, start, 0, 20, 0);
    if (start.toString("latin1", 0, 4) !== "glTF") return null;
    const body = Buffer.alloc(start.readUInt32LE(12));
    readSync(handle, body, 0, body.length, 20);
    return { json: JSON.parse(body.toString("utf8")), data: 28 + body.length };
  } finally {
    closeSync(handle);
  }
}

// quirk: an import with this setting writes the pictures inside a model next to it, as files of their own that
// quirk: neither git nor the model's list of results names. Without them the finished model does not load.
export const unpacks = (head, sidecar) =>
  Boolean(head?.json.images?.some((image) => image.bufferView !== undefined)) &&
  !(sidecar && /^gltf\/embedded_image_handling=[^1]/m.test(sidecar));

const sidecarSkipsUnpack = (sidecar) =>
  Boolean(sidecar && /^gltf\/embedded_image_handling=[^1]/m.test(sidecar));

const PICTURE = /\.(png|jpe?g|webp)$/i;
const picturesBeside = (full, ending = "") =>
  readdirSync(path.dirname(full))
    .filter((name) => name.startsWith(`${path.basename(full, ".glb")}_`) && name.endsWith(ending))
    .filter((name) => PICTURE.test(name.slice(0, name.length - ending.length)));

// quirk: found by their bytes, so Godot's rule for the names is not repeated here. Null when one is missing.
export function picturesOf(full, head) {
  const model = readFileSync(full);
  const beside = picturesBeside(full);
  const bytes = new Map(
    beside.map((name) => [name, readFileSync(path.join(path.dirname(full), name))]),
  );
  const found = new Set();
  for (const { bufferView } of head.json.images) {
    if (bufferView === undefined) continue;
    const { byteOffset = 0, byteLength } = head.json.bufferViews[bufferView];
    const at = head.data + byteOffset;
    const inside = model.subarray(at, at + byteLength);
    const names = beside.filter((name) => bytes.get(name).equals(inside));
    if (!names.length) return null;
    for (const name of names) found.add(name);
  }
  return [...found];
}

// quirk: Whole or not at all: another process may read the same file now.
function put(from, to) {
  const part = `${to}.part-${process.pid}`;
  copyFileSync(from, part, constants.COPYFILE_FICLONE);
  renameSync(part, to);
}

export function give(sketch, shelf) {
  let given = 0;
  const { glbs, others, imports } = scanSketch(sketch);
  if (!imports.size) return given;
  for (const [list, isGlb] of [
    [glbs, true],
    [others, false],
  ]) {
    for (const rel of list) {
      if (!imports.has(`${rel}.import`)) continue;
      const sidecar = text(path.join(sketch, `${rel}.import`));
      if (!sidecar) continue;
      const results = resultsOf(sidecar);
      if (!results.length) continue;
      const mark = path.join(sketch, markOf(rel));
      const { source, dest } = sums(mark);
      if (!source || !dest) continue;
      const full = path.join(sketch, rel);
      const head = isGlb && !sidecarSkipsUnpack(sidecar) ? glbHead(full) : null;
      const pictured = unpacks(head, sidecar);
      const settings = settingsOf(sidecar) + (pictured ? PICTURED : "");
      const entry = path.join(shelf, md5(rel), source, settings);
      if (existsSync(entry)) continue;
      const part = `${entry}.part-${process.pid}`;
      try {
        const whole = createHash("md5");
        for (const file of results) whole.update(readFileSync(path.join(sketch, file)));
        if (whole.digest("hex") !== dest || md5(readFileSync(full)) !== source) continue;
        const pictures = pictured ? picturesOf(full, head) : [];
        if (!pictures) continue;
        mkdirSync(part, { recursive: true });
        for (const file of [...results, markOf(rel)])
          copyFileSync(
            path.join(sketch, file),
            path.join(part, path.basename(file)),
            constants.COPYFILE_FICLONE,
          );
        if (pictured) mkdirSync(path.join(part, "pictures"));
        for (const name of pictures)
          copyFileSync(
            path.join(path.dirname(full), name),
            path.join(part, "pictures", name),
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
  }
  return given;
}

// quirk: The newest result for this source; with settings given, only one made with the same.
function known(shelf, rel, source, settings, pictured) {
  const at = path.join(shelf, md5(rel), source);
  if (settings) return existsSync(path.join(at, settings)) ? path.join(at, settings) : null;
  if (!existsSync(at)) return null;
  const all = readdirSync(at)
    .filter((name) => !name.includes(".part-") && name.endsWith(PICTURED) === pictured)
    .map((name) => path.join(at, name));
  return all.sort((a, b) => statSync(b).mtimeMs - statSync(a).mtimeMs)[0] ?? null;
}

// quirk: puts back what is missing. A picture that is there with other bytes is Godot's to decide.
function restorePictures(entry, full) {
  const names = readdirSync(path.join(entry, "pictures"));
  const dir = path.dirname(full);
  const existing = [];
  const missing = [];
  for (const name of names) {
    const pair = [name, path.join(entry, "pictures", name), path.join(dir, name)];
    if (existsSync(pair[2])) existing.push(pair);
    else missing.push(pair);
  }
  const same = ([, from, to]) => readFileSync(from).equals(readFileSync(to));
  if (!existing.every(same)) return null;
  for (const [, from, to] of missing) put(from, to);
  return missing.map(([name]) => name);
}

function takeOne(sketch, shelf, rel, now, imports) {
  const full = path.join(sketch, rel);
  const mark = path.join(sketch, markOf(rel));
  const sidecar = imports.has(`${rel}.import`) ? text(`${full}.import`) : null;
  const results = sidecar ? resultsOf(sidecar) : [];
  const pictured =
    rel.endsWith(".glb") && !sidecarSkipsUnpack(sidecar) && unpacks(glbHead(full), sidecar);
  const here = results.length > 0 && results.every((file) => existsSync(path.join(sketch, file)));
  const newer = here && existsSync(mark) && statSync(full).mtimeMs < statSync(mark).mtimeMs;
  if (newer && !pictured) return { status: "here", restored: [] };
  const source = md5(readFileSync(full));
  const settings = sidecar && settingsOf(sidecar) + (pictured ? PICTURED : "");
  const current = here && sums(mark).source === source;
  if (current && !pictured) return { status: "here", restored: [] };
  const entry = known(shelf, rel, source, settings, pictured);
  if (!entry) return { status: current ? "here" : "unknown", restored: [] };
  const files = resultsOf(text(path.join(entry, "sidecar")));
  if (sidecar && files.join() !== results.join())
    return { status: current ? "here" : "unknown", restored: [] };
  const restored = pictured ? restorePictures(entry, full) : [];
  utimesSync(entry, now, now);
  if (current) return { status: restored?.length ? "taken" : "here", restored: restored ?? [] };
  if (restored === null) return { status: "unknown", restored: [] };
  for (const file of files) put(path.join(entry, path.basename(file)), path.join(sketch, file));
  put(path.join(entry, path.basename(mark)), mark);
  if (!sidecar) put(path.join(entry, "sidecar"), `${full}.import`);
  return { status: "taken", restored };
}

export function take(sketch, shelf, now = new Date()) {
  const counts = { here: 0, taken: 0, unknown: 0 };
  if (!existsSync(shelf)) return counts;
  const shelves = new Set(readdirSync(shelf));
  mkdirSync(path.join(sketch, ".godot", "imported"), { recursive: true });
  if (!shelves.size) return counts;
  const { glbs, others, imports } = scanSketch(sketch);
  let seenOthers = null;
  // quirk: models first, because the pictures they bring back have finished imports of their own.
  for (const rel of glbs) {
    if (!shelves.has(md5(rel))) continue;
    const { status, restored } = takeOne(sketch, shelf, rel, now, imports);
    counts[status] += 1;
    if (!restored.length) continue;
    if (!seenOthers) seenOthers = new Set(others);
    const dir = path.posix.dirname(rel);
    for (const name of restored) {
      if (name.startsWith(".") || name.endsWith(".import") || name.endsWith(".glb")) continue;
      const picRel = dir === "." ? name : path.posix.join(dir, name);
      if (seenOthers.has(picRel)) continue;
      seenOthers.add(picRel);
      others.push(picRel);
    }
  }
  for (const rel of others) {
    if (!shelves.has(md5(rel))) continue;
    counts[takeOne(sketch, shelf, rel, now, imports).status] += 1;
  }
  return counts;
}

function besides(sketch) {
  const { glbs, imports } = scanSketch(sketch);
  const found = [];
  for (const rel of glbs) {
    if (!imports.has(`${rel}.import`)) continue;
    const full = path.join(sketch, rel);
    const sidecar = text(`${full}.import`);
    if (!sidecar || sidecarSkipsUnpack(sidecar)) continue;
    const head = glbHead(full);
    if (unpacks(head, sidecar)) found.push({ rel, full, head, sidecar });
  }
  return found;
}

// quirk: git calls the unpacked pictures untracked, so a clean of the checkout has to be told to leave them.
export const pictures = (sketch) =>
  besides(sketch).flatMap(({ rel, full }) =>
    picturesBeside(full).map((name) => path.posix.join(path.posix.dirname(rel), name)),
  );

// quirk: a picture somebody packed smaller and committed has other bytes, and Godot leaves it as it is.
function namedPictures(full, head) {
  const beside = picturesBeside(full).map((name) => path.parse(name).name);
  const stem = path.basename(full, ".glb");
  return head.json.images.every(
    ({ bufferView, name }, at) =>
      bufferView === undefined || beside.includes(`${stem}_${name ?? at}`),
  );
}

// quirk: Godot does not notice that an unpacked picture is gone. Without its result it imports the model again, with
// quirk: the settings it has. It writes a picture only when no settings of an earlier one lie there, so those go too.
export function heal(sketch) {
  const broken = besides(sketch).filter(
    ({ full, head }) => !picturesOf(full, head) && !namedPictures(full, head),
  );
  for (const { rel, full, sidecar } of broken) {
    for (const file of [...resultsOf(sidecar), markOf(rel)])
      rmSync(path.join(sketch, file), { force: true });
    const dir = path.dirname(full);
    for (const name of picturesBeside(full, ".import"))
      if (!existsSync(path.join(dir, name.slice(0, -".import".length))))
        rmSync(path.join(dir, name));
  }
  return broken.map(({ rel }) => rel);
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

const USAGE =
  "usage: node scripts/import-store.mjs take|give|sweep|heal|pictures [sketch folder] [godot]";

function main([verb, sketch = "sketches/core-loop", godot = "/usr/bin/godot"]) {
  const verbs = {
    take: () => {
      const { taken, unknown } = take(sketch, shelfFor(godot));
      return `import store: took ${taken} finished imports, ${unknown} not known yet`;
    },
    give: () => {
      const added = give(sketch, shelfFor(godot));
      const removed = sweep(shelfFor(godot));
      return `import store: added ${added}, removed ${removed} not used for ${KEEP_DAYS} days`;
    },
    sweep: () => `import store: removed ${sweep(shelfFor(godot))}`,
    heal: () => {
      const healed = heal(sketch);
      return `import store: ${healed.length} models lack an unpacked picture and import again ${healed.join(" ")}`;
    },
    pictures: () => pictures(sketch).join("\n"),
  };
  if (!verbs[verb]) {
    console.error(USAGE);
    return 2;
  }
  console.log(verbs[verb]());
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(realpathSync(process.argv[1])).href)
  process.exitCode = main(process.argv.slice(2));
