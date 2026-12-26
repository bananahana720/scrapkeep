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
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { isMain, writeJsonAtomic } from "./lib/cli.mjs";
import { gitOptional } from "./lib/git.mjs";
import { requireGodotBinary, resolveGodotBinary, scratchHomeEnv } from "./lib/godot-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { give, heal, shelfFor, sweep, take } from "./import-store.mjs";

export const DEFAULT_SKETCH = "sketches/core-loop";
const STAMP = "scrapkeep-import.json";
const SIDECARS = "scrapkeep-sidecars.json";
const GODOT_ASSET_FILE =
  /(?:^|\/)project\.godot$|\.(?:gd|tscn|tres|glb|png|ogg|wav|ttf|otf|gdshader|json|bin|import|uid)$/i;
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

export function sketchState(root, sketch = DEFAULT_SKETCH) {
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
  return {
    tree: gitOptional(["rev-parse", `HEAD:${sketch}`], { cwd: root }),
    head: gitOptional(["rev-parse", "HEAD"], { cwd: root }),
    importDigest: computeImportDigest(root, sketch),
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

export function captureSidecarImports(root, sketch = DEFAULT_SKETCH) {
  const listing = gitOptional(
    ["ls-files", "-z", "--others", "--ignored", "--exclude-standard", "--", sketch],
    { cwd: root, trim: false },
  );
  const files = {};
  if (!listing) return { version: 1, files };
  const prefix = sketch.replace(/\/+$/, "") + "/";
  const entries = listing
    .split("\0")
    .filter((entry) => entry.startsWith(prefix))
    .map((entry) => entry.slice(prefix.length))
    .filter(isSafeSidecarRel)
    .sort();
  for (const rel of entries) {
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

export function writeImportStamp(root, sketch = DEFAULT_SKETCH, nowOrOptions = new Date()) {
  const isDate = nowOrOptions instanceof Date;
  const now = isDate ? nowOrOptions : (nowOrOptions?.now ?? new Date());
  const godot =
    !isDate && nowOrOptions && "godot" in nowOrOptions ? nowOrOptions.godot : godotIdentity();
  const state = sketchState(root, sketch);
  const sidecarCount = writeSidecarImports(root, sketch);
  writeJsonAtomic(stampPath(root, sketch), {
    tree: state.tree,
    head: state.head,
    ...(state.importDigest ? { importDigest: state.importDigest } : {}),
    ...(typeof sidecarCount === "number" ? { sidecarCount } : {}),
    dirty: state.dirty,
    ...(godot ? { godot } : {}),
    at: now.toISOString(),
  });
  return state;
}

export function checkImportStamp(root, sketch = DEFAULT_SKETCH, options = {}) {
  const godot = "godot" in options ? options.godot : godotIdentity();
  const restoreSidecars = Boolean(options.restoreSidecars);
  const checkSidecars = options.verifySidecars !== false;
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
  const now = sketchState(root, sketch);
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
    stamp.importDigest === now.importDigest &&
    hasValidUidCache(root, sketch);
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
  console.error("usage: node scripts/import-stamp.mjs check|import [--sketch <dir>] [--double]");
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
