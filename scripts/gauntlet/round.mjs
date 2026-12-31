#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { createHash, randomBytes } from "node:crypto";
import {
  existsSync,
  linkSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { resolveGodotBinary } from "../lib/godot-runtime.mjs";
import { ensureSandboxImport, isPidAlive, linkSandboxNodeModules } from "../worktree-sandbox.mjs";
import {
  capture,
  COORD_FILM_QUEUE_DIR,
  coordSlotLock,
  findLane,
  measureAudio,
  verifyBarProvenance,
  PERF_LOCK,
  REPO_ROOT,
  runFilm,
  sealPair,
  unseal,
} from "./eyes.mjs";
import { ROOT } from "./gate.mjs";
import { appendEvent } from "./page.mjs";

export { ROOT };

const TRAILER = "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>";

function git(args, repo = REPO_ROOT) {
  const res = spawnSync("git", ["-C", repo, ...args], { encoding: "utf8" });
  if (res.status !== 0) throw new Error(`git ${args.join(" ")}: ${res.stderr.trim()}`);
  return res.stdout.trim();
}

export function probeCommit({ branch, base = "main", message = [], repo = REPO_ROOT }) {
  const baseSha = git(["rev-parse", `${base}^{commit}`], repo);
  const branchSha = git(["rev-parse", `${branch}^{commit}`], repo);
  const mergeBase = git(["merge-base", baseSha, branchSha], repo);
  if (mergeBase === branchSha) throw new Error(`${branch} has nothing new over ${base}`);
  const found = { base_sha: baseSha, branch_sha: branchSha };
  if (mergeBase === baseSha) return { ...found, probe_sha: branchSha, fast_forward: true };
  const merged = spawnSync("git", ["-C", repo, "merge-tree", "--write-tree", baseSha, branchSha], {
    encoding: "utf8",
  });
  if (merged.status !== 0) {
    throw new Error(`${branch} conflicts with ${base}: the builder must merge ${base} first`);
  }
  const tree = merged.stdout.split("\n")[0].trim();
  const paragraphs = message.length ? message : [`Merge ${branch} into ${base}`];
  const probe = git(
    ["commit-tree", tree, "-p", baseSha, "-p", branchSha, ...paragraphs.flatMap((p) => ["-m", p])],
    repo,
  );
  return { ...found, probe_sha: probe, fast_forward: false };
}

function shipMessage({ laneKey, round, summary, body }) {
  return [`merge(gauntlet/${laneKey}): ${summary || `round ${round}`}`, body, TRAILER];
}

export function barPacks(lane, root = ROOT) {
  return verifyBarProvenance(lane, root);
}

function checkStamp(record, lane) {
  if (
    record.lane !== lane.key ||
    record.lane_sha256 !== lane.frozen_sha256 ||
    record.manifest_sha256 !== lane.manifest_sha256 ||
    JSON.stringify(record.seeds) !== JSON.stringify(lane.seeds)
  )
    throw new Error(`stale or invalid gauntlet manifest for ${lane.key}`);
}

function readRound(dir, key) {
  const record = JSON.parse(readFileSync(path.join(dir, "round.json"), "utf8"));
  checkStamp(record, findLane(key));
  if (record.git_sha !== record.new_sha || record.sanity?.ok !== true)
    throw new Error("invalid round receipt");
  return record;
}

function checkCapture(dir, lane) {
  const record = JSON.parse(readFileSync(path.join(dir, "capture.json"), "utf8"));
  checkStamp(record, lane);
  const audio = JSON.parse(readFileSync(path.join(dir, "audio.json"), "utf8"));
  const flags = record.honest_flags;
  if (
    record.ok !== true ||
    record.git_dirty !== false ||
    !/^[a-f0-9]{40}$/.test(record.git_sha) ||
    record.clip_sha256 !==
      createHash("sha256")
        .update(readFileSync(path.join(dir, "clip.mp4")))
        .digest("hex") ||
    !lane.seeds.every((seed, i) => record.seed_scores?.[i]?.seed === seed) ||
    flags?.profile !== "default" ||
    flags.hud !== true ||
    flags.god !== false ||
    flags.calm !== false ||
    audio.has_audio_stream !== true ||
    audio.non_silent !== true ||
    JSON.stringify(record.audio) !== JSON.stringify(audio)
  )
    throw new Error(`invalid capture receipt in ${dir}`);
}

export function pickBar(packs, round) {
  if (packs.length === 0) throw new Error("no bar packs for this lane yet");
  return packs[(round - 1) % packs.length];
}

export function nextRound(lane, root = ROOT) {
  const dir = path.join(root, "rounds", lane);
  if (!existsSync(dir)) return 1;
  const prepared = readdirSync(dir)
    .map((d) => Number(d))
    .filter((n) => Number.isInteger(n) && existsSync(path.join(dir, String(n), "round.json")));
  return prepared.length ? Math.max(...prepared) + 1 : 1;
}

const GAME_DIR = "sketches/core-loop";

const CAPTURE_TOOLS = ["scripts/dev-console.mjs", "scripts/lib/godot-runtime.mjs"];
const EYES = fileURLToPath(new URL("./eyes.mjs", import.meta.url));
const ROUND_SCRIPT = fileURLToPath(import.meta.url);

function blobAt(sha, file, repo) {
  const res = spawnSync("git", ["-C", repo, "rev-parse", "--verify", "--quiet", `${sha}:${file}`], {
    encoding: "utf8",
  });
  return res.status === 0 ? res.stdout.trim() : "";
}

export function filmKey(laneKey, sha, repo = REPO_ROOT, eyes = readFileSync(EYES)) {
  const tree = git(["rev-parse", `${sha}:${GAME_DIR}`], repo);
  const lane = findLane(laneKey);
  const tools = createHash("sha256")
    .update(eyes)
    .update(lane.manifest_sha256)
    .update(readFileSync(new URL("./gate.mjs", import.meta.url)));
  for (const file of CAPTURE_TOOLS) tools.update(`\0${file}\0${blobAt(sha, file, repo)}`);
  return `${tree.slice(0, 12)}-${lane.frozen_sha256.slice(0, 8)}-${tools.digest("hex").slice(0, 8)}`;
}

export const FILM_TREES = 3;

function treeClaims(dir) {
  const prefix = `${path.basename(dir)}.lock.`;
  return readdirSync(path.dirname(dir))
    .filter((name) => name.startsWith(prefix) && /^\d+$/.test(name.slice(prefix.length)))
    .map((name) => Number(name.slice(prefix.length)));
}

// quirk: prepares run as process group leaders (setsid), and a kill aimed at the prepare alone leaves its film, import and git children working in the tree, so a claim holds while anything in its group is alive.
export function isClaimHolderAlive(pid) {
  if (!Number.isInteger(pid) || pid <= 1) return false;
  if (isPidAlive(pid)) return true;
  try {
    process.kill(-pid, 0);
    return true;
  } catch (error) {
    return error?.code === "EPERM";
  }
}

// quirk: a killed prepare leaves its claim behind, so every claim is a new numbered file that appears whole through a hard link, and numbers only grow: two prepares that find the same dead claim race for one number, and the loser backs off.
export function claimTree(dir, isAlive = isClaimHolderAlive, pid = process.pid) {
  mkdirSync(path.dirname(dir), { recursive: true });
  const claimFile = (n) => `${dir}.lock.${n}`;
  const seen = treeClaims(dir);
  const newest = seen.length ? Math.max(...seen) : 0;
  if (newest > 0) {
    let holder;
    try {
      holder = Number(readFileSync(claimFile(newest), "utf8"));
    } catch {
      return null;
    }
    if (holder > 0 && isAlive(holder)) return null;
  }
  const mine = claimFile(newest + 1);
  const draft = `${dir}.draft-${pid}`;
  writeFileSync(draft, String(pid));
  try {
    linkSync(draft, mine);
  } catch (error) {
    if (error?.code === "EEXIST") return null;
    throw error;
  } finally {
    rmSync(draft, { force: true });
  }
  const release = () => writeFileSync(mine, "0");
  const now = treeClaims(dir);
  if (now.some((n) => n > newest + 1)) {
    release();
    return null;
  }
  for (const n of now) if (n < newest + 1) rmSync(claimFile(n), { force: true });
  return release;
}

export const FILM_TREE_WAIT_MS = 60 * 60 * 1000;

// quirk: a film queued behind a stream of other films would give up while trees keep changing hands, so the wait limit counts only time in which no tree does.
export function claimFreeTree(
  dirs,
  { isAlive = isClaimHolderAlive, waitMs = FILM_TREE_WAIT_MS, pauseMs = 5000, now = Date.now } = {},
) {
  let deadline = now() + waitMs;
  let claims = "";
  for (;;) {
    for (const dir of dirs) {
      const release = claimTree(dir, isAlive);
      if (release) return { dir, release };
    }
    const latest = dirs.map((dir) => Math.max(0, ...treeClaims(dir))).join(",");
    if (latest !== claims) {
      claims = latest;
      deadline = now() + waitMs;
    }
    if (now() >= deadline) {
      throw new Error(
        `all ${dirs.length} film trees stayed busy, none changing hands, for ${waitMs / 60000} minutes`,
      );
    }
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, pauseMs);
  }
}

export function checkoutFilmTree(dir, sha, repo = REPO_ROOT) {
  if (!existsSync(path.join(dir, ".git"))) {
    git(["worktree", "add", "--detach", "--force", dir, sha], repo);
    return;
  }
  // quirk: a prepare killed mid-checkout leaves git's index.lock or HEAD.lock in the tree, and every later checkout there fails; the claim proves nothing else works in this tree, so those locks are stale.
  for (const name of ["index.lock", "HEAD.lock"]) {
    rmSync(path.resolve(dir, git(["rev-parse", "--git-path", name], dir)), { force: true });
  }
  git(["checkout", "--detach", "--force", "--quiet", sha], dir);
}

export function withFilmTree(sha, fn, { repo = REPO_ROOT, trees = FILM_TREES } = {}) {
  const base = path.join(repo, "artifacts", "local", "gauntlet-film");
  const dirs = Array.from({ length: trees }, (_, i) => path.join(base, `f${i}`));
  const { dir, release } = claimFreeTree(dirs);
  try {
    checkoutFilmTree(dir, sha, repo);
    linkSandboxNodeModules(dir, repo);
    ensureSandboxImport({
      worktreeDir: dir,
      godotBin: resolveGodotBinary(),
      sha,
      homeDir: `${dir}-home`,
    });
    return fn(dir);
  } finally {
    release();
  }
}

export function filmAt(laneKey, sha, root = ROOT, repo = REPO_ROOT) {
  const out = path.join(root, "films", laneKey, filmKey(laneKey, sha, repo));
  const lane = findLane(laneKey);
  if (existsSync(path.join(out, "capture.json"))) {
    checkCapture(out, lane);
    return out;
  }
  withFilmTree(
    sha,
    (tree) =>
      capture({
        lane: lane.key,
        out,
        root: tree,
        timeoutMs: 900_000,
        perfLock: PERF_LOCK,
        ahead: new Set(),
        yieldOnActiveRead: true,
        slots: FILM_TREES,
        slotLock: coordSlotLock,
        queueDir: COORD_FILM_QUEUE_DIR,
      }),
    { repo },
  );
  return out;
}

// quirk: filming candidate and base under two separate shared-lock acquisitions forces every prepare through two full perf-writer queues; when both clips are uncached, hold one coord slot and one shared lock across both captures.
export function filmPair(laneKey, newSha, oldSha, root = ROOT, repo = REPO_ROOT, deps = {}) {
  const keyOf = deps.filmKey ?? filmKey;
  const newOut = path.join(root, "films", laneKey, keyOf(laneKey, newSha, repo));
  const oldOut = path.join(root, "films", laneKey, keyOf(laneKey, oldSha, repo));
  const newDone = existsSync(path.join(newOut, "capture.json"));
  const oldDone = existsSync(path.join(oldOut, "capture.json"));
  if (newDone && oldDone) return [newOut, oldOut];
  const filmOne = deps.filmOne ?? filmAt;
  if (newDone) return [newOut, filmOne(laneKey, oldSha, root, repo)];
  if (oldDone) return [filmOne(laneKey, newSha, root, repo), oldOut];
  const withTree = deps.withTree ?? withFilmTree;
  const runLocked = deps.runLocked ?? runFilm;
  withTree(
    newSha,
    (tree) => {
      const res = runLocked(
        process.execPath,
        [
          ROUND_SCRIPT,
          "_film-pair",
          "--lane",
          laneKey,
          "--tree",
          tree,
          "--new-sha",
          newSha,
          "--new-out",
          newOut,
          "--old-sha",
          oldSha,
          "--old-out",
          oldOut,
          "--repo",
          repo,
        ],
        { stdio: "inherit" },
        {
          lock: PERF_LOCK,
          slots: FILM_TREES,
          slotLock: coordSlotLock,
          queueDir: COORD_FILM_QUEUE_DIR,
          ahead: new Set(),
          yieldOnActiveRead: true,
        },
      );
      if (res.error) throw res.error;
      if (res.status !== 0) throw new Error(`_film-pair exited ${res.status}`);
    },
    { repo },
  );
  return [newOut, oldOut];
}

export function judgeBrief({ lane, judgeDir }) {
  return `You are a harsh, blind judge of video-game footage. Praise is useless; only a clear pick and a precise gap help.

You judge two packs. Each pack has two sides, X and Y, with labels stripped and sides shuffled:
- Pack 1: ${path.join(judgeDir, "pack1")}
- Pack 2: ${path.join(judgeDir, "pack2")}
In each pack, pair.png stacks X's 8-frame strip (top) over Y's (bottom), timed left to right. Each side folder has strip.png, sheet.png (16 frames), frames/f1.png to f6.png at full size, and clip.mp4 (about 6 seconds at 30 fps). Inspect strip.png first, then sheet.png and frames/, with your image viewer. When motion matters, pull more frames from clip.mp4 with ffmpeg into ${path.join(judgeDir, "work")} and look at those too.

Judge only this: ${lane.judge}.
Judge what a player would see and feel: quality, clarity, weight, polish, craft. Ignore watermarks, resolution differences and which game you think it is.

For each pack, pick the better side (X or Y, never a tie), give your confidence from 0.5 to 1.0, and name the single biggest visible gap of the losing side against the winner: concrete, visible in the footage, and specific enough that an artist or engineer knows what to change. Then list up to three more gaps.

Read only the two pack folders above. Do not look at git history, branches, other folders, or anything that could tell you where a side came from. Write nothing inside the pack folders. Do not edit any file in your working directory.

End your turn with only this JSON:
{"pack1":{"pick":"X","confidence":0.8,"gap":"...","more":["..."]},"pack2":{"pick":"Y","confidence":0.6,"gap":"...","more":["..."]}}`;
}

export function checkPackSanity(judgeDir, { exec = spawnSync, probeAudio = measureAudio } = {}) {
  const issues = [];
  for (const pack of ["pack1", "pack2"]) {
    const dir = path.join(judgeDir, pack);
    for (const rel of ["pair.png", "X/clip.mp4", "Y/clip.mp4", "X/strip.png", "Y/strip.png"]) {
      const file = path.join(dir, rel);
      if (!existsSync(file) || statSync(file).size === 0) issues.push(`missing:${pack}/${rel}`);
    }
  }
  let pack2Ssim = null;
  let pack2MinSsim = null;
  let minLuma = null;
  const xClip = path.join(judgeDir, "pack2", "X", "clip.mp4");
  const yClip = path.join(judgeDir, "pack2", "Y", "clip.mp4");
  if (issues.length === 0) {
    const statsFile = path.join(judgeDir, ".ssim-check.log");
    const ssimRes = exec(
      "ffmpeg",
      [
        "-v",
        "info",
        "-i",
        xClip,
        "-i",
        yClip,
        "-lavfi",
        `ssim=stats_file=${statsFile}`,
        "-f",
        "null",
        "-",
      ],
      { encoding: "utf8", timeout: 30_000 },
    );
    const out = `${ssimRes.stdout ?? ""}\n${ssimRes.stderr ?? ""}`;
    const allMatch = out.match(/All:([0-9.]+)/);
    if (allMatch) {
      pack2Ssim = Number(allMatch[1]);
      if (pack2Ssim >= 0.99995) issues.push(`identical_pack2_video:ssim=${pack2Ssim}`);
    } else if (ssimRes.status !== 0) {
      issues.push("ssim_probe_failed");
    }
    if (existsSync(statsFile)) {
      const vals = readFileSync(statsFile, "utf8")
        .split("\n")
        .map((l) => l.match(/All:([0-9.]+)/))
        .filter(Boolean)
        .map((m) => Number(m[1]));
      if (vals.length) pack2MinSsim = Math.min(...vals);
      rmSync(statsFile, { force: true });
    }
    for (const [label, clip] of [
      ["X", xClip],
      ["Y", yClip],
    ]) {
      try {
        const audio = probeAudio(clip);
        if (audio.has_audio_stream !== true || audio.non_silent !== true)
          issues.push(`invalid_audio:${label}`);
      } catch (err) {
        issues.push(`invalid_audio:${label}:${err.message}`);
      }
      const lumRes = exec(
        "ffmpeg",
        [
          "-v",
          "info",
          "-i",
          clip,
          "-vf",
          "select=not(mod(n\\,15)),signalstats,metadata=print:key=lavfi.signalstats.YAVG",
          "-f",
          "null",
          "-",
        ],
        { encoding: "utf8", timeout: 30_000 },
      );
      const lOut = `${lumRes.stdout ?? ""}\n${lumRes.stderr ?? ""}`;
      const yavgs = [...lOut.matchAll(/YAVG=([0-9.]+)/g)].map((m) => Number(m[1]));
      if (yavgs.length) {
        const sideMin = Math.min(...yavgs);
        minLuma = minLuma === null ? sideMin : Math.min(minLuma, sideMin);
        if (sideMin < 8) issues.push(`dark_frame:${label}:yavg=${sideMin.toFixed(1)}`);
      }
    }
  }
  return {
    ok: issues.length === 0,
    pack2_ssim: pack2Ssim,
    pack2_min_ssim: pack2MinSsim,
    min_luma: minLuma,
    issues,
  };
}

export function prepareRound({
  lane: laneKey,
  branch,
  base = "main",
  summary = "",
  root = ROOT,
  repo = REPO_ROOT,
}) {
  const lane = findLane(laneKey);
  const round = nextRound(laneKey, root);
  const bar = pickBar(barPacks(laneKey, root), round);
  const probe = probeCommit({
    branch,
    base,
    repo,
    message: shipMessage({
      laneKey,
      round,
      summary,
      body: `${lane.name} lane, gauntlet round ${round}, merged onto ${base} so a blind judge sees exactly what would ship.`,
    }),
  });
  git(["update-ref", `refs/gauntlet/${laneKey}/${round}`, probe.probe_sha], repo);
  const roundDir = path.join(root, "rounds", laneKey, String(round));
  mkdirSync(roundDir, { recursive: true });
  const newSha = probe.probe_sha;
  const baseSha = probe.base_sha;
  const [newDir, oldDir] = filmPair(laneKey, newSha, baseSha, root, repo);
  for (const dir of [newDir, oldDir]) checkCapture(dir, lane);
  const keys = path.join(root, "keys", laneKey, String(round));
  const judgeDir = path.join(root, "blind", randomBytes(6).toString("hex"));
  sealPair({
    a: newDir,
    b: bar,
    out: path.join(judgeDir, "pack1"),
    key: path.join(keys, "pack1.json"),
  });
  sealPair({
    a: newDir,
    b: oldDir,
    out: path.join(judgeDir, "pack2"),
    key: path.join(keys, "pack2.json"),
  });
  const sanity = checkPackSanity(judgeDir);
  if (!sanity.ok) throw new Error(`invalid pack: ${sanity.issues.join(", ")}`);
  const meta = {
    lane: laneKey,
    lane_sha256: lane.frozen_sha256,
    manifest_sha256: lane.manifest_sha256,
    git_sha: newSha,
    seeds: lane.seeds,
    round,
    branch,
    base,
    summary,
    new_sha: newSha,
    branch_sha: probe.branch_sha,
    base_sha: baseSha,
    fast_forward: probe.fast_forward,
    bar,
    new_dir: newDir,
    old_dir: oldDir,
    keys,
    judge_dir: judgeDir,
    sanity,
  };
  writeFileSync(path.join(roundDir, "round.json"), JSON.stringify(meta, null, 2) + "\n");
  writeFileSync(path.join(roundDir, "BRIEF.md"), judgeBrief({ lane, judgeDir }) + "\n");
  return { ...meta, round_dir: roundDir, brief: path.join(roundDir, "BRIEF.md") };
}

export function parseVerdict(text) {
  const start = text.indexOf("{");
  const end = text.lastIndexOf("}");
  if (start < 0 || end <= start) throw new Error("no JSON object in the judge's answer");
  const v = JSON.parse(text.slice(start, end + 1));
  for (const k of ["pack1", "pack2"]) {
    const pick = String(v?.[k]?.pick ?? "").toUpperCase();
    if (pick !== "X" && pick !== "Y") throw new Error(`${k}.pick must be X or Y`);
    v[k].pick = pick;
  }
  return v;
}

export function decide({ meta, verdict }) {
  const bar = unseal({ key: path.join(meta.keys, "pack1.json"), pick: verdict.pack1.pick });
  const delta = unseal({ key: path.join(meta.keys, "pack2.json"), pick: verdict.pack2.pick });
  const beatsBar = bar.winner === "a";
  const beatsOld = delta.winner === "a";
  return {
    lane: meta.lane,
    round: meta.round,
    bar_pick: beatsBar ? "ours" : "bar",
    bar_conf: verdict.pack1.confidence ?? null,
    bar_gap: verdict.pack1.gap ?? "",
    bar_more: verdict.pack1.more ?? [],
    delta_pick: beatsOld ? "new" : "old",
    delta_conf: verdict.pack2.confidence ?? null,
    delta_gap: verdict.pack2.gap ?? "",
    ship: beatsOld,
  };
}

export function shipRound({ lane: laneKey, round, root = ROOT, repo = REPO_ROOT }) {
  const roundDir = path.join(root, "rounds", laneKey, String(round));
  const meta = readRound(roundDir, laneKey);
  const { result } = JSON.parse(readFileSync(path.join(roundDir, "verdict.json"), "utf8"));
  if (!result?.ship) throw new Error(`${laneKey} round ${round} lost to the old build`);
  const base = meta.base ?? "main";
  if (git(["rev-parse", "--abbrev-ref", "HEAD"], repo) !== base) {
    throw new Error(`the checkout at ${repo} is not on ${base}`);
  }
  if (git(["status", "--porcelain", "--untracked-files=no"], repo)) {
    throw new Error(`the checkout at ${repo} has uncommitted changes`);
  }
  let mode = "fast-forward";
  if (git(["rev-parse", "HEAD"], repo) === meta.base_sha) {
    git(["merge", "--ff-only", meta.new_sha], repo);
  } else {
    mode = "merge";
    const message = shipMessage({
      laneKey,
      round,
      summary: meta.summary,
      body: `Gauntlet round ${round}: a blind judge picked it over ${base} at ${meta.base_sha.slice(0, 9)}.`,
    });
    const res = spawnSync(
      "git",
      [
        "-C",
        repo,
        "merge",
        "--no-ff",
        "--no-edit",
        ...message.flatMap((p) => ["-m", p]),
        meta.branch_sha,
      ],
      { encoding: "utf8" },
    );
    if (res.status !== 0) {
      const abort = spawnSync("git", ["-C", repo, "merge", "--abort"], { encoding: "utf8" });
      const why = `${res.stderr ?? ""}${res.stdout ?? ""}`.trim().split("\n").slice(-6).join("\n");
      const abortNote =
        abort.error || abort.status !== 0
          ? `\nmerge --abort also failed: ${abort.error ? abort.error.message : String(abort.stderr ?? "").trim()}`
          : "";
      throw new Error(`git refused to merge ${meta.branch} into ${base}:\n${why}${abortNote}`);
    }
  }
  const shaMain = git(["rev-parse", "HEAD"], repo);
  appendEvent(path.join(root, "ledger.json"), {
    kind: "ship",
    lane: laneKey,
    round: meta.round,
    summary: meta.summary,
    sha_main: shaMain,
    before_dir: meta.old_dir,
    after_dir: meta.new_dir,
    mode,
  });
  return { sha_main: shaMain, mode };
}

function renderBoard() {
  const page = fileURLToPath(new URL("./page.mjs", import.meta.url));
  const res = spawnSync(process.execPath, [page, "render"], {
    stdio: ["ignore", "ignore", "inherit"],
  });
  if (res.status !== 0) console.error("round: the live board did not render; run page.mjs render");
}

function main(argv = process.argv.slice(2)) {
  const [command, ...rest] = argv;
  const flags = {};
  for (let i = 0; i < rest.length; i += 2) flags[rest[i].replace(/^--/, "")] = rest[i + 1];
  if (command === "prepare") {
    console.log(
      JSON.stringify(
        prepareRound({
          lane: flags.lane,
          branch: flags.branch,
          base: flags.base ?? "main",
          summary: flags.summary ?? "",
        }),
        null,
        2,
      ),
    );
    return 0;
  }
  if (command === "verdict") {
    const roundDir = path.join(ROOT, "rounds", flags.lane, String(flags.round));
    const meta = readRound(roundDir, flags.lane);
    const verdict = parseVerdict(flags.json ?? readFileSync(flags.file, "utf8"));
    const result = decide({ meta, verdict });
    writeFileSync(
      path.join(roundDir, "verdict.json"),
      JSON.stringify({ verdict, result }, null, 2) + "\n",
    );
    appendEvent(path.join(ROOT, "ledger.json"), {
      kind: "round",
      ...result,
      sha: meta.new_sha,
      new_dir: meta.new_dir,
      old_dir: meta.old_dir,
    });
    renderBoard();
    console.log(JSON.stringify(result, null, 2));
    return 0;
  }
  if (command === "_film-pair") {
    const lane = findLane(flags.lane);
    capture({
      lane: lane.key,
      out: flags["new-out"],
      root: flags.tree,
      timeoutMs: 900_000,
      perfLock: null,
    });
    checkoutFilmTree(flags.tree, flags["old-sha"], flags.repo);
    linkSandboxNodeModules(flags.tree, flags.repo);
    ensureSandboxImport({
      worktreeDir: flags.tree,
      godotBin: resolveGodotBinary(),
      sha: flags["old-sha"],
      homeDir: `${flags.tree}-home`,
    });
    capture({
      lane: lane.key,
      out: flags["old-out"],
      root: flags.tree,
      timeoutMs: 900_000,
      perfLock: null,
    });
    return 0;
  }
  if (command === "film") {
    const sha = git(["rev-parse", `${flags.ref ?? "HEAD"}^{commit}`]);
    console.log(filmAt(flags.lane, sha));
    return 0;
  }
  if (command === "ship") {
    const shipped = shipRound({ lane: flags.lane, round: flags.round });
    renderBoard();
    console.log(JSON.stringify(shipped, null, 2));
    return 0;
  }
  console.log(
    [
      "Usage: round.mjs prepare --lane <key> --branch <ref> [--base main] [--summary '<one line>']",
      "       round.mjs verdict --lane <key> --round <n> (--json '<judge json>' | --file <path>)",
      "       round.mjs ship --lane <key> --round <n>",
      "       round.mjs film --lane <key> [--ref <commit>]",
      "",
      "Rules:",
      "  - Ship only original or CC0 assets; never copy content from bar footage.",
      "  - Inspect strip.png first, then sheet.png/frames/, pulling ffmpeg frames when motion matters.",
    ].join("\n"),
  );
  return command === "--help" || command === "-h" ? 0 : 2;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    process.exitCode = main();
  } catch (err) {
    console.error(`round: ${err.message}`);
    process.exitCode = 1;
  }
}
