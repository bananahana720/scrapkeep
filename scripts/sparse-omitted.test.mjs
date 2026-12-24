import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { gitExec, sparseOmitted } from "./lib/git.mjs";

test("a file a sparse checkout leaves out is known; a deleted one is not excused", () => {
  const cwd = mkdtempSync(path.join(os.tmpdir(), "sparse-omitted-"));
  const git = (...args) => gitExec(args, { cwd });
  try {
    git("init", "-q");
    for (const dir of ["models", "src"])
      mkdirSync(path.join(cwd, "game", dir), { recursive: true });
    for (const file of [
      "models/a.glb",
      "models/manifest.json",
      "src/gone.gd",
      "src/kept.gd",
    ])
      writeFileSync(path.join(cwd, "game", file), file);
    git("add", ".");
    git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "files");
    assert.deepEqual([...sparseOmitted(path.join(cwd, "game"))], []);
    git(
      "sparse-checkout",
      "set",
      "--no-cone",
      "/*",
      "!/game/models/",
      "/game/models/**/manifest.json",
    );
    rmSync(path.join(cwd, "game/src/gone.gd"));
    assert.deepEqual(
      [...sparseOmitted(path.join(cwd, "game"))],
      ["models/a.glb"],
    );
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
});
