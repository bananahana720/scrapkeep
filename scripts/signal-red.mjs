const DOMAINS_FILE = "src/core/colour_meanings.gd";
const LOOK_KEYS = "ambient|fog|sun|fill|sky|horizon|zenith|haze|sky_top|sky_horizon|fog_color";
const NAMED = /\bColor\.(RED|ORANGE_RED|CRIMSON|FIREBRICK|TOMATO)\b|\bPalette\.HAZARD\b/g;
const HEX = /\bColor(?:\.html)?\(\s*"#?([0-9a-fA-F]{6})(?:[0-9a-fA-F]{2})?"/g;
const PARTS = /\bColor(8)?\(\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)/g;

export function isSignalRed(r, g, b) {
  const high = Math.max(r, g, b);
  const spread = high - Math.min(r, g, b);
  if (high !== r || !spread) return false;
  const hue = (60 * (g - b)) / spread;
  return hue >= -10 && hue <= 14 && spread / high >= 0.65 && high >= 0.6 && high <= 1;
}

const fromHex = (hex) => [0, 2, 4].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255);

export function redsIn(text) {
  const out = [];
  for (const match of text.matchAll(HEX))
    if (isSignalRed(...fromHex(match[1]))) out.push({ at: match.index, colour: `#${match[1]}` });
  for (const match of text.matchAll(PARTS)) {
    const scale = match[1] ? 255 : 1;
    if (isSignalRed(...match.slice(2, 5).map((part) => Number(part) / scale)))
      out.push({ at: match.index, colour: `${match[0]})` });
  }
  return out;
}

function playerDomain(read) {
  const block = /"player":\s*\{([\s\S]*?)\n\t\},/.exec(read(DOMAINS_FILE))?.[1] ?? "";
  const list = (key) =>
    [
      ...(new RegExp(`"${key}":\\s*\\[([^\\]]*)\\]`).exec(block)?.[1] ?? "").matchAll(
        /"res:\/\/([^"]+)"/g,
      ),
    ].map((match) => match[1]);
  const files = new Set(list("files"));
  const dirs = list("dirs");
  return (rel) => files.has(rel) || dirs.some((dir) => rel.startsWith(dir));
}

function rowsOfLooks(code) {
  const key = new RegExp(`"(?:${LOOK_KEYS})"\\s*:`, "g");
  const rows = [];
  const open = [];
  for (let at = 0; at < code.length; at++) {
    if (code[at] === "{") open.push(at);
    else if (code[at] === "}" && open.length) {
      const from = open.pop();
      const own = code.slice(from + 1, at).replace(/\{[^{}]*\}/g, "");
      if (new Set(own.match(key) ?? []).size >= 2) rows.push({ from, text: code.slice(from, at) });
    }
  }
  return rows;
}

export function lintSignalRed(rels, read) {
  const scripts = rels.filter((rel) => rel.endsWith(".gd") && rel.startsWith("src/"));
  if (!scripts.includes(DOMAINS_FILE)) return [];
  const isPlayer = playerDomain(read);
  const looks = new RegExp(`"(?:${LOOK_KEYS})"`, "g");
  const out = new Map();
  const add = (rel, code, at, colour, whose) => {
    const line = code.slice(0, at).split("\n").length;
    out.set(`${rel}:${line}`, {
      rule: "L44",
      rel,
      line,
      message: `${colour} reads as the danger red in ${whose}, so a player stops seeing the warnings. Pick a colour away from red and orange-red`,
    });
  };
  for (const rel of scripts) {
    const text = read(rel);
    const player = isPlayer(rel);
    const mayHaveRows = new Set(text.match(looks) ?? []).size >= 2;
    if (!text.includes("Color") && !text.includes("Palette.HAZARD")) continue;
    if (!player && !mayHaveRows) continue;
    const code = text.replace(/(^|\s)#[^\n"]*$/gm, "$1");
    if (player)
      for (const { at, colour } of redsIn(code)) add(rel, code, at, colour, "a player effect");
    for (const row of mayHaveRows ? rowsOfLooks(code) : []) {
      const found = [
        ...redsIn(row.text),
        ...[...row.text.matchAll(NAMED)].map((m) => ({ at: m.index, colour: m[0] })),
      ];
      for (const { at, colour } of found) add(rel, code, row.from + at, colour, "an arena's light");
    }
  }
  return [...out.values()];
}
