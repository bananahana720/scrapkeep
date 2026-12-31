const NOISE =
  /\b\w*(?:hash|grain|dice|noise|patch|fbm|rand|voronoi|cellular)\w*\s*\(|\btexture(?!Size)\w*\s*\(/;
const CELL_HASH = /\b\w*(?:hash|grain|dice|noise|rand)\w*\s*\(/g;
const SLOPE = /\bdFd[xy](?:Coarse|Fine)?\s*\(/g;

const blank = (text) =>
  text.replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g, (hit) => hit.replace(/[^\n]/g, " "));
const lineAt = (code, at) => code.slice(0, at).split("\n").length;

function argument(code, open) {
  let depth = 1;
  let at = open;
  while (at < code.length && depth) {
    if (code[at] === "(") depth++;
    else if (code[at] === ")") depth--;
    at++;
  }
  return code.slice(open, at - 1);
}

function blocks(code) {
  const out = [];
  let depth = 0;
  let from = 0;
  for (let at = 0; at < code.length; at++) {
    if (code[at] === "{") depth++;
    else if (code[at] === "}" && --depth === 0) {
      out.push({ from, text: code.slice(from, at + 1) });
      from = at + 1;
    }
  }
  return out;
}

const uses = (text, names) => [...names].some((name) => new RegExp(`\\b${name}\\b`).test(text));

export function unevenCorners(source) {
  const code = blank(source);
  const cells = new Set([...code.matchAll(/\b(\w+)\s*=\s*floor\s*\(/g)].map((match) => match[1]));
  if (!cells.size) return [];
  const beside = new RegExp(
    `\\b(?:${[...cells].join("|")})\\s*\\+\\s*(?:1\\.0\\b|vec[234]\\s*\\()`,
  );
  const lines = [...code.matchAll(CELL_HASH)]
    .filter((match) => beside.test(argument(code, match.index + match[0].length)))
    .map((match) => lineAt(code, match.index));
  return [...new Set(lines)];
}

export function screenSlopes(source) {
  const code = blank(source);
  const out = [];
  for (const { from, text } of blocks(code)) {
    if (!/\bNORMAL\w*\s*=/.test(text)) continue;
    const rough = new Set();
    const assigned = [...text.matchAll(/\b(\w+)(?:\.\w+)?\s*(?:[+\-*/]?=)(?!=)\s*([^;]+);/g)];
    for (let grew = true; grew;) {
      grew = false;
      for (const [, name, value] of assigned) {
        const of = value.replace(SLOPE, "slope(");
        if (rough.has(name) || name.startsWith("NORMAL")) continue;
        if (!NOISE.test(of) && !uses(of, rough)) continue;
        rough.add(name);
        grew = true;
      }
    }
    for (const match of text.matchAll(SLOPE)) {
      const of = argument(text, match.index + match[0].length);
      if (NOISE.test(of) || uses(of, rough)) out.push(lineAt(code, from + match.index));
    }
  }
  return [...new Set(out)];
}

export function zeroDepths(source) {
  const code = blank(source);
  const out = [...code.matchAll(/\bPOSITION\.z\s*=\s*0(?:\.0*)?\s*[;*]/g)].map((m) => m.index);
  for (const match of code.matchAll(/\bPOSITION\s*=\s*vec4\s*\(/g)) {
    let args = argument(code, match.index + match[0].length);
    for (let was; was !== args;) [was, args] = [args, args.replace(/\([^()]*\)/g, "")];
    const parts = args.split(",");
    if (parts.length > 2 && /^\s*0(?:\.0*)?\s*$/.test(parts.at(-2))) out.push(match.index);
  }
  return out.sort((a, b) => a - b).map((at) => lineAt(code, at));
}

export function lintShaderText(rels, read) {
  return rels
    .filter((rel) => /\.(?:gd|gdshader|gdshaderinc)$/.test(rel))
    .flatMap((rel) => {
      const text = read(rel);
      const depths = zeroDepths(text).map((line) => ({
        rule: "L74",
        rel,
        line,
        message:
          "clip depth 0.0 is the far end in Vulkan but right before the lens in OpenGL, so a player sees it cover the world. Write CLIP_SPACE_FAR * w",
      }));
      if (rel.endsWith(".gd")) return depths;
      return [
        ...depths,
        ...unevenCorners(text).map((line) => ({
          rule: "L42",
          rel,
          line,
          message:
            "a random value read at cell + 1.0 is rounded unlike the same corner seen from the next cell, so a player sees a ruler-straight step in the ground. Read floor(cell + 1.5), or world_next(cell, corner)",
        })),
        ...screenSlopes(text).map((line) => ({
          rule: "L43",
          rel,
          line,
          message:
            "a normal bent by dFdx/dFdy of noise or a texture is one value for four pixels, so a player sees the surface flicker when the camera moves. Take the slope from the noise itself, or use a normal map",
        })),
      ];
    });
}
