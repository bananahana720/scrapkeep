import { createHash } from "node:crypto";
import {
  appendFileSync,
  existsSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  rmSync,
  statSync,
} from "node:fs";
import path from "node:path";
import { walkEntries } from "./fs-walk.mjs";

const KEPT_DAYS = 14;
const DAY_MS = 86_400_000;
const FOLLOWED = /\.(?:gd|tscn|tres|gdshader|gdshaderinc)$/;
const PATH_IN_TEXT =
  /[\w./:-]*[\w-]\.(?:gd|tscn|scn|tres|res|gdshader|gdshaderinc|json|cfg|csv|txt|bin|png|webp|jpe?g|svg|exr|hdr|bmp|tga|glb|gltf|fbx|blend|obj|wav|ogg|mp3|ttf|otf)\b/g;

const FILE_NAME = new RegExp(`^${PATH_IN_TEXT.source}$`);
const LITERAL = /^(["'])([^"'\\]+)\1$/;

// quirk: what a script preloads, as the end of a path. Null when a file name does not stand whole in one text, as in
// quirk: preload(DIR + WHO + ".gd"): then nobody can tell from the text what is loaded.
export function preloadNames(text) {
  const names = [];
  for (const [, inside] of text.matchAll(/\bpreload\s*\(([^)]*)/g)) {
    const parts = inside.split("+").map((part) => part.trim());
    if (parts.length === 1 && !parts[0]) continue;
    if (parts.length === 1 && /^\w+$/.test(parts[0])) {
      const held = new RegExp(
        `^const[ \\t]+${parts[0]}\\b[^=\\n]*=[ \\t]*(\\S+)[ \\t]*(?:#.*)?$`,
        "m",
      );
      parts[0] = held.exec(text)?.[1] ?? "";
    }
    const last = LITERAL.exec(parts.at(-1))?.[2];
    if (!last || !FILE_NAME.test(last)) return null;
    if (!parts.every((part) => LITERAL.test(part) || /^[\w.]+$/.test(part))) return null;
    if (parts.length > 1) names.push(last);
  }
  return names;
}

const sha = (data) => createHash("sha256").update(data).digest("hex");
const day = (ms) => new Date(ms).toISOString().slice(0, 10);

// quirk: one line for each proof. A line that a stopped writer cut short equals no key.
export function openProofs(folder, { now = Date.now() } = {}) {
  const known = new Set();
  const oldest = `${day(now - KEPT_DAYS * DAY_MS)}.txt`;
  for (const name of existsSync(folder) ? readdirSync(folder) : []) {
    if (name < oldest) rmSync(path.join(folder, name), { force: true });
    else
      for (const line of readFileSync(path.join(folder, name), "utf8").split("\n")) known.add(line);
  }
  return {
    has: (key) => known.has(key),
    add(keys) {
      const fresh = [...new Set(keys)].filter((key) => !known.has(key));
      if (!fresh.length) return;
      mkdirSync(folder, { recursive: true });
      appendFileSync(
        path.join(folder, `${day(now)}.txt`),
        fresh.map((key) => `\n${key}\n`).join(""),
      );
      for (const key of fresh) known.add(key);
    },
  };
}

function engineId(binary) {
  if (!path.isAbsolute(binary)) return binary;
  const { size, mtimeMs } = statSync(binary);
  return `${binary} ${size} ${mtimeMs}`;
}

// quirk: what a script needs to load is itself and all it names, by path or class, through every script, scene and
// quirk: resource on the way. A name that fits no path exactly counts for every file that ends in it.
export function loadInputs(sketchDir, texts, { engine, classOf, standIn, rules = [] }) {
  const entries = walkEntries(sketchDir, { skipHidden: true });
  const files = new Set(entries.filter((entry) => !entry.dir).map((entry) => entry.rel));
  const named = Map.groupBy(files, (rel) => path.posix.basename(rel));
  const classes = new Map(
    [...texts].flatMap(([rel, text]) => (classOf(text) ? [[classOf(text), rel]] : [])),
  );
  const classWord = classes.size
    ? new RegExp(`\\b(?:${[...classes.keys()].join("|")})\\b`, "g")
    : null;
  const read = new Map();
  const body = (rel) => {
    if (!read.has(rel)) read.set(rel, texts.get(rel) ?? readFileSync(path.join(sketchDir, rel)));
    return read.get(rel);
  };

  const nodes = new Map();
  const node = (rel) => {
    if (nodes.has(rel)) return nodes.get(rel);
    const found = { print: rel, next: [], unclear: false };
    nodes.set(rel, found);
    if (standIn(rel)) return found;
    found.print = `${rel} ${sha(body(rel))}`;
    if (!FOLLOWED.test(rel)) return found;
    const text = String(body(rel));
    const next = new Set();
    const missing = new Set();
    for (const [word] of text.matchAll(PATH_IN_TEXT)) {
      const ref = word.replace(/^.*res:\/\//, "");
      const near = path.posix.join(path.posix.dirname(rel), ref);
      const fits = [ref, near].filter((at) => files.has(at));
      const like = fits.length
        ? fits
        : (named.get(path.posix.basename(ref)) ?? []).filter((at) => at.endsWith(ref));
      if (like.length) for (const at of like) next.add(at);
      else missing.add(ref);
    }
    const parted = rel.endsWith(".gd") ? preloadNames(text) : [];
    for (const end of parted ?? [])
      for (const at of files) if (at.endsWith(end.replace(/^.*res:\/\//, ""))) next.add(at);
    if (classWord) for (const [word] of text.matchAll(classWord)) next.add(classes.get(word));
    next.delete(rel);
    found.next = [...next];
    found.unclear = !parted || (rel.endsWith(".gd") && text.includes("uid://"));
    if (missing.size) found.print += ` without ${[...missing].sort().join(" ")}`;
    return found;
  };

  const native = [...files].filter(
    (rel) =>
      /^(?:addons|native)\//.test(rel) && /\.(?:gdextension|so|dylib|dll)$|\/bin\//.test(rel),
  );
  const shared = sha(
    [
      engineId(engine),
      process.platform,
      ...rules,
      ...["project.godot", ...native].filter((rel) => files.has(rel)).map((rel) => node(rel).print),
      ...[...classes].map(([name, rel]) => `${name} ${rel}`).sort(),
    ].join("\n"),
  );

  const keys = new Map();
  const keyOf = (asked, rel) => {
    const seen = new Set([rel]);
    for (const at of seen) {
      const { next, unclear } = node(at);
      if (unclear) return null;
      for (const to of next) seen.add(to);
    }
    return sha([shared, asked, ...[...seen].sort().map((at) => node(at).print)].join("\n"));
  };

  return {
    // quirk: null for a script whose needs cannot be told from its text; it is always loaded.
    key(kind, rel) {
      const asked = `${kind} ${rel}`;
      if (!keys.has(asked)) keys.set(asked, keyOf(asked, rel));
      return keys.get(asked);
    },
    // quirk: Godot reads the files themselves, so an edit during the run would prove a text it never saw.
    unchangedSince(ms) {
      const folders = entries.filter((entry) => entry.dir).map((entry) => entry.rel);
      try {
        return [...read.keys(), ...folders, "."].every(
          (rel) => statSync(path.join(sketchDir, rel)).ctimeMs < ms,
        );
      } catch {
        return false;
      }
    },
  };
}
