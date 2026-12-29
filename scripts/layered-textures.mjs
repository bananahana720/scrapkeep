import { stripGdLineComment } from "./sketch-lint-arch.mjs";

export const KEEPER = "src/core/layered_textures.gd";
const LOADER = "src/core/background_loads.gd";
const LAYERED = /^importer="(?:2d_array_texture|cubemap_texture|cubemap_array_texture)"$/m;
const UID = /^uid="(uid:\/\/\w+)"/m;
const NAMED = /^\[ext_resource\b.*\bpath="res:\/\/([^"]+)"/;
const READ =
  /(?<![\w.])(?:(preload|load)|ResourceLoader\.(?:load|load_threaded_request|load_threaded_get|get_cached_ref))\(\s*(?:["']((?:res|uid):\/\/[^"']+)["']|((?:\w+\.)*)([A-Z][A-Z\d_]*)\b)/g;
const MADE = /\b(?:(\w+)\s*(?::\s*\w*\s*)?=\s*)?(Texture2DArray|Cubemap|CubemapArray)\.new\(/g;
const CONST = /^\s*const\s+([A-Z][A-Z\d_]*)\b[^=\n]*=\s*["']((?:res|uid):\/\/[^"']+)["']/gm;
const SCRIPT = /^\s*const\s+(\w+)\b[^=\n]*=\s*preload\(\s*["']res:\/\/([^"']+\.gd)["']/gm;
const CLASS = /^class_name\s+(\w+)/m;

const escaped = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

function matcher(paths, uids) {
  return (written) => {
    if (written.startsWith("uid://")) return uids.has(written) ? [uids.get(written)] : [];
    const name = written.replace("res://", "");
    if (!name.includes("%")) return paths.has(name) ? [name] : [];
    const shape = new RegExp(`^${name.split(/%[sd]/).map(escaped).join("[^/]+")}$`);
    return [...paths].filter((each) => shape.test(each));
  };
}

function wholeRun(keeper) {
  const list = /^const WHOLE_RUN\b[^[]*\[[^\]]*\]\s*=\s*\[([^\]]*)\]/m.exec(keeper)?.[1] ?? "";
  return new Set([...list.matchAll(/["']res:\/\/([^"']+)["']/g)].map((found) => found[1]));
}

export function lintLayeredTextures({ imports, resources, scripts }) {
  const layered = new Set(
    imports.filter(({ text }) => LAYERED.test(text)).map(({ rel }) => rel.replace(/\.import$/, "")),
  );
  const keeper = scripts.find(({ rel }) => rel === KEEPER)?.text ?? "";
  const always = wholeRun(keeper);
  const uids = new Map(
    imports
      .map(({ rel, text }) => [UID.exec(text)?.[1], rel.replace(/\.import$/, "")])
      .filter(([uid, rel]) => uid && layered.has(rel)),
  );
  const which = matcher(layered, uids);
  const out = [];
  const report = (rel, line, message) =>
    out.push({ rule: "L63", rel, line, message, unconditional: true });

  for (const { rel, text } of resources) {
    if (!text.includes("[ext_resource")) continue;
    let pos = text.indexOf("[ext_resource");
    let cursor = 0;
    let lineNo = 1;
    while (pos >= 0) {
      const lineStart = text.lastIndexOf("\n", pos - 1) + 1;
      const lineEnd = text.indexOf("\n", pos);
      const line = text.slice(lineStart, lineEnd < 0 ? text.length : lineEnd);
      const name = NAMED.exec(line)?.[1];
      if (name && layered.has(name) && !always.has(name)) {
        while (cursor < lineStart) {
          const nl = text.indexOf("\n", cursor);
          if (nl < 0 || nl >= lineStart) {
            cursor = lineStart;
            break;
          }
          lineNo += 1;
          cursor = nl + 1;
        }
        report(
          rel,
          lineNo,
          `names ${name}, which has layers. Read by a pool thread it can crash the driver: set it from a script with BackgroundLoads.scan(), or add it to WHOLE_RUN in ${KEEPER} and to the loading list in game.gd`,
        );
      }
      pos = lineEnd < 0 ? -1 : text.indexOf("[ext_resource", lineEnd + 1);
    }
  }

  const constants = new Map();
  const byName = new Map();
  const files = scripts.map(({ rel, text }) => {
    const own = new Map();
    if (text.includes("class_name ")) {
      const named = CLASS.exec(text)?.[1];
      if (named) byName.set(named, rel);
    }
    if (text.includes("const ") && (text.includes("res://") || text.includes("uid://"))) {
      for (const [, constant, name] of text.matchAll(CONST)) {
        const paths = which(name);
        if (!paths.length) continue;
        own.set(constant, paths);
        constants.set(constant, paths);
      }
    }
    return { rel, text, own };
  });
  const ownOf = new Map(files.map(({ rel, own }) => [rel, own]));
  for (const { rel, text, own } of files) {
    if (rel === LOADER) continue;
    const mayRead =
      text.includes("load(") || text.includes("load_threaded") || text.includes("get_cached_ref(");
    const mayMake = text.includes("Texture2DArray") || text.includes("Cubemap");
    if (!mayRead && !mayMake) continue;
    const place = (at) => {
      const from = text.lastIndexOf("\n", at) + 1;
      const line = text.slice(from, text.indexOf("\n", at) >>> 0);
      return {
        line: text.slice(0, from).split("\n").length,
        commented: stripGdLineComment(line).length <= at - from,
      };
    };
    if (mayRead) {
      const others = text.includes("preload(")
        ? new Map([...text.matchAll(SCRIPT)].map((found) => [found[1], found[2]]))
        : new Map();
      const holder = (before) => {
        const other = before.split(".").at(-2);
        if (!other || other === "self") return own;
        return ownOf.get(others.get(other) ?? byName.get(other)) ?? constants;
      };
      for (const { 1: call, 2: name, 3: before, 4: constant, index } of text.matchAll(READ)) {
        const paths = name ? which(name) : (holder(before).get(constant) ?? []);
        if (!paths.length || (call === "preload" && paths.every((each) => always.has(each))))
          continue;
        const { line, commented } = place(index);
        if (!commented)
          report(
            rel,
            line,
            `reads ${paths[0]}, which has layers, past the one loader: use BackgroundLoads.scan(). This rule cannot follow a path that comes from a variable, an array, a dictionary or joined pieces: look for those yourself`,
          );
      }
    }
    if (!mayMake) continue;
    for (const { 1: kept, 2: made, index } of text.matchAll(MADE)) {
      const length = text.slice(index).search(/^(?:static )?func |^class /m);
      const rest = text.slice(index, length < 0 ? undefined : index + length);
      const { line, commented } = place(index);
      const held = new RegExp(
        `^[^#\\n]*\\bLayeredTextures\\.keep\\(${kept ? `[^#\\n]*\\b${kept}\\b` : ""}`,
        "m",
      );
      if (!commented && !held.test(rest))
        report(
          rel,
          line,
          `makes a ${made} and does not hand it to LayeredTextures.keep(), so it can be freed too early and crash the driver`,
        );
    }
  }
  return out;
}
