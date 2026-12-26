import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { globToRegExp as compileGlob, walkFiles } from "./lib/fs-walk.mjs";

export const RAW_EXTENSIONS = ["bin", "dat", "csv", "txt", "tsv", "raw", "ndjson"];
const literal = new RegExp(`"([^"\\n]*\\.(?:${RAW_EXTENSIONS.join("|")}))"`, "g");

export function globToRegExp(glob) {
  return compileGlob(glob, { questionMark: true, flags: "i" });
}

export function filterList(value) {
  return value
    .replace(/^"(.*)"$/, "$1")
    .split(",")
    .map((item) => item.trim().replace(/^res:\/\//, ""))
    .filter(Boolean);
}

function matchesAny(file, regexes) {
  return regexes.some((re) => re.test(file));
}

export function covered(file, patterns) {
  return patterns.some((pattern) => globToRegExp(pattern).test(file));
}

export function rawLiterals(source) {
  if (!source.includes('"') || !source.includes(".")) return [];
  const found = [];
  for (const match of source.matchAll(literal)) {
    const text = match[1];
    found.push({ text, res: text.startsWith("res://") ? text.slice(6) : null });
  }
  return found;
}

export function resolveLiterals(literals, projectFiles) {
  const files = new Set();
  const unresolved = [];
  for (const { text, res } of literals) {
    let hits = [];
    if (res !== null) {
      const pattern = globToRegExp(res.replace(/%[sd]/g, "*"));
      hits = projectFiles.filter((file) => pattern.test(file));
      if (hits.length === 0) unresolved.push(text);
    } else if (text.startsWith("/")) {
      hits = projectFiles.filter((file) => file.endsWith(text));
    }
    for (const hit of hits) files.add(hit);
  }
  return { files: [...files].sort(), unresolved };
}

function uncoveredWithRegexes(files, includeRes, excludeRes) {
  return files.filter((file) => !matchesAny(file, excludeRes) && !matchesAny(file, includeRes));
}

export function uncoveredFiles({ files, include, exclude = [] }) {
  return uncoveredWithRegexes(files, include.map(globToRegExp), exclude.map(globToRegExp));
}

function normalizeRel(raw) {
  return raw.replaceAll("\\", "/").replace(/^\.\//, "");
}

function isUnderGodotDir(rel) {
  return rel === ".godot" || rel.startsWith(".godot/") || rel.includes("/.godot/");
}

export function listProjectFiles(sketch) {
  const listed = spawnSync(
    "git",
    ["ls-files", "--cached", "--others", "--exclude-standard", "-z", "--", "."],
    {
      cwd: sketch,
      encoding: "utf8",
      maxBuffer: 64 * 1024 * 1024,
      stdio: ["ignore", "pipe", "pipe"],
    },
  );
  if (!listed.error && listed.status === 0) {
    const deletedRes = spawnSync("git", ["ls-files", "--deleted", "-z", "--", "."], {
      cwd: sketch,
      encoding: "utf8",
      maxBuffer: 64 * 1024 * 1024,
      stdio: ["ignore", "pipe", "pipe"],
    });
    if (!deletedRes.error && deletedRes.status === 0) {
      const deleted = new Set(deletedRes.stdout.split("\0").filter(Boolean).map(normalizeRel));
      const seen = new Set();
      const files = [];
      for (const raw of listed.stdout.split("\0")) {
        if (!raw) continue;
        const rel = normalizeRel(raw);
        if (isUnderGodotDir(rel) || deleted.has(rel) || seen.has(rel)) continue;
        seen.add(rel);
        files.push(rel);
      }
      return files;
    }
  }
  return walkFiles(sketch, { skipDir: (_rel, name) => name === ".godot" }).map((e) => e.rel);
}

const escapeRe = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

function parsePresetFilters(presetText, presetName) {
  const block = new RegExp(
    `\\[preset\\.\\d+\\]\\s*\\nname="${escapeRe(presetName)}"[\\s\\S]*?(?=\\n\\[preset\\.\\d+\\.options\\])`,
  ).exec(presetText);
  if (!block) return null;
  const field = (name) => new RegExp(`^${name}=(.*)$`, "m").exec(block[0])?.[1] ?? '""';
  return {
    includeRes: filterList(field("include_filter")).map(globToRegExp),
    excludeRes: filterList(field("exclude_filter")).map(globToRegExp),
  };
}

export function checkPresets(
  sketchDir,
  presetNames,
  { presetText = null, preloadedSrcFiles = null } = {},
) {
  if (presetNames.length === 0) return [];
  const text = presetText ?? readFileSync(path.join(sketchDir, "export_presets.cfg"), "utf8");
  const parsed = presetNames.map((presetName) => ({
    presetName,
    filters: parsePresetFilters(text, presetName),
  }));
  if (parsed.every((entry) => entry.filters === null)) {
    return parsed.map(({ presetName }) => ({
      presetName,
      problems: [`preset "${presetName}" not found`],
      files: [],
    }));
  }

  const projectFiles = listProjectFiles(sketchDir);
  const preloadedMap = preloadedSrcFiles
    ? preloadedSrcFiles instanceof Map
      ? preloadedSrcFiles
      : new Map(preloadedSrcFiles.map((file) => [file.rel, file.text]))
    : null;
  const literals = [];
  for (const rel of projectFiles) {
    if (!rel.startsWith("src/") || !rel.endsWith(".gd")) continue;
    const source = preloadedMap?.has(rel)
      ? preloadedMap.get(rel)
      : readFileSync(path.join(sketchDir, rel), "utf8");
    literals.push(...rawLiterals(source));
  }
  const { files, unresolved } = resolveLiterals(literals, projectFiles);
  const opened = new Set(files);
  const shipped = projectFiles.filter(
    (file) =>
      file.startsWith("assets/") &&
      path.extname(file).toLowerCase() === ".bin" &&
      !opened.has(file),
  );

  return parsed.map(({ presetName, filters }) => {
    if (!filters) {
      return { presetName, problems: [`preset "${presetName}" not found`], files: [] };
    }
    const { includeRes, excludeRes } = filters;
    const problems = uncoveredWithRegexes(files, includeRes, excludeRes).map(
      (file) => `${file} is opened by the game but no include_filter pattern covers it`,
    );
    for (const file of uncoveredWithRegexes(shipped, includeRes, excludeRes)) {
      problems.push(`${file} is baked data under assets/ but no include_filter pattern covers it`);
    }
    for (const missing of unresolved) problems.push(`${missing} names no file in the project`);
    if (files.length === 0) problems.push("no raw data file found: the scan matched nothing");
    return { presetName, problems, files };
  });
}

export function checkPreset({
  sketch,
  presetText,
  presetName = "Linux x64",
  preloadedSrcFiles = null,
}) {
  const { problems, files } = checkPresets(sketch, [presetName], {
    presetText,
    preloadedSrcFiles,
  })[0];
  return { problems, files };
}

if (isMain(import.meta.url)) {
  const sketch = path.join(REPO_ROOT, "sketches/core-loop");
  const presets = process.argv.includes("--preset")
    ? [process.argv[process.argv.indexOf("--preset") + 1]]
    : ["Linux x64", "Linux x64 proof", "macOS"];
  const text = readFileSync(path.join(sketch, "export_presets.cfg"), "utf8");
  let bad = 0;
  for (const { presetName, problems, files } of checkPresets(sketch, presets, {
    presetText: text,
  })) {
    console.log(
      `export include check "${presetName}": ${files.length} raw files read by the game, ${problems.length} problems`,
    );
    for (const problem of problems) console.log("  " + problem);
    bad += problems.length;
  }
  process.exit(bad > 0 ? 1 : 0);
}
