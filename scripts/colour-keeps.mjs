import { isSignalRed } from "./signal-red.mjs";

export const COLOUR_KEEPS_RULES = { red: "L76r", amber: "L76a" };
const DANGER_HOMES = ["src/boss/"];
const DANGER_BASES = ["src/combat/enemy.gd", "src/boss/colossal_boss.gd"];
const TABLES = new Set(["src/core/palette.gd", "src/core/colour_meanings.gd"]);
// quirk: the widest gap at which a literal still reads as the goal lamp's amber (OKLab).
const NEAR_AMBER = 0.045;

const LINE =
  /AMBER|HAZARD|\.of\("danger"|"#?[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?"|(?:Color8?|vec[34])\(\s*[\d.]|Color\.(?:RED|ORANGE_RED|CRIMSON|FIREBRICK|TOMATO)\b/g;
const NAMES = /\b\w+\.(AMBER|HAZARD)\b|"(AMBER|HAZARD)"|\.of\("(danger)"/g;
const HEX = /"#?([0-9a-fA-F]{6})(?:[0-9a-fA-F]{2})?"/g;
const PARTS =
  /\b(Color8?|vec[34])\(\s*(\d*\.?\d+|\d+\.)\s*,\s*(\d*\.?\d+|\d+\.)\s*,\s*(\d*\.?\d+|\d+\.)/g;
const NAMED_REDS = /\bColor\.(RED|ORANGE_RED|CRIMSON|FIREBRICK|TOMATO)\b/g;

const linear = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);

function oklab(r, g, b) {
  const [x, y, z] = [r, g, b].map(linear);
  const l = Math.cbrt(0.4122214708 * x + 0.5363325363 * y + 0.0514459929 * z);
  const m = Math.cbrt(0.2119034982 * x + 0.6806995451 * y + 0.1073969566 * z);
  const s = Math.cbrt(0.0883024619 * x + 0.2817188376 * y + 0.6299787005 * z);
  return [
    0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
  ];
}

const fromHex = (hex) => [0, 2, 4].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255);
const AMBER = oklab(...fromHex("e5a044"));

export function meaningOf(r, g, b) {
  if (isSignalRed(r, g, b)) return "red";
  return Math.hypot(...oklab(r, g, b).map((v, i) => v - AMBER[i])) < NEAR_AMBER ? "amber" : "";
}

export function coloursOn(line) {
  const out = [];
  for (const m of line.matchAll(NAMES)) out.push((m[1] ?? m[2]) === "AMBER" ? "amber" : "red");
  for (const _ of line.matchAll(NAMED_REDS)) out.push("red");
  for (const m of line.matchAll(HEX)) out.push(meaningOf(...fromHex(m[1])));
  for (const m of line.matchAll(PARTS)) {
    const [r, g, b] = m.slice(2, 5).map((v) => Number(v) / (m[1] === "Color8" ? 255 : 1));
    // quirk: a shader's (1, 0, 0) is a direction. Worn edges are baked as (0.88, 0.06, 0): a mask, never seen as red.
    const mask = b === 0 && (g > 0 ? g <= 0.16 : m[1].startsWith("vec") || /mask/i.test(line));
    if (!mask && Math.max(r, g, b) <= 1) out.push(meaningOf(r, g, b));
  }
  return out.filter(Boolean);
}

function splitComment(line, shader) {
  if (shader) {
    const at = line.indexOf("//");
    return at < 0 ? [line, ""] : [line.slice(0, at), line.slice(at)];
  }
  let quoted = false;
  for (let i = 0; i < line.length; i++) {
    if (line[i] === '"' && line[i - 1] !== "\\") quoted = !quoted;
    else if (line[i] === "#" && !quoted) return [line.slice(0, i), line.slice(i)];
  }
  return [line, ""];
}

const SAYS = {
  red: /(?:#|\/\/) danger: \S.{7,}/,
  amber: /(?:#|\/\/) goal: \S.{7,}/,
};
const ASK = {
  red: "red means danger and nothing else. If this warns of a blow, say which: `danger: <what hits the player>` in a comment on this line or the one above. Otherwise take another colour",
  amber:
    "amber means the goal and nothing else. If this shows the way to the goal, say how: `goal: <what it points at>` in a comment on this line or the one above. Usable is cream, the player's own is teal",
};

function isDangerCode(rel, rels, read) {
  if (DANGER_HOMES.some((home) => rel.startsWith(home))) return true;
  let cur = rel;
  for (let i = 0; rels.has(cur) && i < 16; i++) {
    if (DANGER_BASES.includes(cur)) return true;
    cur = /^extends\s+"res:\/\/([^"]+)"/m.exec(read(cur))?.[1];
  }
  return false;
}

export function lintColourKeeps(rels, read) {
  const drawn = rels.filter(
    (rel) =>
      !TABLES.has(rel) &&
      !rel.startsWith("src/dev/") &&
      ((rel.startsWith("src/") && rel.endsWith(".gd")) ||
        (/^(src|assets)\//.test(rel) && /\.gdshader(inc)?$/.test(rel))),
  );
  const known = new Set(drawn);
  const out = [];
  for (const rel of drawn) {
    const text = read(rel);
    let lines;
    let danger;
    let last = -1;
    let number = 0;
    let counted = 0;
    for (const { index } of text.matchAll(LINE)) {
      for (let at; (at = text.indexOf("\n", counted)) >= 0 && at < index; counted = at + 1)
        number++;
      if (number === last) continue;
      last = number;
      lines ??= text.split("\n");
      const shader = !rel.endsWith(".gd");
      const [code, comment] = splitComment(lines[number], shader);
      if (!code.trim()) continue;
      const colours = coloursOn(code);
      if (!colours.length) continue;
      const above = splitComment(lines[number - 1] ?? "", shader);
      const said = above[0].trim() ? comment : `${above[1]}\n${comment}`;
      danger ??= isDangerCode(rel, known, read);
      for (const colour of colours) {
        if (colour === "red" && (danger || code.includes('"allegiance": "hostile"'))) continue;
        if (SAYS[colour].test(said)) continue;
        const rule = COLOUR_KEEPS_RULES[colour];
        out.push({ rule, rel, line: number + 1, message: ASK[colour] });
      }
    }
  }
  return out;
}
