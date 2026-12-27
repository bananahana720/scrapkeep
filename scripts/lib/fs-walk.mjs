import { createHash } from "node:crypto";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";

export function walkEntries(
  directory,
  { baseDir = directory, skipHidden = false, skipDir = null } = {},
) {
  const entries = [];
  // quirk: one path.join for each folder: for each file it costs more than the reading.
  const walk = (dir, relDir) => {
    const start = path.join(dir, "x").slice(0, -1);
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      if (skipHidden && entry.name.startsWith(".")) continue;
      const full = start + entry.name;
      const rel = relDir ? `${relDir}/${entry.name}` : entry.name;
      const isDir = entry.isDirectory();
      if (isDir && skipDir?.(rel, entry.name)) continue;
      entries.push({ rel, full, dir: isDir });
      if (isDir) walk(full, rel);
    }
  };
  if (existsSync(directory)) {
    walk(directory, path.relative(baseDir, directory).split(path.sep).join("/"));
  }
  return entries;
}

export function walkFiles(
  directory,
  { baseDir = directory, extensions = null, skipHidden = false, skipDir = null } = {},
) {
  return walkEntries(directory, { baseDir, skipHidden, skipDir }).filter(
    (entry) => !entry.dir && (!extensions || extensions.has(path.extname(entry.rel))),
  );
}

function escapeGlobPart(text) {
  return text.replace(/[.+^${}()|[\]\\]/g, "\\$&");
}

export function globToRegExp(
  glob,
  { stripSuffix = "", globstar = false, questionMark = false, flags = "" } = {},
) {
  const source =
    stripSuffix && glob.endsWith(stripSuffix) ? glob.slice(0, -stripSuffix.length) : glob;
  if (globstar) {
    const body = source
      .split("/")
      .map((part) => {
        if (part === "**") return ".*";
        const escaped = escapeGlobPart(part).replace(/\*/g, "[^/]*");
        return questionMark ? escaped.replace(/\?/g, "[^/]") : escaped;
      })
      .join("/");
    return new RegExp(`^${body}$`, flags);
  }
  let body = source.split("*").map(escapeGlobPart).join(".*");
  if (questionMark) body = body.replace(/\?/g, ".");
  return new RegExp(`^${body}$`, flags);
}

export function sha256Hex(input) {
  return createHash("sha256").update(input).digest("hex");
}

export function sha256File(filePath) {
  return sha256Hex(readFileSync(filePath));
}

export function parseTsv(text, { trimCells = true } = {}) {
  const lines = String(text ?? "")
    .split("\n")
    .map((line) => line.replace(/\r$/, ""));
  const header = lines[0] ?? "";
  const headerCells = header ? header.split("\t").map((c) => (trimCells ? c.trim() : c)) : [];
  const rows = [];
  for (let i = 1; i < lines.length; i++) {
    const raw = lines[i];
    if (raw.trim() === "") continue;
    const cells = raw.split("\t").map((cell) => (trimCells ? cell.trim() : cell));
    rows.push({ line: i + 1, raw, cells });
  }
  return { header, headerCells, rows };
}
