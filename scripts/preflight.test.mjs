import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { strayStateDirs } from "./lib/godot-runtime.mjs";
import { checkPushedPrivate } from "./hooks/pre-push.mjs";
import {
  findPathLeaks,
  loadPrivateWords,
  scanChanges,
  scanCommits,
  suspectCommits,
  wordHits,
} from "./lib/private-words.mjs";
import {
  checkBase,
  checkGroup,
  checkLook,
  checkPrivate,
  checkRoom,
  checkSaves,
  checkSound,
  defaultBase,
  render,
  summarizeCpuq,
} from "./preflight.mjs";

const GB = 1024 ** 3;
const HOUR = 3600;

function repo(run) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "preflight-"));
  const git = (args, date) =>
    execFileSync("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@t", ...args], {
      encoding: "utf8",
      env: { ...process.env, ...(date ? { GIT_COMMITTER_DATE: `@${date} +0000` } : {}) },
    }).trim();
  const write = (file, body) => {
    mkdirSync(path.dirname(path.join(dir, file)), { recursive: true });
    writeFileSync(path.join(dir, file), body);
  };
  const commit = (file, body, { date, message = file } = {}) => {
    write(file, body);
    git(["add", "-A"]);
    git(["commit", "-qm", message], date);
    return git(["rev-parse", "HEAD"]);
  };
  try {
    git(["init", "-q", "-b", "main"]);
    return run({ dir, git, write, commit });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("a branch without the base fails, a base that moved minutes ago is a note", () => {
  repo(({ dir, git, commit }) => {
    const now = 1_800_000_000;
    const start = commit("a", "a", { date: now - 9 * HOUR });
    git(["branch", "old"]);
    commit("b", "b", { date: now - 600 });
    git(["update-ref", "refs/remotes/origin/t3/round35-a", "HEAD"]);
    git(["checkout", "-q", "old"]);
    assert.equal(checkBase(dir, { base: "origin/t3/round35-a", now }).level, "note");
    assert.equal(
      checkBase(dir, { base: "origin/t3/round35-a", now: now + 3 * HOUR }).level,
      "FAIL",
    );
    const named = checkBase(dir, { base: "origin/t3/round35-a", explicit: true, now });
    assert.equal(named.level, "FAIL");
    assert.match(named.text, /misses 1 commit/);
    assert.match(named.repair, /git merge --no-edit origin\/t3\/round35-a/);
    assert.equal(checkBase(dir, { base: start, explicit: true, now }).level, "ok");
    assert.equal(checkBase(dir, { base: "origin/nothing" }).level, "FAIL");
  });
});

test("either joined half of a round is a good base, trunk alone once it exists", () => {
  repo(({ dir, git, commit }) => {
    commit("a", "a");
    git(["checkout", "-qb", "half-a"]);
    commit("x", "x");
    git(["update-ref", "refs/remotes/origin/t3/round35-a", "HEAD"]);
    git(["checkout", "-qb", "half-b", "main"]);
    commit("y", "y", { date: 2_000_000_000 });
    git(["update-ref", "refs/remotes/origin/t3/round35-b", "HEAD"]);
    git(["checkout", "-q", "half-a"]);
    assert.equal(defaultBase(dir), "origin/t3/round35-a");
    assert.match(checkBase(dir, { base: defaultBase(dir) }).text, /round35-b is newer/);
    git(["update-ref", "refs/remotes/origin/t3/trunk", "half-b"]);
    assert.equal(defaultBase(dir), "origin/t3/trunk");
  });
});

const home = (user) => ["", "home", user].join("/");
const users = (user) => ["", "Users", user].join("/");
const WORDS = [home("zed"), users(""), "secret-host"];

test("private words and home paths are found, placeholder users are not", () => {
  assert.deepEqual(wordHits(`ssh Secret-Host 'ls ${home("zed")}/x'`, WORDS), [
    home("zed"),
    "secret-host",
  ]);
  assert.deepEqual(wordHits("env HOME=/Users/alice /home/runner /home/<name>", WORDS), []);
  assert.deepEqual(wordHits(`${users("quentin")}/x`, WORDS), [users("")]);
  assert.deepEqual(wordHits(`cd ${home("quentin")}/repo`, []), [home("quentin")]);
});

test("only lines a change adds are reported: committed, uncommitted, untracked and messages", () => {
  repo(({ dir, git, write, commit }) => {
    const base = commit("keep.txt", `old ${home("zed")}/line\n`);
    commit("keep.txt", `moved\nold ${home("zed")}/line\n`);
    assert.deepEqual(scanChanges(dir, { base, words: WORDS }), []);
    git(["mv", "keep.txt", "moved.txt"]);
    assert.deepEqual(scanChanges(dir, { base, words: WORDS }), []);
    commit("host.txt", "one\nssh secret-host\n", { message: "run on secret-host" });
    write("new.md", `see ${home("zed")}/notes\n`);
    write("notes/plan.md", "plain\n");
    write("shot.jpg", "x");
    const found = scanChanges(dir, { base, words: WORDS });
    const where = found.map((leak) => leak.where.replace(/commit \w+/, "commit")).sort();
    assert.deepEqual(where, ["commit", "host.txt:2", "new.md:1", "notes/plan.md", "shot.jpg"]);
  });
});

test("a push is refused for a private word in any commit it publishes, a merge of clean work is not", () => {
  repo(({ dir, git, write, commit }) => {
    write("words.txt", "Zyxqhost\n");
    write(".gitignore", "words.txt\n");
    const base = commit("readme.md", "hello\n");
    const env = { SCRAPKEEP_PRIVATE_WORDS: path.join(dir, "words.txt") };
    const said = [];
    const clean = (revisions) =>
      checkPushedPrivate(revisions, { cwd: dir, env, errLog: (line) => said.push(line) });

    git(["switch", "-qc", "side"]);
    commit("side.txt", "side work\n");
    git(["switch", "-q", "main"]);
    commit("main.txt", "main work\n");
    git(["merge", "-q", "--no-edit", "side"]);
    assert.equal(clean([`${base}..HEAD`]), true);

    commit("tool.txt", "runs on Zyxqhost\n");
    commit("tool.txt", "runs elsewhere\n", { message: "tidy" });
    assert.equal(clean([`${base}..HEAD`]), false);
    assert.match(said.join("\n"), /tool\.txt:1 adds .*Zyxqhost/);
  });
});

test("the quick look over many commits names each kind of leak and passes the clean ones", () => {
  repo(({ dir, git, commit }) => {
    const words = ["Zyxqhost"];
    const clean = [];
    const leaking = [];
    commit("readme.md", "hello\n");
    clean.push(commit("a.txt", "@@ one\n:1 1 1 1 A\tnotes/x\n"));
    leaking.push(commit("b.txt", "asks zyxqhost\n"));
    clean.push(commit("b.txt", "asks nobody\n", { message: "tidy" }));
    leaking.push(commit("c.txt", "c\n", { message: "seen on Zyxqhost" }));
    leaking.push(commit("Zyxqhost.txt", "d\n"));
    leaking.push(commit("notes/plan.md", "e\n"));
    leaking.push(commit("tools/f.sh", `cd ${home("quentin")}/repo\n`));
    git(["mv", "a.txt", "shot.jpg"]);
    git(["commit", "-qm", "rename"]);
    leaking.push(git(["rev-parse", "HEAD"]));

    git(["switch", "-qc", "side"]);
    clean.push(commit("side.txt", "side\n"));
    git(["switch", "-q", "main"]);
    clean.push(commit("main.txt", "main\n"));
    git(["merge", "-q", "--no-edit", "side"]);
    clean.push(git(["rev-parse", "HEAD"]));

    git(["switch", "-q", "side"]);
    clean.push(commit("side.txt", "side again\n"));
    git(["switch", "-q", "main"]);
    git(["merge", "-q", "--no-commit", "--no-ff", "side"]);
    leaking.push(commit("main.txt", "main on Zyxqhost\n", { message: "join" }));

    const commits = [...clean, ...leaking];
    const suspects = suspectCommits(dir, { commits, words });
    for (const sha of leaking) assert.ok(suspects.has(sha), git(["log", "-1", "--stat", sha]));
    for (const sha of clean) assert.ok(!suspects.has(sha), git(["log", "-1", "--stat", sha]));
    for (const sha of leaking) assert.ok(scanCommits(dir, { commits: [sha], words }).length);
  });
});

test("a commit the quick look cannot read for certain is left to the full one", () => {
  repo(({ dir, git, commit }) => {
    const words = ["Zyxqhost", "/Zyxq/"];
    const leaking = [];
    const join = (name, body) => {
      git(["switch", "-qc", `side-${leaking.length}`]);
      commit("side.txt", `${leaking.length}\n`);
      git(["switch", "-q", "main"]);
      git(["merge", "-q", "--no-commit", "--no-ff", `side-${leaking.length}`]);
      leaking.push(commit(name, body, { message: "join" }));
    };
    commit("readme.md", "hello\n");
    for (const name of ['a"b.txt', "a\\b.txt", "a\tb.txt", "a\nb.txt", "a\u0001b.txt"])
      join(name, "on Zyxqhost\n");
    join("dotted.txt", `${"\u0130".repeat(8)}\nin /zyxq/quentin me\n`);
    for (const end of ["\u2028", "\u2029", "\r"]) {
      leaking.push(commit(`x${end}Zyxqhost.txt`, "x\n"));
      if (end !== "\r") leaking.push(commit(`x${end}y.jpg`, "x\n"));
    }
    const suspects = suspectCommits(dir, { commits: leaking, words });
    for (const sha of leaking) {
      assert.ok(suspects.has(sha), git(["log", "-1", "--stat", sha]));
      assert.ok(scanCommits(dir, { commits: [sha], words }).length, git(["show", "--stat", sha]));
    }
  });
});

test("when git fails in the quick look every commit is read in full", () => {
  repo(({ dir, commit }) => {
    const sha = commit("a.txt", "a\n");
    const gone = "0".repeat(40);
    assert.deepEqual([...suspectCommits(dir, { commits: [sha, gone], words: [] })], [sha, gone]);
  });
});

test("preflight reads every commit you have not pushed, not only what is left of them", () => {
  repo(({ dir, git, write, commit }) => {
    write("words.txt", "Zyxqhost\n");
    write(".gitignore", "words.txt\n");
    const base = commit("readme.md", "hello\n");
    const env = { SCRAPKEEP_PRIVATE_WORDS: path.join(dir, "words.txt") };
    commit("tool.txt", `cd ${home("quentin")}/repo\n`);
    const [now] = checkPrivate(dir, { base, env });
    assert.equal(now.level, "FAIL");
    assert.match(now.text, /your changes would publish this:\s+tool\.txt:1/);
    commit("tool.txt", "cd repo\n", { message: "tidy" });
    const found = checkPrivate(dir, { base, env });
    assert.deepEqual(
      found.map(({ level }) => level),
      ["FAIL"],
    );
    assert.match(found[0].text, /still hold this:\s+commit \w{10}, tool\.txt:1 adds .*quentin/);
    git(["update-ref", "refs/remotes/origin/side", "HEAD"]);
    assert.equal(checkPrivate(dir, { base, env })[0].level, "ok");
  });
});

test("a commit with a private word in a file or its message is stopped, a merge of clean work is not", () => {
  repo(({ dir, git, write, commit }) => {
    const root = path.resolve(import.meta.dirname, "..");
    for (const file of ["lib", "private-commit.mjs"]) {
      cpSync(path.join(root, "scripts", file), path.join(dir, "scripts", file), {
        recursive: true,
      });
    }
    write("words.txt", "Zyxqhost\n");
    write(".gitignore", "words.txt\nscripts\nhooks\n");
    commit("readme.md", "hello\n");
    const call = 'exec node "$(git rev-parse --show-toplevel)/scripts/private-commit.mjs"';
    for (const [hook, args] of [
      ["pre-commit", "--staged"],
      ["pre-merge-commit", "--staged"],
      ["commit-msg", '--message "$1"'],
    ]) {
      writeFileSync(path.join(dir, ".git/hooks", hook), `#!/bin/sh\n${call} ${args}\n`, {
        mode: 0o755,
      });
    }
    const attempt = (...args) =>
      spawnSync("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@t", ...args], {
        encoding: "utf8",
        env: { ...process.env, SCRAPKEEP_PRIVATE_WORDS: path.join(dir, "words.txt") },
      });
    const stopped = (ran, why) => {
      assert.equal(ran.status, 1, ran.stderr);
      assert.match(ran.stderr, why);
    };
    write("tool.txt", `cd ${home("quentin")}/repo\n`);
    git(["add", "tool.txt"]);
    stopped(attempt("commit", "-m", "tool"), /tool\.txt:1 adds .*quentin/);
    write("tool.txt", "cd repo\n");
    stopped(attempt("commit", "-m", "tool"), /tool\.txt:1 adds .*quentin/);
    git(["add", "tool.txt"]);
    stopped(attempt("commit", "-m", "runs on Zyxqhost"), /the message holds "Zyxqhost"/);
    assert.equal(attempt("commit", "-m", "tool").status, 0);

    git(["switch", "-qc", "side", "HEAD~1"]);
    write("side.txt", "Zyxqhost, published long ago\n");
    git(["add", "side.txt"]);
    git(["commit", "-qnm", "side"]);
    git(["switch", "-q", "main"]);
    const merged = attempt("merge", "--no-edit", "side");
    assert.equal(merged.status, 0, merged.stderr);
    assert.equal(git(["rev-list", "--merges", "--count", "HEAD"]), "1");
  });
});

test("a notes folder the base already has may grow, a new one may not", () => {
  const has = (folder) => folder === "sketches/core-loop/design/briefs";
  assert.deepEqual(findPathLeaks(["sketches/core-loop/design/briefs/b.md"], [], has), []);
  assert.equal(findPathLeaks(["docs/references/a.png"], [], has).length, 1);
  assert.deepEqual(findPathLeaks(["sketches/core-loop/assets/park/rock.jpg"], [], has), []);
});

test("a missing word list is said out loud", () => {
  repo(({ dir }) => {
    assert.match(loadPrivateWords(dir, {}).problem, /git config scrapkeep\.privateWords/);
    assert.match(
      loadPrivateWords(dir, { SCRAPKEEP_PRIVATE_WORDS: "/nowhere" }).problem,
      /does not exist/,
    );
  });
});

test("a saved mute is one note, and no saved mixer state is silence", () => {
  const state = mkdtempSync(path.join(os.tmpdir(), "preflight-sound-"));
  const env = { XDG_STATE_HOME: state };
  const save = (name, mute) => {
    mkdirSync(path.join(state, "wireplumber"), { recursive: true });
    writeFileSync(
      path.join(state, "wireplumber", "stream-properties"),
      `[stream-properties]\nOutput/Audio:application.name:${name}={"volume":1.0, "mute":${mute}}\n`,
    );
  };
  try {
    assert.deepEqual(checkSound(env), []);
    save("Scrapkeep", true);
    assert.deepEqual(
      checkSound(env).map(({ level }) => level),
      ["note"],
    );
    save("Scrapkeep", false);
    assert.deepEqual(checkSound(env), []);
    save("scrapkeep-native-proofs", true);
    assert.deepEqual(checkSound(env), []);
  } finally {
    rmSync(state, { recursive: true, force: true });
  }
});

test("state folders outside the worktree are named, the usual ones are left alone", () => {
  const env = {
    HOME: "/home/user",
    XDG_DATA_HOME: "/home/user/.local/share",
    XDG_CONFIG_HOME: "/w/tree/artifacts/local/h/config",
    XDG_CACHE_HOME: "/tmp/cache",
  };
  assert.deepEqual(strayStateDirs(env, "/w/tree"), [
    { key: "XDG_CACHE_HOME", value: "/tmp/cache" },
  ]);
  assert.equal(checkSaves("/w/tree", env).level, "FAIL");
  assert.equal(checkSaves("/w/tree", { HOME: "/home/user" }).level, "ok");
});

test("a full /tmp fails and a busy PC is only noted", () => {
  const roomy = { free: 25 * GB, used: 0.2 };
  const levels = (input) =>
    checkRoom({ disk: roomy, platform: "linux", ...input }).map((r) => r.level);
  assert.deepEqual(levels({ memory: 30 * GB, tmp: roomy }), ["ok", "ok"]);
  assert.deepEqual(levels({ memory: 9 * GB, tmp: { free: 3 * GB, used: 0.9 } }), ["note", "FAIL"]);
  assert.deepEqual(levels({ memory: 2 * GB, tmp: roomy }), ["FAIL", "ok"]);
});

test("the queue line counts both lanes and this worktree's own jobs", () => {
  const listing = [
    "cpuq held:",
    "  4 a-fast headless mine (12 s)",
    "cpuq wait:",
    "  3 a-import import mine (2 s)",
    "  2 b-run headless other (2 s)",
    "cpuq-look held:",
    "  4 film drawn other (9 s)",
    "cpuq-look wait:",
    "Godot outside the lanes:",
    "  12 3 s, 300 MB godot --headless",
    "",
  ].join("\n");
  assert.equal(
    summarizeCpuq(listing, "mine"),
    "1 running, 2 waiting; look lane 1 running, 0 waiting; 1 games outside the queue; your worktree has 2 jobs there, the next one waits",
  );
});

test("a note never fails the run and every failure shows its repair", () => {
  const text = render(
    [
      { level: "FAIL", name: "maps", text: "stale", repair: "npm run park:bake" },
      { level: "note", name: "queue", text: "busy" },
    ],
    1.25,
  );
  assert.match(text, /repair: {3}npm run park:bake/);
  assert.match(text, /1 thing to repair \(1\.3 s\)/);
});

test("a file of yours that the group being joined also changed is named with its commit", () => {
  repo(({ dir, git, commit }) => {
    const now = 1_800_000_000;
    commit("ring.gd", "ring", { date: now - 9000 });
    git(["checkout", "-qb", "t3/join-1223"]);
    const theirs = commit("ring.gd", "rack", { date: now - 600 }).slice(0, 7);
    commit("other.gd", "other", { date: now - 500 });
    git(["update-ref", "refs/remotes/origin/t3/morning-1223", "HEAD"]);
    git(["checkout", "-qb", "work", "main"]);
    assert.deepEqual(checkGroup(dir, { now }), []);

    const [planned] = checkGroup(dir, { planned: ["ring.gd"], now });
    assert.equal(planned.level, "note");
    assert.match(planned.text, new RegExp(`ring.gd: ${theirs}\\w* in t3/join-1223`));
    assert.equal(planned.text.match(/ring\.gd/g).length, 1);
    assert.doesNotMatch(planned.text, /other\.gd/);
    assert.match(planned.repair, /git log -p HEAD\.\.\S+ -- ring\.gd/);

    writeFileSync(path.join(dir, "ring.gd"), "repaired");
    assert.equal(checkGroup(dir, { now }).length, 1, "an uncommitted change counts");
    commit("ring.gd", "repaired", { date: now - 100 });
    assert.equal(checkGroup(dir, { now }).length, 1, "a committed change counts");
    assert.deepEqual(checkGroup(dir, { now: now + 72 * HOUR }), [], "an old group is history");

    git(["merge", "-q", "-X", "ours", "--no-edit", "t3/join-1223"]);
    assert.deepEqual(checkGroup(dir, { now }), [], "a group you hold says nothing");
  });
});

test("a changed, new or planned file that a player sees names how to look at it", () => {
  repo(({ dir, git, write, commit }) => {
    commit("README.md", "start");
    git(["checkout", "-qb", "work"]);
    assert.deepEqual(checkLook(dir, { base: "main" }), []);
    write("sketches/core-loop/src/ui/hud.gd", "new");
    const [row] = checkLook(dir, { base: "main" });
    assert.equal(row.level, "note");
    assert.match(row.text, /hud\.gd/);
    assert.match(row.repair, /combat-visual-check/);
    const planned = ["sketches/core-loop/src/world/ramps.gd"];
    assert.equal(checkLook(dir, { base: "main", planned }).length, 2);
  });
});
