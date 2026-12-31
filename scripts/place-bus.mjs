import { stripGdLineComment } from "./sketch-lint-arch.mjs";

// quirk: who may sit on the plain "SFX" bus, by file and by what the line sets.
export const PLAIN_SFX = {
  "src/presentation/audio.gd": ["p.bus"], // quirk: the pool's default: each play sets its lane
  "src/presentation/tube_sound.gd": ["one.bus"],
  "src/presentation/great_show.gd": ["_air.bus"],
  "src/presentation/mix_rows.gd": ["lane_bus"], // quirk: the fallback before the lanes are made
};

const PLAIN = /&?"SFX"/;
// quirk: "SFX" only as the fallback of another lane is no choice of "SFX".
const OTHER_FIRST = /"(?:SfxWarn|Ambient)"/;
const ALIAS = /^const\s+(\w+)\s*(?::\s*\w+\s*)?:?=\s*&?"SFX"/gm;

export function plainSfx(text) {
  if (!text.includes('"SFX"')) return [];
  const names = [...text.matchAll(ALIAS)].map((match) => match[1]);
  const plain = names.length
    ? new RegExp(`${PLAIN.source}|(?<![\\w.])(?:${names.join("|")})\\b`)
    : PLAIN;
  const out = [];
  let func = "";
  text.split("\n").forEach((raw, index) => {
    const code = stripGdLineComment(raw);
    func = /^(?:static\s+)?func\s+(\w+)/.exec(code)?.[1] ?? func;
    const set = /([\w.]+\.bus)\s*=(?!=)\s*(.*)/.exec(code);
    const made = /\bspatial_player\((.*)/.exec(code);
    const given = /^\s+return\s+(.*)/.exec(code);
    const [what, value] = set
      ? [set[1], set[2]]
      : made
        ? ["spatial_player", made[1]]
        : given && /(?:^|_)bus$/.test(func)
          ? [func, given[1]]
          : ["", ""];
    if (plain.test(value) && !OTHER_FIRST.test(value)) out.push({ what, line: index + 1 });
  });
  return out;
}

export function lintPlaceBus(rels, read) {
  return rels
    .filter((rel) => rel.startsWith("src/") && rel.endsWith(".gd"))
    .flatMap((rel) =>
      plainSfx(read(rel))
        .filter(({ what }) => !PLAIN_SFX[rel]?.includes(what))
        .map(({ what, line }) => ({
          rule: "L75",
          rel,
          line,
          message: `${what} puts a sound on plain "SFX", so it stays loud in a fight and clear through a hurt. Use PlaceBus.LANE, or MixRows.lane_bus("warn") for a warning`,
        })),
    );
}
