import { createHash } from "node:crypto";
import {
  existsSync,
  appendFileSync,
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

// quirk: the places where a script, scene or resource says for certain which file it needs.
const NEEDED = {
  ".gd":
    /(?:^[ \t]*(?:class(?:_name)?\s+\w+\s+)?extends[ \t]+|\bpreload\s*\(\s*)(["'])([^"'\n]+)\1(?!\s*\+)/gm,
  ".tscn": /^\[ext_resource\b[^\n]*?\bpath=(")([^"\n]+)"/gm,
};
NEEDED[".tres"] = NEEDED[".tscn"];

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
  const quietly = (work) => {
    try {
      return work();
    } catch {
      return [];
    }
  };
  // quirk: a folder or file that cannot be read holds no proof.
  for (const name of quietly(() => readdirSync(folder))) {
    const file = path.join(folder, name);
    if (name < oldest) quietly(() => rmSync(file, { force: true }));
    else for (const line of quietly(() => readFileSync(file, "utf8").split("\n"))) known.add(line);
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
    // quirk: unclear until it has been read to the end, so a file that cannot be read never counts as known.
    const found = { print: rel, next: [], unclear: !standIn(rel) };
    nodes.set(rel, found);
    if (!found.unclear) return found;
    found.print = `${rel} ${sha(body(rel))}`;
    if (!FOLLOWED.test(rel)) {
      found.unclear = false;
      return found;
    }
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
    let astray = false;
    for (const end of parted ?? []) {
      const fits = [...files].filter((at) => at.endsWith(end.replace(/^.*res:\/\//, "")));
      if (!fits.length) astray = true;
      for (const at of fits) next.add(at);
    }
    // quirk: a name that is odd, or fits no file, may be one that the search above cut short.
    for (const [, , ref] of text.matchAll(NEEDED[path.posix.extname(rel)] ?? /(?!)/g)) {
      const at = ref.startsWith("res://")
        ? path.posix.normalize(ref.slice(6))
        : path.posix.join(path.posix.dirname(rel), ref);
      if (files.has(at)) next.add(at);
      else astray = true;
    }
    if (classWord) for (const [word] of text.matchAll(classWord)) next.add(classes.get(word));
    next.delete(rel);
    found.next = [...next];
    // quirk: a file behind a linked folder is there but in no list.
    const unlisted = [...missing].some((ref) =>
      [ref, path.posix.join(path.posix.dirname(rel), ref)].some((at) =>
        existsSync(path.join(sketchDir, at)),
      ),
    );
    found.unclear =
      !parted || astray || unlisted || (rel.endsWith(".gd") && text.includes("uid://"));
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
