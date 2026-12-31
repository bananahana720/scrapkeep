import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { rangeCommits } from "./git.mjs";

function withLastCommitOnly(use) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "range-"));
  try {
    const run = (cwd, ...args) =>
      execFileSync("git", ["-C", cwd, ...args], {
        encoding: "utf8",
        stdio: ["ignore", "pipe", "ignore"],
      }).trim();
    const full = path.join(dir, "full");
    execFileSync("git", ["init", "-q", "-b", "trunk", full]);
    run(full, "config", "user.email", "t@example.com");
    run(full, "config", "user.name", "t");
    run(full, "config", "uploadpack.allowAnySHA1InWant", "true");
    run(full, "config", "uploadpack.allowFilter", "true");
    const commit = (text) => run(full, "commit", "-q", "--allow-empty", "-m", text);
    commit("trunk");
    run(full, "switch", "-q", "-c", "work");
    for (const text of ["one\n\nNo-check: said first", "two", "three"]) commit(text);
    run(full, "switch", "-q", "trunk");
    commit("trunk moves");
    const base = run(full, "rev-parse", "HEAD");
    run(full, "merge", "-q", "--no-ff", "-m", "merged by GitHub", "work");
    const cut = path.join(dir, "cut");
    execFileSync("git", ["clone", "-q", "--depth", "2", `file://${full}`, cut], {
      stdio: "ignore",
    });
    use({ cut, base });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("the messages of every commit are read from a checkout that holds only the last", () =>
  withLastCommitOnly(({ cut, base }) => {
    const before = execFileSync(
      "git",
      ["-C", cut, "log", "--no-merges", "--format=%s", `${base}..HEAD`],
      { encoding: "utf8" },
    );
    assert.equal(before.trim(), "three");
    const read = rangeCommits(base, { cwd: cut, steps: [1] });
    assert.deepEqual(
      read.map(({ text }) => text.split("\n")[0]),
      ["three", "two", "one"],
    );
    assert.match(read[2].text, /No-check: said first/);
    assert.equal(typeof read[2].files, "object");
  }));

test("commits that cannot be fetched stop the check instead of passing unread", () =>
  withLastCommitOnly(({ cut, base }) => {
    assert.throws(() => rangeCommits(base, { cwd: cut, fetch: () => {} }), /unread/);
  }));

// quirk: the wrapper is a shell script, which Windows does not start as `git`.
const noShell = { skip: process.platform === "win32" };

test("a merge is read on the second try, and two failed tries stop the check", noShell, () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "range-"));
  const before = process.env.PATH;
  try {
    const run = (...args) =>
      execFileSync("git", ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@t", ...args], {
        encoding: "utf8",
        stdio: ["ignore", "pipe", "ignore"],
      }).trim();
    const commit = (text) => run("commit", "-q", "--allow-empty", "-m", text);
    run("init", "-q", "-b", "trunk");
    commit("start");
    run("switch", "-q", "-c", "work");
    commit("work");
    run("switch", "-q", "trunk");
    commit("trunk moves");
    const base = run("rev-parse", "HEAD");
    run("merge", "-q", "--no-ff", "-m", "join", "work");
    const real = execFileSync("sh", ["-c", "command -v git"], { encoding: "utf8" }).trim();
    const left = path.join(dir, "left");
    writeFileSync(
      path.join(dir, "git"),
      `#!/bin/sh
if [ "$1" = merge-tree ] && read n < '${left}' && [ "$n" -gt 0 ]; then
  echo $((n - 1)) > '${left}'
  exit 128
fi
exec '${real}' "$@"
`,
      { mode: 0o755 },
    );
    process.env.PATH = `${dir}${path.delimiter}${before}`;
    const readFailing = (times) => {
      writeFileSync(left, `${times}\n`);
      return rangeCommits(base, { cwd: dir, merges: true });
    };
    assert.deepEqual(
      readFailing(1).map(({ text }) => text),
      ["join", "work"],
    );
    assert.throws(() => readFailing(2), /is unread/);
  } finally {
    process.env.PATH = before;
    rmSync(dir, { recursive: true, force: true });
  }
});
