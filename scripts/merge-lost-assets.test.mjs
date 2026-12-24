import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { lostAssets } from "./merge-lost-assets.mjs";

const PARK = "sketches/core-loop/assets/models/park";

test("a merge names the models both sides changed and the changes it does not have", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "lost-assets-"));
  let day = 1;
  const git = (...args) => {
    const date = `2026-01-0${day} 00:00:00 +0000`;
    execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], {
      cwd: root,
      stdio: "pipe",
      env: { ...process.env, GIT_COMMITTER_DATE: date, GIT_AUTHOR_DATE: date },
    });
  };
  const commit = (branch, files) => {
    day += 1;
    git("switch", "-q", branch);
    for (const [name, body] of Object.entries(files))
      writeFileSync(path.join(root, PARK, name), body);
    git("add", "-A");
    git("commit", "-qm", branch);
  };
  try {
    mkdirSync(path.join(root, PARK), { recursive: true });
    git("init", "-q", "-b", "main");
    for (const name of ["tower.glb", "rope.png", "quiet.glb", "notes.txt"])
      writeFileSync(path.join(root, PARK, name), "base\0");
    git("add", "-A");
    git("commit", "-qm", "base");
    git("branch", "side");
    commit("side", { "tower.glb": "older\0", "notes.txt": "a" });
    commit("main", { "tower.glb": "newer\0", "rope.png": "mine\0", "notes.txt": "b" });
    day += 1;
    git("merge", "-q", "--no-ff", "--no-commit", "-X", "ours", "side");
    git("checkout", "side", "--", `${PARK}/tower.glb`);
    git("checkout", "side", "--", `${PARK}/quiet.glb`);
    git("commit", "-qm", "merge");
    const said = lostAssets(["HEAD^!"], { cwd: root });
    assert.equal(said.length, 1, said.join("\n"));
    assert.match(
      said[0],
      /assets\/models\/park\/tower\.glb changed on both sides, kept \w{10}, the OLDER change, not \w{10}$/,
    );

    git("switch", "-qc", "second", "main~1");
    commit("second", { "quiet.glb": "quieter\0" });
    git("switch", "-q", "main");
    git("merge", "-q", "--no-ff", "--no-commit", "second");
    git("checkout", "HEAD", "--", `${PARK}/quiet.glb`);
    git("commit", "-qm", "merge without the change");
    const dropped = lostAssets(["HEAD^!"], { cwd: root });
    assert.equal(dropped.length, 1, dropped.join("\n"));
    assert.match(dropped[0], /quiet\.glb DROPPED: \w{10} changed it and the merge does not$/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
