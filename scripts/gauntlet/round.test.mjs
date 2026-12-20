import { createHash } from "node:crypto";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { findLane } from "./eyes.mjs";
import {
  barPacks,
  checkPackSanity,
  checkoutFilmTree,
  claimFreeTree,
  claimTree,
  filmKey,
  filmPair,
  decide,
  isClaimHolderAlive,
  judgeBrief,
  nextRound,
  parseVerdict,
  pickBar,
  probeCommit,
  shipRound,
} from "./round.mjs";

function scratchRepo(dir) {
  const g = (...args) => {
    const res = spawnSync("git", ["-C", dir, ...args], { encoding: "utf8" });
    if (res.status !== 0) throw new Error(res.stderr);
    return res.stdout.trim();
  };
  const commit = (file, text, msg) => {
    writeFileSync(path.join(dir, file), text);
    g("add", file);
    g("commit", "-q", "-m", msg);
    return g("rev-parse", "HEAD");
  };
  g("init", "-q", "-b", "main");
  g("config", "user.name", "t");
  g("config", "user.email", "t@example.invalid");
  g("config", "commit.gpgsign", "false");
  commit("a.txt", "1\n", "a");
  return { g, commit };
}

test("a probe is main with the branch merged in, so judges see exactly what would ship", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-probe-"));
  try {
    const { g, commit } = scratchRepo(dir);
    g("switch", "-q", "-c", "lane");
    assert.throws(() => probeCommit({ branch: "lane", repo: dir }), /nothing new/);
    const laneSha = commit("b.txt", "lane\n", "b");
    const ff = probeCommit({ branch: "lane", repo: dir });
    assert.deepEqual([ff.fast_forward, ff.probe_sha], [true, laneSha]);
    g("switch", "-q", "main");
    const mainSha = commit("c.txt", "main\n", "c");
    const merged = probeCommit({ branch: "lane", repo: dir, message: ["probe"] });
    assert.equal(merged.fast_forward, false);
    assert.equal(g("rev-parse", `${merged.probe_sha}^1`), mainSha);
    assert.equal(g("rev-parse", `${merged.probe_sha}^2`), laneSha);
    assert.equal(g("show", `${merged.probe_sha}:b.txt`), "lane");
    assert.equal(g("rev-parse", "HEAD"), mainSha);
    commit("b.txt", "main\n", "clash");
    assert.throws(() => probeCommit({ branch: "lane", repo: dir }), /conflicts with main/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("ship moves main to the judged commit and refuses a round that lost", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-ship-"));
  const root = mkdtempSync(path.join(os.tmpdir(), "gauntlet-root-"));
  try {
    const { g, commit } = scratchRepo(dir);
    const baseSha = g("rev-parse", "HEAD");
    g("switch", "-q", "-c", "lane");
    const laneSha = commit("b.txt", "lane\n", "b");
    g("switch", "-q", "main");
    const roundDir = path.join(root, "rounds", "roll", "1");
    mkdirSync(roundDir, { recursive: true });
    const lane = findLane("roll");
    const meta = {
      lane: "roll",
      lane_sha256: lane.frozen_sha256,
      manifest_sha256: lane.manifest_sha256,
      seeds: lane.seeds,
      git_sha: laneSha,
      sanity: { ok: true },
      round: 1,
      branch: "lane",
      base: "main",
      summary: "the ball trails sparks",
      new_sha: laneSha,
      branch_sha: laneSha,
      base_sha: baseSha,
      old_dir: "/films/old",
      new_dir: "/films/new",
    };
    writeFileSync(path.join(roundDir, "round.json"), JSON.stringify(meta));
    const verdict = (ship) =>
      writeFileSync(path.join(roundDir, "verdict.json"), JSON.stringify({ result: { ship } }));
    verdict(false);
    assert.throws(() => shipRound({ lane: "roll", round: 1, root, repo: dir }), /lost/);
    verdict(true);
    for (const field of ["lane_sha256", "manifest_sha256", "seeds", "git_sha"]) {
      writeFileSync(
        path.join(roundDir, "round.json"),
        JSON.stringify({ ...meta, [field]: "changed" }),
      );
      assert.throws(() => shipRound({ lane: "roll", round: 1, root, repo: dir }), /invalid/);
      assert.equal(g("rev-parse", "HEAD"), baseSha);
    }
    writeFileSync(path.join(roundDir, "round.json"), JSON.stringify(meta));
    const shipped = shipRound({ lane: "roll", round: 1, root, repo: dir });
    assert.deepEqual(shipped, { sha_main: laneSha, mode: "fast-forward" });
    const ledger = JSON.parse(readFileSync(path.join(root, "ledger.json"), "utf8"));
    const events = Array.isArray(ledger) ? ledger : ledger.events;
    assert.equal(events.at(-1).kind, "ship");
    assert.equal(events.at(-1).sha_main, laneSha);
  } finally {
    rmSync(dir, { recursive: true, force: true });
    rmSync(root, { recursive: true, force: true });
  }
});

test("a ship that git refuses names git's reason and leaves main untouched", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-ship-refused-"));
  const root = mkdtempSync(path.join(os.tmpdir(), "gauntlet-root-"));
  try {
    const { g, commit } = scratchRepo(dir);
    const baseSha = g("rev-parse", "HEAD");
    g("switch", "-q", "-c", "lane");
    const laneSha = commit("b.txt", "lane\n", "b");
    g("switch", "-q", "main");
    const mainSha = commit("b.txt", "main\n", "main moved");
    const roundDir = path.join(root, "rounds", "roll", "1");
    mkdirSync(roundDir, { recursive: true });
    const lane = findLane("roll");
    const meta = {
      lane: "roll",
      lane_sha256: lane.frozen_sha256,
      manifest_sha256: lane.manifest_sha256,
      seeds: lane.seeds,
      git_sha: laneSha,
      sanity: { ok: true },
      round: 1,
      branch: "lane",
      base: "main",
      summary: "the ball trails sparks",
      new_sha: laneSha,
      branch_sha: laneSha,
      base_sha: baseSha,
    };
    writeFileSync(path.join(roundDir, "round.json"), JSON.stringify(meta));
    writeFileSync(path.join(roundDir, "verdict.json"), JSON.stringify({ result: { ship: true } }));
    assert.throws(() => shipRound({ lane: "roll", round: 1, root, repo: dir }), /CONFLICT/);
    assert.equal(g("rev-parse", "HEAD"), mainSha);
    assert.equal(g("status", "--porcelain"), "");
  } finally {
    rmSync(dir, { recursive: true, force: true });
    rmSync(root, { recursive: true, force: true });
  }
});

test("bar clips rotate by round so one shot cannot be tuned to", () => {
  const packs = ["/r/r1", "/r/r2", "/r/r3"];
  assert.deepEqual(
    [1, 2, 3, 4].map((n) => pickBar(packs, n)),
    ["/r/r1", "/r/r2", "/r/r3", "/r/r1"],
  );
  assert.throws(() => pickBar([], 1), /no bar packs/);
});

test("bar packs require matching provenance and unmodified strips", (t) => {
  const root = mkdtempSync(path.join(os.tmpdir(), "gauntlet-bar-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const dir = path.join(root, "refs", "roll");
  const pack = path.join(dir, "r1");
  mkdirSync(pack, { recursive: true });
  writeFileSync(path.join(pack, "strip.png"), "original");
  const row = {
    game: "Ball",
    source_url: "https://example.org/ball",
    what_it_shows: "Banking",
    why_bar: "Camera lead",
    pack_dir: "r1",
    verified_by_eye: true,
    strip_sha256: createHash("sha256").update("original").digest("hex"),
  };
  const save = (entry) =>
    writeFileSync(path.join(dir, "bar.json"), JSON.stringify({ lane: "roll", clips: [entry] }));
  save(row);
  assert.throws(() => barPacks("roll", root), /clip.mp4/);
  writeFileSync(path.join(pack, "clip.mp4"), "clip");
  assert.deepEqual(barPacks("roll", root), [pack]);
  for (const field of Object.keys(row)) {
    save({ ...row, [field]: " " });
    assert.throws(() => barPacks("roll", root));
  }
  save(row);
  writeFileSync(path.join(pack, "strip.png"), "changed");
  assert.throws(() => barPacks("roll", root), /strip.png/);
  mkdirSync(path.join(dir, "r2"));
  assert.throws(() => barPacks("roll", root), /incomplete/);
});

test("unfinished bars fail, rounds number upward, and an unprepared round is reused", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "gauntlet-round-"));
  try {
    for (const d of ["r1", "r2", "_work"])
      mkdirSync(path.join(root, "refs", "roll", d), { recursive: true });
    writeFileSync(path.join(root, "refs", "roll", "r1", "strip.png"), "x");
    assert.throws(() => barPacks("roll", root), /bar.json/);
    assert.equal(nextRound("roll", root), 1);
    const prepared = (n) => {
      mkdirSync(path.join(root, "rounds", "roll", n), { recursive: true });
      writeFileSync(path.join(root, "rounds", "roll", n, "round.json"), "{}");
    };
    prepared("1");
    mkdirSync(path.join(root, "rounds", "roll", "2"), { recursive: true });
    assert.equal(nextRound("roll", root), 2, "a round whose prepare was stopped is reused");
    prepared("2");
    assert.equal(nextRound("roll", root), 3);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("a verdict is read from the judge's last JSON and needs X or Y picks", () => {
  const v = parseVerdict(
    'Done.\n{"pack1":{"pick":"x","confidence":0.7,"gap":"g1"},"pack2":{"pick":"Y","gap":"g2"}}',
  );
  assert.equal(v.pack1.pick, "X");
  assert.throws(() => parseVerdict('{"pack1":{"pick":"tie"},"pack2":{"pick":"X"}}'), /pack1.pick/);
  assert.throws(() => parseVerdict("no json here"), /no JSON/);
});

test("unsealed picks decide ship and the bar result separately", () => {
  const keys = mkdtempSync(path.join(os.tmpdir(), "gauntlet-keys-"));
  try {
    writeFileSync(
      path.join(keys, "pack1.json"),
      JSON.stringify({ X: "b", Y: "a", a: "/new", b: "/bar" }),
    );
    writeFileSync(
      path.join(keys, "pack2.json"),
      JSON.stringify({ X: "a", Y: "b", a: "/new", b: "/old" }),
    );
    const meta = { lane: "roll", round: 1, keys };
    const won = decide({
      meta,
      verdict: { pack1: { pick: "X", gap: "bar is crisper" }, pack2: { pick: "X", gap: "" } },
    });
    assert.deepEqual([won.bar_pick, won.delta_pick, won.ship], ["bar", "new", true]);
    const lost = decide({ meta, verdict: { pack1: { pick: "Y" }, pack2: { pick: "Y" } } });
    assert.deepEqual([lost.bar_pick, lost.delta_pick, lost.ship], ["ours", "old", false]);
  } finally {
    rmSync(keys, { recursive: true, force: true });
  }
});

test("the judge brief names only the packs and the lane criteria", () => {
  const brief = judgeBrief({ lane: { judge: "sense of speed" }, judgeDir: "/g/blind/3fa9c1" });
  assert.ok(brief.includes("/g/blind/3fa9c1/pack1"));
  assert.ok(brief.includes("/g/blind/3fa9c1/work"));
  assert.ok(!brief.includes("rounds"));
  assert.ok(brief.includes("sense of speed"));
  assert.ok(
    !/keys|ours|bar|baseline|branch name/i.test(
      brief.replace("Do not look at git history, branches", ""),
    ),
  );
});

test("films are keyed by the game tree, lane script and capture tooling, so other tooling commits reuse them", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-film-"));
  try {
    const { commit } = scratchRepo(dir);
    mkdirSync(path.join(dir, "sketches", "core-loop"), { recursive: true });
    mkdirSync(path.join(dir, "scripts", "lib"), { recursive: true });
    const first = commit("sketches/core-loop/game.gd", "extends Node\n", "game");
    const tooling = commit("a.txt", "2\n", "tooling only");
    const flags = commit("scripts/dev-console.mjs", "// boot sync\n", "capture flags");
    const resolver = commit("scripts/lib/godot-runtime.mjs", "// binary\n", "godot resolver");
    const game = commit("sketches/core-loop/game.gd", "extends Node3D\n", "game change");
    assert.equal(filmKey("roll", first, dir), filmKey("roll", tooling, dir));
    assert.notEqual(filmKey("roll", tooling, dir), filmKey("roll", flags, dir));
    assert.notEqual(filmKey("roll", flags, dir), filmKey("roll", resolver, dir));
    assert.notEqual(filmKey("roll", resolver, dir), filmKey("roll", game, dir));
    assert.notEqual(filmKey("roll", game, dir), filmKey("impact", game, dir));
    assert.notEqual(filmKey("roll", game, dir, "eyes a"), filmKey("roll", game, dir, "eyes b"));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a film tree is held by one live process at a time and freed when its holder dies", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-tree-"));
  try {
    const tree = path.join(dir, "f0");
    const release = claimTree(tree, () => true);
    assert.equal(typeof release, "function");
    assert.equal(
      claimTree(tree, () => true),
      null,
    );
    const takeover = claimTree(tree, () => false);
    assert.equal(typeof takeover, "function");
    takeover();
    const again = claimTree(tree, () => true);
    assert.equal(typeof again, "function");
    again();
    assert.deepEqual(readdirSync(dir), ["f0.lock.3"]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("two prepares that find the same dead claim cannot both take the tree", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-tree-race-"));
  try {
    const tree = path.join(dir, "f0");
    const alive = (pid) => pid === 202 || pid === 303;
    claimTree(tree, alive, 101);
    let other = null;
    const first = claimTree(
      tree,
      (pid) => {
        other ??= claimTree(tree, alive, 303);
        return alive(pid);
      },
      202,
    );
    assert.equal(typeof other, "function");
    assert.equal(first, null, "both prepares took the same tree");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a prepare that stalls while others claim and free the tree still backs off", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-tree-stall-"));
  try {
    const tree = path.join(dir, "f0");
    const alive = (pid) => [202, 303, 404, 505].includes(pid);
    claimTree(tree, alive, 101);
    let latest = null;
    const stalled = claimTree(
      tree,
      (pid) => {
        if (latest === null) {
          claimTree(tree, alive, 303)();
          latest = claimTree(tree, alive, 404);
        }
        return alive(pid);
      },
      202,
    );
    assert.equal(typeof latest, "function");
    assert.equal(stalled, null, "a stalled prepare took a tree that was already taken again");
    assert.equal(claimTree(tree, alive, 505), null);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a film waits for a busy tree to free up, and gives up after its limit", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-trees-"));
  try {
    const trees = [path.join(dir, "f0"), path.join(dir, "f1")];
    const holders = trees.map((tree) => claimTree(tree, () => true));
    let checks = 0;
    const holderEndsLater = () => ++checks <= 6;
    const claimed = claimFreeTree(trees, { isAlive: holderEndsLater, pauseMs: 5, waitMs: 5000 });
    assert.ok(trees.includes(claimed.dir));
    assert.ok(checks > 2, "the film took a tree before any holder had finished");
    claimed.release();
    holders.forEach((release) => release());

    trees.forEach((tree) => claimTree(tree, () => true));
    const started = Date.now();
    assert.throws(
      () => claimFreeTree(trees, { isAlive: () => true, pauseMs: 5, waitMs: 50 }),
      /stayed busy/,
    );
    assert.ok(Date.now() - started < 2000, "the film waited past its limit");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a film keeps waiting while other films take turns, and gives up only once no tree changes hands", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-trees-turns-"));
  try {
    const trees = [path.join(dir, "f0"), path.join(dir, "f1")];
    trees.forEach((tree, i) => claimTree(tree, () => true, 100 + i));
    let clock = 0;
    let handovers = 0;
    const now = () => {
      if (handovers < 5) claimTree(trees[0], () => false, 200 + handovers++);
      clock += 10;
      return clock;
    };
    assert.throws(
      () => claimFreeTree(trees, { isAlive: () => true, pauseMs: 1, waitMs: 25, now }),
      /none changing hands/,
    );
    assert.equal(handovers, 5, "the film gave up while trees were still changing hands");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a tree stays held while a killed prepare's film still runs, and frees once the film exits", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-tree-orphan-"));
  // quirk: detached makes the shell lead its own process group, as setsid does for a prepare, and the shell exits at once while its sleep keeps running in that group
  const prepare = Number(
    spawnSync("sh", ["-c", "sleep 60 >/dev/null 2>&1 & echo $$"], {
      detached: true,
      encoding: "utf8",
    }).stdout.trim(),
  );
  try {
    const tree = path.join(dir, "f0");
    writeFileSync(`${tree}.lock.1`, String(prepare));
    assert.equal(
      claimTree(tree),
      null,
      "a prepare took a tree its killed holder's film still uses",
    );
    process.kill(-prepare, "SIGKILL");
    const until = Date.now() + 5000;
    while (isClaimHolderAlive(prepare) && Date.now() < until) {
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 20);
    }
    const release = claimTree(tree);
    assert.equal(typeof release, "function");
    release();
    assert.equal(isClaimHolderAlive(1), false, "init counted as a claim holder");
  } finally {
    try {
      process.kill(-prepare, "SIGKILL");
    } catch {}
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a film tree left locked by a killed checkout still checks out the next film", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-tree-locks-"));
  try {
    const repo = path.join(dir, "repo");
    mkdirSync(repo);
    const { g, commit } = scratchRepo(repo);
    const first = g("rev-parse", "HEAD");
    const second = commit("b.txt", "2\n", "b");
    const tree = path.join(dir, "f0");
    const inTree = (...args) =>
      spawnSync("git", ["-C", tree, ...args], { encoding: "utf8" }).stdout.trim();
    checkoutFilmTree(tree, first, repo);
    for (const name of ["index.lock", "HEAD.lock"]) {
      writeFileSync(path.resolve(tree, inTree("rev-parse", "--git-path", name)), "");
    }
    checkoutFilmTree(tree, second, repo);
    assert.equal(inTree("rev-parse", "HEAD"), second);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("filmPair films both uncached clips under a single shared-lock hold and skips cached clips", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "gauntlet-pair-"));
  try {
    const key = (_lane, sha) => `key-${sha}`;
    let lockedCalls = 0;
    let singleCalls = [];
    const runLocked = (_cmd, args, _opts, lockOpts) => {
      lockedCalls += 1;
      assert.equal(args[1], "_film-pair");
      assert.equal(lockOpts.yieldOnActiveRead, true);
      assert.equal(lockOpts.slots, 3);
      return { status: 0 };
    };
    const [n1, o1] = filmPair("roll", "newsha", "oldsha", root, root, {
      filmKey: key,
      withTree: (_sha, fn) => fn("/fake/tree"),
      runLocked,
      filmOne: (_lane, sha) => {
        singleCalls.push(sha);
        return path.join(root, "films", "roll", `key-${sha}`);
      },
    });
    assert.equal(lockedCalls, 1);
    assert.deepEqual(singleCalls, []);
    mkdirSync(o1, { recursive: true });
    writeFileSync(path.join(o1, "capture.json"), "cached");
    filmPair("roll", "newsha", "oldsha", root, root, {
      filmKey: key,
      withTree: () => assert.fail("should not use pair path when base is cached"),
      runLocked,
      filmOne: (_lane, sha) => {
        singleCalls.push(sha);
        return n1;
      },
    });
    assert.equal(lockedCalls, 1);
    assert.deepEqual(singleCalls, ["newsha"]);
    mkdirSync(n1, { recursive: true });
    writeFileSync(path.join(n1, "capture.json"), "cached");
    const [n3, o3] = filmPair("roll", "newsha", "oldsha", root, root, {
      filmKey: key,
      withTree: () => assert.fail("should not lock when both clips are cached"),
      runLocked,
      filmOne: () => assert.fail("should not film when both clips are cached"),
    });
    assert.deepEqual([n3, o3], [n1, o1]);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("checkPackSanity flags missing files, identical pack2 videos, and dark frames, and passes distinct lit clips", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gauntlet-sanity-"));
  try {
    assert.equal(checkPackSanity(dir).ok, false);
    for (const pack of ["pack1", "pack2"]) {
      for (const side of ["X", "Y"]) mkdirSync(path.join(dir, pack, side), { recursive: true });
      for (const rel of ["pair.png", "X/clip.mp4", "Y/clip.mp4", "X/strip.png", "Y/strip.png"]) {
        writeFileSync(path.join(dir, pack, rel), "ok");
      }
    }
    const lit = {
      exec: (_cmd, args) =>
        args.includes("-lavfi")
          ? { status: 0, stderr: "SSIM Y:0.97 U:0.98 V:0.98 All:0.9785 (16.6)" }
          : { status: 0, stderr: "lavfi.signalstats.YAVG=94.2\nlavfi.signalstats.YAVG=112.0\n" },
    };
    for (const fault of ["has_audio_stream", "non_silent"]) {
      const bad = checkPackSanity(dir, {
        ...lit,
        probeAudio: () => ({ has_audio_stream: true, non_silent: true, [fault]: false }),
      });
      assert.equal(bad.ok, false);
      assert.ok(bad.issues.includes("invalid_audio:X"));
    }
    const pass = checkPackSanity(dir, {
      ...lit,
      probeAudio: () => ({ has_audio_stream: true, non_silent: true }),
    });
    assert.equal(pass.ok, true);
    assert.equal(pass.pack2_ssim, 0.9785);
    assert.equal(pass.min_luma, 94.2);

    const same = checkPackSanity(dir, {
      exec: (_cmd, args) =>
        args.includes("-lavfi")
          ? { status: 0, stderr: "SSIM Y:1.0 U:1.0 V:1.0 All:1.000000 (inf)" }
          : { status: 0, stderr: "lavfi.signalstats.YAVG=100.0\n" },
    });
    assert.equal(same.ok, false);
    assert.ok(same.issues.some((i) => i.startsWith("identical_pack2_video")));

    const dark = checkPackSanity(dir, {
      exec: (_cmd, args) =>
        args.includes("-lavfi")
          ? { status: 0, stderr: "SSIM All:0.94" }
          : { status: 0, stderr: "lavfi.signalstats.YAVG=2.5\n" },
    });
    assert.equal(dark.ok, false);
    assert.ok(dark.issues.some((i) => i.startsWith("dark_frame:")));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
