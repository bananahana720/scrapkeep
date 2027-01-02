#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import {
  closeSync,
  existsSync,
  mkdtempSync,
  openSync,
  readdirSync,
  renameSync,
  rmSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { isMain } from "../lib/cli.mjs";

const HELP = `Usage: node scripts/ci/trunk-import.mjs <folder of the game>

Puts the trunk's newest finished import in place of .godot, for a pull request whose base is another pull request's
branch. GitHub lets such a run read the caches of that branch and of main only, and main's import is an old game's.
Without an answer .godot stays as it is, and Godot imports the rest itself.`;

export const ARTIFACT = "godot-import-trunk";
export const TRUNK = "claude/project-thread-ih1i49-trial-base";
const STAMP = "scrapkeep-import.json";

// quirk: anybody's pull request can upload a file under this name, so only one from the trunk of this repository counts.
export const pickImport = (artifacts) =>
  artifacts
    .filter(
      ({ name, expired, workflow_run: run }) =>
        name === ARTIFACT &&
        !expired &&
        run?.head_branch === TRUNK &&
        run.repository_id === run.head_repository_id,
    )
    .sort((a, b) => b.created_at.localeCompare(a.created_at))[0] ?? null;

const gh = (args, options = {}) =>
  execFileSync("gh", ["api", ...args], { timeout: 120_000, encoding: "utf8", ...options });

function download(id, file) {
  const out = openSync(file, "w");
  try {
    gh([`repos/{owner}/{repo}/actions/artifacts/${id}/zip`], { stdio: ["ignore", out, "inherit"] });
  } finally {
    closeSync(out);
  }
}

export function putInPlace(zip, game) {
  const work = mkdtempSync(path.join(game, ".trunk-import-"));
  try {
    execFileSync("unzip", ["-q", zip, "-d", work]);
    const [packed] = readdirSync(work);
    execFileSync("tar", ["-xf", path.join(work, packed), "-C", work]);
    const fresh = path.join(work, ".godot");
    if (!existsSync(path.join(fresh, STAMP))) throw new Error("the file holds no stamped import");
    rmSync(path.join(game, ".godot"), { recursive: true, force: true });
    renameSync(fresh, path.join(game, ".godot"));
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
}

function main([game, ...rest]) {
  if (!game || game.startsWith("-") || rest.length) {
    console.log(HELP);
    return ["--help", "-h"].includes(game) ? 0 : 2;
  }
  const zip = path.join(os.tmpdir(), "trunk-import.zip");
  try {
    const list = gh([`repos/{owner}/{repo}/actions/artifacts?name=${ARTIFACT}&per_page=100`]);
    const found = pickImport(JSON.parse(list).artifacts);
    if (!found) throw new Error("the trunk has left no import");
    download(found.id, zip);
    putInPlace(zip, game);
    console.log(`trunk import: in place, from ${found.workflow_run.head_sha.slice(0, 9)}`);
  } catch (error) {
    console.log(`::notice title=No import of the trunk::${error.message.split("\n")[0]}`);
  } finally {
    rmSync(zip, { force: true });
  }
  return 0;
}

if (isMain(import.meta.url)) process.exitCode = main(process.argv.slice(2));
