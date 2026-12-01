export function stripFences(content) {
  let fenced = false;
  return String(content ?? "")
    .replace(/\r\n?/g, "\n")
    .split("\n")
    .map((line) => {
      if (/^\s*(```|~~~)/.test(line)) {
        fenced = !fenced;
        return "";
      }
      return fenced ? "" : line;
    });
}

export function visibleMarkdownLines(content, { keepCodeText = false } = {}) {
  return stripFences(content).map((line) =>
    keepCodeText ? line.replace(/`/g, "") : line.replace(/`[^`]*`/g, ""),
  );
}

export function slugifyHeading(heading) {
  return heading
    .replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1")
    .trim()
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s_-]/gu, "")
    .replace(/\s/g, "-");
}

export function collectMarkdownAnchors(content) {
  const lines = visibleMarkdownLines(content, { keepCodeText: true });
  const anchors = new Set();
  const seen = new Map();
  for (const line of lines) {
    const heading = /^#{1,6}\s+(.*?)\s*#*\s*$/.exec(line);
    if (heading) {
      const base = slugifyHeading(heading[1]);
      const count = seen.get(base) ?? 0;
      seen.set(base, count + 1);
      anchors.add(count === 0 ? base : `${base}-${count}`);
    }
    for (const match of line.matchAll(/<a\s+(?:name|id)="([^"]+)"/g)) anchors.add(match[1]);
  }
  return anchors;
}

export function isValidLineAnchor(anchor, lineCount) {
  const match = /^L(\d+)(?:-L(\d+))?$/.exec(anchor);
  if (!match) return false;
  const start = Number(match[1]);
  const end = match[2] ? Number(match[2]) : start;
  return start >= 1 && end >= start && end <= lineCount;
}

export function extractLocalLinks(contentOrLines) {
  const lines = Array.isArray(contentOrLines)
    ? contentOrLines
    : visibleMarkdownLines(contentOrLines);
  const links = [];
  for (const [index, line] of lines.entries()) {
    const lineNumber = index + 1;
    for (const match of line.matchAll(/!?\[[^\]]*\]\((<[^>]+>|[^)]+)\)/g)) {
      const target = match[1]
        .replace(/^<|>$/g, "")
        .replace(/\s+"[^"]*"$/, "")
        .trim();
      if (!target || /^[a-z][a-z0-9+.-]*:/i.test(target)) continue;
      links.push({ line: lineNumber, target });
    }
  }
  return links;
}

function unquoteYaml(value) {
  const trimmed = value.trim();
  if (
    (trimmed.startsWith('"') && trimmed.endsWith('"') && trimmed.length >= 2) ||
    (trimmed.startsWith("'") && trimmed.endsWith("'") && trimmed.length >= 2)
  ) {
    return trimmed.slice(1, -1);
  }
  return trimmed;
}

export function parseYamlFrontmatter(content) {
  const normalized = String(content ?? "").replace(/\r\n?/g, "\n");
  const match = /^---\n([\s\S]*?)\n---\n/.exec(normalized);
  if (!match) return null;
  const rawBlock = match[1];
  const fields = {};
  const rawLines = {};
  const lines = rawBlock.split("\n");
  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    const kv = /^([A-Za-z_][A-Za-z0-9_]*):[ \t]?(.*)$/.exec(line);
    if (!kv) continue;
    const key = kv[1];
    const rest = kv[2].trim();
    rawLines[key] = rest;
    const blockScalar = /^([>|])[+-]?\s*$/.exec(rest);
    if (blockScalar) {
      const style = blockScalar[1];
      const baseIndent = (/^\s*/.exec(line) ?? [""])[0].length;
      const collected = [];
      let j = i + 1;
      while (j < lines.length) {
        const next = lines[j];
        if (next.trim() === "") {
          collected.push("");
          j += 1;
          continue;
        }
        const indent = (/^\s*/.exec(next) ?? [""])[0].length;
        if (indent <= baseIndent) break;
        collected.push(next.trim());
        j += 1;
      }
      fields[key] =
        style === "|"
          ? collected.join("\n").trim()
          : collected.join(" ").replace(/\s+/g, " ").trim();
      i = j - 1;
      continue;
    }
    if (rest === "" && i + 1 < lines.length && /^\s*-\s+/.test(lines[i + 1])) {
      const items = [];
      let j = i + 1;
      while (j < lines.length) {
        const item = /^\s*-\s+(.+)$/.exec(lines[j]);
        if (!item) break;
        items.push(unquoteYaml(item[1]));
        j += 1;
      }
      fields[key] = items;
      i = j - 1;
      continue;
    }
    if (rest.startsWith("[") && rest.endsWith("]")) {
      fields[key] = rest
        .slice(1, -1)
        .split(",")
        .map((s) => unquoteYaml(s))
        .filter(Boolean);
      continue;
    }
    fields[key] = unquoteYaml(rest);
  }
  return { fields, rawLines, rawBlock, body: normalized.slice(match[0].length) };
}
