import { spawnSync } from "node:child_process";
import {
  copyFile,
  cp,
  mkdir,
  mkdtemp,
  readFile,
  rm,
  stat,
  symlink,
  writeFile,
} from "node:fs/promises";
import { existsSync, readdirSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { hardenGamescopeLaunch } from "./dev-console.mjs";
import { checkPreset } from "./export-include-check.mjs";
import { STEM_HASHES, stemHashMismatches } from "./audio-gate.mjs";
import {
  checkImportStamp,
  godotIdentity,
  hasValidUidCache,
  writeImportStamp,
} from "./import-stamp.mjs";
import { bakeKey, clearStaleBakes, keepBakes } from "./lib/bake-stamp.mjs";
import { stageProject, writeWholeList } from "./lib/split-materials.mjs";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import {
  configuredXdgDataHome,
  isolatedXdgStateEnv,
  resolveGodotBinary,
} from "./lib/godot-runtime.mjs";
import { claimState, KEEP_SWITCH, settleState } from "./lib/run-state.mjs";

const root = REPO_ROOT;
const binary = resolveGodotBinary();
const project = path.join(root, "sketches/core-loop");
const stemRoot = path.join(project, "assets/music_ace");
const manifestRel = "spillway/manifest.json";
const preset = "Linux x64";
const proofPreset = "Linux x64 proof";
const WIN_POLICY = "skipper";
const WIN_STAGE = 6;
const RIVET_SEED = 1;
const RIVET_PILOT = "runner_gunner";
const SABLE_SEED = 4;
const SABLE_PILOT = "pylon_engineer";
const CANNON_SEED = 2;
const CANNON_PILOT = "remembered_cannon";
// quirk: the parks a player gets. A game in test mode that names no table plays older maps.
export const PLAYER_TABLE = "park";
// quirk: the three pilots a player can choose.
export const WIN_PROOFS = [
  {
    label: "win proof",
    seed: RIVET_SEED,
    pilot: RIVET_PILOT,
    table: PLAYER_TABLE,
    dir: "",
    timeoutS: 1800,
  },
  {
    label: "win proof (sable)",
    seed: SABLE_SEED,
    pilot: SABLE_PILOT,
    table: PLAYER_TABLE,
    dir: "sable",
    tries: 3,
    timeoutS: 1800,
  },
  {
    label: "win proof (cannon)",
    seed: CANNON_SEED,
    pilot: CANNON_PILOT,
    policy: "completionist",
    table: PLAYER_TABLE,
    dir: "cannon",
    timeoutS: 1800,
  },
];
export const WIN_PROOF_TIMEOUT_S = 900;
export const winProofTimeoutMs = (proof) => (proof.timeoutS ?? WIN_PROOF_TIMEOUT_S) * 1000;
const errorLine = /^(SCRIPT ERROR|ERROR)\b/m;
export const BOSS_SMOKE = ["bowl", "waking", "mind"];
export const BOSS_SMOKE_QUEUE_WAIT_S = 600;
export const BOSS_SMOKE_TIMEOUT_S = 300;
export const BOSS_SMOKE_CRASH_SCRIPT = "res://tools/boss_smoke_crash.gd";
const BOSS_SMOKE_SCRIPT = "res://tools/look_harness.gd";
const gpuQueue = path.join(project, "tools/coordinator/gpu_queue.sh");

export const NOTICES = ["NOTICE", "licenses"];

export async function copyNotices(destination, from = project) {
  for (const rel of NOTICES)
    await cp(path.join(from, rel), path.join(destination, rel), {
      recursive: true,
    });
}

export function missingStems(manifest, directory, exists = existsSync) {
  const missing = [];
  for (const clip of Object.values(manifest.clips ?? {})) {
    for (const stem of manifest.stems ?? []) {
      const file = clip.files?.[stem];
      if (!file) missing.push(`(no ${stem} file named)`);
      else if (!exists(path.join(directory, file))) missing.push(file);
    }
  }
  return missing;
}

export function trackedManifests(directory, list = readdirSync, exists = existsSync) {
  return list(directory)
    .filter((track) => exists(path.join(directory, track, "manifest.json")))
    .sort();
}

export function parseArgs(argv) {
  let stemsFrom = null;
  let runWinProof = false;
  let bossSmokeOnly = false;
  let selfPlay = false;
  let archive = true;
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--win-proof") runWinProof = true;
    else if (arg === "--boss-smoke-only") bossSmokeOnly = true;
    else if (arg === "--self-play") selfPlay = true;
    else if (arg === "--no-archive") archive = false;
    else if (arg === KEEP_SWITCH) continue;
    else if (arg.startsWith("--stems-from=")) stemsFrom = arg.slice("--stems-from=".length);
    else if (arg === "--stems-from" && i + 1 < argv.length) stemsFrom = argv[++i];
    else throw new Error("unknown argument: " + arg);
  }
  return { stemsFrom, winProof: runWinProof, bossSmokeOnly, selfPlay, archive };
}

export function defaultStemsFrom(gitCommonDir) {
  return path.join(path.dirname(gitCommonDir), "sketches/core-loop/assets/music_ace");
}

export function missingStemsMessage(missing, directory, fallback) {
  return `${missing.length} stem file(s) named by the manifest are missing from ${directory}, first ${missing[0]}. The ACE stems are gitignored and cannot be regenerated; pass --stems-from=<music_ace folder that holds spillway/*.ogg> (default: ${fallback}).`;
}

export function bootFailures(output) {
  const failures = [];
  if (errorLine.test(output)) failures.push("SCRIPT ERROR or ERROR line in the boot output");
  const check = /^ACE_CHECK ready=(\w+) clips=(\d+) streams=(\d+)/m.exec(output);
  if (!check) failures.push("no ACE_CHECK line in the boot output");
  else if (check[1] !== "true") failures.push("the sequencer reported the stems not ready");
  return failures;
}

export function releaseGateFailures(output, status) {
  const lines = output.split("\n").map((line) => line.trim());
  const failed = lines.filter((line) => /-> FAIL$|: FAIL\b/.test(line));
  if (status !== 0 || failed.length > 0) {
    return failed.length > 0 ? failed : [`release gate exited ${status} with no FAIL line`];
  }
  return lines.some((line) => /^release_gate_placeholder_test: PASS\b/.test(line))
    ? []
    : ["no release_gate_placeholder_test PASS line in the gate output"];
}

const unquote = (value) => value.replace(/^"(.*)"$/, "$1");

export function parsePresets(text) {
  const sections = {};
  let current = null;
  for (const raw of text.split("\n")) {
    const line = raw.trim();
    const header = /^\[(.+)\]$/.exec(line);
    if (header) current = sections[header[1]] = {};
    else if (current && line.indexOf("=") > 0)
      current[line.slice(0, line.indexOf("="))] = line.slice(line.indexOf("=") + 1);
  }
  const presets = {};
  for (const [id, fields] of Object.entries(sections)) {
    if (id.endsWith(".options") || fields.name === undefined) continue;
    presets[unquote(fields.name)] = {
      fields,
      options: sections[id + ".options"] ?? {},
    };
  }
  return presets;
}

export function proofPresetDrift(presets) {
  const shipped = presets[preset];
  const proof = presets[proofPreset];
  if (!shipped || !proof) return [`preset "${shipped ? proofPreset : preset}" missing`];
  const drift = [];
  const own = new Set(["name", "runnable", "exclude_filter"]);
  for (const part of ["fields", "options"]) {
    const keys = new Set([...Object.keys(shipped[part]), ...Object.keys(proof[part])]);
    for (const key of keys) {
      if (part === "fields" && own.has(key)) continue;
      if (shipped[part][key] !== proof[part][key])
        drift.push(`${part} ${key}: ${shipped[part][key]} shipped, ${proof[part][key]} proof`);
    }
  }
  const list = (value) =>
    unquote(value ?? "")
      .split(",")
      .map((item) => item.trim())
      .filter(Boolean);
  const want = list(shipped.fields.exclude_filter)
    .filter((item) => item !== "tools/*")
    .join(", ");
  const got = list(proof.fields.exclude_filter).join(", ");
  if (want !== got) drift.push(`exclude_filter: proof "${got}", want "${want}"`);
  return drift;
}

// quirk: headless pack proof runs on the debug editor binary, which loads Linux debug GDExtension .so files relative to cwd.
export function proofLibraries(files) {
  return files.filter(
    (rel) =>
      /^addons\/[^/]+\/.*\.linux\.debug\.x86_64\.so$/.test(rel) ||
      /^native\/[^/]+\/bin\/[^/]+\.linux\.[^/]*x86_64\.so$/.test(rel),
  );
}

const closingLeak =
  /^ERROR: (Pages in use exist at exit in PagedAllocator: \w+|\d+ resources still in use at exit\b.*|\d+ RID allocations of type '\w+' were leaked at exit\.)$/;

export function winProofErrorLines(output) {
  const lines = output.split("\n").map((line) => line.trimEnd());
  const result = lines.findIndex((line) => /^bot_run: .+ -> \w+ at stage \d+,/.test(line));
  const bad = [];
  let leaks = 0;
  for (const [i, line] of lines.entries()) {
    if (!errorLine.test(line)) continue;
    if (result >= 0 && i > result && closingLeak.test(line)) leaks++;
    else bad.push(line);
  }
  return { bad, leaks };
}

export function winProofFailures(output, status, rowsText) {
  const failures = [];
  if (status !== 0) failures.push("bot run exited " + status);
  const { bad } = winProofErrorLines(output);
  if (bad.length > 0)
    failures.push(
      `${bad.length} SCRIPT ERROR or ERROR lines in the bot run output, first: ${bad[0]}`,
    );
  const rows = (rowsText ?? "").split("\n").filter((line) => line.trim());
  if (rows.length !== 1) {
    failures.push(`expected one bots.ndjson row, found ${rows.length}`);
    return failures;
  }
  let row;
  try {
    row = JSON.parse(rows[0]);
  } catch {
    failures.push("bots.ndjson row is not JSON");
    return failures;
  }
  if (row.outcome !== "won")
    failures.push(`outcome ${row.outcome} at stage ${row.stage_reached}, not won`);
  else if (row.stage_reached !== WIN_STAGE)
    failures.push(`won at stage ${row.stage_reached}, not stage ${WIN_STAGE}`);
  return failures;
}

export function buildStamp({
  sha,
  dirty,
  stamp,
  godot,
  stems,
  stemsFrom,
  winProof: winProofText,
  bossSmoke: bossSmokeLineText,
  selfPlay = false,
}) {
  return (
    [
      "commit: " + sha,
      "dirty: " + dirty,
      "built: " + stamp,
      "godot: " + godot,
      "stems: " + stems + " from " + stemsFrom,
      ...(selfPlay ? ["self-play pack (tools/ included)"] : []),
      ...(bossSmokeLineText ? [bossSmokeLineText] : []),
      winProofText ?? "win proof: not run (pass --win-proof)",
    ].join("\n") + "\n"
  );
}

function defaultGpuProbe() {
  const res = spawnSync(
    "nvidia-smi",
    ["--query-gpu", "index", "--format", "csv,noheader,nounits"],
    {
      encoding: "utf8",
    },
  );
  return res.status === 0 ? String(res.stdout ?? "") : "";
}

export function resolveBossSmokeGpu({ env = process.env, probe = defaultGpuProbe } = {}) {
  const override = String(env?.SCRAPKEEP_BOSS_SMOKE_GPU ?? "").trim();
  if (/^\d+$/.test(override)) return override;
  const gpus = String(probe() ?? "")
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => /^\d+$/.test(line));
  if (gpus.includes("1")) return "1";
  if (gpus.includes("0")) return "0";
  return "1";
}

export function bossSmokeCommand({
  queue,
  binary: godotBin,
  project: projectDir,
  boss,
  crash = false,
  gpu = "1",
}) {
  return {
    command: queue,
    args: [
      "--gpu",
      String(gpu),
      "--need",
      "3000",
      "--name",
      "boss-smoke-" + boss,
      "--display",
      "--shared",
      "--timeout",
      String(BOSS_SMOKE_QUEUE_WAIT_S),
      "--",
      "timeout",
      "-k",
      "10",
      String(BOSS_SMOKE_TIMEOUT_S),
      "sh",
      "-c",
      'exec "$0" --gpu-index "$SCRAPKEEP_GPU_INDEX" "$@"',
      godotBin,
      "--rendering-driver",
      "vulkan",
      "--display-driver",
      "x11",
      "--audio-driver",
      "Dummy",
      "--path",
      projectDir,
      "--resolution",
      "1280x720",
      "--script",
      crash ? BOSS_SMOKE_CRASH_SCRIPT : BOSS_SMOKE_SCRIPT,
      "--",
      "--boss=" + boss,
    ],
  };
}

export function bossSmokeCrash(env) {
  const value = env.SCRAPKEEP_BOSS_SMOKE_CRASH;
  if (!value) return null;
  if (!BOSS_SMOKE.includes(value))
    throw new Error(`SCRAPKEEP_BOSS_SMOKE_CRASH=${value} is not one of ${BOSS_SMOKE.join(", ")}`);
  return value;
}

export function exitText(status, signal) {
  if (signal) return `signal ${signal}`;
  if (status === 124) return `exit 124 (timed out after ${BOSS_SMOKE_TIMEOUT_S} s)`;
  if (status > 128) {
    const name = Object.entries(os.constants.signals).find(([, n]) => n === status - 128)?.[0];
    if (name) return `exit ${status} (${name})`;
  }
  return `exit ${status}`;
}

const deviceLine = /^(\S+) [\d.]+ - [^-]+ - Using Device #\d+: (.+)$/m;

export function bossSmokeFailures(boss, output, status, signal = null) {
  const failures = [];
  if (signal) failures.push(`${boss}: killed by ${signal}`);
  else if (status !== 0) failures.push(`${boss}: ${exitText(status, null)}`);
  const lines = output.split("\n");
  const pass = lines.findIndex(
    (line) => line.startsWith(`BOSS_SMOKE boss=${boss} `) && line.trim().endsWith(" PASS"),
  );
  if (pass < 0) failures.push(`${boss}: no BOSS_SMOKE PASS line`);
  else if (!lines[pass].includes(` table=${PLAYER_TABLE} `))
    failures.push(`${boss}: not in the parks a player gets`);
  for (const line of pass < 0 ? lines : lines.slice(0, pass))
    if (/^(SCRIPT ERROR|ERROR)\b/.test(line) || /VK_ERROR|vulkan[^\n]*(error|fail)/i.test(line))
      failures.push(`${boss}: ${line.trim()}`);
  const device = output.match(deviceLine);
  if (!device) failures.push(`${boss}: no "Using Device" line`);
  else if (device[1] !== "Vulkan") failures.push(`${boss}: renderer ${device[1]}, not Vulkan`);
  return failures;
}

const runText = ({ status, signal, wall }) =>
  `${exitText(status, signal)}, ${(wall / 1000).toFixed(1)} s wall`;

export function bossSmokeLine(boss, output, runResult) {
  const lines = output.split("\n");
  const pass = lines.find((line) => line.startsWith(`BOSS_SMOKE boss=${boss} `)) ?? "";
  const ticks = pass.match(/ticks=(\d+)/)?.[1] ?? "?";
  const stage = pass.match(/stage=(\d+)/)?.[1] ?? "?";
  const device = output.match(deviceLine)?.[2] ?? "unknown device";
  const after = lines
    .slice(lines.indexOf(pass) + 1)
    .filter((line) => /^(SCRIPT ERROR|ERROR)\b/.test(line)).length;
  return (
    `boss smoke ${boss}: PASS, ${runText(runResult)}, stage ${stage} arena, ${ticks} ticks, Vulkan on ${device}` +
    (after > 0 ? `, ${after} teardown error lines` : "")
  );
}

export function bossSmokeFailLine(boss, failures, runResult) {
  const reasons = failures.map((failure) => failure.slice(`${boss}: `.length));
  return `boss smoke ${boss}: FAIL, ${runText(runResult)}: ${reasons.join("; ")}`;
}

export function runBossSmoke({
  runner,
  queue,
  binary: godotBin,
  project: projectDir,
  bosses = BOSS_SMOKE,
  crash = null,
  gpu = "1",
  env,
  now = Date.now,
}) {
  const lines = [];
  const failures = [];
  for (const boss of bosses) {
    const { command, args } = bossSmokeCommand({
      queue,
      binary: godotBin,
      project: projectDir,
      boss,
      crash: boss === crash,
      gpu,
    });
    const started = now();
    const result = runner(command, args, { env });
    const runResult = {
      status: result.status,
      signal: result.signal ?? null,
      wall: now() - started,
    };
    const output = (result.stdout ?? "") + (result.stderr ?? "");
    const found = bossSmokeFailures(boss, output, result.status, runResult.signal);
    if (found.length > 0) {
      failures.push(...found);
      lines.push(bossSmokeFailLine(boss, found, runResult));
    } else lines.push(bossSmokeLine(boss, output, runResult));
  }
  return { lines, failures };
}

export function howToRun({ sha7 }) {
  return (
    [
      "Scrapkeep core-loop alpha (" + sha7 + ")",
      "",
      "1. Extract the archive anywhere.",
      "2. Keep the music_ace folder next to core-loop.x86_64. Without it the game plays its built-in synth music instead of the recorded stems.",
      "3. Run ./core-loop.x86_64 from any directory.",
      "4. Saves live in ~/.local/share/godot/app_userdata/core-loop/. For a fresh first launch, rename that folder first and rename it back afterwards to keep your progress.",
      "5. On the title, press H for how to play and the controls.",
      "6. Full-alpha sitting (all 6 stages): ./core-loop.x86_64 -- --profile=sitting (all pilots, save untouched) or --profile=sitting-earned (fresh profile). Pass --final-world=1 to stop after World 1, or --final-world=last to keep all 6 stages.",
    ].join("\n") + "\n"
  );
}

export function nextStepLine() {
  return "next: npm run sketch:appimage packs and installs the launcher; then open Scrapkeep from the app menu (or run ~/.local/share/scrapkeep/Scrapkeep.AppImage) and check its window groups under the one icon.";
}

export function packageName(sha7, dirty = false, selfPlay = false) {
  return "scrapkeep-core-loop-" + sha7 + (dirty ? "-dirty" : "") + (selfPlay ? "-selfplay" : "");
}

export function selfPlayPresetText(presetText, name = preset) {
  const lines = presetText.split("\n");
  const start = lines.findIndex((line) => line === `name="${name}"`);
  if (start < 0) throw new Error(`preset "${name}" missing`);
  for (let i = start + 1; i < lines.length && !lines[i].startsWith("["); i++) {
    if (!lines[i].startsWith("exclude_filter=")) continue;
    const kept = lines[i]
      .slice("exclude_filter=".length)
      .replace(/^"|"$/g, "")
      .split(",")
      .map((item) => item.trim())
      .filter((item) => item && item !== "tools/*");
    lines[i] = `exclude_filter="${kept.join(", ")}"`;
    return lines.join("\n");
  }
  throw new Error(`preset "${name}" has no exclude_filter`);
}

export function winProofEnv(state, repoRoot = root, baseEnv = process.env) {
  return {
    ...isolatedXdgEnv(baseEnv, state),
    SCRAPKEEP_REPO_ROOT: repoRoot,
  };
}

export function winProofBotArgs(proof, out) {
  return [
    "--out=" + out,
    "--policy=" + (proof.policy ?? WIN_POLICY),
    "--seeds=" + proof.seed,
    ...(proof.pilot ? ["--pilot=" + proof.pilot] : []),
    ...(proof.table ? ["--table=" + proof.table] : []),
  ];
}

export function winProofLine(row, pack, proof = WIN_PROOFS[0]) {
  const pilot = proof.pilot ? ` pilot ${proof.pilot}` : "";
  const table = proof.table ? ` table ${proof.table}` : "";
  return `${proof.label}: ${row.outcome} at stage ${row.stage_reached}, ${row.ticks} ticks, ${row.wall_seconds} s wall, policy ${proof.policy ?? WIN_POLICY} seed ${proof.seed}${pilot}${table}, pack ${pack}`;
}

export function tarArgs(outDir, sha7, dirty = false, selfPlay = false) {
  const parent = path.dirname(outDir);
  const stamp = path.basename(outDir);
  const name = packageName(sha7, dirty, selfPlay);
  return [
    "-czf",
    path.join(parent, name + ".tar.gz"),
    "-C",
    parent,
    "--transform=s,^" + stamp + "," + name + ",",
    stamp,
  ];
}

function run(command, args, options = {}) {
  const from = performance.now();
  const result = spawnSync(command, args, {
    encoding: "utf8",
    maxBuffer: 64 * 1024 * 1024,
    timeout: 600_000,
    ...options,
  });
  const seconds = Math.round((performance.now() - from) / 1000);
  if (seconds >= 5)
    console.log(`${seconds} s: ${path.basename(command)} ${args.slice(-3).join(" ")}`);
  return result;
}

function bossSmoke(crash, env) {
  const smoke = runBossSmoke({
    runner: (command, args, options) =>
      run(command, args, {
        ...options,
        timeout: (BOSS_SMOKE_QUEUE_WAIT_S + BOSS_SMOKE_TIMEOUT_S + 60) * 1000,
      }),
    queue: gpuQueue,
    binary,
    project,
    crash,
    gpu: resolveBossSmokeGpu(),
    env,
  });
  for (const line of smoke.lines) console.log(line);
  if (smoke.failures.length > 0) fail("boss smoke\n" + smoke.failures.join("\n"));
  return smoke;
}

export const EXPORT_TEMPLATE_REL = "godot/export_templates/4.7.2.stable/linux_release.x86_64";

export function resolveExportTemplate({
  env = process.env,
  home = os.homedir(),
  exists = existsSync,
} = {}) {
  const candidates = [];
  const configured = configuredXdgDataHome(env);
  if (configured) candidates.push(path.join(configured, EXPORT_TEMPLATE_REL));
  const fallback = path.join(home, ".local/share", EXPORT_TEMPLATE_REL);
  if (!candidates.includes(fallback)) candidates.push(fallback);
  return candidates.find((candidate) => exists(candidate)) ?? null;
}

export function isolatedXdgEnv(baseEnv, stateDir) {
  return isolatedXdgStateEnv(baseEnv, stateDir);
}

// quirk: The editor makes an empty export_templates where there is none, so the link comes before any engine start.
export async function withIsolatedXdg(
  fn,
  { baseEnv = process.env, tmpRoot = os.tmpdir(), templates = null } = {},
) {
  const stateDir = await mkdtemp(path.join(tmpRoot, "scrapkeep-export-xdg-"));
  try {
    for (const dir of ["data", "config", "cache"])
      await mkdir(path.join(stateDir, dir), { recursive: true });
    const env = isolatedXdgEnv(baseEnv, stateDir);
    if (templates) {
      const engineData = path.join(configuredXdgDataHome(env), "godot");
      await mkdir(engineData);
      await symlink(templates, path.join(engineData, "export_templates"));
    }
    return await fn(env, stateDir);
  } finally {
    await rm(stateDir, { recursive: true, force: true });
  }
}

export function ensureEditorImport({
  repoRoot = root,
  sketch = "sketches/core-loop",
  godotBin = binary,
  env = process.env,
  xdgEnv,
  runner = run,
  checkStamp = checkImportStamp,
  writeStamp = writeImportStamp,
  hasUidCache = hasValidUidCache,
  identity = godotIdentity,
  log = console.log,
} = {}) {
  const godotId = identity(godotBin);
  const stampOk =
    env.SMOKE_FORCE_IMPORT !== "1" && checkStamp(repoRoot, sketch, { godot: godotId }).ok;
  if (stampOk) {
    log("editor import: cached (import stamp matches HEAD)");
    return { cached: true, ok: true, status: 0, output: "" };
  }
  const projectDir = path.join(repoRoot, sketch);
  const imported = runner(godotBin, ["--headless", "--path", projectDir, "--editor", "--import"], {
    env: xdgEnv,
  });
  const output = (imported.stdout ?? "") + (imported.stderr ?? "");
  if (imported.status !== 0 || errorLine.test(output)) {
    return { cached: false, ok: false, status: imported.status, output };
  }
  if (hasUidCache(repoRoot, sketch)) {
    writeStamp(repoRoot, sketch, { godot: godotId });
  }
  return { cached: false, ok: true, status: imported.status, output };
}

function fail(message) {
  console.error("sketch:export FAIL: " + message);
  process.exit(1);
}

async function main() {
  let args;
  try {
    args = parseArgs(process.argv.slice(2));
  } catch (error) {
    fail(error.message);
  }
  if (!existsSync(binary)) fail("Godot binary missing: " + binary);
  let crash = null;
  try {
    crash = bossSmokeCrash(process.env);
  } catch (error) {
    fail(error.message);
  }
  if (crash) console.log(`boss smoke: crash control on for ${crash} (SCRAPKEEP_BOSS_SMOKE_CRASH)`);
  if (args.bossSmokeOnly) {
    await withIsolatedXdg((xdgEnv) => bossSmoke(crash, xdgEnv));
    return;
  }
  const template = resolveExportTemplate();
  if (!template)
    fail(
      "export template missing: " + path.join(os.homedir(), ".local/share", EXPORT_TEMPLATE_REL),
    );
  const templates = path.resolve(template, "../..");

  const tracks = trackedManifests(stemRoot);
  if (!tracks.includes("spillway"))
    fail("ACE manifest missing: " + path.join(stemRoot, manifestRel));
  const manifests = {};
  for (const track of tracks)
    manifests[track] = JSON.parse(
      await readFile(path.join(stemRoot, track, "manifest.json"), "utf8"),
    );
  const common = run("git", [
    "-C",
    root,
    "rev-parse",
    "--path-format=absolute",
    "--git-common-dir",
  ]);
  if (common.status !== 0) fail("git common dir not found\n" + common.stderr);
  const fallback = defaultStemsFrom(common.stdout.trim());
  const stemsFrom = path.resolve(args.stemsFrom ?? fallback);
  for (const track of tracks) {
    const missing = missingStems(manifests[track], path.join(stemsFrom, track));
    if (missing.length > 0)
      fail(missingStemsMessage(missing, path.join(stemsFrom, track), fallback));
    const manifestPath = path.join(stemRoot, track, "manifest.json");
    const folderManifest = path.join(stemsFrom, track, "manifest.json");
    if (existsSync(folderManifest)) {
      const [tracked, found] = await Promise.all([
        readFile(manifestPath),
        readFile(folderManifest),
      ]);
      if (!tracked.equals(found))
        fail(
          `stem folder manifest differs from the tracked manifest: ${folderManifest} vs ${manifestPath}`,
        );
    }
  }

  const named = tracks.flatMap((track) =>
    Object.values(manifests[track].clips ?? {}).flatMap((clip) =>
      Object.values(clip.files ?? {}).map((f) => `${track}/${f}`),
    ),
  );
  const rejected = stemHashMismatches(path.join(stemRoot, STEM_HASHES), stemsFrom, named);
  if (rejected === null)
    fail(
      `no ${STEM_HASHES} in ${stemRoot}; the packed stems cannot be compared to what was cut (scripts/music/mx stem-hashes writes it)`,
    );
  if (rejected.length > 0)
    fail(
      `${rejected.length} stem file(s) in ${stemsFrom} do not match ${STEM_HASHES}:\n` +
        rejected.map((r) => `  ${r.file}: ${r.why}`).join("\n"),
    );

  const presetText = await readFile(path.join(project, "export_presets.cfg"), "utf8");
  for (const name of [preset, proofPreset]) {
    const included = checkPreset({
      sketch: project,
      presetText,
      presetName: name,
    });
    if (included.problems.length > 0)
      fail(`export include check "${name}"\n` + included.problems.join("\n"));
  }

  const stamp = new Date().toISOString().replace(/[-:]/g, "").replace(/\..*/, "");
  const outDir = path.join(root, "artifacts/local/core-loop-export", stamp);
  const exe = path.join(outDir, "core-loop.x86_64");
  const { smoke, bootText, stemCount } = await withIsolatedXdg(
    async (xdgEnv) => {
      const imported = ensureEditorImport({ xdgEnv });
      if (!imported.ok) fail("editor import failed\n" + imported.output.slice(-2000));

      const gate = run(
        binary,
        [
          "--headless",
          "--path",
          project,
          "--script",
          "res://tests/release_gate_placeholder_test.gd",
        ],
        { env: { ...xdgEnv, SCRAPKEEP_RELEASE_GATE: "1" } },
      );
      const gateFailures = releaseGateFailures(gate.stdout + gate.stderr, gate.status);
      if (gateFailures.length > 0) fail("release gate\n" + gateFailures.join("\n"));

      const placeholders = run(process.execPath, [
        path.join(root, "scripts/placeholder-gate.mjs"),
        "--project",
        project,
        "--limit",
        "0",
      ]);
      const placeholderLine =
        ((placeholders.stdout ?? "") + (placeholders.stderr ?? "")).trim().split("\n").pop() ||
        "no output";
      console.log("placeholder report (not blocking): " + placeholderLine);

      const smokeRun = bossSmoke(crash, xdgEnv);

      await mkdir(outDir, { recursive: true });
      // quirk: The GPU-backed editor rewrites project.godot while baking shaders.
      const staging = path.join(xdgEnv.XDG_CACHE_HOME, "export-project");
      const list = path.join(xdgEnv.XDG_CACHE_HOME, "shipped_materials.tres");
      const listed = writeWholeList({ run, binary, project, env: xdgEnv, out: list });
      console.log("materials to ship with finished shaders: " + listed);
      const made = stageProject(project, staging, ["project.godot", "export_presets.cfg"], list);
      await copyFile(path.join(project, "project.godot"), path.join(staging, "project.godot"));
      const packedPresets = args.selfPlay ? selfPlayPresetText(presetText) : presetText;
      await writeFile(path.join(staging, "export_presets.cfg"), packedPresets);
      const bakeInputs = { presetText: packedPresets, godot: godotIdentity(binary) };
      const bakes = bakeKey(project, bakeInputs);
      console.log("shaders baked earlier: " + clearStaleBakes(project, bakes, made));
      const spec = hardenGamescopeLaunch(
        {
          command: "gamescope",
          wrapper: "gamescope",
          args: [
            "--backend",
            "headless",
            "-W",
            "1280",
            "-H",
            "720",
            "--",
            binary,
            "--audio-driver",
            "Dummy",
            "--path",
            staging,
            "--export-release",
            preset,
            exe,
          ],
        },
        xdgEnv,
      );
      const exported = run(spec.command, spec.args, { env: spec.env });
      const exportText = exported.stdout + exported.stderr;
      if (exported.status !== 0 || errorLine.test(exportText) || !existsSync(exe))
        fail("export failed\n" + exportText.slice(-2000));

      const shaders = exportText.match(/\.vulkan\.cache/g)?.length ?? 0;
      if (!shaders) fail("export packed no baked Vulkan shaders");
      console.log("baked Vulkan shader files: " + shaders);
      await cp(stemsFrom, path.join(outDir, "music_ace"), {
        recursive: true,
        filter: (source) => !source.endsWith(".import") && !source.endsWith(".gdignore"),
      });
      let stemsCopied = 0;
      for (const track of tracks) {
        await mkdir(path.join(outDir, "music_ace", track), { recursive: true });
        await copyFile(
          path.join(stemRoot, track, "manifest.json"),
          path.join(outDir, "music_ace", track, "manifest.json"),
        );
        stemsCopied += Object.keys(manifests[track].clips).length * manifests[track].stems.length;
      }

      const boot = run(exe, ["--headless", "--quit-after", "300", "--music=ace", "--ace-check"], {
        cwd: outDir,
        env: xdgEnv,
      });
      const bootOutput = boot.stdout + boot.stderr;
      const failures = bootFailures(bootOutput);
      if (boot.status !== 0) failures.push("boot exit " + boot.status);
      if (failures.length > 0) fail(failures.join("; ") + "\n" + bootOutput.slice(-2000));

      const parkBoot = run(exe, ["--headless", "--table=park", "--quit-after", "600"], {
        cwd: outDir,
        env: xdgEnv,
      });
      const parkText = parkBoot.stdout + parkBoot.stderr;
      const parkErrors = parkText
        .split("\n")
        .filter((line) => /^(SCRIPT ERROR|ERROR)\b/.test(line));
      if (parkBoot.status !== 0 || parkErrors.length > 0)
        fail(
          "park table boot exit " +
            parkBoot.status +
            "\n" +
            parkErrors.join("\n") +
            "\n" +
            parkText.slice(-1000),
        );
      // quirk: gamescope exits 0 even when its Godot was killed, so a bake counts only once the program has started.
      keepBakes(project, bakes, bakeInputs);
      return { smoke: smokeRun, bootText: bootOutput, stemCount: stemsCopied };
    },
    { templates },
  );

  const head = run("git", ["-C", root, "rev-parse", "HEAD"]);
  if (head.status !== 0) fail("git HEAD not found\n" + head.stderr);
  const sha = head.stdout.trim();
  const sha7 = sha.slice(0, 7);
  const status = run("git", ["-C", root, "status", "--porcelain", "--untracked-files=no"]);
  if (status.status !== 0) fail("git status failed\n" + status.stderr);
  const dirty = status.stdout.trim() !== "";
  const version = sha7 + (dirty ? "-dirty" : "");
  const proofLine = args.winProof ? await winProof(outDir, templates) : null;
  await writeFile(
    path.join(outDir, "BUILD.txt"),
    buildStamp({
      sha,
      dirty,
      stamp,
      godot: "4.7.2.stable",
      stems: stemCount,
      stemsFrom,
      winProof: proofLine,
      bossSmoke: smoke.lines.join("\n"),
      selfPlay: args.selfPlay,
    }),
  );
  await copyNotices(outDir);
  await writeFile(path.join(outDir, "HOW-TO-RUN.txt"), howToRun({ sha7: version }));
  let packageLine = "package: none (--no-archive)";
  if (args.archive) {
    const tar = run("tar", tarArgs(outDir, sha7, dirty, args.selfPlay));
    if (tar.status !== 0) fail("tar failed\n" + tar.stderr);
    const tarball = path.join(
      path.dirname(outDir),
      packageName(sha7, dirty, args.selfPlay) + ".tar.gz",
    );
    packageLine = `package: ${tarball} (${((await stat(tarball)).size / 1048576).toFixed(1)} MiB)`;
  }

  const size = (await stat(exe)).size;
  console.log("version: " + version + " " + stamp);
  console.log(packageLine);
  console.log("executable: " + exe);
  console.log(
    "pack size: " + size + " bytes (" + (size / 1048576).toFixed(1) + " MiB, pack embedded)",
  );
  console.log("stems from: " + stemsFrom);
  console.log("sidecar stems: " + stemCount + " in " + path.join(outDir, "music_ace"));
  console.log("boot tail:\n" + bootText.trim().split("\n").slice(-6).join("\n"));
  if (proofLine) console.log(proofLine);
  if (args.selfPlay)
    console.log(
      "self-play: pack carries tools/ (launch with -- --self-play); not the shipped pack",
    );
  if (args.archive) console.log(nextStepLine());
}

async function winProof(outDir, templates) {
  const drift = proofPresetDrift(
    parsePresets(await readFile(path.join(project, "export_presets.cfg"), "utf8")),
  );
  if (drift.length > 0) fail("proof preset drifted from the shipped preset\n" + drift.join("\n"));
  const proofDir = outDir + "-win-proof";
  if (existsSync(proofDir)) fail("win proof folder already exists: " + proofDir);
  await mkdir(proofDir, { recursive: true });
  const pack = path.join(proofDir, "proof.pck");
  const exported = await withIsolatedXdg(
    (env) =>
      run(binary, ["--headless", "--path", project, "--export-pack", proofPreset, pack], { env }),
    { templates },
  );
  const exportText = exported.stdout + exported.stderr;
  if (exported.status !== 0 || errorLine.test(exportText) || !existsSync(pack))
    fail("proof pack export failed\n" + exportText.slice(-2000));

  const lines = [];
  for (const proof of WIN_PROOFS) {
    const base = path.join(proofDir, proof.dir);
    const result = await playProofTries(proof, (attempt) =>
      playWinProof((proof.tries ?? 1) > 1 ? path.join(base, "try-" + attempt) : base, pack, proof),
    );
    if (!result.ok) fail(proof.label + "\n" + result.failure);
    lines.push(result.line);
  }
  return lines.join("\n");
}

async function playWinProof(base, pack, proof) {
  const state = path.join(base, "state");
  claimState(state);
  for (const dir of ["data", "config", "cache"])
    await mkdir(path.join(state, dir), { recursive: true });
  const libraryFiles = ["addons", "native"].flatMap((dir) =>
    existsSync(path.join(project, dir))
      ? readdirSync(path.join(project, dir), { recursive: true }).map((rel) =>
          path.join(dir, String(rel)).split(path.sep).join("/"),
        )
      : [],
  );
  for (const rel of proofLibraries(libraryFiles)) {
    await mkdir(path.join(path.dirname(pack), path.dirname(rel)), {
      recursive: true,
    });
    await copyFile(path.join(project, rel), path.join(path.dirname(pack), rel));
  }
  const out = path.join(base, "run");
  const bot = run(
    "sh",
    [
      "-c",
      'exec "$0" "$@" 2>&1',
      binary,
      "--headless",
      "--fixed-fps",
      "90",
      "--main-pack",
      pack,
      "--script",
      "res://tools/bot_run.gd",
      "--",
      ...winProofBotArgs(proof, out),
    ],
    {
      cwd: path.dirname(pack),
      timeout: winProofTimeoutMs(proof),
      env: winProofEnv(state),
    },
  );
  const botText = bot.stdout + bot.stderr;
  const rowsPath = path.join(out, "bots.ndjson");
  const rowsText = existsSync(rowsPath) ? await readFile(rowsPath, "utf8") : "";
  const failures = winProofFailures(botText, bot.status, rowsText);
  settleState(state, { ok: failures.length === 0, text: botText });
  if (failures.length > 0)
    return {
      ok: false,
      failure: failures.join("\n") + "\n" + botText.slice(-2000),
      summary: failures[0],
    };
  return {
    ok: true,
    line:
      winProofLine(JSON.parse(rowsText.trim()), pack, proof) +
      `, ${winProofErrorLines(botText).leaks} leak lines at exit`,
  };
}

export async function playProofTries(proof, playOnce) {
  const tries = proof.tries ?? 1;
  const outcomes = [];
  for (let attempt = 1; attempt <= tries; attempt++) {
    const outcome = await playOnce(attempt);
    outcomes.push(outcome);
    if (outcome.ok) break;
  }
  const last = outcomes[outcomes.length - 1];
  if (!last.ok) return { ok: false, failure: last.failure, outcomes };
  const earlier = outcomes.slice(0, -1).map((o, i) => `try ${i + 1}: ${o.summary}`);
  const note =
    tries > 1
      ? ` (try ${outcomes.length} of ${tries}${earlier.length ? "; " + earlier.join("; ") : ""})`
      : "";
  return { ok: true, line: last.line + note, outcomes };
}

if (isMain(import.meta.url)) await main();
