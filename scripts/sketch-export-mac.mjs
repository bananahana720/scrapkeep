import { spawnSync } from "node:child_process";
import { cp, mkdir, readFile, symlink, writeFile } from "node:fs/promises";
import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { checkPreset } from "./export-include-check.mjs";
import { macPack } from "./export-pack-check.mjs";
import { STEM_HASHES, stemHashMismatches } from "./audio-gate.mjs";
import { REPO_ROOT, isMain, writeJsonAtomic } from "./lib/cli.mjs";
import { configuredGodotBin, isolatedHomeAndDataEnv } from "./lib/godot-runtime.mjs";
import {
  bootFailures,
  copyNotices,
  defaultStemsFrom,
  missingStems,
  PARK_BOOT,
  parkBootFault,
  parsePresets,
  selfPlayPresetText,
  trackedManifests,
} from "./sketch-export.mjs";

const root = REPO_ROOT;
const project = path.join(root, "sketches/core-loop");
const stemRoot = path.join(project, "assets/music_ace");
export const MAC_PRESET = "macOS";
const SHIPPED_PRESET = "Linux x64";
export const APP_NAME = "Scrapkeep.app";
const packCheck = path.join(root, "scripts/export-pack-check.mjs");
const TEMPLATE_VERSION = "4.7.2.stable";
const errorLine = /^(SCRIPT ERROR|ERROR)\b/m;

export function parseArgs(argv) {
  let stemsFrom = null;
  let selfPlay = false;
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--self-play") selfPlay = true;
    else if (arg.startsWith("--stems-from=")) stemsFrom = arg.slice("--stems-from=".length);
    else if (arg === "--stems-from" && i + 1 < argv.length) stemsFrom = argv[++i];
    else throw new Error("unknown argument: " + arg);
  }
  return { stemsFrom, selfPlay };
}

export function macPresetDrift(presets) {
  const mac = presets[MAC_PRESET];
  const shipped = presets[SHIPPED_PRESET];
  if (!mac || !shipped) return [`preset "${mac ? SHIPPED_PRESET : MAC_PRESET}" missing`];
  const drift = [];
  for (const key of ["export_filter", "include_filter", "exclude_filter", "script_export_mode"])
    if (mac.fields[key] !== shipped.fields[key])
      drift.push(`${key}: ${mac.fields[key]} mac, ${shipped.fields[key]} shipped`);
  const want = {
    "binary_format/architecture": '"universal"',
    "shader_baker/enabled": "true",
    "codesign/codesign": "1",
    "notarization/notarization": "0",
  };
  for (const [key, value] of Object.entries(want))
    if (mac.options[key] !== value) drift.push(`${key}: ${mac.options[key]}, want ${value}`);
  return drift;
}

// quirk: Godot requires ETC2/ASTC VRAM compression enabled for universal or arm64 macOS exports.
export const ASTC_SETTING = "textures/vram_compression/import_etc2_astc=true";
export function astcProjectText(text) {
  if (text.split("\n").includes(ASTC_SETTING)) return text;
  const lines = text.split("\n");
  const at = lines.indexOf("[rendering]");
  if (at < 0) return text.replace(/\n*$/, "\n\n[rendering]\n\n" + ASTC_SETTING + "\n");
  lines.splice(at + 1, 0, "", ASTC_SETTING);
  return lines.join("\n");
}

export const SWAPPED_FILES = [
  "sketches/core-loop/project.godot",
  "sketches/core-loop/export_presets.cfg",
];
export function swapFilesProblem(porcelain) {
  const changed = porcelain
    .split("\n")
    .filter((line) => line.trim())
    .map((line) => line.slice(3));
  if (changed.length === 0) return null;
  return `${changed.join(", ")} differ from git; an earlier export may have been killed mid-swap. Check with git diff and restore the file (git restore <path>) before exporting.`;
}

export function templatesDir(home) {
  return path.join(home, "Library/Application Support/Godot/export_templates");
}

export function appExecutable(app, list = readdirSync) {
  const dir = path.join(app, "Contents/MacOS");
  const files = list(dir).filter((name) => name !== "music_ace");
  if (files.length !== 1)
    throw new Error(`expected one executable in ${dir}, found ${files.length}`);
  return path.join(dir, files[0]);
}

// quirk: macOS codesign rejects loose data files in Contents/MacOS, so BUILD.txt lives in Contents/Resources.
export function macBuildStamp({
  sha,
  dirty,
  stamp,
  godot,
  stems: stemNote,
  selfPlay,
  boot = null,
}) {
  return (
    [
      "commit: " + sha,
      "dirty: " + dirty,
      "built: " + stamp,
      "godot: " + godot,
      "target: macOS universal .app (runs native arm64 on Apple silicon), ad-hoc signed, not notarized",
      "stems: " + stemNote,
      ...(selfPlay ? ["self-play pack (tools/ included); not the shipped pack"] : []),
      ...(boot
        ? [
            "checked: export include filter, preset drift against Linux x64, ad-hoc seal (codesign --verify --strict), headless boot 300 frames reporting this commit (" +
              boot +
              ")",
            "not checked: release placeholder gate, Vulkan boss smoke, park-table boot, win proof, a windowed launch by a person, Gatekeeper on another Mac",
          ]
        : []),
    ].join("\n") + "\n"
  );
}

export function stampFailures(output, sha) {
  const line = /^SCRAPKEEP_BUILD commit=(\S+) .*source=(\S+)/m.exec(output);
  if (!line) return ["no SCRAPKEEP_BUILD line in the boot output"];
  if (line[1] !== sha || line[2] !== "export")
    return [
      `the app reports commit=${line[1]} source=${line[2]}, want commit=${sha} source=export`,
    ];
  return [];
}

export function isUniversal(archs) {
  const slices = archs.trim().split(/\s+/);
  return slices.includes("arm64") && slices.includes("x86_64");
}

// quirk: a framework is a folder that holds the library under its own name.
export function narrowLibraries(frameworks, lipo) {
  const names = readdirSync(frameworks).filter((name) => /\.(dylib|framework)$/.test(name));
  return names.filter((name) => {
    const inside = name.endsWith(".framework") ? path.basename(name, ".framework") : "";
    const { status, stdout } = lipo(path.join(frameworks, name, inside));
    return status !== 0 || !isUniversal(stdout);
  });
}

export function metalCacheCount(output) {
  return (
    output.match(/Storing File: res:\/\/\.godot\/shader_cache\/[^\r\n]+\.metal\.cache/g)?.length ??
    0
  );
}

export async function withSwappedFiles(changes, body, sidecars = [], cachePath = null) {
  const saved = [...changes.map((change) => change.path), ...sidecars].map((file) => ({
    file,
    text: readFileSync(file, "utf8"),
  }));
  const restore = () => {
    for (const { file, text } of saved)
      if (!existsSync(file) || readFileSync(file, "utf8") !== text) writeFileSync(file, text);
  };
  const onSignal = { SIGINT: () => process.exit(130), SIGTERM: () => process.exit(143) };
  process.once("exit", restore);
  for (const [signal, handler] of Object.entries(onSignal)) process.once(signal, handler);
  try {
    for (const { path: file, text } of changes) writeFileSync(file, text);
    if (!cachePath) return await body();
    // quirk: restoring git's desktop sidecars forces a full VRAM recompress on every export.
    // quirk: reuse only exact matches. Godot still checks source images and imported files.
    const textures = saved.slice(changes.length);
    const cache = existsSync(cachePath) ? JSON.parse(readFileSync(cachePath, "utf8")) : {};
    for (const { file, text } of textures) {
      if (cache[file]?.original === text) writeFileSync(file, cache[file].imported);
    }
    const result = await body();
    const next = {};
    for (const { file, text } of textures) {
      const imported = readFileSync(file, "utf8");
      if (imported !== text && imported.includes('"etc2_astc"'))
        next[file] = { original: text, imported };
    }
    writeJsonAtomic(cachePath, next);
    return result;
  } finally {
    restore();
    process.removeListener("exit", restore);
    for (const [signal, handler] of Object.entries(onSignal))
      process.removeListener(signal, handler);
  }
}

function run(command, args, options = {}) {
  return spawnSync(command, args, {
    encoding: "utf8",
    maxBuffer: 64 * 1024 * 1024,
    timeout: 900_000,
    ...options,
  });
}

function fail(message) {
  console.error("sketch:export-mac FAIL: " + message);
  process.exit(1);
}

export function musicToShip(packsDir, stemsFrom) {
  const tracks = trackedManifests(packsDir);
  const manifests = {};
  const named = [];
  const missing = [];
  for (const track of tracks) {
    manifests[track] = JSON.parse(
      readFileSync(path.join(packsDir, track, "manifest.json"), "utf8"),
    );
    missing.push(
      ...missingStems(manifests[track], path.join(stemsFrom, track)).map((f) => `${track}/${f}`),
    );
    for (const clip of Object.values(manifests[track].clips ?? {}))
      named.push(...Object.values(clip.files ?? {}).map((f) => `${track}/${f}`));
  }
  if (tracks.length === 0) throw new Error(`no music manifests in ${packsDir}`);
  if (missing.length > 0) {
    const more = missing.length > 40 ? [`and ${missing.length - 40} more`] : [];
    const list = [...missing.slice(0, 40), ...more].map((line) => `  ${line}`).join("\n");
    throw new Error(
      `${missing.length} music file(s) are missing from ${stemsFrom}:\n${list}\n` +
        `Run node scripts/stems-sync.mjs, then pass --stems-from=${packsDir}`,
    );
  }
  const rejected = stemHashMismatches(path.join(packsDir, STEM_HASHES), stemsFrom, named);
  if (rejected === null) throw new Error(`no ${STEM_HASHES} in ${packsDir}`);
  if (rejected.length > 0)
    throw new Error(
      `${rejected.length} music file(s) in ${stemsFrom} do not match ${STEM_HASHES}:\n` +
        rejected.map((r) => `  ${r.file}: ${r.why}`).join("\n"),
    );
  return { tracks, manifests, stemsFrom };
}

async function copyMusic({ tracks, manifests, stemsFrom }, app) {
  // quirk: codesign treats loose stems in MacOS as unsigned executables. Keep the game's relative lookup.
  const dest = path.join(app, "Contents/Resources/music_ace");
  await cp(stemsFrom, dest, {
    recursive: true,
    filter: (s) => !s.endsWith(".import") && !s.endsWith(".gdignore"),
  });
  let count = 0;
  for (const track of tracks) {
    await mkdir(path.join(dest, track), { recursive: true });
    await cp(path.join(stemRoot, track, "manifest.json"), path.join(dest, track, "manifest.json"));
    count += Object.keys(manifests[track].clips).length * manifests[track].stems.length;
  }
  await symlink("../Resources/music_ace", path.join(app, "Contents/MacOS/music_ace"));
  return `${count} from ${stemsFrom} into Contents/Resources/music_ace`;
}

async function main() {
  let args;
  try {
    args = parseArgs(process.argv.slice(2));
  } catch (error) {
    fail(error.message);
  }
  if (process.platform !== "darwin")
    fail("the Mac export runs on macOS; on Linux use npm run sketch:export");
  const common = run("git", [
    "-C",
    root,
    "rev-parse",
    "--path-format=absolute",
    "--git-common-dir",
  ]);
  if (common.status !== 0) fail("git common dir not found\n" + common.stderr);
  const stemsFrom = path.resolve(args.stemsFrom ?? defaultStemsFrom(common.stdout.trim()));
  let music;
  try {
    music = musicToShip(stemRoot, stemsFrom);
  } catch (error) {
    fail(error.message);
  }
  const binary = configuredGodotBin();
  if (!binary || !existsSync(binary))
    fail("set GODOT_BIN to the Godot 4.7.2 editor binary: " + binary);
  const realTemplates = path.join(templatesDir(os.homedir()), TEMPLATE_VERSION);
  if (!existsSync(path.join(realTemplates, "macos.zip")))
    fail("export template missing: " + path.join(realTemplates, "macos.zip"));

  const swapStatus = run("git", ["-C", root, "status", "--porcelain", "--", ...SWAPPED_FILES]);
  if (swapStatus.status !== 0) fail("git status failed\n" + swapStatus.stderr);
  const swapProblem = swapFilesProblem(swapStatus.stdout);
  if (swapProblem) fail(swapProblem);

  const presetPath = path.join(project, "export_presets.cfg");
  const presetText = await readFile(presetPath, "utf8");
  const drift = macPresetDrift(parsePresets(presetText));
  if (drift.length > 0)
    fail(`preset "${MAC_PRESET}" drifted from "${SHIPPED_PRESET}"\n` + drift.join("\n"));
  const included = checkPreset({ sketch: project, presetText, presetName: MAC_PRESET });
  if (included.problems.length > 0)
    fail(`export include check "${MAC_PRESET}"\n` + included.problems.join("\n"));

  const stamp = new Date().toISOString().replace(/[-:]/g, "").replace(/\..*/, "");
  const outDir = path.join(
    root,
    "artifacts/local/core-loop-export-mac",
    stamp + (args.selfPlay ? "-selfplay" : ""),
  );
  const home = path.join(outDir, "home");
  await mkdir(templatesDir(home), { recursive: true });
  await symlink(realTemplates, path.join(templatesDir(home), TEMPLATE_VERSION));
  const env = isolatedHomeAndDataEnv(home, process.env);

  const projectPath = path.join(project, "project.godot");
  const projectText = await readFile(projectPath, "utf8");
  const app = path.join(outDir, APP_NAME);
  const swaps = [{ path: projectPath, text: astcProjectText(projectText) }];
  if (args.selfPlay)
    swaps.push({ path: presetPath, text: selfPlayPresetText(presetText, MAC_PRESET) });
  // quirk: ASTC import rewrites tracked texture metadata alongside the disposable .godot cache.
  const tracked = run("git", ["-C", project, "ls-files", "-z", "--", "*.import"]);
  if (tracked.status !== 0) fail("cannot list import sidecars\n" + tracked.stderr);
  const sidecars = tracked.stdout
    .split("\0")
    .filter(Boolean)
    .map((rel) => path.join(project, rel))
    .filter((file) => existsSync(file));
  const exported = await withSwappedFiles(
    swaps,
    () => {
      const imported = run(binary, ["--headless", "--path", project, "--editor", "--import"], {
        env,
      });
      if (imported.status !== 0)
        fail("editor import failed\n" + (imported.stdout + imported.stderr).slice(-2000));
      // quirk: The shader baker silently skips headless exports. Use the offscreen Metal editor.
      return run(
        binary,
        [
          "--embedded",
          "--rendering-driver",
          "metal",
          "--audio-driver",
          "Dummy",
          "--debug",
          "--skip-breakpoints",
          "--ignore-error-breaks",
          "--path",
          project,
          "--export-release",
          MAC_PRESET,
          app,
        ],
        {
          env,
        },
      );
    },
    sidecars,
    path.join(project, ".godot", "mac-astc.json"),
  );
  const exportText = exported.stdout + exported.stderr;
  await writeFile(path.join(outDir, "export.log"), exportText);
  if (exported.status !== 0 || errorLine.test(exportText) || !existsSync(app))
    fail("export failed\n" + exportText.slice(-2000));
  const baked = metalCacheCount(exportText);
  if (!baked)
    fail("no Metal shader cache files were packed, see " + path.join(outDir, "export.log"));
  console.log("Metal shader cache files packed: " + baked);
  const exe = appExecutable(app);
  const narrow = narrowLibraries(path.join(app, "Contents/Frameworks"), (file) =>
    run("lipo", ["-archs", file]),
  );
  if (narrow.length) fail("not built for both kinds of Mac:\n" + narrow.join("\n"));
  const held = run(process.execPath, [packCheck, "--pack=" + macPack(exe)], { env });
  if (held.status !== 0) fail("the app lacks files\n" + held.stdout + held.stderr);
  if (args.selfPlay) {
    const rules = "scripts/challenge/fairness.json";
    await cp(path.join(root, rules), path.join(outDir, rules));
  }

  const musicLine = await copyMusic(music, app);

  const sha = run("git", ["-C", root, "rev-parse", "HEAD"]).stdout.trim();
  const dirty =
    run("git", ["-C", root, "status", "--porcelain", "--untracked-files=no"]).stdout.trim() !== "";
  const godot = run(binary, ["--version"], { env }).stdout.trim();
  const stampFields = { sha, dirty, stamp, godot, stems: musicLine, selfPlay: args.selfPlay };
  await writeFile(path.join(app, "Contents/Resources/BUILD.txt"), macBuildStamp(stampFields));
  await copyNotices(path.join(app, "Contents/Resources"));
  const signed = run("codesign", [
    "--force",
    "--sign",
    "-",
    "--preserve-metadata=entitlements,flags,runtime",
    app,
  ]);
  if (signed.status !== 0) fail("ad-hoc re-sign failed\n" + signed.stderr);
  const verified = run("codesign", ["--verify", "--deep", "--strict", app]);
  if (verified.status !== 0) fail("codesign --verify failed\n" + verified.stderr);

  const bootHome = path.join(outDir, "boot-home");
  await mkdir(bootHome, { recursive: true });
  const bootArgs = ["--headless", "--quit-after", "300", "--music=ace", "--ace-check"];
  const boot = run(exe, bootArgs, {
    cwd: outDir,
    env: isolatedHomeAndDataEnv(bootHome, process.env),
  });
  const bootText = boot.stdout + boot.stderr;
  await writeFile(path.join(outDir, "boot.log"), bootText);
  const failures = bootFailures(bootText);
  failures.push(...stampFailures(bootText, sha));
  if (boot.status !== 0) failures.push("boot exit " + boot.status);
  if (failures.length > 0) fail(failures.join("; ") + "\n" + bootText.slice(-2000));
  const parkHome = path.join(outDir, "park-home");
  await mkdir(parkHome, { recursive: true });
  const parkEnv = isolatedHomeAndDataEnv(parkHome, process.env);
  const parkFault = parkBootFault(run(exe, PARK_BOOT, { cwd: outDir, env: parkEnv }));
  if (parkFault) fail(parkFault);

  await writeFile(
    path.join(outDir, "BUILD.txt"),
    macBuildStamp({ ...stampFields, boot: `exit 0, ${bootArgs.join(" ")}` }),
  );
  console.log("app: " + app);
  console.log("executable: " + exe);
  console.log("stems: " + musicLine);
  console.log("boot tail:\n" + bootText.trim().split("\n").slice(-4).join("\n"));
  console.log("BUILD.txt: " + path.join(outDir, "BUILD.txt"));
}

if (isMain(import.meta.url)) await main();
