import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  ALPHA_PARKS,
  ROWS_FILE,
  SITTING_AREAS,
  alphaPlaceholders,
  evaluate,
  overallStatus,
  parseArgs,
  passed,
  renderTable,
} from "./alpha-bands.mjs";

const SCRIPT_FILE = path.join(path.dirname(fileURLToPath(import.meta.url)), "alpha-bands.mjs");

const SPEC = JSON.parse(readFileSync(ROWS_FILE, "utf8"));
const HEAD = "0123456789abcdef0123456789abcdef01234567";
const row = (rows, id) => rows.find((r) => r.id === id);

function makeRun(policy, seed, { routed = true, kills = 45 } = {}) {
  return {
    bot: {
      run_id: `alpha-${policy}-${seed}`,
      policy,
      seed,
      outcome: routed ? "stages_done" : "stalled",
      boss: routed ? { entered_run_s: 1200, defeated_s: 110 } : null,
      bosses: routed
        ? [
            { id: "brindle", defeated_s: 95 },
            { id: "waking", defeated_s: 105 },
            { id: "mind", defeated_s: 110 },
          ]
        : [],
    },
    log: {
      run_id: `alpha-${policy}-${seed}`,
      tallies: { kills },
    },
  };
}

const makeSeeds = (policy, opts) => [1, 2, 3, 4, 5, 6, 7, 8].map((s) => makeRun(policy, s, opts));

function bandColumns(cell) {
  const bands = SPEC.rows.find((r) => r.id === "alpha-difficulty-bands").targets?.[cell] ?? {};
  return Object.fromEntries(
    Object.entries(bands).map(([col, t]) => [
      col,
      {
        rate:
          t.min != null && t.max != null ? (t.min + t.max) / 2 : t.max != null ? t.max / 2 : t.min,
      },
    ]),
  );
}

function finished() {
  return {
    runs: [...makeSeeds("skipper"), ...makeSeeds("completionist")],
    findings: [],
    playFindings: { rows: [], problems: [] },
    ledger: { rows: [], problems: [] },
    today: "2026-12-01",
    sitting: true,
    head: HEAD,
    frames: Object.fromEntries(
      SPEC.frame_scenes.map((s) => [
        s,
        { pass: true, p99_ms: 14.2, over_hitch: 0, budget: { hitch_ms: 33 } },
      ]),
    ),
    challenge: {
      commit: HEAD,
      table: SPEC.challenge_cells.map((cell) => ({
        cell,
        columns: { expert: { ok: true }, ...bandColumns(cell) },
      })),
    },
    receipts: Object.fromEntries(
      SPEC.rows
        .filter((r) => r.source === "receipt")
        .map((r) => [r.id, { head: HEAD, pass: true, measured: "ok", plant_caught: true }]),
    ),
  };
}

test("schema: covers all 11 Sitting Kit areas, 6 parks, 3 bosses, 11 TLA+ models, and explicit plants on every receipt", () => {
  assert.equal(SPEC.schema, 1);
  assert.deepEqual(SPEC.parks, ALPHA_PARKS);
  assert.deepEqual(SPEC.bosses, ["brindle", "waking", "mind"]);
  assert.equal(SPEC.pilots.length, 6);
  assert.deepEqual(SPEC.hidden_pilots, ["patch"]);
  assert.equal(SPEC.formal_models.length, 11);
  assert.equal(SPEC.frame_scenes.length, 9);
  assert.equal(SPEC.frame_budget_ms, 16.7);

  assert.deepEqual([...new Set(SPEC.rows.map((r) => r.area))].sort(), [...SITTING_AREAS].sort());
  assert.equal(new Set(SPEC.rows.map((r) => r.id)).size, SPEC.rows.length);

  for (const area of SITTING_AREAS) {
    assert.ok(
      SPEC.rows.some((r) => r.area === area && r.status === "gate"),
      `${area} needs a gate row`,
    );
    assert.equal(
      SPEC.rows.filter((r) => r.area === area && r.status === "sitting").length,
      1,
      `${area} needs exactly one sitting row`,
    );
  }

  for (const r of SPEC.rows) {
    assert.ok(["gate", "report", "info", "sitting"].includes(r.status), r.id);
    if (r.status === "sitting") {
      assert.equal(r.source, undefined, r.id);
      continue;
    }
    assert.ok(
      ["bots", "placeholders", "frames", "challenge", "findings", "ledger", "receipt"].includes(
        r.source,
      ),
      r.id,
    );
    if (r.source === "receipt") {
      assert.ok(r.producer && r.producer.length > 0, `${r.id} needs producer`);
      assert.ok(r.plant && r.plant.length > 0, `${r.id} needs explicit plant mutant check`);
    }
  }
});

test("finished full-alpha Stages 1-6 passes every gate row and renders READY", () => {
  const rows = evaluate(SPEC, finished());
  assert.equal(passed(rows), true);
  assert.equal(overallStatus(rows), "READY");
  assert.equal(rows.filter((r) => r.status === "gate").length, 19);
  assert.ok(
    rows
      .filter((r) => r.status !== "sitting")
      .every((r) => r.verdict === "pass" && r.blocks === false),
  );
  assert.equal(rows.filter((r) => r.status === "sitting").length, 11);
  assert.match(
    renderTable(rows, { commit: HEAD.slice(0, 12) }),
    /alpha bands: READY \(every gate row passes\)/,
  );
});

test("without --sitting, un-run sitting-cadence gate rows block READY and report INCOMPLETE", () => {
  const inputs = {
    ...finished(),
    sitting: false,
    runs: [],
    frames: {},
    challenge: null,
    receipts: {},
  };
  const rows = evaluate(SPEC, inputs);
  const notRunGates = rows.filter((r) => r.status === "gate" && r.verdict === "not run");
  assert.equal(notRunGates.length, 17);
  assert.equal(passed(rows), false);
  assert.equal(overallStatus(rows), "INCOMPLETE");
  assert.equal(row(rows, "alpha-placeholders").verdict, "pass");
  assert.equal(row(rows, "alpha-ledger-reviewed").verdict, "pass");
  assert.equal(row(rows, "alpha-formal-models-11").verdict, "not run");
  const table = renderTable(rows);
  assert.doesNotMatch(table, /alpha bands: READY/);
  assert.match(
    table,
    /alpha bands: INCOMPLETE \(17 sitting-cadence gate row\(s\) not run; pass --sitting for READY\)/,
  );
});

test("CLI without --sitting against real rows exits non-zero and never reports READY", () => {
  const proc = spawnSync(process.execPath, [SCRIPT_FILE, "--json", "--head", HEAD], {
    encoding: "utf8",
  });
  assert.notEqual(proc.status, 0);
  const parsed = JSON.parse(proc.stdout);
  assert.equal(parsed.ready, false);
  assert.equal(parsed.sitting, false);
  assert.notEqual(parsed.status, "READY");
  assert.ok(parsed.status === "INCOMPLETE" || parsed.status === "PENDING");
  const notRunGates = parsed.rows.filter((r) => r.status === "gate" && r.verdict === "not run");
  assert.equal(notRunGates.length, 17);
});

test("mutant/plant invariant: receipt without plant_caught === true is void and marks PENDING", () => {
  const inputs = finished();
  inputs.receipts["alpha-formal-models-11"] = {
    head: HEAD,
    pass: true,
    measured: "11/11 TLC pass",
    plant_caught: false,
  };
  const rows = evaluate(SPEC, inputs);
  const r = row(rows, "alpha-formal-models-11");
  assert.equal(r.verdict, "miss");
  assert.equal(r.blocks, true);
  assert.match(r.measured, /^void, the planted fault was not shown caught/);
  assert.equal(passed(rows), false);
  assert.match(
    renderTable(rows),
    /alpha bands: PENDING \(1 gate row\(s\): alpha-formal-models-11\)/,
  );
});

test("all 6 parks placeholders, all-world findings, overdue ledger, and 16.7 ms RTX 4080 budget block", () => {
  const findings = [
    { kind: "park", where: "park_crown", what: "1 greybox", count: 1 },
    { kind: "park", where: "park_pit", what: "1 greybox", count: 1 },
  ];
  assert.equal(alphaPlaceholders(findings).length, 2);

  const inputs = finished();
  inputs.findings = findings;
  inputs.playFindings = {
    rows: [{ id: "PF-99", grade: "major", meets: "World 3 Highdraft crown edge" }],
    problems: [],
  };
  inputs.ledger = {
    rows: [{ test: "mind_test", review: "2026-11-01" }],
    problems: [],
  };
  inputs.frames.mind_arena = { pass: true, p99_ms: 19.4, over_hitch: 0, budget: { hitch_ms: 33 } };

  const rows = evaluate(SPEC, inputs);
  assert.equal(row(rows, "alpha-placeholders").blocks, true);
  assert.equal(row(rows, "alpha-findings-open").blocks, true);
  assert.equal(row(rows, "alpha-ledger-reviewed").blocks, true);
  assert.equal(row(rows, "alpha-frames-4080").blocks, true);
  assert.match(row(rows, "alpha-frames-4080").measured, /mind_arena p99 19\.4 ms.*MISS/);
  assert.equal(passed(rows), false);

  const partialBosses = finished();
  for (let i = 0; i < 4; i++) {
    partialBosses.runs[i] = {
      bot: {
        run_id: `alpha-skipper-${i + 1}`,
        policy: "skipper",
        seed: i + 1,
        outcome: "lost",
        stage_reached: 1,
        boss: null,
      },
      log: { run_id: `alpha-skipper-${i + 1}`, tallies: { kills: 20 } },
    };
  }
  partialBosses.runs[4] = {
    bot: {
      run_id: "alpha-skipper-5",
      policy: "skipper",
      seed: 5,
      outcome: "stages_done",
      boss: { entered_run_s: 400, defeated_s: 95 },
      bosses: [{ id: "brindle", defeated_s: 95 }],
    },
    log: { run_id: "alpha-skipper-5", tallies: { kills: 20 } },
  };
  assert.equal(row(evaluate(SPEC, partialBosses), "alpha-all-bosses-routed").verdict, "miss");

  const botRunWins = finished();
  botRunWins.runs = botRunWins.runs.map((_, index) => ({
    bot: {
      run_id: `alpha-skipper-${index + 1}`,
      policy: "skipper",
      seed: index + 1,
      outcome: "won",
      stage_reached: 6,
      boss: { entered_run_s: 1031.5, defeated_s: 6.2 },
    },
    log: { run_id: `alpha-skipper-${index + 1}`, tallies: { kills: 45 } },
  }));
  const wonRow = row(evaluate(SPEC, botRunWins), "alpha-all-bosses-routed");
  assert.equal(wonRow.verdict, "pass");
  assert.equal(wonRow.measured, "100% of 16");
});

test("CLI arg parsing validates --head, --today, --frames, and --receipt", () => {
  const args = parseArgs([
    "--sitting",
    "--json",
    "--head",
    HEAD,
    "--today",
    "2026-12-01",
    "--frames",
    "mind_arena=f.json",
    "--receipt",
    "alpha-formal-models-11=r.json",
    "--receipts",
    "dir",
  ]);
  assert.equal(args.sitting, true);
  assert.equal(args.json, true);
  assert.equal(args.head, HEAD);
  assert.equal(args.frames.mind_arena, "f.json");
  assert.equal(args.receipts["alpha-formal-models-11"], "r.json");
  assert.deepEqual(args.receiptDirs, ["dir"]);
  assert.throws(() => parseArgs(["--head", "bad"]), /--head takes 7 to 40 hex/);
  assert.throws(() => parseArgs(["--today", "nope"]), /--today takes YYYY-MM-DD/);
  assert.throws(() => parseArgs(["--frames", "badpair"]), /--frames takes/);
  assert.throws(() => parseArgs(["--receipt", "badpair"]), /--receipt takes/);
});
