#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  statSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { isMain, writeJsonAtomic } from "./lib/cli.mjs";
import { walkFiles } from "./lib/fs-walk.mjs";
import { gitOptional } from "./lib/git.mjs";
import { requireGodotBinary, resolveGodotBinary, scratchHomeEnv } from "./lib/godot-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { give, heal, shelfFor, sweep, take } from "./import-store.mjs";

export const DEFAULT_SKETCH = "sketches/core-loop";
const STAMP = "scrapkeep-import.json";
const SIDECARS = "scrapkeep-sidecars.json";
const GODOT_ASSET_FILE =
  /(?:^|\/)project\.godot$|\.(?:gd|tscn|tres|glb|png|ogg|wav|ttf|otf|gdshader|json|bin|import|uid)$/i;
const COMMIT_SHA = /^[0-9a-f]{7,40}$/;
const IMPORTED_PREFIX = "res://.godot/imported/";
const INVALID_IMPORT = /^valid=false$/m;
const FIXED_ASSET_TIME = new Date("2025-01-01T00:00:00Z");
const FETCH_TIMEOUT_MS = 60_000;
export const MAX_INCREMENTAL_IMPORTS = 20;
// quirk: no importer reads these project settings, so a cache stays good when only they change.
const IMPORT_FREE_SECTIONS = new Set(["shader_globals"]);
const GD_CACHE_HEADER_RE = /^\s*(?:@tool\b|@abstract\b|@icon\b|class_name\b|extends\b)/;

export function godotIdentity(godotBin = resolveGodotBinary()) {
  if (!godotBin || !existsSync(godotBin)) return null;
  try {
    return `${path.basename(godotBin)}:${statSync(godotBin).size}`;
  } catch {
    return null;
  }
}

export function isUntrackedGodotAsset(porcelainLine) {
  if (!porcelainLine.startsWith("?? ")) return false;
  let file = porcelainLine.slice(3).trim();
  if (file.startsWith('"') && file.endsWith('"')) file = file.slice(1, -1);
  return GODOT_ASSET_FILE.test(file);
}

export function extractGdImportHeaders(text) {
  const headers = [];
  const lines = text.split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    const trimmed = lines[i].trim();
    if (!GD_CACHE_HEADER_RE.test(trimmed)) continue;
    let entry = trimmed;
    if (/^@icon\s*\(/.test(trimmed) && !trimmed.includes(")")) {
      while (i + 1 < lines.length && !entry.includes(")")) {
        i++;
        entry += " " + lines[i].trim();
      }
    }
    headers.push(entry);
  }
  return headers.join("\n");
}

export function computeImportDigest(root, sketch = DEFAULT_SKETCH) {
  const listing = gitOptional(["ls-tree", "-r", "-z", "HEAD", "--", sketch], {
    cwd: root,
    trim: false,
  });
  if (!listing) return null;
  const entries = listing.split("\0").filter(Boolean);
  if (entries.length === 0) return null;
  const hash = createHash("sha256");
  hash.update("v1\0");
  for (const entry of entries) {
    const tab = entry.indexOf("\t");
    if (tab < 0) return null;
    const meta = entry.slice(0, tab).split(" ");
    if (meta.length !== 3) return null;
    const [mode, , oid] = meta;
    const filePath = entry.slice(tab + 1);
    if (filePath.toLowerCase().endsWith(".gd")) {
      const fullPath = path.join(root, filePath);
      let text;
      try {
        text = readFileSync(fullPath, "utf8");
      } catch {
        return null;
      }
      hash.update(`gd\0${mode}\0${filePath}\0${extractGdImportHeaders(text)}\0`);
    } else {
      hash.update(`blob\0${mode}\0${oid}\0${filePath}\0`);
    }
  }
  return hash.digest("hex");
}

export function sketchState(
  root,
  sketch = DEFAULT_SKETCH,
  { includeDigest = true, computeDigest = computeImportDigest } = {},
) {
  const status = gitOptional(["status", "--porcelain", "--untracked-files=all", "--", sketch], {
    cwd: root,
    trim: false,
  });
  const dirty = Boolean(
    status &&
    status
      .split("\n")
      .filter(Boolean)
      .some((line) => !line.startsWith("?? ") || isUntrackedGodotAsset(line)),
  );
  const revs = gitOptional(["rev-parse", `HEAD:${sketch}`, "HEAD"], { cwd: root });
  const lines = revs ? revs.split(/\r?\n/) : [];
  const tree = lines.length === 2 ? lines[0] : null;
  const head = lines.length === 2 ? lines[1] : null;
  return {
    tree,
    head,
    importDigest: includeDigest ? computeDigest(root, sketch) : null,
    dirty,
  };
}

export function stampPath(root, sketch = DEFAULT_SKETCH) {
  return path.join(root, sketch, ".godot", STAMP);
}

export function sidecarsPath(root, sketch = DEFAULT_SKETCH) {
  return path.join(root, sketch, ".godot", SIDECARS);
}

function isSafeSidecarRel(rel) {
  if (typeof rel !== "string" || !rel.endsWith(".import")) return false;
  if (rel.startsWith("/") || rel.startsWith(".godot/") || rel.includes("\0")) return false;
  return !rel.split("/").some((part) => part === "" || part === "." || part === "..");
}

function listSidecars(root, sketch, lsFilesArgs) {
  const listing = gitOptional(["ls-files", "-z", ...lsFilesArgs, "--", sketch], {
    cwd: root,
    trim: false,
  });
  if (listing === null) return null;
  const prefix = sketch.replace(/\/+$/, "") + "/";
  return listing
    .split("\0")
    .filter((entry) => entry.startsWith(prefix))
    .map((entry) => entry.slice(prefix.length))
    .filter(isSafeSidecarRel)
    .sort();
}

const trackedSidecars = (root, sketch) => listSidecars(root, sketch, []);
const ignoredSidecars = (root, sketch) =>
  listSidecars(root, sketch, ["--others", "--ignored", "--exclude-standard"]);

export function captureSidecarImports(root, sketch = DEFAULT_SKETCH) {
  const files = {};
  for (const rel of ignoredSidecars(root, sketch) ?? []) {
    const full = path.join(root, sketch, rel);
    const source = full.slice(0, -".import".length);
    if (!existsSync(source)) continue;
    try {
      files[rel] = readFileSync(full, "utf8");
    } catch {
      return null;
    }
  }
  return { version: 1, files };
}

export function writeSidecarImports(root, sketch = DEFAULT_SKETCH) {
  const manifest = captureSidecarImports(root, sketch);
  if (!manifest) return null;
  const file = sidecarsPath(root, sketch);
  mkdirSync(path.dirname(file), { recursive: true });
  writeFileSync(file, JSON.stringify(manifest) + "\n");
  return Object.keys(manifest.files).length;
}

export function verifySidecarImports(
  root,
  sketch = DEFAULT_SKETCH,
  { restore = false, expectedCount = null } = {},
) {
  if (expectedCount === 0) return { ok: true, restored: 0, reason: "" };
  const file = sidecarsPath(root, sketch);
  if (!existsSync(file)) {
    return {
      ok: false,
      restored: 0,
      reason: `${sketch}/.godot/${SIDECARS} is missing; re-import to capture gitignored .import sidecars`,
    };
  }
  let manifest;
  try {
    manifest = JSON.parse(readFileSync(file, "utf8"));
  } catch {
    return { ok: false, restored: 0, reason: `${sketch}/.godot/${SIDECARS} is not readable JSON` };
  }
  if (!manifest || typeof manifest.files !== "object" || Array.isArray(manifest.files)) {
    return {
      ok: false,
      restored: 0,
      reason: `${sketch}/.godot/${SIDECARS} has no valid files map`,
    };
  }
  const entries = Object.entries(manifest.files);
  if (expectedCount !== null && entries.length !== expectedCount) {
    return {
      ok: false,
      restored: 0,
      reason: `${sketch}/.godot/${SIDECARS} lists ${entries.length} sidecars, expected ${expectedCount}`,
    };
  }
  const sketchRoot = path.resolve(root, sketch);
  let restored = 0;
  for (const [rel, content] of entries) {
    if (!isSafeSidecarRel(rel) || typeof content !== "string") {
      return {
        ok: false,
        restored,
        reason: `${sketch}/.godot/${SIDECARS} has an unsafe sidecar entry: ${rel}`,
      };
    }
    const dest = path.resolve(sketchRoot, rel);
    if (!dest.startsWith(sketchRoot + path.sep)) {
      return {
        ok: false,
        restored,
        reason: `${sketch}/.godot/${SIDECARS} escapes sketch root: ${rel}`,
      };
    }
    const source = dest.slice(0, -".import".length);
    if (!existsSync(source)) {
      return {
        ok: false,
        restored,
        reason: `${sketch} is missing source asset for sidecar ${rel}`,
      };
    }
    if (!existsSync(dest)) {
      if (restore) {
        mkdirSync(path.dirname(dest), { recursive: true });
        writeFileSync(dest, content);
        restored++;
      } else {
        return {
          ok: false,
          restored,
          reason: `${sketch} is missing gitignored sidecar ${rel}; pass --restore-sidecars or re-import`,
        };
      }
    }
  }
  return { ok: true, restored, reason: "" };
}

function readStamp(root, sketch) {
  try {
    const stamp = JSON.parse(readFileSync(stampPath(root, sketch), "utf8"));
    return stamp && typeof stamp === "object" ? stamp : null;
  } catch {
    return null;
  }
}

function stampCommit(stamp) {
  const head = stamp?.head;
  return !stamp?.dirty && typeof head === "string" && COMMIT_SHA.test(head) ? head : null;
}

function gitLocal(args, options = {}) {
  return gitOptional(args, {
    ...options,
    spawn: (command, argv, spawnOptions) =>
      spawnSync(command, argv, {
        ...spawnOptions,
        env: { ...process.env, GIT_NO_LAZY_FETCH: "1", GIT_TERMINAL_PROMPT: "0" },
      }),
  });
}

const hasCommit = (root, sha) =>
  gitLocal(["cat-file", "-e", `${sha}^{commit}`], { cwd: root }) !== null;

export function fetchStampCommit(root, sketch = DEFAULT_SKETCH) {
  const sha = stampCommit(readStamp(root, sketch));
  if (!sha) return false;
  if (hasCommit(root, sha)) return true;
  gitLocal(["fetch", "--no-tags", "--depth=1", "--filter=blob:none", "origin", sha], {
    cwd: root,
    timeout: FETCH_TIMEOUT_MS,
  });
  return hasCommit(root, sha);
}

export function importSettings(projectText) {
  let counts = true;
  return projectText
    .split(/\r?\n/)
    .filter((line) => {
      // quirk: any line that opens with a bracket ends the free section, so an odd header costs an import, never a stale cache.
      if (/^\s*\[/.test(line))
        counts = !IMPORT_FREE_SECTIONS.has(/^\[([^\]]+)\]\s*$/.exec(line)?.[1]);
      return counts;
    })
    .join("\n");
}

function projectChangeReason(root, sketch, stamp) {
  const sha = stampCommit(stamp);
  if (!sha) return "the import stamp names no clean commit";
  const projectAt = (commit) =>
    gitLocal(["rev-parse", "--verify", "--quiet", `${commit}:${sketch}/project.godot`], {
      cwd: root,
    });
  const before = projectAt(sha);
  const now = projectAt("HEAD");
  if (!before || !now) return `git cannot compare project.godot at ${sha.slice(0, 9)} with HEAD`;
  if (before === now) return "";
  // quirk: a checkout without blobs has to fetch the older file, so this one git call may use the network.
  const textOf = (blob) =>
    gitOptional(["cat-file", "blob", blob], { cwd: root, trim: false, timeout: FETCH_TIMEOUT_MS });
  const [old, current] = [textOf(before), textOf(now)];
  return old !== null && current !== null && importSettings(old) === importSettings(current)
    ? ""
    : `project.godot changed since ${sha.slice(0, 9)}`;
}

export function restoreSidecarImports(
  root,
  sketch = DEFAULT_SKETCH,
  { godot = godotIdentity() } = {},
) {
  const refuse = (reason) => ({ ok: false, restored: 0, reason });
  const stamp = readStamp(root, sketch);
  if (!stamp) return refuse("there is no readable import stamp");
  if (stamp.godot && godot && stamp.godot !== godot)
    return refuse(`the cache was imported with Godot ${stamp.godot}, not ${godot}`);
  const projectChange = projectChangeReason(root, sketch, stamp);
  if (projectChange) return refuse(projectChange);

  let files;
  try {
    files = JSON.parse(readFileSync(sidecarsPath(root, sketch), "utf8"))?.files;
  } catch {
    return refuse(`${SIDECARS} is missing or not readable JSON`);
  }
  if (!files || typeof files !== "object" || Array.isArray(files))
    return refuse(`${SIDECARS} has no valid files map`);
  const entries = Object.entries(files);
  const unsafe = entries.find(([rel, text]) => !isSafeSidecarRel(rel) || typeof text !== "string");
  if (unsafe) return refuse(`${SIDECARS} has an unsafe sidecar entry: ${unsafe[0]}`);
  if (typeof stamp.sidecarCount === "number" && stamp.sidecarCount !== entries.length)
    return refuse(`${SIDECARS} lists ${entries.length} sidecars, expected ${stamp.sidecarCount}`);
  const trackedList = trackedSidecars(root, sketch);
  if (!trackedList) return refuse("git cannot list the tracked .import files");

  const tracked = new Set(trackedList);
  let restored = 0;
  for (const [rel, text] of entries) {
    const dest = path.join(root, sketch, rel);
    if (tracked.has(rel) || existsSync(dest)) continue;
    if (!existsSync(dest.slice(0, -".import".length))) continue;
    // quirk: Godot never retries an asset whose sidecar says valid=false, even after its source is fixed.
    if (INVALID_IMPORT.test(text)) continue;
    try {
      writeFileSync(dest, text, { flag: "wx" });
    } catch (error) {
      return { ok: false, restored, reason: `cannot write ${rel}: ${error.message}` };
    }
    restored++;
  }
  return { ok: true, restored, reason: "" };
}

export function writeImportStamp(root, sketch = DEFAULT_SKETCH, nowOrOptions = new Date()) {
  const isDate = nowOrOptions instanceof Date;
  const now = isDate ? nowOrOptions : (nowOrOptions?.now ?? new Date());
  const godot =
    !isDate && nowOrOptions && "godot" in nowOrOptions ? nowOrOptions.godot : godotIdentity();
  const incrementalImports = nowOrOptions?.incrementalImports;
  const state = sketchState(root, sketch);
  const sidecarCount = writeSidecarImports(root, sketch);
  writeJsonAtomic(stampPath(root, sketch), {
    tree: state.tree,
    head: state.head,
    ...(state.importDigest ? { importDigest: state.importDigest } : {}),
    ...(typeof sidecarCount === "number" ? { sidecarCount } : {}),
    dirty: state.dirty,
    ...(godot ? { godot } : {}),
    ...(Number.isInteger(incrementalImports) ? { incrementalImports } : {}),
    at: now.toISOString(),
  });
  return state;
}

export function checkImportStamp(root, sketch = DEFAULT_SKETCH, options = {}) {
  const godot = "godot" in options ? options.godot : godotIdentity();
  const restoreSidecars = Boolean(options.restoreSidecars);
  const checkSidecars = options.verifySidecars !== false;
  const computeDigest = options.computeDigest ?? computeImportDigest;
  const file = stampPath(root, sketch);
  if (!existsSync(path.join(root, sketch, ".godot")))
    return { ok: false, reason: `${sketch} has no .godot folder; it was never imported` };
  if (!existsSync(file))
    return {
      ok: false,
      reason: `${sketch}/.godot has no import stamp, so the tree it was imported at is unknown`,
    };
  let stamp;
  try {
    stamp = JSON.parse(readFileSync(file, "utf8"));
  } catch {
    return { ok: false, reason: `${sketch}/.godot/${STAMP} is not readable JSON` };
  }
  const now = sketchState(root, sketch, { includeDigest: false });
  if (!now.tree) return { ok: false, reason: `git cannot name the tree of ${sketch} at HEAD` };
  if (stamp.dirty)
    return { ok: false, reason: `${sketch}/.godot was imported with uncommitted sketch edits` };
  if (now.dirty)
    return { ok: false, reason: `${sketch} has uncommitted edits that no import stamp covers` };
  const exactTree = stamp.tree === now.tree;
  const matchingImportDigest =
    !exactTree &&
    typeof stamp.importDigest === "string" &&
    stamp.importDigest.length > 0 &&
    hasValidUidCache(root, sketch) &&
    stamp.importDigest === computeDigest(root, sketch);
  if (!exactTree && !matchingImportDigest)
    return {
      ok: false,
      reason: `${sketch}/.godot was imported at commit ${String(stamp.head).slice(0, 9)}, whose sketch differs from HEAD ${String(now.head).slice(0, 9)}`,
    };
  if (stamp.godot && godot && stamp.godot !== godot)
    return {
      ok: false,
      reason: `${sketch}/.godot was imported with Godot ${stamp.godot}, which differs from ${godot}`,
    };
  if (!checkSidecars && !restoreSidecars) {
    return { ok: true, reason: "", restoredSidecars: 0 };
  }
  if (typeof stamp.sidecarCount !== "number") {
    if (!exactTree || restoreSidecars) {
      return {
        ok: false,
        reason: `${sketch}/.godot stamp has no sidecar .import manifest; re-import to capture gitignored .import files`,
      };
    }
    return { ok: true, reason: "", restoredSidecars: 0 };
  }
  const sidecars = verifySidecarImports(root, sketch, {
    restore: restoreSidecars,
    expectedCount: stamp.sidecarCount,
  });
  if (!sidecars.ok) return { ok: false, reason: sidecars.reason };
  return { ok: true, reason: "", restoredSidecars: sidecars.restored };
}

export const REIMPORT_HINT =
  "run `node scripts/import-stamp.mjs import` (imports and stamps; add --double to force two passes), or pass --stale-import-ok to run anyway";

const IMPORT_SCRIPT_ERROR = /^\s*SCRIPT ERROR\b/m;
const IMPORT_REIMPORT_WARNING =
  /^\s*(?:WARNING|ERROR):.*(?:reimport|import|uid_cache|could not (?:load|open|preload|import)|failed to (?:load|import))/im;

export function hasValidUidCache(root, sketch = DEFAULT_SKETCH) {
  const uidCache = path.join(root, sketch, ".godot", "uid_cache.bin");
  try {
    return statSync(uidCache).size > 0;
  } catch {
    return false;
  }
}

// quirk: where the C library is older than the one our native helper is built for (cloud containers), the editor refuses
// quirk: the helper and then crashes while it closes, after its last piece of work. The import is whole by then.
export function closedBadlyAfterImport(output) {
  return (
    /Can't open dynamic library: .*version `GLIBC_[\d.]+' not found/.test(output) &&
    /DONE[^\n]*loading_editor_layout/.test(output)
  );
}

export function isCleanImportPass({ status, signal = null, output = "", uidCacheValid = false }) {
  if ((status !== 0 || signal) && !closedBadlyAfterImport(output)) return false;
  if (!uidCacheValid) return false;
  if (IMPORT_SCRIPT_ERROR.test(output)) return false;
  if (IMPORT_REIMPORT_WARNING.test(output)) return false;
  return true;
}

function runGodotImportPass(root, sketch) {
  const godot = requireGodotBinary();
  const scratchDir = mkdtempSync(path.join(os.tmpdir(), "import-stamp-"));
  try {
    return spawnSync(
      godot,
      ["--headless", "--path", path.join(root, sketch), "--editor", "--import"],
      {
        encoding: "utf8",
        maxBuffer: 1 << 28,
        env: {
          ...process.env,
          ...scratchHomeEnv(() => scratchDir),
        },
      },
    );
  } finally {
    rmSync(scratchDir, { recursive: true, force: true });
  }
}

export function importSketch(root, sketch = DEFAULT_SKETCH, options = {}) {
  const doublePass = Boolean(options.doublePass);
  const runPass = options.runPass ?? runGodotImportPass;
  const checkUid = options.hasUidCache ?? (() => hasValidUidCache(root, sketch));

  const first = runPass(root, sketch, 1);
  const firstOutput = `${first.stdout ?? ""}${first.stderr ?? ""}`;
  const firstClean = isCleanImportPass({
    status: first.status,
    signal: first.signal ?? null,
    output: firstOutput,
    uidCacheValid: checkUid(),
  });
  if (!doublePass && firstClean) {
    return { passes: 1, skippedSecond: true };
  }

  const second = runPass(root, sketch, 2);
  const secondOutput = `${second.stdout ?? ""}${second.stderr ?? ""}`;
  if (
    ((second.status !== 0 || second.signal) && !closedBadlyAfterImport(secondOutput)) ||
    IMPORT_SCRIPT_ERROR.test(secondOutput) ||
    !checkUid()
  ) {
    throw new Error(
      `the second import was not clean (exit ${second.status ?? second.signal}); no stamp written`,
    );
  }
  return { passes: 2, skippedSecond: false };
}

function importedNames(rel, text) {
  if (!/^\[remap\]$/m.test(text)) return null;
  const importer = /^importer="([^"]+)"$/m.exec(text)?.[1];
  if (!importer) return null;
  const source = rel.slice(0, -".import".length);
  const sourceHash = createHash("md5").update(`res://${source}`).digest("hex");
  const names = [`${path.posix.basename(source)}-${sourceHash}.md5`];
  const dest = /^dest_files=(.*)$/m.exec(text)?.[1];
  if (dest === undefined)
    return ["keep", "skip"].includes(importer) || INVALID_IMPORT.test(text) ? names : null;
  let files;
  try {
    files = JSON.parse(dest);
  } catch {
    return null;
  }
  if (!Array.isArray(files) || files.some((file) => typeof file !== "string")) return null;
  for (const file of files)
    if (file.startsWith(IMPORTED_PREFIX)) names.push(file.slice(IMPORTED_PREFIX.length));
  return names;
}

export function unreferencedImports(root, sketch = DEFAULT_SKETCH) {
  const refuse = (reason) => ({ files: [], reason });
  const sketchRoot = path.join(root, sketch);
  const tracked = trackedSidecars(root, sketch);
  if (!tracked) return refuse("git cannot list the tracked .import files");
  const sidecars = walkFiles(sketchRoot, {
    extensions: new Set([".import"]),
    skipDir: (rel) => rel === ".godot",
  });
  const onDisk = new Set(sidecars.map(({ rel }) => rel));
  const absent = tracked.find((rel) => !onDisk.has(rel));
  if (absent) return refuse(`tracked ${absent} is not on disk`);
  const named = new Set();
  for (const { rel, full } of sidecars) {
    const names = importedNames(rel, readFileSync(full, "utf8"));
    if (!names) return refuse(`${rel} cannot be parsed`);
    for (const name of names) named.add(name);
  }
  const files = walkFiles(path.join(sketchRoot, ".godot", "imported"))
    .filter(({ rel }) => !named.has(rel))
    .map(({ full }) => full);
  return { files, reason: "" };
}

function assetsChangedSinceStamp(root, sketch) {
  const sha = stampCommit(readStamp(root, sketch));
  if (!sha) return null;
  const listing = gitLocal(
    ["diff", "--no-renames", "--name-only", "-z", `${sha}..HEAD`, "--", `${sketch}/assets`],
    { cwd: root, trim: false },
  );
  return listing === null ? null : new Set(listing.split("\0").filter(Boolean));
}

function setAssetTimes(root, sketch, changed) {
  const now = new Date();
  for (const { rel, full } of walkFiles(path.join(root, sketch, "assets"), { baseDir: root })) {
    const time = changed.has(rel) ? now : FIXED_ASSET_TIME;
    utimesSync(full, time, time);
  }
}

function countImportedSince(root, sketch, startMs) {
  return walkFiles(path.join(root, sketch, ".godot", "imported"), {
    extensions: new Set([".md5"]),
  }).filter(({ full }) => statSync(full).mtimeMs >= startMs).length;
}

const sidecarSummary = ({ ok, restored, reason }) =>
  `restored ${restored} sidecar .import files${ok ? "" : `: ${reason}`}`;

// quirk: hashFiles hashes contents without names, so an exact cache hit does not rule out a renamed asset.
export function ciImport(root, sketch = DEFAULT_SKETCH, options = {}) {
  const { cacheHit = false, log = console.log, runPass = runGodotImportPass } = options;
  const godot = "godot" in options ? options.godot : godotIdentity();
  const strict = Boolean(options.seedsCache) && !cacheHit;
  const cacheDir = path.join(root, sketch, ".godot");
  const timed = (label, run) => {
    const start = performance.now();
    try {
      return run();
    } finally {
      log(`import timing: ${label} ${((performance.now() - start) / 1000).toFixed(1)} s`);
    }
  };
  const importAndStamp = (incrementalImports) => {
    const start = Date.now();
    const { passes } = importSketch(root, sketch, {
      runPass: (...args) => timed(`Godot pass ${args[2]}`, () => runPass(...args)),
    });
    timed("stamp", () => writeImportStamp(root, sketch, { godot, incrementalImports }));
    log(
      `imported ${countImportedSince(root, sketch, start)} assets of ${sketch} in ${passes} pass${passes === 1 ? "" : "es"}, ${incrementalImports} incremental imports after a clean one`,
    );
  };

  const importIncrementally = () => {
    if (!existsSync(cacheDir)) return "no .godot folder was restored";
    const previous = readStamp(root, sketch)?.incrementalImports;
    const chain = Number.isInteger(previous) && previous > 0 ? previous : 0;
    if (strict && chain >= MAX_INCREMENTAL_IMPORTS)
      return `the cache comes from ${chain} incremental imports in a row`;
    timed("fetch stamp commit", () => fetchStampCommit(root, sketch));
    const sidecars = timed("restore sidecars", () =>
      restoreSidecarImports(root, sketch, { godot }),
    );
    log(sidecarSummary(sidecars));
    if (strict && !sidecars.ok) return sidecars.reason;
    timed("set asset times", () => {
      const changed = assetsChangedSinceStamp(root, sketch);
      if (changed) setAssetTimes(root, sketch, changed);
    });
    try {
      importAndStamp(chain + 1);
    } catch (error) {
      return `the incremental import failed: ${error.message}`;
    }
    return "";
  };

  const cleanReason = importIncrementally();
  if (cleanReason) {
    log(`running a clean import: ${cleanReason}`);
    rmSync(cacheDir, { recursive: true, force: true });
    for (const rel of ignoredSidecars(root, sketch) ?? [])
      rmSync(path.join(root, sketch, rel), { force: true });
    timed("set asset times", () => setAssetTimes(root, sketch, new Set()));
    importAndStamp(0);
    return { clean: true, reason: cleanReason };
  }
  const { files, reason } = timed("prune", () => {
    const unreferenced = unreferencedImports(root, sketch);
    for (const file of unreferenced.files) rmSync(file, { force: true });
    return unreferenced;
  });
  log(`pruned ${files.length} files from .godot/imported${reason ? `: ${reason}` : ""}`);
  return { clean: false, reason: "" };
}

// quirk: the store only saves time. Without it, or when it fails, Godot imports everything itself.
function shareImports(move, sketchDir) {
  try {
    return move(sketchDir, shelfFor(requireGodotBinary()));
  } catch (error) {
    console.error(`import store: not used, ${error.message}`);
    return null;
  }
}

function main(argv) {
  const root =
    gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() }) ?? process.cwd();
  const at = argv.indexOf("--sketch");
  const sketch = at >= 0 ? argv[at + 1] : DEFAULT_SKETCH;
  const doublePass = argv.includes("--double");
  const restoreSidecars = argv.includes("--restore-sidecars");
  const verb = argv[0];
  if (verb === "check") {
    const result = checkImportStamp(root, sketch, { restoreSidecars });
    const restoredNote =
      result.ok && result.restoredSidecars > 0
        ? ` (restored ${result.restoredSidecars} sidecar .import files)`
        : "";
    console.log(
      result.ok
        ? `import stamp matches HEAD for ${sketch}${restoredNote}`
        : `stale import: ${result.reason}`,
    );
    return result.ok ? 0 : 1;
  }
  if (verb === "import") {
    const store = (move) => shareImports(move, path.join(root, sketch));
    const taken = store(take)?.taken ?? 0;
    if (taken) console.log(`import store: took ${taken} finished imports from other checkouts`);
    store(heal);
    const { passes } = importSketch(root, sketch, { doublePass });
    const state = writeImportStamp(root, sketch);
    store(give);
    store((_, shelf) => sweep(shelf));
    console.log(
      `imported ${sketch} in ${passes} pass${passes === 1 ? "" : "es"} and stamped tree ${state.tree?.slice(0, 9)} (HEAD ${state.head?.slice(0, 9)})`,
    );
    return 0;
  }
  if (verb === "restore-sidecars") {
    console.log(sidecarSummary(restoreSidecarImports(root, sketch)));
    return 0;
  }
  if (verb === "ci-import") {
    ciImport(root, sketch, {
      cacheHit: argv.includes("--cache-hit"),
      seedsCache: argv.includes("--seeds-cache"),
    });
    return 0;
  }
  console.error(
    "usage: node scripts/import-stamp.mjs check|import|restore-sidecars [--sketch <dir>] [--double]\n" +
      "       node scripts/import-stamp.mjs ci-import [--sketch <dir>] [--cache-hit] [--seeds-cache]",
  );
  return 2;
}

if (isMain(import.meta.url)) {
  if (process.argv[2] === "import") {
    await enterQueue({ cores: CORES.import, kind: "import", label: "import" });
  }
  try {
    process.exitCode = main(process.argv.slice(2));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
