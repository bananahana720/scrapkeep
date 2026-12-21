#!/usr/bin/env node
// Whole-run audio journey gate:
// Checks a full recorded run (.mp4/.m4a/.wav/.ogg) as one continuous listening journey:
//   1. No unplanned silence > MAX_SILENCE_S (1.5 s) below SILENCE_DB (-48 dBFS) after audio starts.
//   2. Each boss section has real dynamic rise and fall (p95 - p10 >= MIN_BOSS_RANGE_DB across 2 s windows).
//   3. The ending is NOT the quietest active section of the run (mean >= min_roam - 0.5 dB).
//
// Usage:
//   node scripts/audio-journey-gate.mjs --input run.m4a [--timeline timeline.json] [--ffmpeg /path/to/ffmpeg]
//   node scripts/audio-journey-gate.mjs --self-test

import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { isMain, parseCliArgs } from "./lib/cli.mjs";

export const SILENCE_DB = -48.0;
export const MAX_SILENCE_S = 1.5;
export const SILENCE_WIN_S = 0.1;
export const BOSS_WIN_S = 2.0;
export const MIN_BOSS_RANGE_DB = 3.0;
export const ENDING_FLOOR_SLACK_DB = 0.5;
export const ANALYSIS_RATE = 8000;

function findFfmpeg(override) {
  if (override) return override;
  for (const cand of ["/opt/homebrew/bin/ffmpeg", "/usr/bin/ffmpeg", "ffmpeg"]) {
    const res = spawnSync(cand, ["-version"], { encoding: "utf8" });
    if (res.status === 0) return cand;
  }
  throw new Error("ffmpeg not found");
}

function rmsDb(samples, start, end) {
  const n = Math.max(0, end - start);
  if (n === 0) return -120.0;
  let sum = 0.0;
  for (let i = start; i < end; i++) {
    const s = samples[i];
    sum += s * s;
  }
  const rms = Math.sqrt(sum / n);
  return rms <= 1e-6 ? -120.0 : 20.0 * Math.log10(rms);
}

function percentile(sorted, p) {
  if (sorted.length === 0) return -120.0;
  const idx = Math.min(sorted.length - 1, Math.max(0, Math.round(p * (sorted.length - 1))));
  return sorted[idx];
}

export function decodeMonoFloat(inputPath, ffmpegPath) {
  const ff = findFfmpeg(ffmpegPath);
  const res = spawnSync(
    ff,
    [
      "-v",
      "error",
      "-i",
      inputPath,
      "-vn",
      "-ac",
      "1",
      "-ar",
      String(ANALYSIS_RATE),
      "-f",
      "f32le",
      "pipe:1",
    ],
    { maxBuffer: 256 * 1024 * 1024 },
  );
  if (res.status !== 0) {
    throw new Error(`ffmpeg decode failed: ${(res.stderr || "").toString().trim()}`);
  }
  const buf = res.stdout;
  return new Float32Array(buf.buffer, buf.byteOffset, Math.floor(buf.byteLength / 4));
}

export function analyzeJourney(samples, rate = ANALYSIS_RATE, timeline = []) {
  const failures = [];
  const winLen = Math.max(1, Math.round(SILENCE_WIN_S * rate));
  const totalWins = Math.floor(samples.length / winLen);
  let firstActive = -1;
  let lastActive = -1;
  for (let i = 0; i < totalWins; i++) {
    const db = rmsDb(samples, i * winLen, (i + 1) * winLen);
    if (db > SILENCE_DB) {
      if (firstActive < 0) firstActive = i;
      lastActive = i;
    }
  }
  const silences = [];
  if (firstActive >= 0) {
    let runStart = -1;
    for (let i = firstActive; i <= lastActive; i++) {
      const db = rmsDb(samples, i * winLen, (i + 1) * winLen);
      if (db <= SILENCE_DB) {
        if (runStart < 0) runStart = i;
      } else if (runStart >= 0) {
        const dur = (i - runStart) * SILENCE_WIN_S;
        if (dur > MAX_SILENCE_S) {
          silences.push({
            start: +(runStart * SILENCE_WIN_S).toFixed(2),
            end: +(i * SILENCE_WIN_S).toFixed(2),
            duration: +dur.toFixed(2),
          });
        }
        runStart = -1;
      }
    }
  }
  for (const s of silences) {
    failures.push({
      code: "silence_gap",
      detail: `unplanned silence ${s.start}s-${s.end}s (${s.duration}s > ${MAX_SILENCE_S}s)`,
    });
  }

  const sectionStats = [];
  for (const sec of timeline) {
    const sIdx = Math.max(0, Math.round(sec.start * rate));
    const eIdx = Math.min(samples.length, Math.round(sec.end * rate));
    const meanDb = rmsDb(samples, sIdx, eIdx);
    const bWin = Math.max(1, Math.round(BOSS_WIN_S * rate));
    const winDbs = [];
    for (let p = sIdx; p + bWin <= eIdx; p += bWin) {
      winDbs.push(rmsDb(samples, p, p + bWin));
    }
    if (winDbs.length === 0) winDbs.push(meanDb);
    winDbs.sort((a, b) => a - b);
    const rangeDb = percentile(winDbs, 0.95) - percentile(winDbs, 0.1);
    sectionStats.push({
      name: sec.name,
      kind: sec.kind || "park",
      start: sec.start,
      end: sec.end,
      meanDb: +meanDb.toFixed(2),
      rangeDb: +rangeDb.toFixed(2),
    });
    if (sec.kind === "boss" && rangeDb < MIN_BOSS_RANGE_DB) {
      failures.push({
        code: "flat_boss",
        detail: `boss '${sec.name}' dynamic range ${rangeDb.toFixed(2)} dB < ${MIN_BOSS_RANGE_DB} dB`,
      });
    }
  }

  const parks = sectionStats.filter((s) => s.kind === "park");
  const active = sectionStats.filter((s) => s.kind !== "title");
  const ending = sectionStats.find((s) => s.kind === "ending");
  if (ending && parks.length > 0) {
    const minPark = Math.min(...parks.map((p) => p.meanDb));
    const minAll = Math.min(...active.map((a) => a.meanDb));
    if (
      ending.meanDb < minPark - ENDING_FLOOR_SLACK_DB ||
      (active.length > 1 && ending.meanDb <= minAll)
    ) {
      failures.push({
        code: "quiet_ending",
        detail: `ending mean ${ending.meanDb.toFixed(2)} dB is quietest (min park ${minPark.toFixed(2)} dB, min active ${minAll.toFixed(2)} dB)`,
      });
    }
  }

  return {
    ok: failures.length === 0,
    durationS: +(samples.length / rate).toFixed(2),
    leadingSilenceS:
      firstActive >= 0
        ? +(firstActive * SILENCE_WIN_S).toFixed(2)
        : +(samples.length / rate).toFixed(2),
    silences,
    sections: sectionStats,
    failures,
  };
}

function makeTone(rate, startS, endS, amp, freq = 220) {
  const out = new Float32Array(Math.round((endS - startS) * rate));
  for (let i = 0; i < out.length; i++) {
    out[i] = amp * Math.sin((2 * Math.PI * freq * i) / rate);
  }
  return out;
}

function concat(chunks) {
  const total = chunks.reduce((a, c) => a + c.length, 0);
  const out = new Float32Array(total);
  let off = 0;
  for (const c of chunks) {
    out.set(c, off);
    off += c.length;
  }
  return out;
}

function makeCleanFixture() {
  const rate = 4000;
  const park1 = makeTone(rate, 0, 6, 0.12, 196);
  const bossLow = makeTone(rate, 0, 4, 0.09, 110);
  const bossHigh = makeTone(rate, 0, 6, 0.28, 164.8);
  const park2 = makeTone(rate, 0, 6, 0.13, 220);
  const ending = makeTone(rate, 0, 6, 0.22, 261.6);
  const timeline = [
    { name: "park_1", kind: "park", start: 0, end: 6 },
    { name: "boss_1", kind: "boss", start: 6, end: 16 },
    { name: "park_2", kind: "park", start: 16, end: 22 },
    { name: "ending", kind: "ending", start: 22, end: 28 },
  ];
  return { rate, samples: concat([park1, bossLow, bossHigh, park2, ending]), timeline };
}

export function runSelfTest() {
  const base = makeCleanFixture();
  const clean = analyzeJourney(base.samples, base.rate, base.timeline);
  if (!clean.ok) {
    throw new Error(`clean fixture unexpectedly failed: ${JSON.stringify(clean.failures)}`);
  }

  // Planted fault 1: 2.0 s silence mid-run
  const gap = base.samples.slice();
  gap.fill(0, Math.round(5 * base.rate), Math.round(7 * base.rate));
  const rGap = analyzeJourney(gap, base.rate, base.timeline);
  if (!rGap.failures.some((f) => f.code === "silence_gap")) {
    throw new Error("planted fault silence_gap was not caught");
  }

  // Planted fault 2: flat-loudness boss section
  const flat = base.samples.slice();
  const flatBoss = makeTone(base.rate, 6, 16, 0.2, 146.8);
  flat.set(flatBoss, Math.round(6 * base.rate));
  const rFlat = analyzeJourney(flat, base.rate, base.timeline);
  if (!rFlat.failures.some((f) => f.code === "flat_boss")) {
    throw new Error("planted fault flat_boss was not caught");
  }

  // Planted fault 3: quiet ending
  const quiet = base.samples.slice();
  const qEnd = makeTone(base.rate, 22, 28, 0.05, 261.6);
  quiet.set(qEnd, Math.round(22 * base.rate));
  const rQuiet = analyzeJourney(quiet, base.rate, base.timeline);
  if (!rQuiet.failures.some((f) => f.code === "quiet_ending")) {
    throw new Error("planted fault quiet_ending was not caught");
  }

  return {
    ok: true,
    clean,
    plantedFaults: ["silence_gap", "flat_boss", "quiet_ending"],
  };
}

if (isMain(import.meta.url)) {
  const { values } = parseCliArgs(process.argv.slice(2), {
    values: ["input", "timeline", "ffmpeg"],
    flags: ["self-test"],
  });
  if (values["self-test"]) {
    const out = runSelfTest();
    console.log(JSON.stringify(out, null, 2));
    process.exit(0);
  }
  const input = String(values.input || "");
  if (!input || !existsSync(input)) {
    console.error(
      "usage: node scripts/audio-journey-gate.mjs --input <audio-or-video> [--timeline <json>] | --self-test",
    );
    process.exit(2);
  }
  const timelinePath = values.timeline ? String(values.timeline) : "";
  const timeline = timelinePath ? JSON.parse(readFileSync(timelinePath, "utf8")) : [];
  const samples = decodeMonoFloat(input, values.ffmpeg ? String(values.ffmpeg) : "");
  const report = analyzeJourney(samples, ANALYSIS_RATE, timeline);
  console.log(JSON.stringify(report, null, 2));
  process.exit(report.ok ? 0 : 1);
}
