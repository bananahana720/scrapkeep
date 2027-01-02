import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  realpathSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { checkImportStamp, godotIdentity, stampPath } from "./import-stamp.mjs";
import {
  BOSS_SMOKE,
  EXPORT_TEMPLATE_REL,
  bootFailures,
  parkBootFault,
  bossSmokeCommand,
  bossSmokeFailures,
  bossSmokeLine,
  bossSmokeFailLine,
  bossSmokeCrash,
  copyNotices,
  resolveBossSmokeGpu,
  BOSS_SMOKE_CRASH_SCRIPT,
  BOSS_SMOKE_QUEUE_WAIT_S,
  BOSS_SMOKE_TIMEOUT_S,
  exitText,
  buildStamp,
  runBossSmoke,
  defaultStemsFrom,
  howToRun,
  isolatedXdgEnv,
  nextStepLine,
  missingStems,
  missingStemsMessage,
  packageName,
  parseArgs,
  playProofTries,
  parsePresets,
  proofPresetDrift,
  releaseGateFailures,
  resolveExportTemplate,
  tarArgs,
  trackedManifests,
  winProofErrorLines,
  winProofFailures,
  winProofLine,
  WIN_PROOFS,
  WIN_PROOF_TIMEOUT_S,
  winProofBotArgs,
  winProofEnv,
  winProofTimeoutMs,
  withIsolatedXdg,
  proofLibraries,
  selfPlayPresetText,
  ensureEditorImport,
} from "./sketch-export.mjs";

test("proofLibraries picks each add-on's linux debug library, the game's own native libraries, and nothing else", () => {
  const files = [
    "native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so",
    "native/horde_stepper/horde_stepper.cpp",
    "addons/terrain_3d/bin/libterrain.linux.debug.x86_64.so",
    "addons/terrain_3d/bin/libterrain.linux.release.x86_64.so",
    "addons/terrain_3d/bin/libterrain.windows.debug.x86_64.dll",
    "addons/terrain_3d/terrain.gdextension",
    "src/world/terrain.gd",
  ];
  assert.deepEqual(proofLibraries(files), [
    "native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so",
    "addons/terrain_3d/bin/libterrain.linux.debug.x86_64.so",
  ]);
});

const manifest = {
  stems: ["drums", "bass"],
  clips: {
    calm: { files: { drums: "calm.drums.ogg", bass: "calm.bass.ogg" } },
    open: { files: { drums: "open.drums.ogg", bass: "open.bass.ogg" } },
  },
};

test("a manifest whose stems all exist reports none missing", () => {
  assert.deepEqual(
    missingStems(manifest, "/d", () => true),
    [],
  );
});

test("a stem file the manifest names but the folder lacks is reported", () => {
  const present = new Set(["/d/calm.drums.ogg", "/d/calm.bass.ogg", "/d/open.drums.ogg"]);
  assert.deepEqual(
    missingStems(manifest, "/d", (file) => present.has(file)),
    ["open.bass.ogg"],
  );
});

test("a clip with no file named for a stem is reported", () => {
  const broken = { stems: ["drums"], clips: { calm: { files: {} } } };
  assert.equal(missingStems(broken, "/d", () => true).length, 1);
});

test("boot output passes only with a ready ACE_CHECK and no error line", () => {
  assert.deepEqual(bootFailures("ACE_CHECK ready=true clips=9 streams=27 missing=\n"), []);
  assert.equal(bootFailures("SCRIPT ERROR: x\nACE_CHECK ready=true clips=9 streams=27").length, 1);
  assert.equal(bootFailures("ACE_CHECK ready=false clips=0 streams=0 missing=/x").length, 1);
  assert.equal(bootFailures("nothing").length, 1);
});

test("a start in the first park passes only without an error and with exit 0", () => {
  const boot = (stderr, status = 0) => parkBootFault({ status, stdout: "a\n", stderr }, "linux");
  assert.equal(boot("WARNING: x\n"), null);
  assert.match(boot("ERROR: no ground\n"), /ERROR: no ground/);
  assert.match(boot("", 1), /exit 1/);
});

test("release gate output passes only with exit 0 and a PASS line", () => {
  assert.deepEqual(
    releaseGateFailures("[skip] x\nrelease_gate_placeholder_test: PASS (3 checks)\n", 0),
    [],
  );
});

test("release gate FAIL lines are returned", () => {
  const out = [
    "[placeholder row 3] The Dig: placeholder on the gorge -> FAIL",
    "[placeholder row 4] The High Cables: placeholder on the reach -> FAIL",
    "release_gate_placeholder_test: FAIL (2 of 5 checks)",
  ].join("\n");
  assert.equal(releaseGateFailures(out, 1).length, 3);
});

test("release gate with status 1 fails even beside a PASS line", () => {
  assert.equal(
    releaseGateFailures("release_gate_placeholder_test: PASS (3 checks)\n", 1).length,
    1,
  );
  assert.equal(releaseGateFailures("nothing", 0).length, 1);
});

test("parseArgs reads both --stems-from forms, defaults to null and rejects others", () => {
  assert.deepEqual(parseArgs([]), {
    stemsFrom: null,
    winProof: false,
    bossSmokeOnly: false,
    selfPlay: false,
    archive: true,
  });
  assert.deepEqual(parseArgs(["--stems-from=/a"]), {
    stemsFrom: "/a",
    winProof: false,
    bossSmokeOnly: false,
    selfPlay: false,
    archive: true,
  });
  assert.deepEqual(parseArgs(["--stems-from", "/b"]), {
    stemsFrom: "/b",
    winProof: false,
    bossSmokeOnly: false,
    selfPlay: false,
    archive: true,
  });
  assert.throws(() => parseArgs(["--nope"]), /unknown argument: --nope/);
});

test("defaultStemsFrom points at the main checkout's music_ace folder", () => {
  assert.equal(
    defaultStemsFrom("/home/x/repo/.git"),
    "/home/x/repo/sketches/core-loop/assets/music_ace",
  );
});

test("missingStemsMessage names the folder, the flag and the default, never a regeneration tool", () => {
  const message = missingStemsMessage(["a.ogg", "b.ogg"], "/d", "/m");
  assert.equal(
    message,
    "2 stem file(s) named by the manifest are missing from /d, first a.ogg. The ACE stems are gitignored and cannot be regenerated; pass --stems-from=<music_ace folder that holds spillway/*.ogg> (default: /m).",
  );
  assert.ok(message.includes("--stems-from="));
  assert.ok(!message.includes("package_music"));
});

test("parseArgs reads --win-proof beside --stems-from", () => {
  assert.deepEqual(parseArgs(["--win-proof"]), {
    stemsFrom: null,
    winProof: true,
    bossSmokeOnly: false,
    selfPlay: false,
    archive: true,
  });
  assert.deepEqual(parseArgs(["--stems-from=/a", "--win-proof"]), {
    stemsFrom: "/a",
    winProof: true,
    bossSmokeOnly: false,
    selfPlay: false,
    archive: true,
  });
});

const presetsText = readFileSync(
  new URL("../sketches/core-loop/export_presets.cfg", import.meta.url),
  "utf8",
);

test("the real proof preset matches the shipped preset except name, runnable and tools/*", () => {
  const presets = parsePresets(presetsText);
  assert.deepEqual(Object.keys(presets), ["Linux x64", "Linux x64 proof", "macOS"]);
  assert.equal(presets["Linux x64 proof"].options["texture_format/s3tc_bptc"], "true");
  assert.deepEqual(proofPresetDrift(presets), []);
});

test("a changed proof option is one drift", () => {
  const mutated = presetsText.replace(
    /(\[preset\.1\.options\][^[]*texture_format\/s3tc_bptc=)true/,
    "$1false",
  );
  assert.notEqual(mutated, presetsText);
  assert.equal(proofPresetDrift(parsePresets(mutated)).length, 1);
});

const row = (outcome, stage = 6) =>
  JSON.stringify({
    policy: "skipper",
    seed: 1,
    outcome,
    stage_reached: stage,
    ticks: 9000,
  });

test("a single won row with exit 0 and no error line passes", () => {
  assert.deepEqual(winProofFailures("bot_run: skipper seed 1 -> won\n", 0, row("won") + "\n"), []);
});

test("a lost row fails", () => {
  assert.equal(winProofFailures("", 0, row("lost", 3)).length, 1);
});

test("a stalled or until row fails", () => {
  assert.equal(winProofFailures("", 0, row("stalled", 4)).length, 1);
  assert.equal(winProofFailures("", 0, row("until", 6)).length, 1);
});

test("two rows fail", () => {
  assert.equal(winProofFailures("", 0, row("won") + "\n" + row("won") + "\n").length, 1);
});

test("an ERROR line fails beside a won row", () => {
  assert.equal(winProofFailures("ERROR: boom\n", 0, row("won")).length, 1);
});

const RESULT =
  "bot_run: skipper seed 13 (line_splicer) -> won at stage 6, 56971 ticks (633.0 s game)\n";
const LEAKS = [
  "ERROR: Pages in use exist at exit in PagedAllocator: N20RasterizerSceneDummy21GeometryInstanceDummyE",
  "ERROR: 8 resources still in use at exit (run with --verbose for details).",
  "ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.",
];

test("the engine's leak lines after the result are counted and do not fail a won run", () => {
  const output = RESULT + LEAKS.join("\n") + "\n";
  assert.deepEqual(winProofFailures(output, 0, row("won")), []);
  assert.equal(winProofErrorLines(output).leaks, 3);
});

test("a leak line before the result, or without one, fails", () => {
  assert.equal(winProofFailures(LEAKS[1] + "\n" + RESULT, 0, row("won")).length, 1);
  assert.equal(winProofFailures(LEAKS[1] + "\n", 0, row("won")).length, 1);
});

test("any other error after the result still fails", () => {
  for (const line of ["ERROR: boom", "SCRIPT ERROR: Invalid call", "ERROR: 8 resources were lost"])
    assert.equal(winProofFailures(RESULT + line + "\n", 0, row("won")).length, 1, line);
});

test("status 1 fails beside a won row", () => {
  assert.equal(winProofFailures("", 1, row("won")).length, 1);
});

test("buildStamp has each key", () => {
  const text = buildStamp({
    sha: "abc1234def",
    dirty: false,
    stamp: "20261005T051752",
    godot: "4.7.2.stable",
    stems: 24,
    stemsFrom: "/m/music_ace",
  });
  for (const line of [
    "commit: abc1234def",
    "dirty: false",
    "built: 20261005T051752",
    "godot: 4.7.2.stable",
    "stems: 24 from /m/music_ace",
  ])
    assert.ok(text.split("\n").includes(line), line);
});

test("howToRun names the files, the save folder and H, with no table", () => {
  const text = howToRun({ sha7: "abc1234" });
  assert.ok(text.startsWith("Scrapkeep core-loop alpha (abc1234)\n"));
  for (const part of [
    "music_ace",
    "core-loop.x86_64",
    "app_userdata/core-loop",
    "press H",
    "./core-loop.x86_64 -- --profile=sitting",
    "--profile=sitting-earned",
    "--final-world=last",
  ])
    assert.ok(text.includes(part), part);
  assert.ok(!text.includes("|"));
  assert.ok(text.split(/\s+/).filter(Boolean).length < 140);
});

test("packageName and tarArgs", () => {
  assert.equal(packageName("abc1234"), "scrapkeep-core-loop-abc1234");
  assert.deepEqual(tarArgs("/a/b/20261005T051752", "abc1234"), [
    "-czf",
    "/a/b/scrapkeep-core-loop-abc1234.tar.gz",
    "-C",
    "/a/b",
    "--transform=s,^20261005T051752,scrapkeep-core-loop-abc1234,",
    "20261005T051752",
  ]);
});

test("packageName and tarArgs add -dirty on a dirty tree", () => {
  assert.equal(packageName("abc1234", true), "scrapkeep-core-loop-abc1234-dirty");
  assert.equal(packageName("abc1234", false), "scrapkeep-core-loop-abc1234");
  assert.deepEqual(tarArgs("/a/b/20261005T051752", "abc1234", true), [
    "-czf",
    "/a/b/scrapkeep-core-loop-abc1234-dirty.tar.gz",
    "-C",
    "/a/b",
    "--transform=s,^20261005T051752,scrapkeep-core-loop-abc1234-dirty,",
    "20261005T051752",
  ]);
});

test("buildStamp records the win proof line or says it did not run", () => {
  const base = {
    sha: "abc1234def",
    dirty: false,
    stamp: "20261005T051752",
    godot: "4.7.2.stable",
    stems: 24,
    stemsFrom: "/m/music_ace",
  };
  const line =
    "win proof: won at stage 6, 100 ticks, 1.5 s wall, policy skipper seed 1, pack /x/proof.pck";
  assert.ok(
    buildStamp({ ...base, winProof: line })
      .split("\n")
      .includes(line),
  );
  assert.ok(buildStamp(base).split("\n").includes("win proof: not run (pass --win-proof)"));
});

test("winProofLine formats a won row", () => {
  const won = {
    outcome: "won",
    stage_reached: 6,
    ticks: 34170,
    wall_seconds: 86.65,
  };
  assert.equal(
    winProofLine(won, "/x/proof.pck"),
    "win proof: won at stage 6, 34170 ticks, 86.65 s wall, policy skipper seed 1 pilot runner_gunner table park, pack /x/proof.pck",
  );
});

test("WIN_PROOFS plays the three pilots a player can choose, each pinned by --pilot, Rivet first", () => {
  assert.deepEqual(
    WIN_PROOFS.map((proof) => [proof.label, proof.seed, proof.pilot ?? null]),
    [
      ["win proof", 1, "runner_gunner"],
      ["win proof (sable)", 4, "pylon_engineer"],
      ["win proof (cannon)", 2, "remembered_cannon"],
    ],
  );
  assert.equal(new Set(WIN_PROOFS.map((proof) => proof.dir)).size, WIN_PROOFS.length);
});

test("every win proof gets 1800 s, for the parks are large", () => {
  assert.equal(WIN_PROOF_TIMEOUT_S, 900);
  assert.deepEqual(
    WIN_PROOFS.map((proof) => [proof.dir, winProofTimeoutMs(proof)]),
    [
      ["", 1_800_000],
      ["sable", 1_800_000],
      ["cannon", 1_800_000],
    ],
  );
});

test("winProofLine formats the cannon proof with its pilot", () => {
  const won = {
    outcome: "won",
    stage_reached: 6,
    ticks: 34249,
    wall_seconds: 180.84,
  };
  assert.equal(
    winProofLine(won, "/x/proof.pck", WIN_PROOFS[2]),
    "win proof (cannon): won at stage 6, 34249 ticks, 180.84 s wall, policy completionist seed 2 pilot remembered_cannon table park, pack /x/proof.pck",
  );
  assert.equal(winProofLine(won, "/x/proof.pck", WIN_PROOFS[0]), winProofLine(won, "/x/proof.pck"));
});

test("trackedManifests ships every track folder that holds a manifest, sorted", () => {
  const folders = ["title", "spillway", "renders", "mind"];
  const held = new Set([
    "/m/title/manifest.json",
    "/m/spillway/manifest.json",
    "/m/mind/manifest.json",
  ]);
  assert.deepEqual(
    trackedManifests(
      "/m",
      () => folders,
      (file) => held.has(file),
    ),
    ["mind", "spillway", "title"],
  );
});

const vulkanBanner =
  "Vulkan 1.4.341 - Forward+ - Using Device #1: NVIDIA - NVIDIA GeForce RTX 3060";
const smokeOut = (boss) =>
  [
    "Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org",
    vulkanBanner,
    `BOSS_SMOKE boss=${boss} table=park map=park_crown stage=4 ticks=300 in_arena=true rendering=forward_plus driver=vulkan device=NVIDIA GeForce RTX 3060 PASS`,
  ].join("\n");

test("boss smoke boots each boss through the GPU queue on Vulkan with the queue's card index and two timeouts", () => {
  assert.deepEqual(BOSS_SMOKE, ["bowl", "waking", "mind"]);
  const { command, args } = bossSmokeCommand({
    queue: "/q.sh",
    binary: "/godot",
    project: "/p",
    boss: "waking",
  });
  assert.equal(command, "/q.sh");
  assert.deepEqual(args.slice(0, args.indexOf("--") + 1), [
    "--gpu",
    "1",
    "--need",
    "3000",
    "--name",
    "boss-smoke-waking",
    "--display",
    "--shared",
    "--timeout",
    String(BOSS_SMOKE_QUEUE_WAIT_S),
    "--",
  ]);
  const inner = args.slice(args.indexOf("--") + 1);
  assert.deepEqual(inner.slice(0, 4), ["timeout", "-k", "10", String(BOSS_SMOKE_TIMEOUT_S)]);
  assert.ok(inner.includes('exec "$0" --gpu-index "$SCRAPKEEP_GPU_INDEX" "$@"'));
  assert.deepEqual(
    inner.slice(inner.indexOf("--rendering-driver"), inner.indexOf("--rendering-driver") + 2),
    ["--rendering-driver", "vulkan"],
  );
  assert.deepEqual(
    inner.slice(inner.indexOf("--display-driver"), inner.indexOf("--display-driver") + 2),
    ["--display-driver", "x11"],
  );
  assert.deepEqual(
    inner.slice(inner.indexOf("--audio-driver"), inner.indexOf("--audio-driver") + 2),
    ["--audio-driver", "Dummy"],
  );
  assert.ok(
    inner.indexOf("--audio-driver") < inner.indexOf("--script"),
    "an engine flag goes before --script",
  );
  assert.equal(inner[inner.indexOf("--script") + 1], "res://tools/look_harness.gd");
  assert.equal(args.at(-1), "--boss=waking");
});

test("a boss check that ran in an older map is red", () => {
  assert.deepEqual(bossSmokeFailures("mind", smokeOut("mind"), 0), []);
  assert.deepEqual(
    bossSmokeFailures("mind", smokeOut("mind").replace("table=park", "table=alpha"), 0),
    ["mind: not in the parks a player gets"],
  );
});

test("the crash control swaps in the crashing entry script for one boss only", () => {
  const { args } = bossSmokeCommand({
    queue: "/q.sh",
    binary: "/godot",
    project: "/p",
    boss: "mind",
    crash: true,
  });
  assert.equal(args[args.indexOf("--script") + 1], BOSS_SMOKE_CRASH_SCRIPT);
  assert.equal(BOSS_SMOKE_CRASH_SCRIPT, "res://tools/boss_smoke_crash.gd");
  assert.equal(args.at(-1), "--boss=mind");
});

test("the crash control is off unless SCRAPKEEP_BOSS_SMOKE_CRASH names a boss, and a typo is refused", () => {
  assert.equal(bossSmokeCrash({}), null);
  assert.equal(bossSmokeCrash({ SCRAPKEEP_BOSS_SMOKE_CRASH: "" }), null);
  assert.equal(bossSmokeCrash({ SCRAPKEEP_BOSS_SMOKE_CRASH: "waking" }), "waking");
  assert.throws(
    () => bossSmokeCrash({ SCRAPKEEP_BOSS_SMOKE_CRASH: "wakng" }),
    /SCRAPKEEP_BOSS_SMOKE_CRASH=wakng is not one of bowl, waking, mind/,
  );
});

test("exitText names the timeout and the signal behind a shell exit code", () => {
  assert.equal(exitText(0, null), "exit 0");
  assert.equal(exitText(124, null), `exit 124 (timed out after ${BOSS_SMOKE_TIMEOUT_S} s)`);
  assert.equal(exitText(139, null), "exit 139 (SIGSEGV)");
  assert.equal(exitText(134, null), "exit 134 (SIGABRT)");
  assert.equal(exitText(3, null), "exit 3");
  assert.equal(exitText(null, "SIGTERM"), "signal SIGTERM");
});

test("boss smoke passes a clean Vulkan run and names exit, wall time and device", () => {
  assert.deepEqual(bossSmokeFailures("waking", smokeOut("waking"), 0), []);
  assert.equal(
    bossSmokeLine("waking", smokeOut("waking"), { status: 0, signal: null, wall: 41234 }),
    "boss smoke waking: PASS, exit 0, 41.2 s wall, stage 4 arena, 300 ticks, Vulkan on NVIDIA - NVIDIA GeForce RTX 3060",
  );
});

test("boss smoke fails a crash, a timeout, a missing PASS, an error before PASS and a non-Vulkan device", () => {
  assert.deepEqual(bossSmokeFailures("mind", smokeOut("mind"), null, "SIGSEGV"), [
    "mind: killed by SIGSEGV",
  ]);
  assert.deepEqual(bossSmokeFailures("mind", smokeOut("mind"), 139), ["mind: exit 139 (SIGSEGV)"]);
  assert.deepEqual(bossSmokeFailures("mind", vulkanBanner, 124), [
    `mind: exit 124 (timed out after ${BOSS_SMOKE_TIMEOUT_S} s)`,
    "mind: no BOSS_SMOKE PASS line",
  ]);
  assert.deepEqual(bossSmokeFailures("mind", vulkanBanner, 0), ["mind: no BOSS_SMOKE PASS line"]);
  const crashLine = "ERROR: BUG, indexing did not unpair geometries from light.";
  const early = [vulkanBanner, crashLine, smokeOut("mind").split("\n").at(-1)].join("\n");
  assert.deepEqual(bossSmokeFailures("mind", early, 0), ["mind: " + crashLine]);
  const gl = smokeOut("bowl").replace(
    vulkanBanner,
    "OpenGL API 3.3.0 NVIDIA 610.57.04 - Compatibility - Using Device: NVIDIA - NVIDIA GeForce RTX 3060",
  );
  assert.deepEqual(bossSmokeFailures("bowl", gl, 0), ['bowl: no "Using Device" line']);
  const fallback = smokeOut("bowl").replace("Vulkan 1.4.341", "OpenGL 3.3");
  assert.deepEqual(bossSmokeFailures("bowl", fallback, 0), ["bowl: renderer OpenGL, not Vulkan"]);
  const teardown = smokeOut("bowl") + "\n" + crashLine;
  assert.deepEqual(bossSmokeFailures("bowl", teardown, 0), []);
  assert.match(
    bossSmokeLine("bowl", teardown, { status: 0, signal: null, wall: 1000 }),
    /, 1 teardown error lines$/,
  );
});

test("a failed boss prints one FAIL line with exit, wall time and the reasons", () => {
  assert.equal(
    bossSmokeFailLine("mind", ["mind: exit 134 (SIGABRT)", "mind: no BOSS_SMOKE PASS line"], {
      status: 134,
      signal: null,
      wall: 12049,
    }),
    "boss smoke mind: FAIL, exit 134 (SIGABRT), 12.0 s wall: exit 134 (SIGABRT); no BOSS_SMOKE PASS line",
  );
});

test("runBossSmoke prints a PASS or FAIL line for every boss and fails on any crash", () => {
  const calls = [];
  let clock = 0;
  const now = () => (clock += 5000);
  const runner = (command, args) => {
    calls.push(args.at(-1));
    const boss = args.at(-1).slice("--boss=".length);
    return boss === "mind"
      ? { status: 139, signal: null, stdout: vulkanBanner, stderr: "" }
      : { status: 0, signal: null, stdout: smokeOut(boss), stderr: "" };
  };
  const result = runBossSmoke({ runner, queue: "/q.sh", binary: "/godot", project: "/p", now });
  assert.deepEqual(calls, ["--boss=bowl", "--boss=waking", "--boss=mind"]);
  assert.equal(result.lines.length, 3);
  assert.match(result.lines[0], /^boss smoke bowl: PASS, exit 0, 5\.0 s wall,/);
  assert.match(result.lines[1], /^boss smoke waking: PASS, exit 0, 5\.0 s wall,/);
  assert.equal(
    result.lines[2],
    "boss smoke mind: FAIL, exit 139 (SIGSEGV), 5.0 s wall: exit 139 (SIGSEGV); no BOSS_SMOKE PASS line",
  );
  assert.deepEqual(result.failures, ["mind: exit 139 (SIGSEGV)", "mind: no BOSS_SMOKE PASS line"]);
});

test("runBossSmoke starts every boss with the save folder it is given", () => {
  const env = { XDG_DATA_HOME: "/box/data" };
  const folders = [];
  const runner = (command, args, options) => {
    folders.push(options.env.XDG_DATA_HOME);
    return { status: 0, signal: null, stdout: smokeOut("bowl"), stderr: "" };
  };
  runBossSmoke({ runner, queue: "/q.sh", binary: "/godot", project: "/p", env, now: () => 0 });
  assert.deepEqual(folders, ["/box/data", "/box/data", "/box/data"]);
});

test("runBossSmoke builds the crash command only for the boss the control names", () => {
  const scripts = [];
  const runner = (command, args) => {
    scripts.push(args[args.indexOf("--script") + 1]);
    return {
      status: 0,
      signal: null,
      stdout: smokeOut(args.at(-1).slice("--boss=".length)),
      stderr: "",
    };
  };
  runBossSmoke({
    runner,
    queue: "/q.sh",
    binary: "/godot",
    project: "/p",
    crash: "waking",
    now: () => 0,
  });
  assert.deepEqual(scripts, [
    "res://tools/look_harness.gd",
    BOSS_SMOKE_CRASH_SCRIPT,
    "res://tools/look_harness.gd",
  ]);
});

test("an export for testing alone can leave out the archive", () => {
  assert.equal(parseArgs(["--self-play"]).archive, true);
  assert.equal(parseArgs(["--self-play", "--no-archive"]).archive, false);
});

test("parseArgs reads --boss-smoke-only", () => {
  assert.deepEqual(parseArgs(["--boss-smoke-only"]), {
    stemsFrom: null,
    winProof: false,
    bossSmokeOnly: true,
    selfPlay: false,
    archive: true,
  });
});

test("a won row below stage 6 fails the win proof", () => {
  assert.equal(winProofFailures("", 0, row("won", 5)).length, 1);
});

test("every win proof plays the parks a player gets, and Sable's pins its pilot and seed", () => {
  assert.deepEqual([...new Set(WIN_PROOFS.map((proof) => proof.table))], ["park"]);
  const park = WIN_PROOFS.find((proof) => proof.dir === "sable");
  assert.equal(park.pilot, "pylon_engineer");
  assert.equal(park.seed, 4);
  assert.equal(WIN_PROOFS.filter((proof) => proof.dir === park.dir).length, 1);
  assert.throws(() => parseArgs(["--win-proof", "--park-win-proof"]), /unknown argument/);
  const won = { outcome: "won", stage_reached: 6, ticks: 1, wall_seconds: 2 };
  assert.match(winProofLine(won, "/x/proof.pck", park), /pilot pylon_engineer table park, pack/);
});

test("only Sable's proof retries, up to 3 tries, and every try's outcome reaches the summary", async () => {
  assert.deepEqual(
    WIN_PROOFS.filter((proof) => (proof.tries ?? 1) > 1).map((proof) => [proof.label, proof.tries]),
    [["win proof (sable)", 3]],
  );
  const park = WIN_PROOFS.find((proof) => proof.dir === "sable");
  const scripted = (results) => {
    const seen = [];
    return {
      seen,
      play: async (attempt) => {
        seen.push(attempt);
        return results[attempt - 1];
      },
    };
  };
  const stall = (stage) => ({
    ok: false,
    failure: "stalled " + stage,
    summary: "outcome stalled at stage " + stage,
  });
  const win = { ok: true, line: "win proof (sable): won at stage 6" };

  const second = scripted([stall(6), win, win]);
  const passed = await playProofTries(park, second.play);
  assert.equal(passed.ok, true);
  assert.deepEqual(second.seen, [1, 2]);
  assert.equal(
    passed.line,
    "win proof (sable): won at stage 6 (try 2 of 3; try 1: outcome stalled at stage 6)",
  );

  const never = scripted([stall(6), stall(3), stall(6)]);
  const failed = await playProofTries(park, never.play);
  assert.equal(failed.ok, false);
  assert.deepEqual(never.seen, [1, 2, 3]);
  assert.equal(failed.failure, "stalled 6");

  const once = scripted([stall(2), win]);
  const single = await playProofTries(
    WIN_PROOFS.find((proof) => proof.dir === "cannon"),
    once.play,
  );
  assert.equal(single.ok, false);
  assert.deepEqual(once.seen, [1]);

  const first = scripted([win]);
  assert.equal(
    (await playProofTries(park, first.play)).line,
    "win proof (sable): won at stage 6 (try 1 of 3)",
  );

  for (const file of ["./sketch-export.mjs", "./cloud/export-headless.mjs"])
    assert.match(
      readFileSync(new URL(file, import.meta.url), "utf8"),
      /playProofTries\(proof, /,
      file,
    );
});

test("every win proof's bot args carry its pilot and table, and the cloud export builds them the same way", () => {
  for (const proof of WIN_PROOFS) {
    const args = winProofBotArgs(proof, "/x/run");
    assert.ok(args.includes("--seeds=" + proof.seed), proof.label);
    assert.equal(args.includes("--pilot=" + proof.pilot), Boolean(proof.pilot), proof.label);
    assert.equal(args.includes("--table=" + proof.table), Boolean(proof.table), proof.label);
  }
  const cloud = readFileSync(new URL("./cloud/export-headless.mjs", import.meta.url), "utf8");
  assert.match(cloud, /\.\.\.winProofBotArgs\(proof, out\)/);
  assert.doesNotMatch(cloud, /"--seeds=" \+/);
  const local = readFileSync(new URL("./sketch-export.mjs", import.meta.url), "utf8");
  assert.match(local, /\.\.\.winProofBotArgs\(proof, out\)/);
  assert.equal(local.match(/"--seeds=" \+/g).length, 1);
});

test("buildStamp records the boss smoke lines before the win proof", () => {
  const text = buildStamp({
    sha: "a",
    dirty: false,
    stamp: "s",
    godot: "g",
    stems: 1,
    stemsFrom: "f",
    bossSmoke: "boss smoke bowl: PASS",
  });
  assert.match(text, /stems: 1 from f\nboss smoke bowl: PASS\nwin proof: not run/);
});

test("parseArgs reads --self-play and the default leaves it off", () => {
  assert.equal(parseArgs([]).selfPlay, false);
  assert.equal(parseArgs(["--self-play"]).selfPlay, true);
  assert.equal(parseArgs(["--win-proof", "--self-play"]).selfPlay, true);
});

test("--self-play keeps tools/ in the shipped preset and nothing else changes", () => {
  const swapped = selfPlayPresetText(presetsText);
  const exclude = (text, name) => {
    const lines = text.split("\n");
    const start = lines.findIndex((line) => line === `name="${name}"`);
    return lines.slice(start).find((line) => line.startsWith("exclude_filter="));
  };
  assert.match(exclude(presetsText, "Linux x64"), /tools\/\*/);
  assert.doesNotMatch(exclude(swapped, "Linux x64"), /tools\//);
  assert.equal(
    exclude(swapped, "Linux x64"),
    'exclude_filter="tests/*, design-v2/*, design-v3/*, perf-lab/*, assets/music_ace/*, src/dev/run_telemetry*.gd, src/dev/sandbox_page.gd, src/dev/sandbox_known.gd, src/dev/sandbox_values.gd"',
  );
  assert.equal(exclude(swapped, "Linux x64 proof"), exclude(presetsText, "Linux x64 proof"));
  const before = presetsText.split("\n");
  const after = swapped.split("\n");
  assert.equal(after.length, before.length);
  assert.equal(after.filter((line, i) => line !== before[i]).length, 1);
  assert.match(parsePresets(presetsText)["Linux x64"].fields.exclude_filter, /tools\/\*/);
  assert.throws(() => selfPlayPresetText('[preset.9]\nname="other"\n'), /missing/);
});

test("the self-play package is named apart from the shipped one", () => {
  assert.equal(packageName("abc1234", false, true), "scrapkeep-core-loop-abc1234-selfplay");
  assert.equal(packageName("abc1234", true, true), "scrapkeep-core-loop-abc1234-dirty-selfplay");
  assert.equal(packageName("abc1234"), "scrapkeep-core-loop-abc1234");
  assert.ok(
    tarArgs("/a/b/20261005T051752", "abc1234", false, true)[1].endsWith("abc1234-selfplay.tar.gz"),
  );
  assert.deepEqual(tarArgs("/a/b/s", "abc1234"), tarArgs("/a/b/s", "abc1234", false, false));
});

test("BUILD.txt records a self-play pack and the default stamp does not", () => {
  const base = {
    sha: "a",
    dirty: false,
    stamp: "s",
    godot: "g",
    stems: 1,
    stemsFrom: "/x",
    winProof: null,
    bossSmoke: null,
  };
  assert.match(buildStamp({ ...base, selfPlay: true }), /^self-play pack \(tools\/ included\)$/m);
  assert.equal(buildStamp(base), buildStamp({ ...base, selfPlay: false }));
  assert.doesNotMatch(buildStamp(base), /self-play/);
});

test("nextStepLine points at sketch:appimage and the launcher check", () => {
  const line = nextStepLine();
  assert.ok(!line.includes("\n"));
  assert.match(line, /npm run sketch:appimage/);
  assert.match(line, /app menu/);
});

test("resolveExportTemplate checks XDG_DATA_HOME first and falls back to homedir/.local/share", () => {
  const xdgPath = path.join("/xdg-data", EXPORT_TEMPLATE_REL);
  const homePath = path.join("/home/someone/.local/share", EXPORT_TEMPLATE_REL);
  assert.equal(
    resolveExportTemplate({
      env: { XDG_DATA_HOME: "/xdg-data" },
      home: "/home/someone",
      exists: (p) => p === xdgPath || p === homePath,
    }),
    xdgPath,
  );
  assert.equal(
    resolveExportTemplate({
      env: { XDG_DATA_HOME: "/xdg-data" },
      home: "/home/someone",
      exists: (p) => p === homePath,
    }),
    homePath,
  );
  assert.equal(
    resolveExportTemplate({
      env: {},
      home: "/home/someone",
      exists: (p) => p === homePath,
    }),
    homePath,
  );
  assert.equal(
    resolveExportTemplate({
      env: { XDG_DATA_HOME: "/xdg-data" },
      home: "/home/someone",
      exists: () => false,
    }),
    null,
  );
});

test("isolatedXdgEnv and withIsolatedXdg isolate XDG dirs and clean up on return or throw", async () => {
  const built = isolatedXdgEnv({ PATH: "/bin", XDG_DATA_HOME: "/live" }, "/tmp/iso");
  assert.equal(built.PATH, "/bin");
  assert.equal(built.XDG_DATA_HOME, "/tmp/iso/data");
  assert.equal(built.XDG_CONFIG_HOME, "/tmp/iso/config");
  assert.equal(built.XDG_CACHE_HOME, "/tmp/iso/cache");

  const tmpRoot = mkdtempSync(path.join(os.tmpdir(), "sketch-export-test-"));
  try {
    let seenDir = null;
    await withIsolatedXdg(
      async (env, dir) => {
        seenDir = dir;
        assert.equal(env.XDG_DATA_HOME, path.join(dir, "data"));
        assert.equal(env.XDG_CONFIG_HOME, path.join(dir, "config"));
        assert.equal(env.XDG_CACHE_HOME, path.join(dir, "cache"));
        assert.ok(existsSync(env.XDG_DATA_HOME));
        assert.ok(existsSync(env.XDG_CONFIG_HOME));
        assert.ok(existsSync(env.XDG_CACHE_HOME));
      },
      { baseEnv: { XDG_DATA_HOME: "/live" }, tmpRoot },
    );
    assert.ok(seenDir && !existsSync(seenDir));

    let failedDir = null;
    await assert.rejects(
      withIsolatedXdg(
        async (_env, dir) => {
          failedDir = dir;
          throw new Error("boom");
        },
        { baseEnv: {}, tmpRoot },
      ),
      /boom/,
    );
    assert.ok(failedDir && !existsSync(failedDir));
  } finally {
    rmSync(tmpRoot, { recursive: true, force: true });
  }
});

test("withIsolatedXdg has the export templates in place before the first engine start", async () => {
  const tmpRoot = mkdtempSync(path.join(os.tmpdir(), "sketch-export-test-"));
  try {
    const templates = path.join(tmpRoot, "templates");
    mkdirSync(templates);
    await withIsolatedXdg(
      async (env) => {
        const linked = path.join(env.XDG_DATA_HOME, "godot", "export_templates");
        assert.equal(realpathSync(linked), realpathSync(templates));
      },
      { baseEnv: {}, tmpRoot, templates },
    );
    assert.ok(existsSync(templates));
  } finally {
    rmSync(tmpRoot, { recursive: true, force: true });
  }
  const source = readFileSync(new URL("./sketch-export.mjs", import.meta.url), "utf8");
  assert.match(source, /\{ templates \},?\s*\);/);
});

test("winProofEnv passes SCRAPKEEP_REPO_ROOT beside isolated XDG dirs and playWinProof uses it", () => {
  const env = winProofEnv("/tmp/proof/state", "/repo", { PATH: "/bin" });
  assert.equal(env.PATH, "/bin");
  assert.equal(env.SCRAPKEEP_REPO_ROOT, "/repo");
  assert.equal(env.XDG_DATA_HOME, "/tmp/proof/state/data");
  assert.equal(env.XDG_CONFIG_HOME, "/tmp/proof/state/config");
  assert.equal(env.XDG_CACHE_HOME, "/tmp/proof/state/cache");

  const defaultEnv = winProofEnv("/tmp/proof/state", undefined, {});
  assert.ok(
    existsSync(path.join(defaultEnv.SCRAPKEEP_REPO_ROOT, "scripts/challenge/fairness.json")),
  );

  const source = readFileSync(new URL("./sketch-export.mjs", import.meta.url), "utf8");
  assert.match(source, /env:\s*winProofEnv\(state\)/);
});

test("resolveBossSmokeGpu picks GPU 1 when present, falls back to GPU 0 on single-GPU machines, and honors env override", () => {
  assert.equal(resolveBossSmokeGpu({ env: {}, probe: () => "0\n1\n" }), "1");
  assert.equal(resolveBossSmokeGpu({ env: {}, probe: () => "0\n" }), "0");
  assert.equal(resolveBossSmokeGpu({ env: {}, probe: () => "" }), "1");
  assert.equal(
    resolveBossSmokeGpu({ env: { SCRAPKEEP_BOSS_SMOKE_GPU: "0" }, probe: () => "0\n1\n" }),
    "0",
  );
  const { args } = bossSmokeCommand({
    queue: "/q.sh",
    binary: "/godot",
    project: "/p",
    boss: "bowl",
    gpu: "0",
  });
  assert.equal(args[args.indexOf("--gpu") + 1], "0");
});

test("the export ships NOTICE and the licences folder beside the executable, as the game holds them", async () => {
  const sketch = fileURLToPath(new URL("../sketches/core-loop/", import.meta.url));
  const out = mkdtempSync(path.join(os.tmpdir(), "export-notices-"));
  try {
    await copyNotices(out);
    for (const rel of ["NOTICE", "licenses/ACE-Music-v1-Flash-Community-License.txt"]) {
      assert.ok(existsSync(path.join(out, rel)), `${rel} is not in what the export ships`);
      assert.ok(
        readFileSync(path.join(out, rel)).equals(readFileSync(path.join(sketch, rel))),
        rel,
      );
    }
  } finally {
    rmSync(out, { recursive: true, force: true });
  }
});

test("the export copies the notices into the folder it packs into the tarball", () => {
  const source = readFileSync(new URL("./sketch-export.mjs", import.meta.url), "utf8");
  assert.match(source, /await copyNotices\(outDir\);/);
  assert.ok(source.indexOf("await copyNotices(outDir);") < source.indexOf('run("tar", tarArgs('));
});

test("ensureEditorImport gates --editor --import on import stamp, honors SMOKE_FORCE_IMPORT, guards errors/uid cache, and fails closed outside git", () => {
  const scratch = mkdtempSync(path.join(os.tmpdir(), "export-import-gate-"));
  const cleanEnv = { ...process.env };
  for (const key of Object.keys(cleanEnv)) {
    if (key.startsWith("GIT_")) delete cleanEnv[key];
  }
  const git = (cwd, ...args) => {
    const res = spawnSync(
      "git",
      ["-c", "user.name=t", "-c", "user.email=t@example.com", "-C", cwd, ...args],
      { encoding: "utf8", env: cleanEnv },
    );
    assert.equal(res.status, 0, res.stderr);
  };
  try {
    const repo = path.join(scratch, "repo");
    const sketchDir = path.join(repo, "sketches/core-loop");
    mkdirSync(sketchDir, { recursive: true });
    writeFileSync(path.join(sketchDir, "project.godot"), "config_version=5\n");
    writeFileSync(path.join(repo, ".gitignore"), ".godot/\n");
    git(repo, "init", "-q", "-b", "trunk");
    git(repo, "add", "-A");
    git(repo, "commit", "-q", "-m", "init");

    const logFile = path.join(scratch, "calls.log");
    const modeFile = path.join(scratch, "mode.txt");
    const fakeGodot = path.join(scratch, "fake-godot");
    writeFileSync(modeFile, "ok");
    writeFileSync(
      fakeGodot,
      `#!/bin/sh
echo "CALL:$*" >> "${logFile}"
mode=$(cat "${modeFile}")
project=""
prev=""
for arg in "$@"; do
  if [ "$prev" = "--path" ]; then project="$arg"; fi
  prev="$arg"
done
if [ "$mode" = "script-error" ]; then
  mkdir -p "$project/.godot"
  printf 'uid' > "$project/.godot/uid_cache.bin"
  echo "SCRIPT ERROR: broken parse"
  exit 0
fi
if [ "$mode" = "no-uid" ]; then
  mkdir -p "$project/.godot"
  exit 0
fi
mkdir -p "$project/.godot"
printf 'uid' > "$project/.godot/uid_cache.bin"
exit 0
`,
    );
    chmodSync(fakeGodot, 0o755);

    const callCount = () =>
      existsSync(logFile)
        ? readFileSync(logFile, "utf8").trim().split("\n").filter(Boolean).length
        : 0;

    writeFileSync(modeFile, "script-error");
    const bad = ensureEditorImport({
      repoRoot: repo,
      godotBin: fakeGodot,
      env: {},
      xdgEnv: cleanEnv,
      log: () => {},
    });
    assert.equal(bad.ok, false);
    assert.equal(bad.cached, false);
    assert.equal(existsSync(stampPath(repo, "sketches/core-loop")), false);
    assert.equal(callCount(), 1);

    rmSync(path.join(sketchDir, ".godot"), { recursive: true, force: true });
    writeFileSync(modeFile, "no-uid");
    const noUid = ensureEditorImport({
      repoRoot: repo,
      godotBin: fakeGodot,
      env: {},
      xdgEnv: cleanEnv,
      log: () => {},
    });
    assert.equal(noUid.ok, true);
    assert.equal(noUid.cached, false);
    assert.equal(existsSync(stampPath(repo, "sketches/core-loop")), false);
    assert.equal(callCount(), 2);

    writeFileSync(modeFile, "ok");
    const first = ensureEditorImport({
      repoRoot: repo,
      godotBin: fakeGodot,
      env: {},
      xdgEnv: cleanEnv,
      log: () => {},
    });
    assert.equal(first.ok, true);
    assert.equal(first.cached, false);
    assert.equal(callCount(), 3);
    assert.equal(
      checkImportStamp(repo, "sketches/core-loop", { godot: godotIdentity(fakeGodot) }).ok,
      true,
    );

    const logs = [];
    const second = ensureEditorImport({
      repoRoot: repo,
      godotBin: fakeGodot,
      env: {},
      xdgEnv: cleanEnv,
      log: (line) => logs.push(line),
    });
    assert.equal(second.ok, true);
    assert.equal(second.cached, true);
    assert.equal(callCount(), 3);
    assert.deepEqual(logs, ["editor import: cached (import stamp matches HEAD)"]);

    const forced = ensureEditorImport({
      repoRoot: repo,
      godotBin: fakeGodot,
      env: { SMOKE_FORCE_IMPORT: "1" },
      xdgEnv: cleanEnv,
      log: () => {},
    });
    assert.equal(forced.ok, true);
    assert.equal(forced.cached, false);
    assert.equal(callCount(), 4);

    const nonGit = path.join(scratch, "non-git");
    mkdirSync(path.join(nonGit, "sketches/core-loop"), { recursive: true });
    writeFileSync(path.join(nonGit, "sketches/core-loop/project.godot"), "config_version=5\n");
    const nonGitFirst = ensureEditorImport({
      repoRoot: nonGit,
      godotBin: fakeGodot,
      env: {},
      xdgEnv: cleanEnv,
      log: () => {},
    });
    const nonGitSecond = ensureEditorImport({
      repoRoot: nonGit,
      godotBin: fakeGodot,
      env: {},
      xdgEnv: cleanEnv,
      log: () => {},
    });
    assert.equal(nonGitFirst.cached, false);
    assert.equal(nonGitSecond.cached, false);
    assert.equal(callCount(), 6);

    const source = readFileSync(new URL("./sketch-export.mjs", import.meta.url), "utf8");
    assert.ok(
      source.indexOf("ensureEditorImport({ xdgEnv })") > 0 &&
        source.indexOf("ensureEditorImport({ xdgEnv })") < source.indexOf('"export-project"'),
    );
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
});
