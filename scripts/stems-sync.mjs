import { randomBytes } from "node:crypto";
import {
  constants,
  copyFileSync,
  existsSync,
  linkSync,
  mkdirSync,
  readFileSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { sha256File as sha256, sha256Hex } from "./lib/fs-walk.mjs";
import { gitExec } from "./lib/git.mjs";

const HASHES = "STEMS.sha256";
const MUSIC = path.join("sketches", "core-loop", "assets", "music_ace");
const CACHE_REL = path.join("artifacts", "local", "stems-sync.cache.json");
const CACHE_VERSION = 1;
const RACY_STAT_NS = 100_000_000n;

export function parseHashes(text) {
  const out = new Map();
  for (const line of text.split("\n")) {
    const m = /^([0-9a-f]{64})\s+(\S.*)$/.exec(line.trim());
    if (m) out.set(m[2], m[1]);
  }
  return out;
}

function syncListed(
  to,
  sources,
  listed,
  { hashFile = sha256, linkFile = linkSync, copyFile = copyFileSync } = {},
) {
  const result = { copied: [], present: [], mismatched: [], missing: [] };
  for (const [rel, hash] of listed) {
    const dest = path.join(to, rel);
    if (existsSync(dest)) {
      if (hashFile(dest) === hash) result.present.push(rel);
      else
        result.mismatched.push({
          file: rel,
          why: "the file here has a different sha256 and was left alone",
        });
      continue;
    }
    let found = null;
    let differs = null;
    for (const dir of sources) {
      const src = path.join(dir, rel);
      if (!existsSync(src)) continue;
      if (hashFile(src) === hash) {
        found = src;
        break;
      }
      differs = src;
    }
    if (found) {
      mkdirSync(path.dirname(dest), { recursive: true });
      let linked = false;
      try {
        try {
          linkFile(found, dest);
          linked = true;
        } catch (error) {
          if (!["EXDEV", "EPERM", "EACCES", "ENOSYS"].includes(error.code)) throw error;
          copyFile(found, dest, constants.COPYFILE_EXCL);
        }
      } catch (error) {
        if (error.code !== "EEXIST") throw error;
      }
      if (linked || hashFile(dest) === hash) result.copied.push(rel);
      else result.mismatched.push({ file: rel, why: `copy from ${found} does not hash as listed` });
    } else if (differs)
      result.mismatched.push({
        file: rel,
        why: `${differs} has a different sha256 than listed; not copied`,
      });
    else result.missing.push(rel);
  }
  return result;
}

export function sync(to, sources, opts = {}) {
  const hashFilePath = path.join(to, HASHES);
  if (!existsSync(hashFilePath))
    throw new Error(
      `${hashFilePath}: no hash list in the target (run scripts/music/mx stem-hashes in a checkout that holds the Oggs)`,
    );
  const listed = parseHashes(readFileSync(hashFilePath, "utf8"));
  return syncListed(to, sources, listed, opts);
}

export function defaultSources(repo, home = os.homedir()) {
  const common = gitExec(["rev-parse", "--git-common-dir"], { cwd: repo });
  const mainRepo = path.resolve(repo, common, "..");
  const scratch = path.join(home, "scratch");
  return [
    path.join(mainRepo, MUSIC),
    path.join(scratch, "music-reno", "canonical-oggs"),
    path.join(scratch, "w46", "music_ace-v2"),
    path.join(scratch, "w33", "music_ace-full"),
    path.join(scratch, "w19", "music_ace-full"),
    path.join(scratch, "w18", "music_ace-full"),
    path.join(scratch, "w17", "music_ace-full"),
    path.join(scratch, "repage", "music_ace"),
  ];
}

function isWarmCacheValid(cachePath, target, manifestSha256, listed, marker, now) {
  if (!existsSync(marker)) return false;
  let cache;
  try {
    cache = JSON.parse(readFileSync(cachePath, "utf8"));
  } catch {
    return false;
  }
  if (
    !cache ||
    typeof cache !== "object" ||
    Array.isArray(cache) ||
    cache.version !== CACHE_VERSION ||
    cache.destDir !== target ||
    cache.manifestSha256 !== manifestSha256 ||
    !Number.isSafeInteger(cache.writtenMs) ||
    !cache.files ||
    typeof cache.files !== "object" ||
    Array.isArray(cache.files)
  ) {
    return false;
  }
  if (Object.keys(cache.files).length !== listed.size) return false;
  const nowMs = Math.trunc(now());
  if (!Number.isSafeInteger(nowMs)) return false;
  const writtenNs = BigInt(cache.writtenMs) * 1_000_000n;
  const nowNs = BigInt(nowMs) * 1_000_000n;
  for (const rel of listed.keys()) {
    if (!Object.hasOwn(cache.files, rel)) return false;
    const entry = cache.files[rel];
    if (!entry || typeof entry !== "object") return false;
    let st;
    try {
      st = statSync(path.join(target, rel), { bigint: true });
    } catch {
      return false;
    }
    if (!st.isFile()) return false;
    if (
      st.size.toString() !== entry.size ||
      st.ino.toString() !== entry.ino ||
      st.mtimeNs.toString() !== entry.mtimeNs ||
      st.ctimeNs.toString() !== entry.ctimeNs
    ) {
      return false;
    }
    if (
      writtenNs - st.mtimeNs < RACY_STAT_NS ||
      writtenNs - st.ctimeNs < RACY_STAT_NS ||
      nowNs - st.mtimeNs < RACY_STAT_NS ||
      nowNs - st.ctimeNs < RACY_STAT_NS
    ) {
      return false;
    }
  }
  return true;
}

function writeWarmCache(cachePath, target, manifestSha256, listed, writtenMs) {
  if (!Number.isSafeInteger(writtenMs)) return;
  try {
    const files = Object.create(null);
    for (const rel of listed.keys()) {
      const st = statSync(path.join(target, rel), { bigint: true });
      if (!st.isFile()) return;
      files[rel] = {
        size: st.size.toString(),
        ino: st.ino.toString(),
        mtimeNs: st.mtimeNs.toString(),
        ctimeNs: st.ctimeNs.toString(),
      };
    }
    const payload = {
      version: CACHE_VERSION,
      destDir: target,
      manifestSha256,
      writtenMs,
      files,
    };
    const dir = path.dirname(cachePath);
    mkdirSync(dir, { recursive: true });
    const tmp = path.join(
      dir,
      `.stems-sync.cache.${process.pid}.${randomBytes(6).toString("hex")}.tmp`,
    );
    try {
      writeFileSync(tmp, JSON.stringify(payload));
      renameSync(tmp, cachePath);
    } catch {
      try {
        rmSync(tmp, { force: true });
      } catch {
        // quirk: fail-open cleanup when cache dir is read-only or vanished mid-write.
      }
    }
  } catch {
    // quirk: fail-open cache write so read-only checkouts never fail ensureStems().
  }
}

export function ensureStems(
  repo,
  { skipWithoutSource = false, hashFile = sha256, now = Date.now } = {},
) {
  const target = path.resolve(repo, MUSIC);
  const hashFilePath = path.join(target, HASHES);
  if (!existsSync(hashFilePath)) return;
  const hashText = readFileSync(hashFilePath, "utf8");
  const listed = parseHashes(hashText);
  const marker = path.join(target, ".gdignore");
  const cachePath = path.resolve(repo, CACHE_REL);
  let manifestSha256 = null;
  if (listed.size > 0 && existsSync(marker) && existsSync(cachePath)) {
    manifestSha256 = sha256Hex(hashText);
    if (isWarmCacheValid(cachePath, target, manifestSha256, listed, marker, now)) return;
  }
  // quirk: watermark before cryptographic sync so in-flight mutations cannot predate writtenMs - 100 ms.
  const verifyStartMs = Math.trunc(now());
  const sources = defaultSources(repo).filter(
    (dir) => path.resolve(dir) !== target && existsSync(dir),
  );
  const { copied, present, missing, mismatched } = syncListed(target, sources, listed, {
    hashFile,
  });
  if (skipWithoutSource && !copied.length && !present.length && !mismatched.length) return;
  if (missing.length || mismatched.length || (!copied.length && !present.length))
    throw new Error(
      `stems-sync: ${copied.length + present.length} verified, ${missing.length} missing, ${mismatched.length} mismatched in ${target}`,
    );
  if (!existsSync(marker)) writeFileSync(marker, "", { flag: "a" });
  if (existsSync(marker)) {
    writeWarmCache(cachePath, target, manifestSha256 ?? sha256Hex(hashText), listed, verifyStartMs);
  }
}

function main(argv) {
  const repo = REPO_ROOT;
  const take = (name) => argv.flatMap((a, i) => (a === name ? [argv[i + 1]] : []));
  const to = take("--to")[0] ?? path.join(repo, MUSIC);
  const from = take("--from");
  const sources = (from.length ? from : defaultSources(repo)).filter(
    (d) => path.resolve(d) !== path.resolve(to),
  );
  const r = sync(to, sources);
  for (const m of r.mismatched) console.log(`mismatched  ${m.file}: ${m.why}`);
  for (const f of r.missing) console.log(`missing     ${f}: no source holds it`);
  console.log(
    `stems-sync: ${r.copied.length} copied, ${r.present.length} present, ${r.mismatched.length} mismatched, ${r.missing.length} missing (target ${to})`,
  );
  return r.mismatched.length || r.missing.length ? 1 : 0;
}

if (isMain(import.meta.url)) process.exit(main(process.argv.slice(2)));
