const regexCache = new Map();

function getParkRegexes(parks) {
  const key = parks.join("|");
  let cached = regexCache.get(key);
  if (!cached) {
    const park = `park_(${key})`;
    const name = `&?"${park}"`;
    const test = `(?:(?:==|!=)\\s*${name}|${name}\\s*(?:==|!=))`;
    cached = {
      parkRe: new RegExp(park),
      arm: new RegExp(`^\\s*${name}(?:\\s*,\\s*${name})*\\s*:\\s*$`),
      branch: new RegExp(`^\\s*(?:el)?if\\b.*${test}|\\bif\\b[^"#]*${test}.*\\belse\\b`),
    };
    regexCache.set(key, cached);
  }
  return cached;
}

const CHECK_OR_EQ_RE = /\b(?:check|eq)\(/;

export function namedParkBranches(rel, text, parks) {
  if (!parks.length || !text.includes('"park_')) return [];
  const { parkRe, arm, branch } = getParkRegexes(parks);
  const file = rel.split("/").at(-1);
  const out = [];
  let pos = text.indexOf('"park_');
  let cursor = 0;
  let lineNo = 1;
  let lastLineStart = -1;
  while (pos >= 0) {
    const lineStart = text.lastIndexOf("\n", pos - 1) + 1;
    const lineEnd = text.indexOf("\n", pos);
    if (lineStart !== lastLineStart) {
      lastLineStart = lineStart;
      const line = text.slice(lineStart, lineEnd < 0 ? text.length : lineEnd);
      const found = arm.exec(line) ?? (CHECK_OR_EQ_RE.test(line) ? null : branch.exec(line));
      if (found) {
        const named = parkRe.exec(found[0])[1];
        if (!new RegExp(`(?:^|_)${named}[_.]`).test(file)) {
          while (cursor < lineStart) {
            const nl = text.indexOf("\n", cursor);
            if (nl < 0 || nl >= lineStart) {
              cursor = lineStart;
              break;
            }
            lineNo += 1;
            cursor = nl + 1;
          }
          out.push({
            rule: "L49",
            rel,
            line: lineNo,
            message: `makes an exception for park_${named} by name, so it goes red when a plan moves that thing to another park. Put the difference in the park's data row and read it here`,
          });
        }
      }
    }
    pos = lineEnd < 0 ? -1 : text.indexOf('"park_', lineEnd + 1);
  }
  return out;
}
