import {
  constants,
  copyFileSync,
  existsSync,
  linkSync,
  mkdirSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { sha256File as sha256 } from "./lib/fs-walk.mjs";
import { gitExec } from "./lib/git.mjs";

const HASHES = "STEMS.sha256";
const MUSIC = path.join("sketches", "core-loop", "assets", "music_ace");

export function parseHashes(text) {
  const out = new Map();
  for (const line of text.split("\n")) {
    const m = /^([0-9a-f]{64})\s+(\S.*)$/.exec(line.trim());
    if (m) out.set(m[2], m[1]);
  }
  return out;
}

export function sync(to, sources) {
  const hashFile = path.join(to, HASHES);
  if (!existsSync(hashFile))
    throw new Error(
      `${hashFile}: no hash list in the target (run scripts/music/mx stem-hashes in a checkout that holds the Oggs)`,
    );
  const listed = parseHashes(readFileSync(hashFile, "utf8"));
  const result = { copied: [], present: [], mismatched: [], missing: [] };
  for (const [rel, hash] of listed) {
    const dest = path.join(to, rel);
    if (existsSync(dest)) {
      if (sha256(dest) === hash) result.present.push(rel);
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
      if (sha256(src) === hash) {
        found = src;
        break;
      }
      differs = src;
    }
    if (found) {
      mkdirSync(path.dirname(dest), { recursive: true });
      try {
        try {
          linkSync(found, dest);
        } catch (error) {
          if (!["EXDEV", "EPERM", "EACCES", "ENOSYS"].includes(error.code)) throw error;
          copyFileSync(found, dest, constants.COPYFILE_EXCL);
        }
      } catch (error) {
        if (error.code !== "EEXIST") throw error;
      }
      if (sha256(dest) !== hash)
        result.mismatched.push({ file: rel, why: `copy from ${found} does not hash as listed` });
      else result.copied.push(rel);
    } else if (differs)
      result.mismatched.push({
        file: rel,
        why: `${differs} has a different sha256 than listed; not copied`,
      });
    else result.missing.push(rel);
  }
  return result;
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

export function ensureStems(repo, { skipWithoutSource = false } = {}) {
  const target = path.resolve(repo, MUSIC);
  if (!existsSync(path.join(target, HASHES))) return;
  const sources = defaultSources(repo).filter(
    (dir) => path.resolve(dir) !== target && existsSync(dir),
  );
  const { copied, present, missing, mismatched } = sync(target, sources);
  if (skipWithoutSource && !copied.length && !present.length && !mismatched.length) return;
  if (missing.length || mismatched.length || (!copied.length && !present.length))
    throw new Error(
      `stems-sync: ${copied.length + present.length} verified, ${missing.length} missing, ${mismatched.length} mismatched in ${target}`,
    );
  const marker = path.join(target, ".gdignore");
  if (!existsSync(marker)) writeFileSync(marker, "", { flag: "a" });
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
