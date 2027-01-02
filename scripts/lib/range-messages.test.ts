import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { rangeCommits } from "./git.ts";

interface ShallowFixture {
  readonly cut: string;
  readonly base: string;
}

function withLastCommitOnly(use: (fixture: ShallowFixture) => void): void {
  const dir = mkdtempSync(path.join(os.tmpdir(), "range-"));
  try {
    const run = (cwd: string, ...args: string[]): string =>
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
    const commit = (text: string): string => run(full, "commit", "-q", "--allow-empty", "-m", text);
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

test("the messages of every commit are read from a checkout that holds only the last", (): void =>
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
    assert.match(read[2]?.text ?? "", /No-check: said first/);
    assert.equal(typeof read[2]?.files, "object");
  }));

test("commits that cannot be fetched stop the check instead of passing unread", (): void =>
  withLastCommitOnly(({ cut, base }) => {
    assert.throws(() => rangeCommits(base, { cwd: cut, fetch: () => {} }), /unread/);
  }));
