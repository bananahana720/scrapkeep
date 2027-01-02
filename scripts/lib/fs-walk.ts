import { createHash } from "node:crypto";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";

export interface WalkEntry {
  readonly rel: string;
  readonly full: string;
  readonly dir: boolean;
}

export interface WalkEntriesOptions {
  readonly baseDir?: string;
  readonly skipHidden?: boolean;
  readonly skipDir?: ((rel: string, name: string) => boolean) | null;
}

export interface WalkFilesOptions extends WalkEntriesOptions {
  readonly extensions?: ReadonlySet<string> | null;
}

export interface GlobRegExpOptions {
  readonly stripSuffix?: string;
  readonly globstar?: boolean;
  readonly questionMark?: boolean;
  readonly flags?: string;
}

export interface TsvRow {
  readonly line: number;
  readonly raw: string;
  readonly cells: string[];
}

export interface ParsedTsv {
  readonly header: string;
  readonly headerCells: string[];
  readonly rows: TsvRow[];
}

export function walkEntries(directory: string, options: WalkEntriesOptions = {}): WalkEntry[] {
  const baseDir = options.baseDir ?? directory;
  const skipHidden = options.skipHidden ?? false;
  const skipDir = options.skipDir ?? null;
  const entries: WalkEntry[] = [];
  // quirk: one path.join for each folder: for each file it costs more than the reading.
  const walk = (dir: string, relDir: string): void => {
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

export function walkFiles(directory: string, options: WalkFilesOptions = {}): WalkEntry[] {
  const extensions = options.extensions ?? null;
  return walkEntries(directory, options).filter(
    (entry) => !entry.dir && (!extensions || extensions.has(path.extname(entry.rel))),
  );
}

function escapeGlobPart(text: string): string {
  return text.replace(/[.+^${}()|[\]\\]/g, "\\$&");
}

export function globToRegExp(glob: string, options: GlobRegExpOptions = {}): RegExp {
  const stripSuffix = options.stripSuffix ?? "";
  const globstar = options.globstar ?? false;
  const questionMark = options.questionMark ?? false;
  const flags = options.flags ?? "";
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

export function sha256Hex(input: string | NodeJS.ArrayBufferView): string {
  return createHash("sha256").update(input).digest("hex");
}

export function sha256File(filePath: string): string {
  return sha256Hex(readFileSync(filePath));
}

export function parseTsv(
  text: string | null | undefined,
  options: { readonly trimCells?: boolean } = {},
): ParsedTsv {
  const trimCells = options.trimCells ?? true;
  const lines = String(text ?? "")
    .split("\n")
    .map((line) => line.replace(/\r$/, ""));
  const header = lines[0] ?? "";
  const headerCells = header ? header.split("\t").map((c) => (trimCells ? c.trim() : c)) : [];
  const rows: TsvRow[] = [];
  for (let i = 1; i < lines.length; i++) {
    const raw = lines[i] ?? "";
    if (raw.trim() === "") continue;
    const cells = raw.split("\t").map((cell) => (trimCells ? cell.trim() : cell));
    rows.push({ line: i + 1, raw, cells });
  }
  return { header, headerCells, rows };
}
