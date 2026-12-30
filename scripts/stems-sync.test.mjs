import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  statSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { defaultSources, ensureStems, parseHashes, sync } from "./stems-sync.mjs";

const sha = (text) => createHash("sha256").update(text).digest("hex");
const MUSIC = path.join("sketches", "core-loop", "assets", "music_ace");
const CACHE_REL = path.join("artifacts", "local", "stems-sync.cache.json");

function sleepMs(ms) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

function git(cwd, ...args) {
  return execFileSync("git", args, {
    cwd,
    encoding: "utf8",
    env: {
      ...process.env,
      GIT_AUTHOR_NAME: "Test",
      GIT_AUTHOR_EMAIL: "test@example.invalid",
      GIT_COMMITTER_NAME: "Test",
      GIT_COMMITTER_EMAIL: "test@example.invalid",
    },
  }).trim();
}

function makeWorktreeFixture(t, stems) {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "stems-sync-wt-"));
  const home = process.env.HOME;
  t.after(() => {
    if (home === undefined) delete process.env.HOME;
    else process.env.HOME = home;
    rmSync(tmp, { recursive: true, force: true });
  });
  process.env.HOME = tmp;

  const primary = path.join(tmp, "primary");
  const wt = path.join(tmp, "wt");
  const primaryMusic = path.join(primary, MUSIC);
  const wtMusic = path.join(wt, MUSIC);
  mkdirSync(primaryMusic, { recursive: true });
  writeFileSync(
    path.join(primary, ".gitignore"),
    [
      "artifacts/local/",
      "sketches/core-loop/assets/music_ace/**/*.ogg",
      "sketches/core-loop/assets/music_ace/.gdignore",
      "",
    ].join("\n"),
  );
  writeFileSync(
    path.join(primaryMusic, "STEMS.sha256"),
    stems.map(([rel, text]) => `${sha(text)}  ${rel}`).join("\n") + "\n",
  );
  for (const [rel, text] of stems) {
    const src = path.join(primaryMusic, rel);
    mkdirSync(path.dirname(src), { recursive: true });
    writeFileSync(src, text);
  }
  git(primary, "init", "-q");
  git(primary, "add", ".gitignore", path.join(MUSIC, "STEMS.sha256"));
  git(primary, "commit", "-q", "-m", "init");
  git(primary, "worktree", "add", "-q", "--detach", wt, "HEAD");
  return { tmp, primary, wt, primaryMusic, wtMusic, cachePath: path.join(wt, CACHE_REL) };
}

function layout(listed, held) {
  const root = mkdtempSync(path.join(os.tmpdir(), "stems-sync-"));
  const to = path.join(root, "to");
  const src = path.join(root, "src");
  for (const dir of [to, src]) mkdirSync(path.join(dir, "pack"), { recursive: true });
  writeFileSync(
    path.join(to, "STEMS.sha256"),
    listed.map(([rel, text]) => `${sha(text)}  ${rel}`).join("\n") + "\n",
  );
  for (const [where, rel, text] of held)
    writeFileSync(path.join(where === "to" ? to : src, rel), text);
  return { root, to, src };
}

test("copies an absent stem whose source hashes as listed, leaves a present one alone", () => {
  const { root, to, src } = layout(
    [
      ["pack/a.ogg", "A"],
      ["pack/b.ogg", "B"],
    ],
    [
      ["to", "pack/a.ogg", "A"],
      ["src", "pack/b.ogg", "B"],
    ],
  );
  try {
    const r = sync(to, [src]);
    assert.deepEqual(
      [r.copied, r.present, r.mismatched, r.missing],
      [["pack/b.ogg"], ["pack/a.ogg"], [], []],
    );
    assert.equal(readFileSync(path.join(to, "pack/b.ogg"), "utf8"), "B");
    assert.equal(
      statSync(path.join(to, "pack/b.ogg")).ino,
      statSync(path.join(src, "pack/b.ogg")).ino,
    );
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("sync copies a verified stem when the source is on another filesystem", (t) => {
  if (!existsSync("/dev/shm") || statSync("/dev/shm").dev === statSync(os.tmpdir()).dev)
    return t.skip("needs a second filesystem");
  const { root, to } = layout([["a.ogg", "A"]], []);
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const other = mkdtempSync("/dev/shm/stems-sync-");
  t.after(() => rmSync(other, { recursive: true, force: true }));
  writeFileSync(path.join(other, "a.ogg"), "A");
  assert.deepEqual(sync(to, [other]).copied, ["a.ogg"]);
  writeFileSync(path.join(other, "a.ogg"), "changed");
  assert.equal(readFileSync(path.join(to, "a.ogg"), "utf8"), "A");
});

test("planted mismatch: a stale file in the target is named and never overwritten", () => {
  const { root, to, src } = layout(
    [["pack/a.ogg", "A"]],
    [
      ["to", "pack/a.ogg", "STALE"],
      ["src", "pack/a.ogg", "A"],
    ],
  );
  try {
    const r = sync(to, [src]);
    assert.equal(r.mismatched.length, 1);
    assert.equal(r.mismatched[0].file, "pack/a.ogg");
    assert.equal(readFileSync(path.join(to, "pack/a.ogg"), "utf8"), "STALE");
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("planted mismatch: a source with the wrong hash is not copied", () => {
  const { root, to, src } = layout([["pack/a.ogg", "A"]], [["src", "pack/a.ogg", "STALE"]]);
  try {
    const r = sync(to, [src]);
    assert.equal(r.copied.length, 0);
    assert.equal(r.mismatched.length, 1);
    assert.equal(existsSync(path.join(to, "pack/a.ogg")), false);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("a listed stem no source holds is reported missing; a second source can supply it", () => {
  const { root, to, src } = layout([["pack/a.ogg", "A"]], []);
  try {
    assert.deepEqual(sync(to, [src]).missing, ["pack/a.ogg"]);
    const second = path.join(root, "second");
    mkdirSync(path.join(second, "pack"), { recursive: true });
    writeFileSync(path.join(second, "pack/a.ogg"), "A");
    assert.deepEqual(sync(to, [src, second]).copied, ["pack/a.ogg"]);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("a target with no hash list is an error, never a pass", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "stems-sync-"));
  try {
    assert.throws(() => sync(root, []), /no hash list/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("parseHashes reads sha256sum lines and skips the rest", () => {
  const m = parseHashes(`${sha("x")}  a/b.ogg\nnot a line\n`);
  assert.deepEqual([...m], [["a/b.ogg", sha("x")]]);
});

test("defaultSources prefers the main checkout and canonical Oggs over old scratch copies", () => {
  const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
  const common = execFileSync("git", ["-C", repo, "rev-parse", "--git-common-dir"], {
    encoding: "utf8",
  }).trim();
  const mainMusic = path.resolve(
    repo,
    common,
    "..",
    "sketches",
    "core-loop",
    "assets",
    "music_ace",
  );
  const home = path.join(os.tmpdir(), "stems-sync-home");
  const sources = defaultSources(repo, home);
  assert.equal(sources[0], mainMusic);
  assert.equal(sources[1], path.join(home, "scratch", "music-reno", "canonical-oggs"));
  assert.equal(sources[2], path.join(home, "scratch", "w46", "music_ace-v2"));
  assert.equal(sources[3], path.join(home, "scratch", "w33", "music_ace-full"));
  assert.equal(sources.at(-1), path.join(home, "scratch", "repage", "music_ace"));
});

test("sync skips post-hardlink re-hash on clean linkSync, but verifies destination on copy fallback and EEXIST races", (t) => {
  {
    const { root, to, src } = layout([["pack/a.ogg", "A"]], [["src", "pack/a.ogg", "A"]]);
    t.after(() => rmSync(root, { recursive: true, force: true }));
    const hashed = [];
    const r = sync(to, [src], {
      hashFile: (filePath) => {
        hashed.push(filePath);
        return sha(readFileSync(filePath));
      },
    });
    assert.deepEqual(r.copied, ["pack/a.ogg"]);
    assert.deepEqual(hashed, [path.join(src, "pack/a.ogg")]);
  }

  {
    const { root, to, src } = layout([["pack/a.ogg", "A"]], [["src", "pack/a.ogg", "A"]]);
    t.after(() => rmSync(root, { recursive: true, force: true }));
    const hashed = [];
    const r = sync(to, [src], {
      hashFile: (filePath) => {
        hashed.push(filePath);
        return sha(readFileSync(filePath));
      },
      linkFile: () => {
        const err = new Error("cross-device link");
        err.code = "EXDEV";
        throw err;
      },
    });
    assert.deepEqual(r.copied, ["pack/a.ogg"]);
    assert.deepEqual(hashed, [path.join(src, "pack/a.ogg"), path.join(to, "pack/a.ogg")]);
  }

  {
    const { root, to, src } = layout([["pack/a.ogg", "A"]], [["src", "pack/a.ogg", "A"]]);
    t.after(() => rmSync(root, { recursive: true, force: true }));
    const hashed = [];
    const r = sync(to, [src], {
      hashFile: (filePath) => {
        hashed.push(filePath);
        return sha(readFileSync(filePath));
      },
      linkFile: (_from, dest) => {
        writeFileSync(dest, "CORRUPT");
        const err = new Error("file exists");
        err.code = "EEXIST";
        throw err;
      },
    });
    assert.deepEqual(r.copied, []);
    assert.equal(r.mismatched.length, 1);
    assert.equal(r.mismatched[0].file, "pack/a.ogg");
    assert.deepEqual(hashed, [path.join(src, "pack/a.ogg"), path.join(to, "pack/a.ogg")]);
  }

  {
    const { root, to, src } = layout([["pack/a.ogg", "A"]], [["src", "pack/a.ogg", "A"]]);
    t.after(() => rmSync(root, { recursive: true, force: true }));
    const hashed = [];
    const r = sync(to, [src], {
      hashFile: (filePath) => {
        hashed.push(filePath);
        return sha(readFileSync(filePath));
      },
      linkFile: (_from, dest) => {
        writeFileSync(dest, "A");
        const err = new Error("file exists");
        err.code = "EEXIST";
        throw err;
      },
    });
    assert.deepEqual(r.copied, ["pack/a.ogg"]);
    assert.deepEqual(r.mismatched, []);
    assert.deepEqual(hashed, [path.join(src, "pack/a.ogg"), path.join(to, "pack/a.ogg")]);
  }

  {
    const { root, to, src } = layout([["pack/a.ogg", "A"]], [["to", "pack/a.ogg", "A"]]);
    t.after(() => rmSync(root, { recursive: true, force: true }));
    const hashed = [];
    const hashFile = (filePath) => {
      hashed.push(filePath);
      return sha(readFileSync(filePath));
    };
    assert.deepEqual(sync(to, [src], { hashFile }).present, ["pack/a.ogg"]);
    assert.deepEqual(sync(to, [src], { hashFile }).present, ["pack/a.ogg"]);
    assert.deepEqual(hashed, [path.join(to, "pack/a.ogg"), path.join(to, "pack/a.ogg")]);
  }
});

test("ensureStems writes cache under artifacts/local (never assets/music_ace), keeps git clean, and skips re-hashing on aged warm hit", (t) => {
  const { wt, wtMusic, cachePath } = makeWorktreeFixture(t, [
    ["pack/a.ogg", "AAAA"],
    ["pack/b.ogg", "BBBB"],
  ]);

  ensureStems(wt);
  assert.equal(existsSync(cachePath), true);
  assert.equal(existsSync(path.join(wtMusic, ".gdignore")), true);

  const musicEntries = readdirSync(wtMusic, { recursive: true });
  assert.equal(
    musicEntries.some((entry) => String(entry).includes("cache")),
    false,
  );
  assert.equal(git(wt, "status", "--porcelain", "--untracked-files=all"), "");

  sleepMs(120);
  const hashedWarmup = [];
  const countingHash = (log) => (filePath) => {
    log.push(filePath);
    return sha(readFileSync(filePath));
  };
  ensureStems(wt, { hashFile: countingHash(hashedWarmup) });
  assert.equal(hashedWarmup.length, 2);

  const hashedHit = [];
  ensureStems(wt, { hashFile: countingHash(hashedHit) });
  assert.deepEqual(hashedHit, []);

  const cache = JSON.parse(readFileSync(cachePath, "utf8"));
  assert.equal(cache.version, 1);
  assert.equal(cache.destDir, path.resolve(wt, MUSIC));
  assert.equal(cache.manifestSha256, sha(readFileSync(path.join(wtMusic, "STEMS.sha256"), "utf8")));
  assert.equal(Number.isSafeInteger(cache.writtenMs), true);
  assert.deepEqual(Object.keys(cache.files).sort(), ["pack/a.ogg", "pack/b.ogg"]);
  for (const entry of Object.values(cache.files)) {
    assert.equal(typeof entry.size, "string");
    assert.equal(typeof entry.ino, "string");
    assert.equal(typeof entry.mtimeNs, "string");
    assert.equal(typeof entry.ctimeNs, "string");
  }
});

test("ensureStems invalidates cache on manifest, .gdignore, size/inode/mtime/ctime, and corrupt JSON changes", (t) => {
  const { wt, wtMusic, cachePath } = makeWorktreeFixture(t, [
    ["pack/a.ogg", "AAAA"],
    ["pack/b.ogg", "BBBB"],
  ]);
  const aPath = path.join(wtMusic, "pack/a.ogg");
  const marker = path.join(wtMusic, ".gdignore");
  const manifestPath = path.join(wtMusic, "STEMS.sha256");
  const originalManifest = readFileSync(manifestPath, "utf8");

  const runCounted = (nowOffsetMs = 0) => {
    const hashed = [];
    ensureStems(wt, {
      now: () => Date.now() + nowOffsetMs,
      hashFile: (filePath) => {
        hashed.push(filePath);
        return sha(readFileSync(filePath));
      },
    });
    return hashed;
  };

  ensureStems(wt);
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);

  writeFileSync(manifestPath, `${originalManifest}# updated\n`);
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);
  writeFileSync(manifestPath, originalManifest);
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);

  rmSync(marker);
  assert.equal(runCounted(500).length, 2);
  assert.equal(existsSync(marker), true);
  assert.equal(runCounted(500).length, 0);

  writeFileSync(aPath, "AAAA-extra");
  assert.throws(() => runCounted(500), /1 mismatched/);
  writeFileSync(aPath, "AAAA");
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);

  const prevIno = statSync(aPath, { bigint: true }).ino;
  const swapPath = path.join(wtMusic, "pack/a.ogg.swap");
  writeFileSync(swapPath, "AAAA");
  renameSync(swapPath, aPath);
  assert.notEqual(statSync(aPath, { bigint: true }).ino, prevIno);
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);

  const badIno = JSON.parse(readFileSync(cachePath, "utf8"));
  badIno.files["pack/a.ogg"].ino = String(BigInt(badIno.files["pack/a.ogg"].ino) + 1n);
  writeFileSync(cachePath, JSON.stringify(badIno));
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);

  const past = new Date(Date.now() - 10_000);
  utimesSync(aPath, past, past);
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);

  const beforeChmod = statSync(aPath, { bigint: true });
  chmodSync(aPath, 0o600);
  const afterChmod = statSync(aPath, { bigint: true });
  assert.equal(afterChmod.size, beforeChmod.size);
  assert.equal(afterChmod.ino, beforeChmod.ino);
  assert.equal(afterChmod.mtimeNs, beforeChmod.mtimeNs);
  assert.notEqual(afterChmod.ctimeNs, beforeChmod.ctimeNs);
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);

  writeFileSync(cachePath, "{corrupt json");
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);

  const badVersion = JSON.parse(readFileSync(cachePath, "utf8"));
  badVersion.version = 999;
  writeFileSync(cachePath, JSON.stringify(badVersion));
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);

  const badDir = JSON.parse(readFileSync(cachePath, "utf8"));
  badDir.destDir = "/tmp/other-checkout";
  writeFileSync(cachePath, JSON.stringify(badDir));
  assert.equal(runCounted(500).length, 2);
  assert.equal(runCounted(500).length, 0);
});

test("ensureStems racy-stat guard forces cryptographic verification on same-size overwrites within < 100 ms", (t) => {
  const { wt, wtMusic, cachePath } = makeWorktreeFixture(t, [["pack/a.ogg", "AAAA"]]);
  const aPath = path.join(wtMusic, "pack/a.ogg");

  ensureStems(wt);
  writeFileSync(aPath, "BBBB");

  const st = statSync(aPath, { bigint: true });
  const cache = JSON.parse(readFileSync(cachePath, "utf8"));
  cache.files["pack/a.ogg"] = {
    size: st.size.toString(),
    ino: st.ino.toString(),
    mtimeNs: st.mtimeNs.toString(),
    ctimeNs: st.ctimeNs.toString(),
  };

  cache.writtenMs = Number(st.mtimeNs / 1_000_000n) + 25;
  writeFileSync(cachePath, JSON.stringify(cache));
  assert.throws(() => ensureStems(wt, { now: () => cache.writtenMs + 5000 }), /1 mismatched/);

  cache.writtenMs = Number(st.mtimeNs / 1_000_000n) - 10;
  writeFileSync(cachePath, JSON.stringify(cache));
  assert.throws(() => ensureStems(wt, { now: () => cache.writtenMs + 5000 }), /1 mismatched/);

  const fileMs = Number(st.mtimeNs / 1_000_000n);
  cache.writtenMs = fileMs + 500;
  writeFileSync(cachePath, JSON.stringify(cache));
  assert.throws(() => ensureStems(wt, { now: () => fileMs + 50 }), /1 mismatched/);

  const oldTime = new Date(Date.now() - 60_000);
  utimesSync(aPath, oldTime, oldTime);
  const backdatedSt = statSync(aPath, { bigint: true });
  const ctimeMs = Number(backdatedSt.ctimeNs / 1_000_000n);
  cache.files["pack/a.ogg"] = {
    size: backdatedSt.size.toString(),
    ino: backdatedSt.ino.toString(),
    mtimeNs: backdatedSt.mtimeNs.toString(),
    ctimeNs: backdatedSt.ctimeNs.toString(),
  };
  cache.writtenMs = ctimeMs + 25;
  writeFileSync(cachePath, JSON.stringify(cache));
  assert.throws(() => ensureStems(wt, { now: () => ctimeMs + 5000 }), /1 mismatched/);
});

test("ensureStems fails open cleanly when cache path cannot be written", (t) => {
  const { wt, cachePath } = makeWorktreeFixture(t, [["pack/a.ogg", "AAAA"]]);
  mkdirSync(cachePath, { recursive: true });
  ensureStems(wt);
  const leftovers = readdirSync(path.dirname(cachePath)).filter((name) => name.endsWith(".tmp"));
  assert.deepEqual(leftovers, []);
});
