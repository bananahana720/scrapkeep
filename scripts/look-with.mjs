const ROWS = [
  [
    /^sketches\/core-loop\/assets\/models\/.*(?:pilot|anim|brindle)[^/]*\.glb$/,
    "node scripts/motion-check.mjs <model> && node scripts/clip-look.mjs <model> <clip>",
  ],
  [
    /^sketches\/core-loop\/(?:src\/(?:combat|boss)\/|src\/presentation\/.*_fx)/,
    "node scripts/attack-film.mjs <kind> --front, then node scripts/film-check.mjs <film>",
  ],
  [
    /^sketches\/core-loop\/(?:src\/(?:world|movement)\/|assets\/park\/)/,
    "node scripts/robots.mjs --parks <changed park> --seconds 60",
  ],
  [/^sketches\/core-loop\/src\/ui\//, "npm run dev:console -- recipe combat-visual-check"],
  [
    /^sketches\/core-loop\/(?:src\/presentation\/|assets\/(?!audio|music|registry|asset_budgets))/,
    "node scripts/agent-play.mjs start --session <new name> --stage <park>, then open its pictures",
  ],
];

export function lookWith(files) {
  const found = new Map();
  for (const file of files) {
    const row = ROWS.find(([pattern]) => pattern.test(file));
    if (row) found.set(row[1], [...(found.get(row[1]) ?? []), file]);
  }
  return [...found].map(([command, seen]) => ({ command, files: seen }));
}
