import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { localCommits, namesThisComputer } from "./commit-identity.mjs";
import { checkPushedIdentity } from "./hooks/pre-push.mjs";

const HOOK = path.join(import.meta.dirname, "commit-identity.mjs");
const LOCAL = "worker@laptop.local";
const PUBLIC = "worker@example.org";

function repo(run) {
  const home = mkdtempSync(path.join(os.tmpdir(), "identity-"));
  const env = {
    ...Object.fromEntries(Object.entries(process.env).filter(([key]) => !key.startsWith("GIT_"))),
    HOME: home,
    GIT_CONFIG_GLOBAL: path.join(home, "none"),
    GIT_CONFIG_NOSYSTEM: "1",
  };
  const cwd = path.join(home, "work");
  const git = (...args) => {
    const ran = spawnSync("git", args, { cwd, env, encoding: "utf8" });
    assert.equal(ran.status, 0, `${args.join(" ")}: ${ran.stderr}`);
    return ran.stdout.trim();
  };
  const commit = (file, address) => {
    writeFileSync(path.join(cwd, file), file);
    git("add", file);
    git("-c", "user.name=w", "-c", `user.email=${address}`, "commit", "-qm", file);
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
  for (const good of [PUBLIC, "1+w@users.noreply.github.com", "w@local.example.org"]) {
    assert.ok(!namesThisComputer(good), good);
  }
});

test("a commit with a computer's address is refused without printing it", () => {
  repo(({ cwd, env, git }) => {
    const run = (extra) =>
      spawnSync(process.execPath, [HOOK], { cwd, env: { ...env, ...extra }, encoding: "utf8" });
    git("config", "user.name", "w");
    git("config", "user.email", LOCAL);
    const red = run();
    assert.equal(red.status, 1);
    assert.match(red.stderr, /git config user\.email "\$\(git log -1 --format=%ae ebbf93515d\)"/);
    assert.doesNotMatch(red.stderr, /laptop|worker@/);
    git("config", "user.email", PUBLIC);
    assert.equal(run().status, 0);
    assert.equal(run({ GIT_AUTHOR_EMAIL: LOCAL }).status, 1);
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

    commit("mine", LOCAL);
    const said = [];
    assert.equal(checkPushedIdentity(range(), { cwd, errLog: (line) => said.push(line) }), false);
    assert.match(said.join("\n"), new RegExp(`git switch -c <new-branch> ${pushed.slice(0, 10)}`));
    assert.doesNotMatch(said.join("\n"), /laptop|worker@/);
    assert.equal(checkPushedIdentity(["origin/main..HEAD"], { cwd, errLog: () => {} }), false);

    git("switch", "-qc", "fixed", pushed);
    git("merge", "-q", "--squash", "main");
    git("commit", "-qm", "the same work");
    assert.equal(checkPushedIdentity(range(), { cwd }), true);
  });
});
