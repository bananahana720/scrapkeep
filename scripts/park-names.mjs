export function namedParkBranches(rel, text, parks) {
  if (!parks.length || !text.includes('"park_')) return [];
  const park = `park_(${parks.join("|")})`;
  const name = `&?"${park}"`;
  const test = `(?:(?:==|!=)\\s*${name}|${name}\\s*(?:==|!=))`;
  const arm = new RegExp(`^\\s*${name}(?:\\s*,\\s*${name})*\\s*:\\s*$`);
  const branch = new RegExp(`^\\s*(?:el)?if\\b.*${test}|\\bif\\b[^"#]*${test}.*\\belse\\b`);
  const file = rel.split("/").at(-1);
  return text.split("\n").flatMap((line, index) => {
    const found = arm.exec(line) ?? (/\b(?:check|eq)\(/.test(line) ? null : branch.exec(line));
    if (!found) return [];
    const named = new RegExp(park).exec(found[0])[1];
    if (new RegExp(`(?:^|_)${named}[_.]`).test(file)) return [];
    return [
      {
        rule: "L49",
        rel,
        line: index + 1,
        message: `makes an exception for park_${named} by name, so it goes red when a plan moves that thing to another park. Put the difference in the park's data row and read it here`,
      },
    ];
  });
}
