import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { goneModels, stagedUnlisted, trackedAssets, unlisted } from "./asset-rows.mjs";

const ASSETS = "sketches/core-loop/assets";
const registry = (...names) =>
  JSON.stringify({ assets: names.map((name) => ({ path: `res://assets/${name}` })) });

test("a picture or model is named until the list has its path", () => {
  const files = ["a.png", "b.GLB", "c.svg", "a.png.import"].map((name) => `${ASSETS}/${name}`);
  assert.deepEqual(unlisted(files, registry("a.png")), [`${ASSETS}/b.GLB`]);
});

test("the commit check names what the commit adds, and in a merge only what neither side had", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "asset-rows-"));
  const git = (...args) =>
    execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], {
      cwd: root,
      stdio: "pipe",
    });
  const put = (name, text = "x") => {
    mkdirSync(path.dirname(path.join(root, ASSETS, name)), { recursive: true });
    writeFileSync(path.join(root, ASSETS, name), text);
  };
  try {
    git("init", "-q", "-b", "main");
    put("registry.json", registry("listed.png"));
    put("old.png");
    put("models/camp/kept.glb");
    put("models/camp/lost.glb");
    git("add", ".");
    git("commit", "-qm", "base");
    git("switch", "-qc", "side");
    put("theirs.png");
    git("add", ".");
    git("commit", "-qm", "side");
    git("switch", "-q", "main");
    git("merge", "--no-ff", "--no-commit", "-q", "side");
    put("new.png");
    put("listed.png");
    git("add", ".");
    assert.deepEqual(stagedUnlisted(root), [`${ASSETS}/new.png`]);
    put("registry.json", registry("listed.png", "new.png"));
    assert.deepEqual(stagedUnlisted(root), [`${ASSETS}/new.png`]);
    git("add", ".");
    assert.deepEqual(stagedUnlisted(root), []);
    rmSync(path.join(root, ASSETS, "old.png"));
    assert.ok(!trackedAssets(root).includes(`${ASSETS}/old.png`));
    assert.deepEqual(goneModels(root), []);
    rmSync(path.join(root, ASSETS, "models/camp/lost.glb"));
    assert.deepEqual(goneModels(root), [`${ASSETS}/models/camp/lost.glb`]);
    git("rm", "-q", `${ASSETS}/models/camp/lost.glb`);
    assert.deepEqual(goneModels(root), []);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
