import { stripGdLineComment } from "./sketch-lint-arch.mjs";

// L61. A texture with several layers that is freed soon after its upload crashes the graphics driver (Godot 4.7.2).
// So all of them are read by BackgroundLoads and held by LayeredTextures, and this names every other way in.
// It does not follow a path handed over in a variable or an argument: load(path) is not named.

export const KEEPER = "src/core/layered_textures.gd";
const LOADER = "src/core/background_loads.gd";
const LAYERED = /^importer="(?:2d_array_texture|cubemap_texture|cubemap_array_texture)"$/m;
const NAMED = /^\[ext_resource\b.*\bpath="res:\/\/([^"]+)"/;
const READ =
  /(?<![\w.])(?:(preload|load)|ResourceLoader\.(?:load|load_threaded_request|load_threaded_get|get_cached_ref))\(\s*(?:"res:\/\/([^"]+)"|(?:\w+\.)*([A-Z][A-Z\d_]*)\b)/g;
const MADE = /\b(Texture2DArray|Cubemap|CubemapArray)\.new\(/g;
const CONST = /^\s*const\s+([A-Z][A-Z\d_]*)\b[^=\n]*=\s*"res:\/\/([^"]+)"/gm;

const escaped = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

// "a_%s.webp" stands for every file of that folder it can become.
function matcher(paths) {
  return (name) => {
    if (!name.includes("%")) return paths.has(name) ? [name] : [];
    const shape = new RegExp(`^${name.split(/%[sd]/).map(escaped).join("[^/]+")}$`);
    return [...paths].filter((each) => shape.test(each));
  };
}

function wholeRun(keeper) {
  const list = /^const WHOLE_RUN\b[^[]*\[[^\]]*\]\s*=\s*\[([^\]]*)\]/m.exec(keeper)?.[1] ?? "";
  return new Set([...list.matchAll(/"res:\/\/([^"]+)"/g)].map((found) => found[1]));
}

// Every list holds { rel, text }.
export function lintLayeredTextures({ imports, resources, scripts }) {
  const layered = new Set(
    imports.filter(({ text }) => LAYERED.test(text)).map(({ rel }) => rel.replace(/\.import$/, "")),
  );
  const keeper = scripts.find(({ rel }) => rel === KEEPER)?.text ?? "";
  const always = wholeRun(keeper);
  const which = matcher(layered);
  const out = [];
  const report = (rel, line, message) =>
    out.push({ rule: "L61", rel, line, message, unconditional: true });

  for (const { rel, text } of resources)
    text.split("\n").forEach((line, at) => {
      const name = NAMED.exec(line)?.[1];
      if (name && layered.has(name) && !always.has(name))
        report(
          rel,
          at + 1,
          `names ${name}, which has layers. Read by a pool thread it can crash the driver: set it from a script with BackgroundLoads.scan(), or add it to WHOLE_RUN in ${KEEPER} and to the loading list in game.gd`,
        );
    });

  const constants = new Map();
  const files = scripts.map(({ rel, text }) => {
    const own = new Map();
    for (const [, constant, name] of text.matchAll(CONST)) {
      const paths = which(name);
      if (!paths.length) continue;
      own.set(constant, paths);
      constants.set(constant, paths);
    }
    return { rel, text, own };
  });
  for (const { rel, text, own } of files) {
    if (rel === LOADER) continue;
    const place = (at) => {
      const from = text.lastIndexOf("\n", at) + 1;
      const line = text.slice(from, text.indexOf("\n", at) >>> 0);
      return {
        line: text.slice(0, from).split("\n").length,
        commented: stripGdLineComment(line).length <= at - from,
      };
    };
    for (const { 0: whole, 1: call, 2: name, 3: constant, index } of text.matchAll(READ)) {
      const other = constant && whole.includes(`.${constant}`) ? constants : own;
      const paths = name ? which(name) : (other.get(constant) ?? []);
      if (!paths.length || (call === "preload" && paths.every((each) => always.has(each))))
        continue;
      const { line, commented } = place(index);
      if (!commented)
        report(
          rel,
          line,
          `reads ${paths[0]}, which has layers, past the one loader: use BackgroundLoads.scan()`,
        );
    }
    for (const { 1: made, index } of text.matchAll(MADE)) {
      const length = text.slice(index).search(/^(?:static )?func |^class /m);
      const rest = text.slice(index, length < 0 ? undefined : index + length);
      const { line, commented } = place(index);
      if (!commented && !/^[^#\n]*\bLayeredTextures\.keep\(/m.test(rest))
        report(
          rel,
          line,
          `makes a ${made} and does not hand it to LayeredTextures.keep(), so it can be freed too early and crash the driver`,
        );
    }
  }
  return out;
}
