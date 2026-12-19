#!/usr/bin/env node

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { cellVerdict, meets, targetFor } from "./challenge/lib.mjs";
import { median } from "./checkpoint.mjs";
import { LEDGER_FILE, parseLedger, pastReview } from "./known-failing.mjs";
import { REPO_ROOT, formatJson, isMain, parseCliArgs, writeJsonAtomic } from "./lib/cli.mjs";
import { gitOptional } from "./lib/git.mjs";
import { scan } from "./placeholder-gate.mjs";
import { FINDINGS_FILE, parseFindings } from "./redteam/lib.mjs";
import { COMMIT, describeBand, readBotDir, receiptRow } from "./world1-bands.mjs";

export const ROWS_FILE = path.join(REPO_ROOT, "scripts", "alpha-bands.rows.json");
export const ALPHA_PARKS = [
  "park_dam",
  "park_flume",
  "park_pit",
  "park_sinkhole",
  "park_islands",
  "park_crown",
];
export const SITTING_AREAS = [
  "Core feel",
  "Wardens and bosses",
  "In-run growth",
  "Progression across runs",
  "Pilots",
  "Stages and world",
  "Look",
  "Sound and music",
  "Clarity",
  "Difficulty and pacing",
  "Stability",
];

const read = (file) =>
  readFileSync(path.isAbsolute(file) ? file : path.join(REPO_ROOT, file), "utf8");
const has = (file) => existsSync(path.isAbsolute(file) ? file : path.join(REPO_ROOT, file));
const isNum = (v) => typeof v === "number" && Number.isFinite(v);

const within = (v, row) =>
  v !== null &&
  (row.min === undefined || v >= row.min - 1e-9) &&
  (row.max === undefined || v <= row.max + 1e-9);

const fmt = (v) => (v === null ? "n/a" : Number.isInteger(v) ? String(v) : v.toFixed(2));

const alphaRouted = ({ bot }) => {
  if (bot.outcome !== "stages_done" && bot.outcome !== "won") return false;
  if (Array.isArray(bot.bosses))
    return bot.bosses.length >= 3 && bot.bosses.every((b) => isNum(b?.defeated_s));
  return (!isNum(bot.stage_reached) || bot.stage_reached >= 6) && isNum(bot.boss?.defeated_s);
};

export const ALPHA_MEASURES = {
  routed: (run) => (typeof run.bot.outcome !== "string" ? null : alphaRouted(run) ? 1 : 0),
  kills: ({ log }) => (isNum(log?.tallies?.kills) ? log.tallies.kills : null),
};

function botRow(row, runs, ctx) {
  const byPolicy = (policy) => runs.filter((r) => r.bot.policy === policy);
  if (row.stat === "each_policy") {
    const counts = ctx.policies.map((p) => {
      const got = new Set(byPolicy(p).map((r) => r.bot.seed));
      let n = 0;
      while (got.has(n + 1)) n++;
      return [p, n];
    });
    return {
      measured: counts.map(([p, n]) => `${p} seeds 1-${n}`).join(", "),
      pass: counts.every(([, n]) => within(n, row)),
    };
  }
  const measure = ALPHA_MEASURES[row.metric];
  if (!measure) return { measured: `unknown metric ${row.metric}`, pass: false };
  const list = row.policy ? byPolicy(row.policy) : runs;
  const all = list.map((r) => measure(r, ctx));
  const vs = all.filter(isNum);
  if (!list.length)
    return {
      measured: `no ${row.policy ?? ""} runs`.replace("  ", " "),
      pass: false,
      noData: true,
    };
  const gaps = all.length - vs.length;
  if (gaps)
    return {
      measured: `no data: ${gaps} of ${list.length} runs lack the field`,
      pass: false,
      noData: true,
    };
  let v = null;
  if (row.stat === "median") v = median(vs);
  else if (row.stat === "min") v = Math.min(...vs);
  else if (row.stat === "max") v = Math.max(...vs);
  else if (row.stat === "share") v = vs.reduce((s, x) => s + x, 0) / all.length;
  else if (row.stat === "share_positive") v = vs.filter((x) => x > 0).length / all.length;
  else return { measured: `unknown stat ${row.stat}`, pass: false };
  const shown = row.stat.startsWith("share")
    ? `${Math.round(v * 100)}% of ${all.length}`
    : `${fmt(v)}${row.unit ? " " + row.unit : ""} over ${vs.length}`;
  return { measured: shown, pass: within(v, row) };
}

export function alphaPlaceholders(findings, parks = ALPHA_PARKS) {
  return findings.filter((f) => f.kind !== "park" || parks.includes(f.where));
}

function placeholderRow(row, findings, parks) {
  const mine = alphaPlaceholders(findings, parks);
  const total = mine.reduce((s, f) => s + (f.count ?? 1), 0);
  const sample = mine
    .slice(0, 3)
    .map((f) => `${f.where}: ${f.what}`)
    .join("; ");
  return { measured: `${total}${sample ? " (" + sample + ")" : ""}`, pass: within(total, row) };
}

function frameRow(row, frames, scenes) {
  const missing = scenes.filter((s) => !frames[s]);
  if (missing.length === scenes.length)
    return { measured: "no frame summaries given", pass: false, noData: true };
  const sceneOk = (s) => {
    const f = frames[s];
    if (!f || f.pass !== true) return false;
    if (row.max !== undefined && (!isNum(f.p99_ms) || f.p99_ms > row.max + 1e-9)) return false;
    return true;
  };
  const parts = scenes.map((s) =>
    frames[s]
      ? `${s} p99 ${frames[s].p99_ms} ms, ${frames[s].over_hitch} over ${frames[s].budget?.hitch_ms ?? "?"} ms${sceneOk(s) ? "" : " MISS"}`
      : `${s} missing`,
  );
  return {
    measured: parts.join("; "),
    pass: missing.length === 0 && scenes.every(sceneOk),
  };
}

function regrade(cell, overrides = {}) {
  if (!cell.columns) return cell;
  const columns = {};
  for (const [id, col] of Object.entries(cell.columns)) {
    if (typeof col?.rate !== "number") {
      columns[id] = col;
      continue;
    }
    const target = overrides[id] ?? targetFor(cell.kind, id);
    columns[id] = { ...col, target, ok: col.incomplete ? null : meets(target, col.rate) };
  }
  return { ...cell, columns };
}

function recordedBands(targets) {
  const bands = Object.entries(targets ?? {}).flatMap(([cell, cols]) =>
    Object.entries(cols).map(
      ([col, t]) =>
        `${cell} ${col} ${[t.min != null ? `>= ${Math.round(t.min * 100)}%` : "", t.max != null ? `<= ${Math.round(t.max * 100)}%` : ""].filter(Boolean).join(" ")}`,
    ),
  );
  return bands.length ? `harness targets; recorded: ${bands.join(", ")}` : "harness targets";
}

function challengeRow(row, table, cells) {
  if (!table) return { measured: "no challenge table given", pass: false, noData: true };
  const byCell = new Map(
    (table.table ?? []).map((c) => [c.cell, regrade(c, row.targets?.[c.cell])]),
  );
  const unmeasured = (id) =>
    Object.keys(row.targets?.[id] ?? {}).filter((col) => {
      const c = byCell.get(id).columns[col];
      return typeof c?.rate !== "number" || c.incomplete;
    });
  const verdictOf = (id) => {
    if (!byCell.has(id)) return "missing";
    if (!byCell.get(id).columns) return "no columns";
    const gap = unmeasured(id);
    return gap.length ? `not measured (${gap.join(", ")})` : cellVerdict(byCell.get(id));
  };
  const verdicts = cells.map((id) => [id, verdictOf(id)]);
  const ungraded = verdicts.some(
    ([, v]) => v === "missing" || v === "no columns" || v.startsWith("not measured"),
  );
  return {
    measured:
      verdicts.map(([id, v]) => `${id} ${v}`).join(", ") +
      (table.commit ? ` (table at ${String(table.commit).slice(0, 8)})` : ""),
    pass: verdicts.every(([, v]) => v === "pass"),
    ...(ungraded ? { noData: true } : {}),
    threshold: recordedBands(row.targets),
  };
}

function findingsRow(row, findings) {
  if (!findings)
    return { measured: "play findings file not on this base", pass: false, noData: true };
  if (findings.problems.length)
    return {
      measured: `the findings file does not parse (${findings.problems.length} problem(s))`,
      pass: false,
      noData: true,
    };
  const mine = findings.rows.filter((f) => row.grades.includes(f.grade));
  return {
    measured: `${mine.length}${mine.length ? " (" + mine.map((f) => f.id).join(", ") + ")" : ""}`,
    pass: within(mine.length, row),
  };
}

function ledgerRow(row, ledger, today) {
  if (!ledger)
    return { measured: "known-failing ledger not on this base", pass: false, noData: true };
  if (ledger.problems.length)
    return {
      measured: `the ledger does not parse (${ledger.problems.length} problem(s))`,
      pass: false,
      noData: true,
    };
  const late = pastReview(ledger.rows, today);
  return {
    measured: `${late.length} of ${ledger.rows.length} past review on ${today}${
      late.length
        ? " (" +
          late
            .slice(0, 4)
            .map((r) => r.test)
            .join(", ") +
          (late.length > 4 ? ", ..." : "") +
          ")"
        : ""
    }`,
    pass: within(late.length, row),
  };
}

export function evaluate(spec, inputs) {
  const ctx = {
    policies: spec.bots?.policies ?? ["skipper", "completionist"],
    parks: spec.parks ?? ALPHA_PARKS,
  };
  const runs = inputs.runs ?? [];
  return spec.rows.map((row) => {
    if (row.status === "sitting")
      return {
        id: row.id,
        area: row.area,
        stages: row.stages ?? [1, 2, 3, 4, 5, 6],
        label: row.label,
        status: row.status,
        enforced_from: null,
        measured: "-",
        threshold: "-",
        verdict: "his call",
        blocks: false,
      };
    let result;
    if (row.cadence === "sitting" && !inputs.sitting)
      result = { measured: "not run (sitting cadence; pass --sitting)", pass: null, skipped: true };
    else if (row.source === "bots")
      result = runs.length
        ? botRow(row, runs, ctx)
        : { measured: "no bot runs given", pass: false, noData: true };
    else if (row.source === "placeholders")
      result = placeholderRow(row, inputs.findings ?? [], ctx.parks);
    else if (row.source === "frames")
      result = frameRow(row, inputs.frames ?? {}, spec.frame_scenes ?? []);
    else if (row.source === "challenge")
      result = challengeRow(row, inputs.challenge, spec.challenge_cells ?? []);
    else if (row.source === "findings") result = findingsRow(row, inputs.playFindings ?? null);
    else if (row.source === "ledger") result = ledgerRow(row, inputs.ledger ?? null, inputs.today);
    else if (row.source === "receipt")
      result = receiptRow(row, inputs.receipts?.[row.id] ?? null, inputs.head ?? null);
    else result = { measured: `unknown source ${row.source}`, pass: false };
    const threshold = result.threshold ?? (row.status === "info" ? "-" : describeBand(row));
    const verdict = result.skipped
      ? "not run"
      : row.status === "info"
        ? "info"
        : result.pass
          ? "pass"
          : result.noData
            ? "no data"
            : "miss";
    const blocks = row.status === "gate" && !result.skipped && result.pass !== true;
    return {
      id: row.id,
      area: row.area,
      stages: row.stages ?? [1, 2, 3, 4, 5, 6],
      label: row.label,
      status: row.status,
      enforced_from: row.enforced_from ?? null,
      measured: result.measured,
      threshold,
      verdict,
      blocks,
    };
  });
}

export const passed = (rows) =>
  rows.every((r) => !r.blocks && !(r.status === "gate" && r.verdict === "not run"));

export function overallStatus(rows) {
  if (rows.some((r) => r.blocks)) return "PENDING";
  if (rows.some((r) => r.status === "gate" && r.verdict === "not run")) return "INCOMPLETE";
  return "READY";
}

export function renderTable(rows, meta = {}) {
  const lines = [
    `# Full-Alpha Stages 1-6 RVTM${meta.commit ? " at " + meta.commit : ""}`,
    "",
    "| Row | Area | Stages | Measured | Band | Verdict | Status |",
    "| --- | --- | --- | --- | --- | --- | --- |",
  ];
  for (const r of rows.filter((x) => x.status !== "sitting")) {
    const status =
      r.status === "report" && r.enforced_from
        ? `report until ${r.enforced_from.join(", ")}`
        : r.status;
    const stageRange =
      Array.isArray(r.stages) && r.stages.length
        ? r.stages.length === 1
          ? `S${r.stages[0]}`
          : `S${r.stages[0]}-S${r.stages[r.stages.length - 1]}`
        : "S1-S6";
    lines.push(
      `| ${r.label} | ${r.area} | ${stageRange} | ${r.measured.replace(/\|/g, "/")} | ${r.threshold} | ${r.verdict}${r.blocks ? " (blocks)" : ""} | ${status} |`,
    );
  }
  const blocking = rows.filter((r) => r.blocks);
  const notRunGates = rows.filter((r) => r.status === "gate" && r.verdict === "not run");
  const statusLine = blocking.length
    ? `alpha bands: PENDING (${blocking.length} gate row(s): ${blocking.map((r) => r.id).join(", ")}${
        notRunGates.length
          ? `; ${notRunGates.length} sitting-cadence gate row(s) not run; pass --sitting for READY`
          : ""
      })`
    : notRunGates.length
      ? `alpha bands: INCOMPLETE (${notRunGates.length} sitting-cadence gate row(s) not run; pass --sitting for READY)`
      : "alpha bands: READY (every gate row passes)";
  lines.push("", statusLine);
  const his = rows.filter((r) => r.status === "sitting");
  if (his.length)
    lines.push(
      "",
      "Only Andrew decides these, at his full-alpha sitting (listed, never graded):",
      ...his.map((r) => `- ${r.area}: ${r.label}`),
    );
  return lines.join("\n");
}

function parseKeyVal(raw, flagName) {
  const eq = raw.indexOf("=");
  if (eq < 1 || eq === raw.length - 1) throw new Error(`${flagName} takes <key>=<path>: ${raw}`);
  return [raw.slice(0, eq), raw.slice(eq + 1)];
}

export function parseArgs(argv) {
  const { values } = parseCliArgs(argv, {
    flags: ["sitting", "json"],
    values: ["challenge", "head", "today", "out", "rows", "project"],
    multi: ["bots", "frames", "receipt", "receipts"],
  });
  const head = values.head ?? null;
  if (head !== null && !COMMIT.test(head))
    throw new Error(`--head takes 7 to 40 hex characters of a commit: ${head}`);
  const today = values.today ?? new Date().toISOString().slice(0, 10);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(today) || Number.isNaN(Date.parse(today)))
    throw new Error(`--today takes YYYY-MM-DD: ${today}`);
  const frames = Object.fromEntries(values.frames.map((v) => parseKeyVal(v, "--frames")));
  const receipts = Object.fromEntries(values.receipt.map((v) => parseKeyVal(v, "--receipt")));
  return {
    bots: values.bots,
    challenge: values.challenge ?? null,
    frames,
    receipts,
    receiptDirs: values.receipts,
    sitting: values.sitting,
    json: values.json,
    out: values.out ?? null,
    head,
    today,
    rows: values.rows ? path.resolve(values.rows) : ROWS_FILE,
    project: values.project
      ? path.resolve(values.project)
      : path.join(REPO_ROOT, "sketches/core-loop"),
  };
}

function checkoutHead() {
  return gitOptional(["rev-parse", "HEAD"], { cwd: REPO_ROOT });
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  const head = args.head ?? checkoutHead();
  const spec = JSON.parse(read(args.rows));
  const runs = args.bots.flatMap((d) => readBotDir(path.resolve(d)));
  const frames = Object.fromEntries(
    Object.entries(args.frames).map(([k, f]) => [k, JSON.parse(readFileSync(f, "utf8"))]),
  );
  const receiptFiles = {};
  for (const dir of args.receiptDirs)
    for (const row of spec.rows.filter((r) => r.source === "receipt"))
      if (existsSync(path.join(dir, `${row.id}.json`)))
        receiptFiles[row.id] = path.join(dir, `${row.id}.json`);
  Object.assign(receiptFiles, args.receipts);
  const receipts = Object.fromEntries(
    Object.entries(receiptFiles).map(([k, f]) => [k, JSON.parse(readFileSync(f, "utf8"))]),
  );
  const inputs = {
    runs,
    sitting: args.sitting,
    challenge: args.challenge ? JSON.parse(readFileSync(args.challenge, "utf8")) : null,
    frames,
    findings: scan(args.project),
    playFindings: has(FINDINGS_FILE) ? parseFindings(read(FINDINGS_FILE)) : null,
    ledger: has(LEDGER_FILE) ? parseLedger(read(LEDGER_FILE)) : null,
    receipts,
    head,
    today: args.today,
  };
  const rows = evaluate(spec, inputs);
  const ready = passed(rows);
  const status = overallStatus(rows);
  const out = args.json
    ? formatJson({ status, ready, sitting: args.sitting, head, rows }).trimEnd()
    : renderTable(rows, { commit: head ? head.slice(0, 12) : null });
  console.log(out);
  if (!args.json)
    console.log(
      `Read ${args.sitting ? "with" : "without"} --sitting, judging ${head ? head.slice(0, 12) : "no head"}.`,
    );
  if (args.out) {
    mkdirSync(args.out, { recursive: true });
    writeJsonAtomic(path.join(args.out, "alpha-bands.json"), {
      status,
      ready,
      sitting: args.sitting,
      head,
      bots: args.bots,
      rows,
    });
    writeFileSync(
      path.join(args.out, "alpha-bands.md"),
      renderTable(rows, { commit: head ? head.slice(0, 12) : null }) + "\n",
    );
  }
  process.exitCode = ready ? 0 : 1;
}

if (isMain(import.meta.url)) main();
