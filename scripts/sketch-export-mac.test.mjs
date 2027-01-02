import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { spawn, spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import {
  SWAPPED_FILES,
  stampFailures,
  swapFilesProblem,
  withSwappedFiles,
  APP_NAME,
  ASTC_SETTING,
  MAC_PRESET,
  appExecutable,
  astcProjectText,
  macBuildStamp,
  macPresetDrift,
  metalCacheCount,
  musicToShip,
  isUniversal,
  narrowLibraries,
  parseArgs,
  templatesDir,
} from "./sketch-export-mac.mjs";
import { parsePresets, selfPlayPresetText } from "./sketch-export.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const committed = (rel) => {
  const shown = spawnSync("git", ["-C", root, "show", "HEAD:" + rel], { encoding: "utf8" });
  assert.equal(shown.status, 0, shown.stderr);
  return shown.stdout;
};
const presetsText = committed("sketches/core-loop/export_presets.cfg");
const projectText = committed("sketches/core-loop/project.godot");

test("the committed Mac preset packs what the shipped Linux preset packs", () => {
  assert.deepEqual(macPresetDrift(parsePresets(presetsText)), []);
});

test("macPresetDrift names a filter, architecture or signing change", () => {
  const filter = presetsText.replace(/(name="macOS"[\s\S]*?exclude_filter=")tests\/\*, /, "$1");
  assert.notEqual(filter, presetsText);
  assert.match(macPresetDrift(parsePresets(filter)).join("\n"), /^exclude_filter:/);
  const arch = presetsText.replace(
    'binary_format/architecture="universal"',
    'binary_format/architecture="x86_64"',
  );
  assert.match(macPresetDrift(parsePresets(arch)).join("\n"), /binary_format\/architecture/);
  const signing = presetsText.replace("codesign/codesign=1", "codesign/codesign=0");
  assert.match(macPresetDrift(parsePresets(signing)).join("\n"), /codesign\/codesign/);
  const noBake = parsePresets(presetsText);
  noBake[MAC_PRESET].options["shader_baker/enabled"] = "false";
  assert.match(macPresetDrift(noBake).join("\n"), /shader_baker\/enabled/);
  assert.deepEqual(macPresetDrift({}), [`preset "${MAC_PRESET}" missing`]);
});

test("only packed Metal cache entries count as a bake", () => {
  const row = "savepack | Storing File: res://.godot/shader_cache/Scene/abc/def.metal.cache";
  assert.equal(metalCacheCount(row + "\n" + row), 2);
  assert.equal(metalCacheCount(row.replace("metal", "vulkan")), 0);
  assert.equal(metalCacheCount(row.replace("Storing File", "Skipping File")), 0);
});

test("reject a missing or single-architecture swarm extension", () => {
  assert.ok(isUniversal("x86_64 arm64\n"));
  for (const fault of ["", "arm64", "x86_64", "x86_64 arm64e"])
    assert.equal(isUniversal(fault), false);
});

test("a failed ASTC import restores the original sidecar, including local edits", async () => {
  await withSwapFileAsync(async (file) => {
    await assert.rejects(
      withSwappedFiles(
        [],
        () => {
          writeFileSync(file, "ASTC import\n");
          throw new Error("export failed");
        },
        [file],
      ),
      /export failed/,
    );
    assert.equal(readFileSync(file, "utf8"), "original\n");
  });
});

test("an ASTC sidecar is reusable only until the texture import settings change", async () => {
  await withSwapFileAsync(async (file) => {
    const cache = file + ".json";
    const astc = 'imported_formats=["s3tc_bptc", "etc2_astc"]\n';
    const inside = (fn) => withSwappedFiles([], fn, [file], cache);
    await inside(() => writeFileSync(file, astc));
    assert.equal(readFileSync(file, "utf8"), "original\n");
    assert.equal(await inside(() => readFileSync(file, "utf8")), astc);
    writeFileSync(file, "local edit\n");
    assert.equal(await inside(() => readFileSync(file, "utf8")), "local edit\n");
  });
});

test("the self-play swap on the Mac preset drops tools/ there and leaves the Linux presets alone", () => {
  const swapped = selfPlayPresetText(presetsText, MAC_PRESET);
  const presets = parsePresets(swapped);
  assert.doesNotMatch(presets[MAC_PRESET].fields.exclude_filter, /tools\//);
  assert.match(presets["Linux x64"].fields.exclude_filter, /tools\/\*/);
  const before = presetsText.split("\n");
  assert.equal(swapped.split("\n").filter((line, i) => line !== before[i]).length, 1);
});

test("astcProjectText turns on ETC2/ASTC import once, inside [rendering]", () => {
  assert.ok(
    !projectText.includes(ASTC_SETTING),
    "the committed project leaves ETC2/ASTC import off",
  );
  const on = astcProjectText(projectText);
  const lines = on.split("\n");
  const at = lines.indexOf(ASTC_SETTING);
  assert.ok(at > lines.indexOf("[rendering]"));
  assert.ok(
    !lines.slice(lines.indexOf("[rendering]") + 1, at).some((line) => line.startsWith("[")),
  );
  assert.equal(astcProjectText(on), on);
  assert.equal(
    astcProjectText("[application]\n"),
    "[application]\n\n[rendering]\n\n" + ASTC_SETTING + "\n",
  );
});

test("parseArgs reads --self-play and --stems-from and refuses anything else", () => {
  assert.deepEqual(parseArgs([]), { stemsFrom: null, selfPlay: false });
  assert.deepEqual(parseArgs(["--self-play", "--stems-from=/s"]), {
    stemsFrom: "/s",
    selfPlay: true,
  });
  assert.deepEqual(parseArgs(["--stems-from", "/t"]).stemsFrom, "/t");
  assert.throws(() => parseArgs(["--win-proof"]), /unknown argument/);
});

test("templatesDir and appExecutable find the macOS paths", () => {
  assert.equal(templatesDir("/h"), "/h/Library/Application Support/Godot/export_templates");
  const app = "/o/" + APP_NAME;
  assert.equal(
    appExecutable(app, () => ["Scrapkeep", "music_ace"]),
    "/o/Scrapkeep.app/Contents/MacOS/Scrapkeep",
  );
  assert.throws(() => appExecutable(app, () => []), /expected one executable/);
});

test("BUILD.txt names the stems, the self-play pack and what was not checked", () => {
  const text = macBuildStamp({
    sha: "abc",
    dirty: false,
    stamp: "s",
    godot: "4.7.2",
    stems: "3 from /s",
    selfPlay: true,
    boot: "exit 0",
  });
  assert.match(text, /^commit: abc\n/);
  assert.match(text, /stems: 3 from \/s/);
  assert.match(text, /self-play pack/);
  assert.match(text, /not checked: .*win proof/);
  assert.doesNotMatch(
    macBuildStamp({
      sha: "a",
      dirty: false,
      stamp: "s",
      godot: "g",
      stems: "x",
      selfPlay: false,
      boot: "b",
    }),
    /self-play/,
  );
});

test("the stamp written into the app carries the fields build_stamp.gd reads and no check lines", () => {
  const inside = macBuildStamp({
    sha: "abc",
    dirty: false,
    stamp: "s",
    godot: "g",
    stems: "x",
    selfPlay: false,
  });
  assert.match(inside, /^commit: abc\ndirty: false\nbuilt: s\n/);
  assert.doesNotMatch(inside, /checked:/);
});

test("stampFailures wants the app to report this commit from its own BUILD.txt", () => {
  const sha = "90497047b5c085810154ba32e2d5866af8e1dd3b";
  assert.deepEqual(
    stampFailures(`x\nSCRAPKEEP_BUILD commit=${sha} dirty=false built=s source=export\n`, sha),
    [],
  );
  assert.match(
    stampFailures("SCRAPKEEP_BUILD commit=unknown dirty=false built=unknown source=none\n", sha)[0],
    /commit=unknown source=none/,
  );
  assert.match(
    stampFailures(`SCRAPKEEP_BUILD commit=${sha} dirty=false built= source=checkout\n`, sha)[0],
    /source=checkout/,
  );
  assert.deepEqual(stampFailures("no stamp here", sha), [
    "no SCRAPKEEP_BUILD line in the boot output",
  ]);
});

function withSwapFile(fn) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "swap-"));
  const file = path.join(dir, "project.godot");
  writeFileSync(file, "original\n");
  try {
    return fn(file);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

async function withSwapFileAsync(fn) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "swap-"));
  const file = path.join(dir, "project.godot");
  writeFileSync(file, "original\n");
  try {
    return await fn(file);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("withSwappedFiles restores the file after the body returns and after it throws", async () => {
  await withSwapFileAsync(async (file) => {
    const seen = await withSwappedFiles([{ path: file, text: "swapped\n" }], () =>
      readFileSync(file, "utf8"),
    );
    assert.equal(seen, "swapped\n");
    assert.equal(readFileSync(file, "utf8"), "original\n");
    await assert.rejects(
      withSwappedFiles([{ path: file, text: "swapped\n" }], () => {
        throw new Error("export failed");
      }),
      /export failed/,
    );
    assert.equal(readFileSync(file, "utf8"), "original\n");
  });
});

const moduleUrl = pathToFileURL(path.join(root, "scripts/sketch-export-mac.mjs")).href;
const childScript = (file, body) =>
  `const { withSwappedFiles } = await import(${JSON.stringify(moduleUrl)});\n` +
  `await withSwappedFiles([{ path: ${JSON.stringify(file)}, text: "swapped\\n" }], ${body});`;

test("withSwappedFiles restores the file when the body exits the process", () => {
  withSwapFile((file) => {
    const child = spawnSync(process.execPath, [
      "--input-type=module",
      "-e",
      childScript(file, "() => process.exit(1)"),
    ]);
    assert.equal(child.status, 1);
    assert.equal(readFileSync(file, "utf8"), "original\n");
  });
});

test("withSwappedFiles restores the file when the process gets SIGTERM", async () => {
  await withSwapFileAsync(async (file) => {
    const body =
      'async () => { console.log("swapped"); await new Promise((r) => setTimeout(r, 30000)); }';
    const child = spawn(process.execPath, ["--input-type=module", "-e", childScript(file, body)], {
      stdio: ["ignore", "pipe", "inherit"],
    });
    await new Promise((resolve) => child.stdout.once("data", resolve));
    assert.equal(readFileSync(file, "utf8"), "swapped\n");
    child.kill("SIGTERM");
    const code = await new Promise((resolve) => child.once("exit", resolve));
    assert.equal(code, 143);
    assert.equal(readFileSync(file, "utf8"), "original\n");
  });
});

test("the macOS export puts NOTICE and the licences in the app's Resources before it seals the app", () => {
  const source = readFileSync(new URL("./sketch-export-mac.mjs", import.meta.url), "utf8");
  const copy = 'await copyNotices(path.join(app, "Contents/Resources"));';
  assert.ok(source.includes(copy), "the macOS export never copies NOTICE and the licences");
  assert.ok(source.indexOf(copy) < source.indexOf('run("codesign", ['));
});

test("the Mac export refuses music that lacks one file or holds another one", (t) => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "mac-music-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const files = { drums: "drop.drums.ogg", bass: "drop.bass.ogg" };
  const packs = path.join(dir, "packs");
  const from = path.join(dir, "from");
  for (const at of [packs, from]) mkdirSync(path.join(at, "park"), { recursive: true });
  const manifest = { stems: Object.keys(files), clips: { drop: { files } } };
  writeFileSync(path.join(packs, "park/manifest.json"), JSON.stringify(manifest));
  const lines = Object.values(files).map(
    (file) => `${createHash("sha256").update(file).digest("hex")}  park/${file}`,
  );
  writeFileSync(path.join(packs, "STEMS.sha256"), lines.join("\n") + "\n");
  for (const file of Object.values(files)) writeFileSync(path.join(from, "park", file), file);

  assert.deepEqual(musicToShip(packs, from).tracks, ["park"]);
  writeFileSync(path.join(from, "park", files.bass), "an older cut");
  assert.throws(() => musicToShip(packs, from), /1 music file.* do not match[^]*drop\.bass\.ogg/);
  rmSync(path.join(from, "park", files.bass));
  assert.throws(() => musicToShip(packs, from), /1 music file.* missing[^]*park\/drop\.bass\.ogg/);
});

test("swapFilesProblem refuses to start when a swapped file differs from git", () => {
  const repo = mkdtempSync(path.join(os.tmpdir(), "swap-repo-"));
  try {
    const git = (...args) => spawnSync("git", ["-C", repo, ...args], { encoding: "utf8" });
    git("init", "-q");
    for (const rel of SWAPPED_FILES) {
      mkdirSync(path.dirname(path.join(repo, rel)), { recursive: true });
      writeFileSync(path.join(repo, rel), "[rendering]\n");
    }
    git("add", ".");
    git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "base");
    assert.equal(
      swapFilesProblem(git("status", "--porcelain", "--", ...SWAPPED_FILES).stdout),
      null,
    );
    writeFileSync(path.join(repo, SWAPPED_FILES[0]), astcProjectText("[rendering]\n"));
    const problem = swapFilesProblem(git("status", "--porcelain", "--", ...SWAPPED_FILES).stdout);
    assert.match(problem, /sketches\/core-loop\/project\.godot differ from git/);
    assert.doesNotMatch(problem, /export_presets/);
  } finally {
    rmSync(repo, { recursive: true, force: true });
  }
});

test("every library of the app must be built for both kinds of Mac", () => {
  const frameworks = mkdtempSync(path.join(os.tmpdir(), "mac-libraries-"));
  try {
    writeFileSync(path.join(frameworks, "libswarm.dylib"), "");
    mkdirSync(path.join(frameworks, "libground.framework"));
    const ground = path.join(frameworks, "libground.framework/libground");
    const narrow = (groundSays, status = 0) =>
      narrowLibraries(frameworks, (file) =>
        file === ground ? { status, stdout: groundSays } : { status: 0, stdout: "x86_64 arm64\n" },
      );
    assert.deepEqual(narrow("x86_64 arm64\n"), []);
    assert.deepEqual(narrow("arm64\n"), ["libground.framework"]);
    assert.deepEqual(narrow("x86_64 arm64\n", 1), ["libground.framework"]);
  } finally {
    rmSync(frameworks, { recursive: true, force: true });
  }
});
