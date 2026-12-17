import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import {
  appendLedgerRows,
  buildReproCommand,
  dedupeFindings,
  ingestSitting,
  parseArgs,
  parseCrashHarvest,
  parseNotesNdjson,
  parseVerdicts,
  toLedgerRows,
} from "./ingest-sitting.mjs";
import { checkLedger, COLUMNS, parseLedger, PRINCIPLES } from "./ui-audit.mjs";

const SCRIPT = fileURLToPath(new URL("./ingest-sitting.mjs", import.meta.url));
const REAL_PRINCIPLES = JSON.parse(readFileSync(PRINCIPLES, "utf8")).principles;

test("parseNotesNdjson extracts marks, >=25ms hitch bursts, PlayWatch faults, and skips noise/malformed lines", () => {
  const ndjson = [
    JSON.stringify({ kind: "start", t: 0, utc: "2026-12-15T01:00:00Z", seed: 42, pilot: "sable" }),
    JSON.stringify({ kind: "objective", t: 3, stage: 1, words: "Break the Warden" }),
    JSON.stringify({
      kind: "hitch",
      t: 10.2,
      stage: 2,
      flow: "stage",
      at: [14.23, 2.0, -31.89],
      frames: 1,
      worst_ms: 21.0,
      total_ms: 21.0,
    }),
    JSON.stringify({
      kind: "hitch",
      t: 14.5,
      stage: 2,
      flow: "stage",
      at: [14.23, 2.0, -31.89],
      frames: 3,
      worst_ms: 64.5,
      total_ms: 142.0,
    }),
    JSON.stringify({
      kind: "mark",
      n: 1,
      t: 22.1,
      stage: 2,
      flow: "boss",
      at: [5.0, 1.0, -12.4],
      words: "Make him hit walls",
      fps: 58,
    }),
    JSON.stringify({
      kind: "stuck",
      t: 31.0,
      stage: 4,
      flow: "stage",
      at: [-88.5, 0.2, 42.1],
    }),
    "{not-valid-json",
    JSON.stringify({ kind: "end", t: 50.0, marks: 1, hitches: 1 }),
  ].join("\n");

  const parsed = parseNotesNdjson(ndjson, { source: "notes-20261215.ndjson" });
  assert.equal(parsed.malformed, 1);
  assert.equal(parsed.items.length, 3);

  const hitch = parsed.items.find((i) => i.kind === "hitch");
  assert.equal(hitch.severity, "blocker");
  assert.equal(hitch.stage, 2);
  assert.equal(hitch.seed, 42);
  assert.equal(hitch.pilot, "sable");
  assert.deepEqual(hitch.at, [14.2, 2.0, -31.9]);
  assert.equal(hitch.worstMs, 64.5);

  const mark = parsed.items.find((i) => i.kind === "mark");
  assert.equal(mark.boss, true);
  assert.equal(mark.stage, 2);
  assert.match(mark.finding, /Player F8 mark #1/);
  assert.match(mark.finding, /Make him hit walls/);

  const stuck = parsed.items.find((i) => i.kind === "stuck");
  assert.equal(stuck.class, "traversal-stuck");
  assert.equal(stuck.stage, 4);
});

test("parseVerdicts extracts notyet blockers, fixes notes, vetoes, and ignores clean accepts", () => {
  const verdicts = {
    schema: "scrapkeep-sitting-kit/1",
    savedAt: "2026-12-15T03:10:00Z",
    build: { short: "17087a13" },
    areas: {
      "core-feel": { verdict: "accept", note: "", vetos: {} },
      clarity: {
        verdict: "fixes",
        note: "Stage 2 flume HUD overlaps reticle with kest\nFont too small on seed 99",
        vetos: {},
      },
      "wardens-bosses": {
        verdict: "notyet",
        note: "Brindle phase 3 charge clips arena wall",
        vetos: { abc123: "veto", def456: "keep" },
      },
      stability: {
        verdict: "notyet",
        note: "",
        vetos: {},
      },
    },
  };

  const { items } = parseVerdicts(verdicts, { source: "verdicts.json" });
  assert.equal(items.length, 5);

  const clarityItems = items.filter((i) => i.class === "sitting-clarity");
  assert.equal(clarityItems.length, 2);
  assert.equal(clarityItems[0].stage, 2);
  assert.equal(clarityItems[0].pilot, "kest");
  assert.equal(clarityItems[1].seed, 99);
  assert.equal(clarityItems[0].severity, "major");

  const brindle = items.find((i) => i.finding.includes("Brindle"));
  assert.equal(brindle.severity, "blocker");
  assert.equal(brindle.boss, true);
  assert.equal(brindle.stage, 2);

  const veto = items.find((i) => i.kind === "verdict-veto");
  assert.ok(veto);
  assert.equal(veto.severity, "minor");

  const emptyNotYet = items.find((i) => i.class === "sitting-stability");
  assert.equal(emptyNotYet.severity, "blocker");
  assert.match(emptyNotYet.finding, /marked notyet/);
});

test("parseCrashHarvest extracts blocker crashes and major script errors with pilot and seed", () => {
  const harvestJson = {
    tool: "crash-harvest",
    commit: "17087a13c",
    started: "2026-12-15T02:00:00Z",
    findings: [
      {
        severity: "blocker",
        area: "stability",
        key: "crash:res://src/combat/boss.gd:88:Program crashed with signal 11",
        title: "Crash at res://src/combat/boss.gd:88: Program crashed with signal 11 on Brindle",
        signature: {
          kind: "crash",
          where: "res://src/combat/boss.gd:88",
          message: "Program crashed with signal 11",
        },
        count: 2,
        runs: [{ id: "greedy-rivet-77", pilot: "rivet", seed: 77 }],
      },
      {
        severity: "major",
        area: "stability",
        key: "script:res://src/ui/hud.gd:41:Nil access",
        title: "Script error at res://src/ui/hud.gd:41: Nil access",
        signature: {
          kind: "script",
          where: "res://src/ui/hud.gd:41",
          message: "Nil access",
        },
        count: 1,
        runs: [{ id: "run-1", pilot: null, seed: null }],
      },
    ],
  };

  const { items } = parseCrashHarvest(harvestJson, { source: "findings.json" });
  assert.equal(items.length, 2);
  assert.equal(items[0].class, "engine-crash");
  assert.equal(items[0].severity, "blocker");
  assert.equal(items[0].pilot, "rivet");
  assert.equal(items[0].seed, 77);
  assert.equal(items[0].boss, true);
  assert.equal(items[1].class, "script-error");
  assert.equal(items[1].severity, "major");
});

test("dedupeFindings collapses by (stage, class, kind), keeps worst severity/hitch, and buildReproCommand emits valid dev:console commands", () => {
  const dupes = [
    {
      source: "a.ndjson:2",
      origin: "notes",
      kind: "hitch",
      class: "frame-hitch",
      principle: "P5",
      severity: "major",
      stage: 2,
      flow: "stage",
      boss: false,
      at: [10.0, 1.0, -20.0],
      seed: 17,
      pilot: "sable",
      where: "stage 2 stage",
      finding: "Frame hitch burst: worst 32.0 ms",
      evidence: "a.ndjson:2 t=5s",
      worstMs: 32.0,
      totalMs: 60.0,
      frames: 2,
    },
    {
      source: "a.ndjson:9",
      origin: "notes",
      kind: "hitch",
      class: "frame-hitch",
      principle: "P5",
      severity: "blocker",
      stage: 2,
      flow: "stage",
      boss: false,
      at: [42.5, 3.0, -88.2],
      seed: 17,
      pilot: "sable",
      where: "stage 2 stage",
      finding: "Frame hitch burst: worst 78.4 ms",
      evidence: "a.ndjson:9 t=19s",
      worstMs: 78.4,
      totalMs: 140.0,
      frames: 4,
    },
    {
      source: "a.ndjson:12",
      origin: "notes",
      kind: "hitch",
      class: "frame-hitch",
      principle: "P5",
      severity: "major",
      stage: 3,
      flow: "boss",
      boss: true,
      at: [1.0, 0.0, 2.0],
      seed: null,
      pilot: null,
      where: "stage 3 boss",
      finding: "Frame hitch burst: worst 30.0 ms",
      evidence: "a.ndjson:12 t=45s",
      worstMs: 30.0,
      totalMs: 30.0,
      frames: 1,
    },
  ];

  const deduped = dedupeFindings(dupes);
  assert.equal(deduped.length, 2);
  assert.equal(deduped[0].stage, 2);
  assert.equal(deduped[0].occurrences, 2);
  assert.equal(deduped[0].severity, "blocker");
  assert.equal(deduped[0].worstMs, 78.4);
  assert.equal(deduped[0].frames, 6);
  assert.deepEqual(deduped[0].at, [42.5, 3.0, -88.2]);

  const reproStage2 = buildReproCommand(deduped[0]);
  assert.equal(
    reproStage2,
    'npm run dev:console -- run --seed 17 "calm on; seed 17; pilot sable; wait 60; pick 1; stage 2; wait 30; warp 42.5 -88.2; wait 15; inspect perf 15; assert finite; quit"',
  );

  const reproBoss = buildReproCommand(deduped[1]);
  assert.match(
    reproBoss,
    /pilot 1; wait 60; pick 1; stage 3; wait 30; boss; wait 30; warp 1\.0 2\.0/,
  );
});

test("toLedgerRows and appendLedgerRows preserve existing rows, stay idempotent, and satisfy ui-audit checkLedger", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "ingest-sitting-ledger-"));
  try {
    const ledgerPath = path.join(dir, "UI-FINDINGS.tsv");
    const existingLine =
      "UF-07\tP2\tclose-colours\tsrc/ui/gauge.gd\tWelded health segment\tcolour_cvd_test.gd\tfixed\tcolour_cvd_test.gd\t2026-11-14";
    writeFileSync(ledgerPath, `${COLUMNS.join("\t")}\n${existingLine}\n`, "utf8");

    const findings = [
      {
        principle: "P5",
        class: "frame-hitch",
        where: "stage 2 stage at (42.5, 3.0, -88.2)",
        finding: "Frame hitch burst\twith\nnewlines",
        evidence: "notes.ndjson:9 t=19s",
      },
      {
        principle: "P10",
        class: "sitting-clarity",
        where: "sitting-kit:clarity stage 2",
        finding: "HUD overlaps reticle",
        evidence: "build 17087a13 sitting-kit clarity (fixes)",
      },
    ];

    const existingRows = parseLedger(readFileSync(ledgerPath, "utf8"));
    const first = toLedgerRows(findings, { existingRows, today: "2026-12-15" });
    assert.equal(first.appended.length, 2);
    assert.equal(first.appended[0].id, "UF-08");
    assert.equal(first.appended[1].id, "UF-09");
    assert.doesNotMatch(first.appended[0].finding, /[\t\n]/);

    const dry = appendLedgerRows(ledgerPath, first.appended, { dryRun: true });
    assert.equal(dry.dryRun, true);
    assert.equal(dry.appendedCount, 2);
    assert.equal(parseLedger(readFileSync(ledgerPath, "utf8")).length, 1);

    const written = appendLedgerRows(ledgerPath, first.appended, { dryRun: false });
    assert.equal(written.appendedCount, 2);
    assert.equal(written.totalAfter, 3);

    const reloaded = parseLedger(readFileSync(ledgerPath, "utf8"));
    assert.equal(reloaded.length, 3);
    assert.equal(reloaded[0].id, "UF-07");
    assert.equal(reloaded[1].id, "UF-08");
    assert.equal(reloaded[2].id, "UF-09");

    const uiErrors = checkLedger(reloaded, REAL_PRINCIPLES, {
      test: () => true,
      capture: () => true,
      lint: () => true,
      read: () => "",
    });
    assert.deepEqual(uiErrors, []);

    const second = toLedgerRows(findings, { existingRows: reloaded, today: "2026-12-15" });
    assert.equal(second.appended.length, 0);
    assert.equal(second.skipped.length, 2);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("CLI cold-start handles --help, fixture directory ingestion, --dry-run, and --write-ledger", () => {
  const help = spawnSync(process.execPath, [SCRIPT, "--help"], { encoding: "utf8" });
  assert.equal(help.status, 0, help.stderr);
  assert.match(help.stdout, /Usage: node scripts\/ingest-sitting\.mjs/);
  assert.match(help.stdout, /--write-ledger/);

  const bad = spawnSync(process.execPath, [SCRIPT], { encoding: "utf8" });
  assert.equal(bad.status, 2);
  assert.match(bad.stderr, /pass at least one of --notes/);

  const dir = mkdtempSync(path.join(os.tmpdir(), "ingest-sitting-cli-"));
  try {
    const notesDir = path.join(dir, "notes");
    mkdirSync(notesDir, { recursive: true });
    writeFileSync(
      path.join(notesDir, "notes-20261215.ndjson"),
      [
        JSON.stringify({ kind: "start", t: 0, seed: 11, pilot: "tarn" }),
        JSON.stringify({
          kind: "hitch",
          t: 4.5,
          stage: 1,
          flow: "stage",
          at: [12.0, 1.0, 24.5],
          frames: 2,
          worst_ms: 48.0,
          total_ms: 82.0,
        }),
        JSON.stringify({
          kind: "mark",
          n: 1,
          t: 9.0,
          stage: 1,
          flow: "stage",
          at: [15.5, 1.0, 26.0],
          words: "Follow the water road",
          fps: 60,
        }),
      ].join("\n") + "\n",
      "utf8",
    );
    const verdictsPath = path.join(dir, "verdicts.json");
    writeFileSync(
      verdictsPath,
      JSON.stringify({
        schema: "scrapkeep-sitting-kit/1",
        savedAt: "2026-12-15T05:00:00Z",
        build: { short: "17087a13" },
        areas: {
          clarity: { verdict: "fixes", note: "Reticle clips prompt on stage 1", vetos: {} },
        },
      }),
      "utf8",
    );
    const crashesPath = path.join(dir, "findings.json");
    writeFileSync(
      crashesPath,
      JSON.stringify({
        tool: "crash-harvest",
        commit: "17087a13",
        findings: [
          {
            severity: "blocker",
            area: "stability",
            key: "crash:res://src/game.gd:10:Program crashed with signal 11",
            title: "Crash at res://src/game.gd:10: Program crashed with signal 11",
            signature: {
              kind: "crash",
              where: "res://src/game.gd:10",
              message: "Program crashed with signal 11",
            },
            count: 1,
            runs: [{ id: "greedy-sable-7", pilot: "sable", seed: 7 }],
          },
        ],
      }),
      "utf8",
    );
    const ledgerPath = path.join(dir, "UI-FINDINGS.tsv");
    writeFileSync(
      ledgerPath,
      `${COLUMNS.join("\t")}\nUF-01\tP4\tsmall-text\tsrc/ui/ui_tokens.gd\tFloor 15px\tui_text_floor_test.gd\tfixed\tui_text_floor_test.gd\t2026-11-13\n`,
      "utf8",
    );

    const dryRun = spawnSync(
      process.execPath,
      [
        SCRIPT,
        "--notes",
        notesDir,
        "--verdicts",
        verdictsPath,
        "--crashes",
        crashesPath,
        "--ledger",
        ledgerPath,
        "--dry-run",
        "--today",
        "2026-12-15",
        "--json",
      ],
      { encoding: "utf8" },
    );
    assert.equal(dryRun.status, 0, dryRun.stderr);
    const parsedDry = JSON.parse(dryRun.stdout);
    assert.equal(parsedDry.dedupedCount, 4);
    assert.equal(parsedDry.ledger.dryRun, true);
    assert.equal(parsedDry.ledger.appendedCount, 4);
    assert.equal(parseLedger(readFileSync(ledgerPath, "utf8")).length, 1);

    const writeRun = spawnSync(
      process.execPath,
      [
        SCRIPT,
        "--notes",
        notesDir,
        "--verdicts",
        verdictsPath,
        "--crashes",
        crashesPath,
        "--ledger",
        ledgerPath,
        "--write-ledger",
        "--today",
        "2026-12-15",
      ],
      { encoding: "utf8" },
    );
    assert.equal(writeRun.status, 0, writeRun.stderr);
    assert.match(writeRun.stdout, /repro: npm run dev:console -- run/);
    assert.match(writeRun.stdout, /ledger \(wrote\): 4 row\(s\)/);

    const rowsAfter = parseLedger(readFileSync(ledgerPath, "utf8"));
    assert.equal(rowsAfter.length, 5);
    assert.equal(rowsAfter[0].id, "UF-01");
    assert.equal(rowsAfter[1].id, "UF-02");
    assert.equal(rowsAfter[4].id, "UF-05");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("parseArgs validates flags and ingestSitting handles missing inputs cleanly", () => {
  assert.throws(() => parseArgs(["--bogus"]), /unknown argument/);
  assert.throws(() => parseArgs(["--hitch-ms", "0", "--notes", "x"]), /--hitch-ms must be > 0/);
  assert.throws(() => parseArgs(["--today", "not-a-date", "--notes", "x"]), /YYYY-MM-DD/);

  const res = ingestSitting({ notesInputs: ["/nonexistent/sitting-notes-missing.ndjson"] });
  assert.equal(res.dedupedCount, 0);
  assert.equal(res.stats.missingInputs.length, 1);
});
