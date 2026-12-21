import { spawnSync } from "node:child_process";
import {
  cpSync,
  existsSync,
  symlinkSync,
  writeFileSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
} from "node:fs";
import { join } from "node:path";
import { REPO_ROOT, isMain, parseCliArgs, writeJsonAtomic } from "./lib/cli.mjs";
import { gitExec } from "./lib/git.mjs";
import { godotStateEnv, requireGodotBinary, withGodotBin } from "./lib/godot-runtime.mjs";

import {
  checkBase as checkPaths,
  checkBaseline,
  checkImports,
  checkRun,
  verifyReceipt,
  verifyReport,
} from "./phase4-shift-left-gate.mjs";
import { ensureNodeModules } from "./ensure-node-modules.mjs";
import { captureArgs } from "./gauntlet/eyes.mjs";
import { defaultSources, parseHashes } from "./stems-sync.mjs";
import { sha256File } from "./lib/fs-walk.mjs";

const contractPath =
  "/home/andrew/Projects/scrapkeep/artifacts/local/audit/phase5-music-contract.json";
const baseline = "scripts/sketch-lint.baseline.json";

const read = (path) => JSON.parse(readFileSync(path, "utf8"));
const ranges = {
  "5.1A": [1, 2],
  "5.1B": [3, 12],
};

export function select(contract, slice) {
  const { schema, requirements, slices } = contract;
  if (schema !== "scrapkeep-phase5-music-contract/1" || !Array.isArray(requirements))
    throw new Error("invalid Phase 5 contract");
  if (!slices || Object.keys(slices).length !== 2) throw new Error("invalid slice fences");
  if (slice !== "all" && !Object.hasOwn(ranges, slice)) throw new Error("unknown slice");
  const keys = new Set();
  for (const [name, [first, last]] of Object.entries(ranges)) {
    const fence = slices[name];
    for (const field of ["owned_files", "owned_test_globs"]) {
      const paths = fence?.[field];
      const prefix = field === "owned_files" ? "sketches/core-loop/" : "sketches/core-loop/tests/";
      if (
        !Array.isArray(paths) ||
        !paths.length ||
        paths.some(
          (p) =>
            (!p.startsWith(prefix) && !p.startsWith("scripts/")) ||
            p.includes("..") ||
            p.includes("**"),
        )
      )
        throw new Error("invalid fence for " + name);
    }
    for (let n = first; n <= last; n++) {
      const id = "P5-MUS-" + String(n).padStart(2, "0");
      const row = requirements.find((r) => r.id === id);
      if (
        row?.slice !== name ||
        typeof row.probe_key !== "string" ||
        !/^[a-z][a-z_0-9]+$/.test(row.probe_key) ||
        keys.has(row.probe_key)
      )
        throw new Error("missing or invalid requirement " + id);
      keys.add(row.probe_key);
    }
  }
  if (requirements.length !== keys.size) throw new Error("extra requirements");
  return requirements.filter((r) => slice === "all" || r.slice === slice);
}

function probe(slice) {
  checkImports(REPO_ROOT);
  const local = join(REPO_ROOT, "artifacts/local");
  mkdirSync(local, { recursive: true });
  const dir = mkdtempSync(join(local, ".phase5-music-"));
  try {
    const setup = slice === "5.1B" ? null : worktreeEvidence(dir);
    const out = join(dir, "report.json");
    const run = spawnSync(
      requireGodotBinary(),
      [
        "--headless",
        "--path",
        join(REPO_ROOT, "sketches/core-loop"),
        "--script",
        "res://tools/phase5_music_probe.gd",
        "--",
        "--slice=" + slice,
        "--out=" + out,
      ],
      { encoding: "utf8", timeout: 240000, killSignal: "SIGKILL", env: godotStateEnv(dir) },
    );
    checkRun(run);
    const report = read(out);
    if (slice !== "5.1A") {
      const packs = report.results.find((row) => row.id === "P5-MUS-03");
      const fallback = /playing the synth engine instead/i.test(run.stdout + run.stderr);
      packs.checks.push("no_fallback");
      packs.detail.no_fallback = !fallback;
      packs.passed &&= !fallback;
    }
    if (setup) report.results.unshift(setup);
    report.results.sort((a, b) => a.id.localeCompare(b.id));
    return report;
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

export function main(argv, run = probe) {
  const { values } = parseCliArgs(argv, {
    values: ["contract", "slice", "base", "verify-receipt", "out"],
    flags: ["expect-red"],
  });
  const { slice = "all", base, out } = values;
  const contract = read(values.contract ?? contractPath);
  const rows = select(contract, slice);
  if (base)
    checkBase(
      base,
      contract.slices[slice] ?? {
        owned_files: Object.values(contract.slices).flatMap((f) => f.owned_files),
        owned_test_globs: Object.values(contract.slices).flatMap((f) => f.owned_test_globs),
      },
    );
  if (values["verify-receipt"]) verifyReceipt(read(values["verify-receipt"]));
  const report = run(slice);
  if (out) writeJsonAtomic(out, report);
  verifyReport(rows, report, values["expect-red"]);
  return (
    slice + " " + rows.length + "/" + rows.length + (values["expect-red"] ? " red" : " passed")
  );
}

export { checkBaseline, checkImports, checkRun, verifyReceipt, verifyReport };

export function checkBase(base, fence, cwd) {
  checkPaths(base, fence && { ...fence, owned_files: [...fence.owned_files, baseline] }, cwd);
}

const music = "sketches/core-loop/assets/music_ace";

function verified(root, pins) {
  let count = 0;
  for (const [name, hash] of pins) {
    const file = join(root, music, name);
    if (existsSync(file) && sha256File(file) === hash) count++;
  }
  return count;
}

function capturePreflight(dir, pins) {
  const root = join(dir, "movie");
  const out = join(root, "artifacts/local/movie");
  for (const file of ["scripts", music, ".gitignore", "package.json", "package-lock.json"])
    cpSync(join(REPO_ROOT, file), join(root, file), {
      recursive: true,
      filter: (path) => !path.endsWith(".ogg"),
    });
  symlinkSync(join(REPO_ROOT, "node_modules"), join(root, "node_modules"), "dir");
  gitExec(["init", "-q"], { cwd: root });
  const launcher = join(root, "gamescope");
  const receipt = join(root, "launch.json");
  writeFileSync(
    launcher,
    `#!/usr/bin/env node
const args = process.argv.slice(2);
const fs = process.getBuiltinModule("node:fs");
if (args.includes("--write-movie")) {
  const sketch = args[args.indexOf("--path") + 1];
  const files = fs.readdirSync(sketch + "/assets/music_ace", {recursive: true});
  fs.writeFileSync(${JSON.stringify(receipt)}, JSON.stringify({sketch,files}));
}
`,
    { mode: 0o755 },
  );
  const run = spawnSync(process.execPath, captureArgs({ script: "quit", out, root }), {
    cwd: root,
    encoding: "utf8",
    timeout: 90000,
    env: withGodotBin(launcher, { ...process.env, PATH: root + ":" + process.env.PATH }),
  });
  if (!existsSync(receipt) || read(receipt).sketch !== join(root, "sketches/core-loop"))
    throw new Error("movie launch not observed: " + (run.error ?? run.stderr + run.stdout));
  const files = new Set(read(receipt).files);
  return verified(
    root,
    [...pins].filter(([file]) => files.has(file)),
  );
}

function worktreeEvidence(dir) {
  const pins = parseHashes(readFileSync(join(REPO_ROOT, music, "STEMS.sha256"), "utf8"));
  const status = () =>
    gitExec(["status", "--porcelain", "--untracked-files=all"], { cwd: REPO_ROOT });
  const before = status();
  const deps = ensureNodeModules(REPO_ROOT);
  const local = verified(REPO_ROOT, pins);
  const movie = capturePreflight(dir, pins);
  const facts = {
    canonical: defaultSources(REPO_ROOT).some((path) =>
      path.endsWith("/music-reno/canonical-oggs"),
    ),
    hydrated: deps.ok && pins.size === 768 && local === 768,
    clean:
      before === status() && !gitExec(["status", "--porcelain", "--", music], { cwd: REPO_ROOT }),
    movie_ready: movie === 768,
  };
  return {
    id: "P5-MUS-01",
    probe_key: "worktree_stems_and_preflight",
    checks: Object.keys(facts),
    passed: Object.values(facts).every(Boolean),
    detail: { ...facts, local, movie, pins: pins.size },
  };
}

if (isMain(import.meta.url)) {
  try {
    console.log(main(process.argv.slice(2)));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
