import { access, readFile } from "node:fs/promises";
import path from "node:path";

export function stripFences(content) {
  let fenced = false;
  const lines = Array.isArray(content)
    ? content
    : String(content ?? "")
        .replace(/\r\n?/g, "\n")
        .split("\n");
  return lines.map((line) => {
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

export function collectMarkdownAnchors(contentOrLines) {
  const lines = Array.isArray(contentOrLines)
    ? contentOrLines
    : visibleMarkdownLines(contentOrLines, { keepCodeText: true });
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

export async function validateLocalMarkdownLinks({ root, files, hasFile = null, loadDoc = null }) {
  const existsCache = new Map();
  const docCache = new Map();
  const checkExists =
    hasFile ??
    (async (relPath) => {
      if (!existsCache.has(relPath)) {
        try {
          await access(path.join(root, relPath));
          existsCache.set(relPath, true);
        } catch {
          existsCache.set(relPath, false);
        }
      }
      return existsCache.get(relPath);
    });
  const readDoc =
    loadDoc ??
    (async (relPath) => {
      if (!docCache.has(relPath)) {
        const content = await readFile(path.join(root, relPath), "utf8");
        const unfenced = stripFences(content);
        let cachedAnchors = null;
        docCache.set(relPath, {
          lines: unfenced.map((line) => line.replace(/`[^`]*`/g, "")),
          lineCount: unfenced.length,
          get anchors() {
            if (cachedAnchors === null) {
              cachedAnchors = collectMarkdownAnchors(
                unfenced.map((line) => line.replace(/`/g, "")),
              );
            }
            return cachedAnchors;
          },
        });
      }
      return docCache.get(relPath);
    });

  let checkedLinks = 0;
  const failures = [];
  for (const file of files) {
    const { lines } = await readDoc(file);
    for (const { line, target } of extractLocalLinks(lines)) {
      checkedLinks += 1;
      if (target.startsWith("/")) {
        failures.push({
          file,
          line,
          target,
          message:
            "non-portable absolute link: " +
            target +
            "; replace with a repo-relative path from this file",
        });
        continue;
      }
      const [rawPath, rawAnchor] = target.split("#");
      let anchor = "";
      let decodedPath = "";
      try {
        anchor = rawAnchor ? decodeURIComponent(rawAnchor) : "";
        decodedPath = rawPath ? decodeURIComponent(rawPath) : "";
      } catch {
        failures.push({
          file,
          line,
          target,
          message: "malformed percent-encoding in link: " + target,
        });
        continue;
      }
      let targetFile = file;
      if (decodedPath) {
        targetFile = path.posix.normalize(path.posix.join(path.posix.dirname(file), decodedPath));
        if (targetFile === ".." || targetFile.startsWith("../")) {
          failures.push({
            file,
            line,
            target,
            message: "link escapes repository: " + target,
          });
          continue;
        }
        if (!(await checkExists(targetFile))) {
          failures.push({
            file,
            line,
            target,
            message:
              "missing link target: " + target + "; update to an existing repo-relative path",
          });
          continue;
        }
      }
      if (!anchor || !targetFile.endsWith(".md")) continue;
      const doc = await readDoc(targetFile);
      if (!isValidLineAnchor(anchor, doc.lineCount) && !doc.anchors.has(anchor)) {
        failures.push({
          file,
          line,
          target,
          message: "broken anchor: " + target + " (no heading or <a id> for #" + anchor + ")",
        });
      }
    }
  }
  return { checkedLinks, failures };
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
