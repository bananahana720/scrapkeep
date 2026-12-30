import assert from "node:assert/strict";
import { execFile, spawnSync } from "node:child_process";
import fs, { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { syncBuiltinESMExports } from "node:module";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { promisify } from "node:util";
import { Worker, isMainThread, parentPort, workerData } from "node:worker_threads";

const execFileAsync = promisify(execFile);
const SELF_URL = new URL(import.meta.url);
const WORKER_FLAG = "audioGateTestWorker";
const AUDIO_GATE_URL = new URL("./audio-gate.mjs", import.meta.url).href;

if (!isMainThread && workerData?.[WORKER_FLAG] === true && parentPort) {
  const mod = await import(workerData.url);
  // oxlint-disable-next-line unicorn/require-post-message-target-origin -- Node worker_threads MessagePort, not window.postMessage
  parentPort.postMessage(await mod[workerData.name](...workerData.args));
}

function callAudioGateInWorker(exportName, args) {
  return new Promise((resolve, reject) => {
    const worker = new Worker(SELF_URL, {
      workerData: { [WORKER_FLAG]: true, url: AUDIO_GATE_URL, name: exportName, args },
      execArgv: [],
    });
    let settled = false;
    worker.once("message", (value) => {
      settled = true;
      resolve(value);
    });
    worker.once("error", (err) => {
      settled = true;
      reject(err);
    });
    worker.once("exit", (code) => {
      if (!settled && code !== 0) reject(new Error(`worker exited with code ${code}`));
    });
  });
}
import {
  bankIds,
  cueFindings,
  cueKey,
  cueList,
  decode,
  defaultJobs,
  hasFfmpeg,
  hashFindings,
  judge,
  measureFilesAsync,
  measureGameAsync,
  missingInputs,
  oggLongestPage,
  pageFindings,
  readManifests,
  resolveJobs,
  run,
  runAsync,
  missingCues,
  parseArgs,
  parseEbur128,
  report,
  seamStep,
  specialCues,
  staleAgainstManifest,
  stemHashMismatches,
  wiredSet,
  writeStemHashes,
} from "./audio-gate.mjs";
import { scan } from "./placeholder-gate.mjs";

if (isMainThread) {
  function project(files) {
    const dir = mkdtempSync(path.join(os.tmpdir(), "audio-gate-"));
    for (const [rel, data] of Object.entries(files)) {
      mkdirSync(path.dirname(path.join(dir, rel)), { recursive: true });
      writeFileSync(path.join(dir, rel), data);
    }
    return dir;
  }

  function sineWav(frames, amplitude, hz = 1000, rate = 48000) {
    const data = Buffer.alloc(frames * 4);
    for (let f = 0; f < frames; f++) {
      const v = Math.round(Math.sin((2 * Math.PI * hz * f) / rate) * amplitude * 32767);
      data.writeInt16LE(v, f * 4);
      data.writeInt16LE(v, f * 4 + 2);
    }
    const head = Buffer.alloc(44);
    head.write("RIFF", 0);
    head.writeUInt32LE(36 + data.length, 4);
    head.write("WAVEfmt ", 8);
    head.writeUInt32LE(16, 16);
    head.writeUInt16LE(1, 20);
    head.writeUInt16LE(2, 22);
    head.writeUInt32LE(rate, 24);
    head.writeUInt32LE(rate * 4, 28);
    head.writeUInt16LE(4, 32);
    head.writeUInt16LE(16, 34);
    head.write("data", 36);
    head.writeUInt32LE(data.length, 40);
    return Buffer.concat([head, data]);
  }

  test("cueKey makes files, theme folders and clip ids comparable", () => {
    assert.equal(cueKey("euro-brindle-p3-s2801.wav"), "euro_brindle_p3");
    assert.equal(cueKey("boss-mind-s2402-129bpm.mp3"), "boss_mind");
    assert.equal(cueKey("brindle-p2-furnace"), "brindle_p2_furnace");
    assert.equal(cueKey("foreman_presence.wav"), "foreman_presence");
  });

  test("the cue list covers all 17 special WAVs and the boss cues", () => {
    assert.equal(specialCues().length, 17);
    const ids = cueList().map((c) => c.id);
    for (const id of [
      "splitter_break_split",
      "linker_spawn",
      "stinger_boss_defeated",
      "hype_drop",
      "euro-mind-final",
      "brindle",
    ])
      assert.ok(ids.includes(id), id);
  });

  test("a cue is present when the bank, a theme or a file can play it", () => {
    const wired = wiredSet({
      bank: 'const TRIM_DB := {"boss_phase": -4.0}\n\tmatch id:\n\t\t"foreman_tell":\n',
      manifests: [{ theme: "brindle", clips: { calm: {} } }, { theme: "euro_waking_final" }],
      files: ["/x/assets/sfx/linker_break.ogg"],
    });
    const cues = [
      { id: "boss_phase", type: "sound", group: "boss" },
      { id: "foreman_tell", type: "sound", group: "special" },
      { id: "linker_break", type: "sound", group: "special" },
      { id: "brindle", type: "track", group: "boss" },
      { id: "euro-waking-final", type: "track", group: "boss" },
      { id: "hype_drop", type: "sound", group: "boss" },
      { id: "mind-final", type: "track", group: "boss" },
    ];
    const missing = missingCues(cues, wired, ["/renders/mind-final-s2701.mp3"]);
    assert.deepEqual(
      missing.map((f) => f.what),
      [
        "sound hype_drop has no audio in the game or the render folders",
        "track mind-final rendered (mind-final-s2701.mp3) but not in the game",
      ],
    );
    assert.ok(bankIds('"a_b": 1, "c"').has("a_b"));
  });

  test("cue findings need the game's sound bank and feed the placeholder gate", () => {
    const none = project({ "src/core/park_defs.gd": "" });
    const game = project({
      "src/presentation/sfx_bank.gd": '"boss_arena_in" "boss_phase" "stinger_boss_defeated"',
    });
    try {
      assert.deepEqual(cueFindings(none), []);
      assert.equal(cueFindings(game).length, cueList().length - 3);
      const audio = scan(game).filter((f) => f.kind === "audio");
      assert.equal(audio.length, cueList().length - 3);
    } finally {
      rmSync(none, { recursive: true, force: true });
      rmSync(game, { recursive: true, force: true });
    }
  });

  test("a wrong project or music path never reads as a pass", () => {
    const empty = project({ "README.md": "" });
    try {
      const args = parseArgs([
        "--project",
        empty,
        "--music",
        path.join(empty, "nope"),
        "--cues-only",
      ]);
      assert.deepEqual(
        missingInputs(args, []).map((f) => f.what),
        ["no src/presentation/sfx_bank.gd; cues not checked", "music folder not found"],
      );
      assert.equal(missingInputs({ ...args, cuesOnly: false }, [{ clips: {} }]).length, 3);
      assert.notEqual(run(args).findings.length, 0);
    } finally {
      rmSync(empty, { recursive: true, force: true });
    }
  });

  test("parseEbur128 reads the summary, not the running lines", () => {
    const stderr =
      "[Parsed_ebur128_0] t: 1 M: -20 S: -20 I: -19.0 LUFS\nSummary:\n\n  Integrated loudness:\n    I:         -16.2 LUFS\n\n  True peak:\n    Peak:       -2.9 dBFS\n";
    assert.deepEqual(parseEbur128(stderr), { lufs: -16.2, truePeak: -2.9 });
    assert.deepEqual(parseEbur128("nothing"), { lufs: null, truePeak: null });
  });

  test("seamStep passes a whole-cycle loop and catches a wrap that clicks", () => {
    const loop = (frames, cut = frames) => {
      const s = new Float32Array(frames * 2);
      for (let f = 0; f < frames; f++)
        s[f * 2] = s[f * 2 + 1] = Math.sin((2 * Math.PI * f) / 48) * 0.5;
      return { s, cut };
    };
    const clean = loop(4800);
    assert.equal(seamStep(clean.s, 4800, 0).ok, true);
    const click = loop(4800 + 12);
    assert.equal(seamStep(click.s, 4812, 0).ok, false);
    assert.equal(seamStep(clean.s, 4800, 480).ok, true);
  });

  test("parseArgs takes repeated music folders, a loop pattern and --jobs", () => {
    const args = parseArgs([
      "--music",
      "a",
      "--music=b",
      "--loops",
      "seam",
      "--jobs=4",
      "--json",
      "--cues-only",
    ]);
    assert.deepEqual(args.music, [path.resolve("a"), path.resolve("b")]);
    assert.ok(args.loops.test("x-seam.wav"));
    assert.equal(args.jobs, 4);
    assert.equal(args.json && args.cuesOnly, true);
    assert.equal(parseArgs(["--jobs", "2"]).jobs, 2);
    assert.equal(parseArgs([]).jobs, defaultJobs());
    assert.ok(defaultJobs() >= 1 && defaultJobs() <= 16);
    assert.equal(resolveJobs(undefined), defaultJobs());
    assert.throws(() => parseArgs(["--jobs", "0"]));
    assert.throws(() => parseArgs(["--jobs=-2"]));
    assert.throws(() => parseArgs(["--jobs=1.5"]));
    assert.throws(() => parseArgs(["--jobs=abc"]));
    assert.throws(() => parseArgs(["--nope"]));
  });

  test("report lists each kind and never passes with findings", () => {
    assert.equal(report([]), "audio gate: PASS");
    const text = report([{ kind: "unchecked", where: "ffmpeg", what: "not found" }]);
    assert.match(text, /Not checked: 1/);
    assert.match(text, /FAIL/);
  });

  test(
    "judge measures loudness, true peak and seams through ffmpeg",
    { skip: !hasFfmpeg() && "no ffmpeg" },
    () => {
      const dir = project({
        "on-target-loop.wav": sineWav(48000 * 12, 0.158),
        "loud-click-loop.wav": sineWav(48000 * 12 + 12, 0.5),
      });
      try {
        const good = judge("on-target", decode(path.join(dir, "on-target-loop.wav")), 48000, {
          loop: true,
        });
        assert.deepEqual(good.found, []);
        assert.ok(Math.abs(good.row.lufs + 16) < 0.3, String(good.row.lufs));
        const bad = judge("loud", decode(path.join(dir, "loud-click-loop.wav")), 48000, {
          loop: true,
        });
        assert.deepEqual(bad.found.map((f) => f.kind).sort(), ["loudness", "seam"]);
      } finally {
        rmSync(dir, { recursive: true, force: true });
      }
    },
  );

  test("a clip whose length or loudness differs from its manifest is stale", () => {
    const t = { name: "spillway/calm", frames: 988672, measuredLufs: -16 };
    assert.deepEqual(staleAgainstManifest(t, 988672, -15.9), []);
    assert.deepEqual(
      staleAgainstManifest(t, 988673, -16).map((f) => f.kind),
      ["stale"],
    );
    assert.deepEqual(
      staleAgainstManifest(t, 988672, -14.2).map((f) => f.kind),
      ["stale"],
    );
    assert.deepEqual(
      staleAgainstManifest({ name: "old/calm", frames: null, measuredLufs: null }, 5, -3),
      [],
    );
  });

  test("STEMS.sha256 rejects a stale, an unlisted and a re-encoded stem and names each", () => {
    const dir = project({
      "spillway/calm.drums.ogg": "fresh drums",
      "spillway/calm.bass.ogg": "fresh bass",
      "spillway/calm.other.ogg": "fresh other",
    });
    const named = ["spillway/calm.drums.ogg", "spillway/calm.bass.ogg", "spillway/calm.other.ogg"];
    const list = path.join(dir, "STEMS.sha256");
    try {
      assert.equal(stemHashMismatches(list, dir, named), null, "no list is not a pass");
      assert.equal(writeStemHashes(list, dir, named), 3);
      assert.deepEqual(stemHashMismatches(list, dir, named), [], "the good pack passes");
      writeFileSync(path.join(dir, "spillway/calm.bass.ogg"), "an older mix under the same name");
      const bad = stemHashMismatches(list, dir, named);
      assert.deepEqual(
        bad.map((r) => r.file),
        ["spillway/calm.bass.ogg"],
        "the planted stale Ogg is named and nothing else",
      );
      assert.match(bad[0].why, /sha256 differs/);
      const unlisted = stemHashMismatches(list, dir, [...named, "spillway/build.drums.ogg"]);
      assert.deepEqual(
        unlisted.map((r) => r.file),
        ["spillway/calm.bass.ogg"],
        "a named file that is not on disk is not this check's finding",
      );
      writeFileSync(path.join(dir, "spillway/build.drums.ogg"), "new, never hashed");
      assert.ok(
        stemHashMismatches(list, dir, [...named, "spillway/build.drums.ogg"]).some(
          (r) => r.file === "spillway/build.drums.ogg" && /not listed/.test(r.why),
        ),
      );
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  const hasLibvorbis = () =>
    hasFfmpeg() &&
    /libvorbis/.test(String(spawnSync("ffmpeg", ["-hide_banner", "-encoders"]).stdout));

  test(
    "the gate flags a stale pack and an unhashed one, and passes the good pack",
    { skip: !hasLibvorbis() && "no ffmpeg with libvorbis" },
    async () => {
      const dir = mkdtempSync(path.join(os.tmpdir(), "audio-gate-stale-"));
      const music = path.join(dir, "assets/music_ace/zone");
      mkdirSync(music, { recursive: true });
      const tone = (file, seconds, level) =>
        execFileAsync("ffmpeg", [
          "-v",
          "error",
          "-y",
          "-f",
          "lavfi",
          "-i",
          `sine=frequency=440:duration=${seconds}:sample_rate=44100`,
          "-af",
          `volume=${level}`,
          "-ac",
          "2",
          "-c:a",
          "libvorbis",
          file,
        ]);
      try {
        await Promise.all(
          ["drums", "bass", "other"].map((stem) =>
            tone(path.join(music, `calm.${stem}.ogg`), 12, 0.02),
          ),
        );
        const manifest = {
          theme: "zone",
          rate: 44100,
          level_db: 0,
          stems: ["drums", "bass", "other"],
          clips: {
            calm: {
              files: { drums: "calm.drums.ogg", bass: "calm.bass.ogg", other: "calm.other.ogg" },
            },
          },
        };
        const write = (clip) =>
          writeFileSync(
            path.join(music, "manifest.json"),
            JSON.stringify({ ...manifest, clips: { calm: { ...manifest.clips.calm, ...clip } } }),
          );
        write({});
        const base = parseArgs(["--project", dir]);
        const staleKinds = (res) =>
          res.findings
            .filter((f) => f.kind === "stale" || f.where.endsWith("STEMS.sha256"))
            .map((f) => f.kind);
        const first = run(base);
        assert.deepEqual(staleKinds(first), ["unchecked"], "no hash list: unchecked, never a pass");
        writeStemHashes(
          path.join(dir, "assets/music_ace", "STEMS.sha256"),
          path.join(dir, "assets/music_ace"),
          ["zone/calm.drums.ogg", "zone/calm.bass.ogg", "zone/calm.other.ogg"],
        );
        const measured = first.rows[0].lufs;
        write({ measured: { lufs: measured } });
        assert.deepEqual(
          staleKinds(run(base)),
          [],
          "the good pack: hashes match, loudness matches its manifest",
        );
        write({ measured: { lufs: measured + 2 } });
        assert.deepEqual(
          staleKinds(run(base)),
          ["stale"],
          "a manifest cut from a louder mix flags the clip",
        );
        write({ measured: { lufs: measured } });
        await tone(path.join(music, "calm.bass.ogg"), 12, 0.02);
        assert.ok(
          staleKinds(run(base)).includes("stale"),
          "a re-encoded stem differs from the hash list",
        );
      } finally {
        rmSync(dir, { recursive: true, force: true });
      }
    },
  );

  function oggOf(granules, rate = 44100) {
    const page = (granule, body) => {
      const head = Buffer.alloc(27 + 1);
      head.write("OggS", 0, "latin1");
      head.writeBigInt64LE(BigInt(granule), 6);
      head[26] = 1;
      head[27] = body.length;
      return Buffer.concat([head, body]);
    };
    const id = Buffer.alloc(30);
    id.write("\x01vorbis", 0, "latin1");
    id[11] = 2;
    id.writeUInt32LE(rate, 12);
    return Buffer.concat([
      page(0, id),
      ...granules.map((g) => page(g, Buffer.from("OggS is not a page here"))),
    ]);
  }

  test("a packed Ogg stored in one-second pages is named, a short-paged one passes", () => {
    const long = oggOf([44100, 88200, 132300]);
    const short = oggOf(Array.from({ length: 150 }, (_, i) => (i + 1) * 882));
    assert.equal(oggLongestPage(long), 1);
    assert.equal(oggLongestPage(short), 0.02);
    assert.equal(oggLongestPage(Buffer.from("fresh drums")), null, "not an Ogg is not judged");
    assert.equal(
      oggLongestPage(long.subarray(0, 40)),
      null,
      "a file cut off inside its first page is not judged, and does not throw",
    );
    const manifest = (pack, files) => ({ dir: pack, clips: { calm: { files } } });
    const dir = project({
      "assets/music_ace/spillway/calm.drums.ogg": short,
      "assets/music_ace/spillway/calm.bass.ogg": long,
    });
    try {
      const found = pageFindings(dir, [
        manifest("spillway", {
          drums: "calm.drums.ogg",
          bass: "calm.bass.ogg",
          other: "calm.other.ogg",
        }),
      ]);
      assert.deepEqual(
        found.map((f) => [f.kind, f.where]),
        [["pages", "spillway/calm.bass.ogg"]],
        "the long-paged stem is named; the short one and the absent one are not",
      );
      assert.match(found[0].what, /repage\.py apply/);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  test(
    "measureGameAsync, measureFilesAsync and runAsync match sync metering bit-for-bit across workers",
    { skip: !hasFfmpeg() && "no ffmpeg" },
    async () => {
      const cleanLoop11s = sineWav(48000 * 11, 0.158, 1000, 48000);
      const dir = project({
        "src/presentation/sfx_bank.gd": "",
        "assets/music_ace/alpha/long_clean.a.wav": sineWav(48000 * 13, 0.08, 1000, 48000),
        "assets/music_ace/alpha/long_clean.b.wav": sineWav(48000 * 13, 0.078, 1000, 48000),
        "assets/music_ace/alpha/short_hot.wav": sineWav(48000 * 2, 0.99, 440, 48000),
        "assets/music_ace/alpha/loud_click.wav": sineWav(48000 * 12 + 12, 0.5, 1000, 48000),
        "assets/music_ace/beta/clean_loop.wav": cleanLoop11s,
        "assets/music_ace/beta/stale_len.wav": sineWav(48000 * 3, 0.158, 500, 48000),
        "loose/one-loop.wav": cleanLoop11s,
        "loose/two-click-loop.wav": sineWav(48000 * 2 + 12, 0.95, 1000, 48000),
        "loose/three-stinger.wav": sineWav(48000 * 1, 0.1, 440, 48000),
      });
      try {
        writeFileSync(
          path.join(dir, "assets/music_ace/alpha/manifest.json"),
          JSON.stringify({
            theme: "alpha",
            rate: 48000,
            level_db: 0,
            clips: {
              long_clean: {
                files: { a: "long_clean.a.wav", b: "long_clean.b.wav" },
                loop: true,
                sample_count: 48000 * 13,
              },
              short_hot: {
                files: { full: "short_hot.wav" },
                loop: false,
              },
              missing_one: {
                files: { full: "does_not_exist.wav" },
                loop: true,
              },
              loud_click: {
                files: { full: "loud_click.wav" },
                loop: true,
              },
            },
          }),
        );
        writeFileSync(
          path.join(dir, "assets/music_ace/beta/manifest.json"),
          JSON.stringify({
            theme: "beta",
            rate: 48000,
            level_db: 0,
            clips: {
              clean_loop: {
                files: { full: "clean_loop.wav" },
                loop: true,
                sample_count: 48000 * 11,
              },
              stale_len: {
                files: { full: "stale_len.wav" },
                loop: false,
                sample_count: 48000 * 3 + 7,
              },
              missing_two: {
                files: { full: "also_missing.wav" },
                loop: false,
              },
            },
          }),
        );

        const manifests = readManifests(dir);
        const looseFiles = [
          path.join(dir, "loose/one-loop.wav"),
          path.join(dir, "loose/two-click-loop.wav"),
          path.join(dir, "loose/three-stinger.wav"),
        ];
        const args = parseArgs(["--project", dir, "--music", path.join(dir, "loose"), "--jobs=4"]);

        const [syncGame, asyncGame4, asyncGame1, syncFiles, asyncFiles, syncRun, asyncRun, cli] =
          await Promise.all([
            callAudioGateInWorker("measureGame", [manifests]),
            measureGameAsync(manifests, { jobs: 4 }),
            callAudioGateInWorker("measureGameAsync", [manifests, { jobs: 1 }]),
            callAudioGateInWorker("measureFiles", [looseFiles, /loop/i]),
            measureFilesAsync(looseFiles, /loop/i, { jobs: 3 }),
            callAudioGateInWorker("run", [args]),
            runAsync(args),
            execFileAsync(
              process.execPath,
              [
                path.join(import.meta.dirname, "audio-gate.mjs"),
                "--project",
                dir,
                "--music",
                path.join(dir, "loose"),
                "--jobs=4",
                "--json",
              ],
              { encoding: "utf8" },
            ).then(
              (res) => ({ status: 0, stdout: res.stdout, stderr: res.stderr }),
              (err) => ({ status: err.code, stdout: err.stdout ?? "", stderr: err.stderr ?? "" }),
            ),
          ]);

        assert.deepEqual(asyncGame4, syncGame);
        assert.deepEqual(asyncGame1, syncGame);
        assert.deepEqual(
          asyncGame4.rows.map((r) => r.name),
          syncGame.rows.map((r) => r.name),
        );
        assert.ok(asyncGame4.found.some((f) => f.kind === "peak"));
        assert.ok(asyncGame4.found.some((f) => f.kind === "loudness"));
        assert.ok(asyncGame4.found.some((f) => f.kind === "seam"));
        assert.ok(asyncGame4.found.some((f) => f.kind === "stale"));
        assert.ok(asyncGame4.found.some((f) => f.kind === "unchecked"));

        assert.deepEqual(asyncFiles, syncFiles);
        assert.deepEqual(asyncRun, syncRun);

        assert.equal(cli.status, 1, cli.stderr);
        assert.deepEqual(JSON.parse(cli.stdout), {
          rows: syncRun.rows,
          findings: syncRun.findings,
        });
      } finally {
        rmSync(dir, { recursive: true, force: true });
      }
    },
  );

  async function countReadFileSync(fn) {
    const reads = [];
    const orig = fs.readFileSync;
    fs.readFileSync = (...args) => {
      reads.push(String(args[0]));
      return orig(...args);
    };
    syncBuiltinESMExports();
    try {
      const value = await fn();
      return { value, reads };
    } finally {
      fs.readFileSync = orig;
      syncBuiltinESMExports();
    }
  }

  test("run and runAsync keep [...hashFound, ...pageFound] order when files fail both checks", async () => {
    const shortA = oggOf([882, 1764, 2646]);
    const shortB = oggOf([882, 1764, 3000]);
    const longA = oggOf([44100, 88200]);
    const longB = oggOf([44100, 90000]);
    const longC = oggOf([44100, 92000]);
    const dir = project({
      "src/presentation/sfx_bank.gd": '"boss_phase"',
      "assets/music_ace/pack/a_ok.ogg": shortA,
      "assets/music_ace/pack/b_stale.ogg": shortA,
      "assets/music_ace/pack/c_long.ogg": longA,
      "assets/music_ace/pack/d_both.ogg": longA,
      "assets/music_ace/pack/e_unlisted_long.ogg": longC,
      "assets/music_ace/pack/f_stale.wav": Buffer.from("wav-before"),
      "assets/music_ace/pack/g_unlisted.wav": Buffer.from("wav-unlisted"),
      "assets/music_ace/pack/manifest.json": JSON.stringify({
        theme: "pack",
        rate: 44100,
        clips: {
          calm: {
            files: {
              a: "a_ok.ogg",
              b: "b_stale.ogg",
              c: "c_long.ogg",
              d: "d_both.ogg",
              e: "e_unlisted_long.ogg",
              f: "f_stale.wav",
              g: "g_unlisted.wav",
              h: "h_missing.ogg",
            },
          },
        },
      }),
    });
    try {
      const musicDir = path.join(dir, "assets/music_ace");
      writeStemHashes(path.join(musicDir, "STEMS.sha256"), musicDir, [
        "pack/a_ok.ogg",
        "pack/b_stale.ogg",
        "pack/c_long.ogg",
        "pack/d_both.ogg",
        "pack/f_stale.wav",
      ]);
      writeFileSync(path.join(musicDir, "pack/b_stale.ogg"), shortB);
      writeFileSync(path.join(musicDir, "pack/d_both.ogg"), longB);
      writeFileSync(path.join(musicDir, "pack/f_stale.wav"), Buffer.from("wav-after"));

      const manifests = readManifests(dir);
      const expected = [...hashFindings(dir, manifests), ...pageFindings(dir, manifests)];
      const args = parseArgs(["--project", dir]);
      const syncRes = run(args);
      const asyncRes = await runAsync(args);
      const stemOnly = (res) =>
        res.findings.filter((f) => f.kind === "stale" || f.kind === "pages");

      assert.deepEqual(stemOnly(syncRes), expected);
      assert.deepEqual(stemOnly(asyncRes), expected);
      assert.deepEqual(
        stemOnly(syncRes).map((f) => [f.kind, f.where]),
        [
          ["stale", "pack/b_stale.ogg"],
          ["stale", "pack/d_both.ogg"],
          ["stale", "pack/e_unlisted_long.ogg"],
          ["stale", "pack/f_stale.wav"],
          ["stale", "pack/g_unlisted.wav"],
          ["pages", "pack/c_long.ogg"],
          ["pages", "pack/d_both.ogg"],
          ["pages", "pack/e_unlisted_long.ogg"],
        ],
      );
      assert.deepEqual(asyncRes, syncRes);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  test("missing STEMS.sha256 still reports bad Ogg pages, and zero stems on disk stays clean", async () => {
    const noHash = project({
      "src/presentation/sfx_bank.gd": '"boss_phase"',
      "assets/music_ace/pack/bad.ogg": oggOf([44100, 88200]),
      "assets/music_ace/pack/good.ogg": oggOf([882, 1764]),
      "assets/music_ace/pack/manifest.json": JSON.stringify({
        theme: "pack",
        rate: 44100,
        clips: { calm: { files: { bad: "bad.ogg", good: "good.ogg", absent: "absent.ogg" } } },
      }),
    });
    const noStems = project({
      "src/presentation/sfx_bank.gd": '"boss_phase"',
      "assets/music_ace/pack/manifest.json": JSON.stringify({
        theme: "pack",
        rate: 44100,
        clips: { calm: { files: { drums: "calm.drums.ogg" } } },
      }),
    });
    try {
      const noHashManifests = readManifests(noHash);
      const noHashExpected = [
        ...hashFindings(noHash, noHashManifests),
        ...pageFindings(noHash, noHashManifests),
      ];
      const noHashArgs = parseArgs(["--project", noHash]);
      const noHashSync = run(noHashArgs);
      const noHashAsync = await runAsync(noHashArgs);
      const stemParts = (res) =>
        res.findings.filter((f) => f.where.endsWith("STEMS.sha256") || f.kind === "pages");

      assert.deepEqual(stemParts(noHashSync), noHashExpected);
      assert.deepEqual(stemParts(noHashAsync), noHashExpected);
      assert.deepEqual(
        stemParts(noHashSync).map((f) => f.kind),
        ["unchecked", "pages"],
      );

      const noStemsManifests = readManifests(noStems);
      assert.deepEqual(hashFindings(noStems, noStemsManifests), []);
      assert.deepEqual(pageFindings(noStems, noStemsManifests), []);
      const noStemsArgs = parseArgs(["--project", noStems]);
      const noStemsSync = run(noStemsArgs);
      const noStemsAsync = await runAsync(noStemsArgs);
      assert.deepEqual(
        noStemsSync.findings.filter(
          (f) => f.kind === "stale" || f.kind === "pages" || f.where.endsWith("STEMS.sha256"),
        ),
        [],
      );
      assert.deepEqual(noStemsAsync, noStemsSync);
    } finally {
      rmSync(noHash, { recursive: true, force: true });
      rmSync(noStems, { recursive: true, force: true });
    }
  });

  test("cueFindings reuses preloaded manifests identically to reading them from disk", async () => {
    const dir = project({
      "src/presentation/sfx_bank.gd": '"boss_arena_in" "boss_phase" "foreman_tell"',
      "assets/music_ace/brindle/manifest.json": JSON.stringify({
        theme: "brindle",
        clips: { calm: {} },
      }),
      "assets/music_ace/euro_waking_final/manifest.json": JSON.stringify({
        theme: "euro_waking_final",
        clips: { drive: {} },
      }),
    });
    try {
      const manifests = readManifests(dir);
      const delivered = ["/renders/mind-final-s2701.mp3"];
      assert.deepEqual(cueFindings(dir, [], manifests), cueFindings(dir));
      assert.deepEqual(cueFindings(dir, delivered, manifests), cueFindings(dir, delivered));

      const withPreloaded = await countReadFileSync(() => cueFindings(dir, delivered, manifests));
      const withoutPreloaded = await countReadFileSync(() => cueFindings(dir, delivered));
      assert.equal(withPreloaded.reads.filter((p) => p.endsWith("manifest.json")).length, 0);
      assert.equal(withoutPreloaded.reads.filter((p) => p.endsWith("manifest.json")).length, 2);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  test("run and runAsync read each manifest once and each Ogg stem once", async () => {
    const short = oggOf([882, 1764, 2646]);
    const dir = project({
      "src/presentation/sfx_bank.gd": '"boss_phase"',
      "assets/music_ace/t1/calm.drums.ogg": short,
      "assets/music_ace/t1/calm.bass.ogg": short,
      "assets/music_ace/t1/manifest.json": JSON.stringify({
        theme: "t1",
        rate: 44100,
        clips: {
          calm: { files: { drums: "calm.drums.ogg", bass: "calm.bass.ogg", absent: "absent.ogg" } },
        },
      }),
      "assets/music_ace/t2/calm.drums.ogg": short,
      "assets/music_ace/t2/calm.bass.ogg": short,
      "assets/music_ace/t2/manifest.json": JSON.stringify({
        theme: "t2",
        rate: 44100,
        clips: {
          calm: { files: { drums: "calm.drums.ogg", bass: "calm.bass.ogg", absent: "absent.ogg" } },
        },
      }),
      "assets/music_ace/t3/calm.drums.ogg": short,
      "assets/music_ace/t3/calm.unlisted.ogg": short,
      "assets/music_ace/t3/calm.unlisted.wav": Buffer.from("RIFF"),
      "assets/music_ace/t3/manifest.json": JSON.stringify({
        theme: "t3",
        rate: 44100,
        clips: {
          calm: {
            files: {
              drums: "calm.drums.ogg",
              unlistedOgg: "calm.unlisted.ogg",
              unlistedWav: "calm.unlisted.wav",
              absent: "absent.ogg",
            },
          },
        },
      }),
    });
    try {
      const musicDir = path.join(dir, "assets/music_ace");
      writeStemHashes(path.join(musicDir, "STEMS.sha256"), musicDir, [
        "t1/calm.drums.ogg",
        "t1/calm.bass.ogg",
        "t2/calm.drums.ogg",
        "t2/calm.bass.ogg",
        "t3/calm.drums.ogg",
      ]);
      const args = parseArgs(["--project", dir]);
      const cuesArgs = parseArgs(["--project", dir, "--cues-only"]);

      const syncRes = await countReadFileSync(() => run(args));
      const asyncRes = await countReadFileSync(() => runAsync(args));
      const cuesRes = await countReadFileSync(() => run(cuesArgs));

      for (const res of [syncRes, asyncRes]) {
        assert.equal(res.reads.filter((p) => p.endsWith("manifest.json")).length, 3);
        assert.equal(res.reads.filter((p) => p.endsWith(".ogg")).length, 6);
        assert.equal(res.reads.filter((p) => p.endsWith(".wav")).length, 0);
      }
      assert.equal(cuesRes.reads.filter((p) => p.endsWith("manifest.json")).length, 3);
      assert.equal(cuesRes.reads.filter((p) => p.endsWith(".ogg")).length, 0);
      assert.deepEqual(asyncRes.value, syncRes.value);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
}
