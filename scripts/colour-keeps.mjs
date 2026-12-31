import { isSignalRed } from "./signal-red.mjs";

export const COLOUR_KEEPS_RULES = { red: "L78r", amber: "L78a" };
const DANGER_HOMES = ["src/boss/"];
const DANGER_BASES = ["src/combat/enemy.gd", "src/boss/colossal_boss.gd"];
const TABLES = new Set(["src/core/palette.gd", "src/core/colour_meanings.gd"]);
const TOKENS = "src/ui/ui_tokens.gd";

const NUMBER = String.raw`\s*(\d*\.?\d+|\d+\.)\s*`;
const COLOURS = new RegExp(
  [
    // quirk: meaningOfMatch reads the word before the dot. Asked for here, it would be tried at every word of the source.
    String.raw`\.(?<name>[A-Z][A-Z_]+)\b`,
    String.raw`"(?<row>AMBER|HAZARD)"`,
    String.raw`\.of\("(?<meaning>danger)"`,
    String.raw`["'=]#?(?<hex>[0-9a-fA-F]{6})(?:[0-9a-fA-F]{2})?["'\]]`,
    String.raw`Color\.hex\(\s*0x(?<long>[0-9a-fA-F]{6})[0-9a-fA-F]{2}\b`,
    String.raw`(?<maker>\bColor8?|\bvec[34]|\.from_rgba8)\(${NUMBER},${NUMBER},${NUMBER}`,
  ].join("|"),
  "g",
);
const NAMED = {
  AMBER: "amber",
  HAZARD: "red",
  ORANGE: "amber",
  DARK_ORANGE: "amber",
  RED: "red",
  ORANGE_RED: "red",
  CRIMSON: "red",
  FIREBRICK: "red",
  TOMATO: "red",
};
const ENGINE_NAMES = new Set([
  "ORANGE",
  "DARK_ORANGE",
  "RED",
  "ORANGE_RED",
  "CRIMSON",
  "FIREBRICK",
  "TOMATO",
]);
const BAKED = /mask|wear|worn|SurfaceTool|set_pixel|finish/i;

const linear = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);

function readsAmber(r, g, b) {
  const [x, y, z] = [r, g, b].map(linear);
  const l = Math.cbrt(0.4122214708 * x + 0.5363325363 * y + 0.0514459929 * z);
  const m = Math.cbrt(0.2119034982 * x + 0.6806995451 * y + 0.1073969566 * z);
  const s = Math.cbrt(0.0883024619 * x + 0.2817188376 * y + 0.6299787005 * z);
  const light = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s;
  const a = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s;
  const c = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s;
  const hue = (Math.atan2(c, a) * 180) / Math.PI;
  // quirk: these bounds leave out brass (hue 90), copper (dark), sand and lamp cream (pale) and the orange of heat (hue 47).
  return hue >= 58 && hue <= 80 && Math.hypot(a, c) >= 0.125 && light >= 0.72 && light <= 0.86;
}

const fromHex = (hex) => [0, 2, 4].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255);

export function meaningOf(r, g, b) {
  // quirk: a value above 1 is the same colour, brighter.
  const top = Math.max(1, r, g, b);
  const parts = [r / top, g / top, b / top];
  if (isSignalRed(...parts)) return "red";
  return readsAmber(...parts) ? "amber" : "";
}

function meaningOfMatch(found, line, tokens) {
  const { groups } = found;
  const { name, row, meaning, hex, long, maker } = groups;
  if (name) {
    const alias = /\w*$/.exec(found.input.slice(Math.max(0, found.index - 9), found.index))[0];
    if (alias === "UiTokens") return tokens.get(name) ?? "";
    return ENGINE_NAMES.has(name) === (alias === "Color") ? (NAMED[name] ?? "") : "";
  }
  if (row) return NAMED[row];
  if (meaning) return "red";
  if (hex ?? long) return meaningOf(...fromHex(hex ?? long));
  const scale = maker === "Color8" || maker === ".from_rgba8" ? 255 : 1;
  const [r, g, b] = [found[7], found[8], found[9]].map((v) => Number(v) / scale);
  // quirk: a shader's (1, 0, 0) is a direction, and worn edges are baked as (0.88, 0.06, 0). Nobody sees either as red.
  if (b === 0 && g <= 0.16 && (maker.startsWith("vec") || BAKED.test(line))) return "";
  return meaningOf(r, g, b);
}

// quirk: comments become blanks, so every place in the code keeps its line and column.
export function withoutComments(text, shader) {
  const blank = (part) => part.replace(/[^\n]/g, " ");
  if (shader) return text.replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g, blank);
  return text.replace(/"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|#[^\n]*/g, (part) =>
    part[0] === "#" ? blank(part) : part,
  );
}

const SAYS = { red: /\bdanger: \S.{7,}/i, amber: /\bgoal: \S.{7,}/i };
const ASK = {
  red: "red means danger and nothing else. If this warns of a blow, say which: `danger: <what hits the player>` in a comment on this line or right above. Otherwise take another colour",
  amber:
    "amber means the goal and nothing else. If this shows the way to the goal, say how: `goal: <what it points at>` in a comment on this line or right above. Usable is cream, the player's own is teal",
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

function commentsAt(lines, code, index) {
  const own = (at) => lines[at].slice(code[at].trimEnd().length);
  let said = own(index);
  for (let at = index - 1; at >= 0 && !code[at].trim() && lines[at].trim(); at--)
    said = `${own(at)}\n${said}`;
  return said;
}

function tokenMeanings(rels, read) {
  const out = new Map();
  if (!rels.has(TOKENS)) return out;
  for (const [, name, value] of read(TOKENS).matchAll(/^const (\w+) :?= *(.+)$/gm)) {
    const [first] = value.matchAll(COLOURS);
    const meaning = first && meaningOfMatch(first, value, out);
    if (meaning) out.set(name, meaning);
  }
  return out;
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
  const tokens = tokenMeanings(known, read);
  const out = [];
  for (const rel of drawn) {
    const text = read(rel);
    let code;
    let row;
    let lines;
    let danger;
    for (const match of text.matchAll(COLOURS)) {
      const end = text.indexOf("\n", match.index);
      const around = text.slice(
        text.lastIndexOf("\n", match.index) + 1,
        end < 0 ? text.length : end,
      );
      const colour = meaningOfMatch(match, around, tokens);
      if (!colour) continue;
      if (!code) {
        lines = text.split("\n");
        code = withoutComments(text, !rel.endsWith(".gd"));
        row = code.split("\n");
      }
      if (!code.startsWith(match[0], match.index)) continue;
      const index = code.slice(0, match.index).split("\n").length - 1;
      danger ??= isDangerCode(rel, known, read);
      if (colour === "red" && (danger || row[index].includes('"allegiance": "hostile"'))) continue;
      if (SAYS[colour].test(commentsAt(lines, row, index))) continue;
      out.push({ rule: COLOUR_KEEPS_RULES[colour], rel, line: index + 1, message: ASK[colour] });
    }
  }
  return out;
}
