import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { isNobodysMailbox, localCommits, namesThisComputer } from "./commit-identity.mjs";
import { checkPushedIdentity } from "./hooks/pre-push.mjs";

const HOOK = path.join(import.meta.dirname, "commit-identity.mjs");
const LOCAL = "worker@laptop.local";
const ORDINARY = "worker@example.org";
const PUBLIC = "1+worker@users.noreply.github.com";
// quirk: far on both sides of the moment from which an ordinary address stops a push, so the clock never matters.
const OLDER = "2000-01-01T00:00:00Z";
const LATER = "2090-01-01T00:00:00Z";
const ADDRESS_PARTS = /laptop|buildbox|worker@|example\.org/;

function repo(run) {
  const home = mkdtempSync(path.join(os.tmpdir(), "identity-"));
  const env = {
    ...Object.fromEntries(Object.entries(process.env).filter(([key]) => !key.startsWith("GIT_"))),
    HOME: home,
    GIT_CONFIG_GLOBAL: path.join(home, "none"),
    GIT_CONFIG_NOSYSTEM: "1",
    GIT_AUTHOR_DATE: LATER,
    GIT_COMMITTER_DATE: LATER,
  };
  const cwd = path.join(home, "work");
  const gitWith = (extra, ...args) => {
    const ran = spawnSync("git", args, { cwd, env: { ...env, ...extra }, encoding: "utf8" });
    assert.equal(ran.status, 0, `${args.join(" ")}: ${ran.stderr}`);
    return ran.stdout.trim();
  };
  const git = (...args) => gitWith({}, ...args);
  const commit = (file, author, { committer = author, written = LATER, made = written } = {}) => {
    writeFileSync(path.join(cwd, file), file);
    git("add", file);
    const who = {
      GIT_AUTHOR_NAME: "w",
      GIT_AUTHOR_EMAIL: author,
      GIT_AUTHOR_DATE: written,
      GIT_COMMITTER_NAME: "w",
      GIT_COMMITTER_EMAIL: committer,
      GIT_COMMITTER_DATE: made,
    };
    gitWith(who, "commit", "-qm", file);
    return git("rev-parse", "HEAD");
  };
  const push = (branch) => {
    git("push", "-q", "origin", branch);
    git("fetch", "-q", "origin");
  };
  try {
    spawnSync("git", ["init", "-q", "--bare", path.join(home, "origin.git")], { env });
    spawnSync("git", ["init", "-q", "-b", "main", cwd], { env });
    git("remote", "add", "origin", path.join(home, "origin.git"));
    return run({ cwd, env, git, commit, push });
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
}

test("an address that names a computer is told apart from a real one", () => {
  for (const bad of [LOCAL, "w@Laptop.LOCAL.", "w@local", "w@buildbox", "w@host.", "w", ""]) {
    assert.ok(namesThisComputer(bad), bad);
  }
  for (const good of [ORDINARY, PUBLIC, "w@local.example.org"]) {
    assert.ok(!namesThisComputer(good), good);
  }
});

test("only the three no-reply forms are nobody's mailbox", () => {
  for (const good of [PUBLIC, "noreply@github.com", "noreply@anthropic.com"]) {
    assert.ok(isNobodysMailbox(good), good);
  }
  for (const bad of [
    "x@users.noreply.github.com.example.org",
    "noreply@github.com.example.org",
    "noreply@anthropic.com.example.org",
    "x@nousers.noreply.github.com",
    "x@github.com",
    ORDINARY,
    LOCAL,
    "",
  ]) {
    assert.ok(!isNobodysMailbox(bad), bad);
  }
});

test("a commit with a mailbox or a computer's address is refused without printing it", () => {
  repo(({ cwd, env, git }) => {
    const run = (extra) =>
      spawnSync(process.execPath, [HOOK], { cwd, env: { ...env, ...extra }, encoding: "utf8" });
    git("config", "user.name", "w");
    let fix;
    for (const address of [ORDINARY, LOCAL]) {
      git("config", "user.email", address);
      const red = run();
      assert.equal(red.status, 1);
      fix = /^ {2}(git config user\.email .*)$/m.exec(red.stderr)?.[1];
      assert.ok(fix, red.stderr);
      assert.doesNotMatch(red.stderr, ADDRESS_PARTS);
    }
    assert.equal(spawnSync("sh", ["-c", fix], { cwd, env }).status, 0);
    assert.equal(run().status, 0, "the command in the message does not cure it");
    assert.equal(run({ GIT_AUTHOR_EMAIL: ORDINARY }).status, 1);
    const older = { GIT_AUTHOR_EMAIL: ORDINARY, GIT_AUTHOR_DATE: OLDER };
    assert.equal(
      run(older).status,
      0,
      "the author of an older commit was refused when it is picked",
    );
    assert.equal(run({ ...older, GIT_AUTHOR_EMAIL: LOCAL }).status, 1);
    assert.equal(run({ GIT_COMMITTER_EMAIL: "w@buildbox" }).status, 1);
  });
});

test("only commits that no remote has stop a push, and the way out rewrites nothing", () => {
  repo(({ cwd, git, commit, push }) => {
    commit("first", PUBLIC);
    git("switch", "-qc", "trunk");
    commit("already-public", LOCAL);
    push("trunk");
    git("switch", "-q", "main");
    const pushed = commit("work", PUBLIC);
    push("main");
    git("config", "user.name", "w");
    git("config", "user.email", PUBLIC);
    git("merge", "-q", "--no-edit", "trunk");
    const range = () => [git("rev-parse", "HEAD"), "--not", "--remotes"];
    assert.deepEqual(localCommits(range(), { cwd }), [], "a pushed commit stopped the push");
    const sinceBase = localCommits(["origin/main..HEAD"], { cwd });
    assert.deepEqual(sinceBase, [], "a pushed commit in a --base range stopped the push");

    commit("mine", LOCAL);
    const said = [];
    assert.equal(checkPushedIdentity(range(), { cwd, errLog: (line) => said.push(line) }), false);
    assert.match(said.join("\n"), new RegExp(`git switch -c <new-branch> ${pushed.slice(0, 10)}`));
    assert.doesNotMatch(said.join("\n"), ADDRESS_PARTS);
    assert.equal(checkPushedIdentity(["origin/main..HEAD"], { cwd, errLog: () => {} }), false);

    git("switch", "-qc", "fixed", pushed);
    git("merge", "-q", "--squash", "main");
    git("commit", "-qm", "the same work");
    assert.equal(checkPushedIdentity(range(), { cwd }), true);
  });
});

test("an ordinary mailbox stops the push from the cut-off on, each address by its own date", () => {
  repo(({ cwd, git, commit, push }) => {
    const base = commit("base", PUBLIC);
    push("main");
    const stopped = () => {
      const said = [];
      const sent = checkPushedIdentity(["HEAD", "--not", "--remotes"], {
        cwd,
        errLog: (line) => said.push(line),
      });
      assert.doesNotMatch(said.join("\n"), ADDRESS_PARTS);
      return !sent;
    };
    const only = (file, author, dates) => {
      git("switch", "-qC", "case", base);
      commit(file, author, dates);
      return stopped();
    };

    assert.ok(only("new", ORDINARY), "a later commit with a mailbox went through");
    assert.ok(only("written", ORDINARY, { committer: PUBLIC }), "the author was not asked");
    assert.ok(
      only("made", PUBLIC, { committer: ORDINARY, written: OLDER, made: LATER }),
      "the committer was not judged by its own date",
    );
    assert.ok(!only("old", ORDINARY, { written: OLDER }), "an older commit was stopped");
    assert.ok(only("host", LOCAL, { written: OLDER }), "an older computer address went through");

    git("switch", "-qC", "waiting", base);
    const old = commit("waiting", ORDINARY, { written: OLDER });
    git("switch", "-qC", "case", base);
    commit("ahead", PUBLIC);
    git("config", "user.name", "w");
    git("config", "user.email", PUBLIC);
    git("cherry-pick", old);
    assert.equal(git("log", "-1", "--format=%ae"), ORDINARY);
    assert.ok(!stopped(), "an older commit picked later was stopped");
  });
});
