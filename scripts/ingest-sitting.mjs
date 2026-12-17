#!/usr/bin/env node

import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { randomUUID } from "node:crypto";
import path from "node:path";

import { isMain, REPO_ROOT } from "./lib/cli.mjs";
import { COLUMNS as UI_COLUMNS, LEDGER as DEFAULT_UI_LEDGER, parseLedger } from "./ui-audit.mjs";

export const DEFAULT_HITCH_MS = 25;
export const DEFAULT_LEDGER_PATH = DEFAULT_UI_LEDGER;
export const SEVERITY_ORDER = ["blocker", "major", "minor", "watch"];

const STAGE_NAME_TO_NUM = {
  dam: 1,
  flume: 2,
  brindle: 2,
  "slag bowl": 2,
  pit: 3,
  sinkhole: 4,
  waking: 4,
  islands: 5,
  crown: 6,
  mind: 6,
};

const BOSS_PATTERN = /\b(brindle|waking|mind|boss|slag\s+bowl)\b/i;
const PILOT_PATTERN = /\b(sable|rivet|kest|tarn|tally|cannon|patch)\b/i;
const SEED_PATTERN = /\bseed\s*[=:#]?\s*(\d+)\b/i;
const STAGE_NUM_PATTERN = /\bstage\s*#?\s*([1-6])\b/i;
const STAGE_WORD_PATTERN =
  /\b(dam|flume|brindle|slag\s+bowl|pit|sinkhole|waking|islands|crown|mind)\b/i;

const AREA_MAP = {
  "core-feel": { principle: "P5", cls: "sitting-feel" },
  "wardens-bosses": { principle: "P1", cls: "sitting-boss" },
  "in-run-growth": { principle: "P11", cls: "sitting-growth" },
  progression: { principle: "P12", cls: "sitting-progression" },
  pilots: { principle: "P6", cls: "sitting-pilots" },
  "stage-world": { principle: "P1", cls: "sitting-world" },
  look: { principle: "P2", cls: "sitting-look" },
  "sound-music": { principle: "P9", cls: "sitting-audio" },
  clarity: { principle: "P10", cls: "sitting-clarity" },
  "difficulty-pacing": { principle: "P1", cls: "sitting-pacing" },
  stability: { principle: "P5", cls: "sitting-stability" },
};

const NOTE_KIND_MAP = {
  mark: { principle: "P11", cls: "sitting-mark", severity: "major" },
  hitch: { principle: "P5", cls: "frame-hitch", severity: "major" },
  fell: { principle: "P5", cls: "traversal-fell", severity: "blocker" },
  stuck: { principle: "P5", cls: "traversal-stuck", severity: "major" },
  hung: { principle: "P5", cls: "traversal-hung", severity: "major" },
  wedged: { principle: "P5", cls: "traversal-wedged", severity: "major" },
  blank: { principle: "P11", cls: "objective-blank", severity: "major" },
  bar: { principle: "P1", cls: "hull-bar-drift", severity: "major" },
};

const CRASH_KIND_MAP = {
  crash: { principle: "P5", cls: "engine-crash", severity: "blocker" },
  script: { principle: "P5", cls: "script-error", severity: "major" },
  error: { principle: "P5", cls: "engine-error", severity: "minor" },
};

const SKIP_DIRS = new Set([".git", "node_modules", ".godot"]);

function severityRank(level) {
  const idx = SEVERITY_ORDER.indexOf(level);
  return idx === -1 ? SEVERITY_ORDER.length : idx;
}

function sanitizeCell(value) {
  return String(value ?? "")
    .replace(/[\t\r\n]+/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

function sanitizeClass(raw) {
  const cleaned = String(raw ?? "")
    .toLowerCase()
    .replace(/[^a-z-]+/g, "-")
    .replace(/-+/g, "-")
    .replace(/^-|-$/g, "");
  return /^[a-z][a-z-]*$/.test(cleaned) ? cleaned : "sitting-finding";
}

function extractHintsFromText(text) {
  const src = String(text ?? "");
  let stage = null;
  const numMatch = STAGE_NUM_PATTERN.exec(src);
  if (numMatch) {
    stage = Number(numMatch[1]);
  } else {
    const wordMatch = STAGE_WORD_PATTERN.exec(src);
    if (wordMatch) {
      const normalized = wordMatch[1].toLowerCase().replace(/\s+/g, " ");
      stage = STAGE_NAME_TO_NUM[normalized] ?? null;
    }
  }
  const boss = BOSS_PATTERN.test(src);
  const pilotMatch = PILOT_PATTERN.exec(src);
  const pilot = pilotMatch ? pilotMatch[1].toLowerCase() : null;
  const seedMatch = SEED_PATTERN.exec(src);
  const seed = seedMatch ? Number(seedMatch[1]) : null;
  return { stage, boss, pilot, seed };
}

function normalizeCoords(at) {
  if (!Array.isArray(at) || at.length < 3) return null;
  const nums = at.slice(0, 3).map(Number);
  if (!nums.every(Number.isFinite)) return null;
  return nums.map((n) => Number(n.toFixed(1)));
}

export function collectNoteFiles(inputs) {
  const files = [];
  const missing = [];
  const walk = (target) => {
    const st = statSync(target, { throwIfNoEntry: false });
    if (!st) {
      missing.push(target);
      return;
    }
    if (st.isDirectory()) {
      for (const name of readdirSync(target).sort()) {
        if (SKIP_DIRS.has(name)) continue;
        walk(path.join(target, name));
      }
    } else if (/\.ndjson$/i.test(target) || inputs.includes(target)) {
      files.push(target);
    }
  };
  for (const input of inputs) walk(input);
  return { files: [...new Set(files)].sort(), missing };
}

export function parseNotesNdjson(
  text,
  { source = "notes.ndjson", hitchMs = DEFAULT_HITCH_MS } = {},
) {
  const items = [];
  const meta = { seed: null, pilot: null, hitchMs };
  let malformed = 0;
  let totalRows = 0;
  const lines = String(text ?? "").split(/\r?\n/);

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (!line) continue;
    totalRows++;
    let row;
    try {
      row = JSON.parse(line);
    } catch {
      malformed++;
      continue;
    }
    if (!row || typeof row !== "object" || Array.isArray(row)) {
      malformed++;
      continue;
    }
    const kind = String(row.kind ?? "");
    if (kind === "start") {
      if (Number.isInteger(row.seed)) meta.seed = row.seed;
      if (typeof row.pilot === "string" && row.pilot.trim()) meta.pilot = row.pilot.trim();
      continue;
    }
    if (kind === "end" || kind === "objective") continue;
    const spec = NOTE_KIND_MAP[kind];
    if (!spec) continue;

    if (kind === "hitch") {
      const worst = Number(row.worst_ms ?? 0);
      const total = Number(row.total_ms ?? 0);
      if (Math.max(worst, total) < hitchMs) continue;
    }

    const stage = Number.isInteger(row.stage) && row.stage > 0 ? row.stage : null;
    const at = normalizeCoords(row.at);
    const flow = typeof row.flow === "string" ? row.flow : null;
    const boss = flow === "boss";
    const seed = Number.isInteger(row.seed) ? row.seed : meta.seed;
    const pilot = typeof row.pilot === "string" && row.pilot.trim() ? row.pilot.trim() : meta.pilot;
    const worstMs = kind === "hitch" ? Number(row.worst_ms ?? 0) : null;
    const totalMs = kind === "hitch" ? Number(row.total_ms ?? 0) : null;
    const frames = kind === "hitch" ? Number(row.frames ?? 1) : null;
    const severity =
      kind === "hitch" && worstMs !== null && worstMs >= 50 ? "blocker" : spec.severity;

    let summary;
    if (kind === "hitch") {
      summary = `Frame hitch burst: worst ${worstMs.toFixed(1)} ms (${frames} frame(s), total ${totalMs.toFixed(1)} ms)${flow ? ` in ${flow}` : ""}`;
    } else if (kind === "mark") {
      const words =
        typeof row.words === "string" && row.words.trim() ? ` [${row.words.trim()}]` : "";
      const fps = Number.isFinite(Number(row.fps)) ? ` @ ${row.fps} fps` : "";
      summary = `Player F8 mark #${row.n ?? "?"}${words}${fps}`;
    } else if (kind === "bar") {
      summary = `Hull bar drift: shown ${row.shown} vs hull ${row.hull}`;
    } else if (kind === "blank") {
      summary = `Objective plate stayed blank (${row.id || "unknown"})`;
    } else {
      summary = `PlayWatch ${kind}${flow ? ` during ${flow}` : ""}`;
    }

    const placeParts = [];
    if (stage !== null) placeParts.push(`stage ${stage}`);
    if (flow) placeParts.push(flow);
    if (at) placeParts.push(`at (${at.join(", ")})`);
    const where = placeParts.length > 0 ? placeParts.join(" ") : "sitting-notes";

    items.push({
      source: `${source}:${i + 1}`,
      origin: "notes",
      kind,
      class: spec.cls,
      principle: spec.principle,
      severity,
      stage,
      flow,
      boss,
      at,
      seed,
      pilot,
      where,
      finding: summary,
      evidence: `${path.basename(source)}:${i + 1}${row.t !== undefined ? ` t=${row.t}s` : ""}`,
      worstMs,
      totalMs,
      frames,
      t: Number.isFinite(Number(row.t)) ? Number(row.t) : null,
      utc: typeof row.utc === "string" ? row.utc : null,
    });
  }

  return { items, meta, totalRows, malformed };
}

export function parseVerdicts(data, { source = "verdicts.json" } = {}) {
  const items = [];
  if (!data || typeof data !== "object") return { items };
  const areas = data.areas && typeof data.areas === "object" ? data.areas : {};
  const buildShort = data.build?.short ? `build ${data.build.short}` : path.basename(source);

  for (const [areaId, entry] of Object.entries(areas)) {
    if (!entry || typeof entry !== "object") continue;
    const verdict = String(entry.verdict ?? "").toLowerCase();
    const mapping = AREA_MAP[areaId] ?? {
      principle: "P11",
      cls: sanitizeClass(`sitting-${areaId}`),
    };
    const noteLines = String(entry.note ?? "")
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter(Boolean);

    if (
      verdict === "notyet" ||
      verdict === "fixes" ||
      (verdict !== "accept" && noteLines.length > 0)
    ) {
      const severity = verdict === "notyet" ? "blocker" : verdict === "fixes" ? "major" : "minor";
      const kind =
        verdict === "notyet"
          ? "verdict-notyet"
          : verdict === "fixes"
            ? "verdict-fixes"
            : "verdict-note";
      const lines =
        noteLines.length > 0 ? noteLines : [`Area "${areaId}" marked ${verdict} without note`];

      for (const noteLine of lines) {
        const hints = extractHintsFromText(noteLine);
        const isBoss = hints.boss || (areaId === "wardens-bosses" && /\bboss\b/i.test(noteLine));
        items.push({
          source: `${source}#${areaId}`,
          origin: "verdicts",
          kind,
          class: mapping.cls,
          principle: mapping.principle,
          severity,
          stage: hints.stage,
          flow: isBoss ? "boss" : null,
          boss: isBoss,
          at: null,
          seed: hints.seed,
          pilot: hints.pilot,
          where: `sitting-kit:${areaId}${hints.stage ? ` stage ${hints.stage}` : ""}`,
          finding: noteLine,
          evidence: `${buildShort} sitting-kit ${areaId} (${verdict || "note"})`,
          worstMs: null,
          totalMs: null,
          frames: null,
          t: null,
          utc: typeof data.savedAt === "string" ? data.savedAt : null,
        });
      }
    }

    const vetos = entry.vetos && typeof entry.vetos === "object" ? entry.vetos : {};
    for (const [vetoKey, choice] of Object.entries(vetos)) {
      if (choice !== "veto") continue;
      items.push({
        source: `${source}#${areaId}:veto:${vetoKey}`,
        origin: "verdicts",
        kind: "verdict-veto",
        class: mapping.cls,
        principle: mapping.principle,
        severity: "minor",
        stage: null,
        flow: null,
        boss: false,
        at: null,
        seed: null,
        pilot: null,
        where: `sitting-kit:${areaId} veto ${vetoKey}`,
        finding: `Coordinator call vetoed in ${areaId} (key ${vetoKey})`,
        evidence: `${buildShort} sitting-kit ${areaId} veto ${vetoKey}`,
        worstMs: null,
        totalMs: null,
        frames: null,
        t: null,
        utc: typeof data.savedAt === "string" ? data.savedAt : null,
      });
    }
  }

  return { items };
}

export function parseCrashHarvest(data, { source = "findings.json" } = {}) {
  const items = [];
  if (!data || typeof data !== "object" || !Array.isArray(data.findings)) return { items };
  const commit =
    data.commit && data.commit !== "unknown" ? `commit ${data.commit}` : path.basename(source);

  for (const finding of data.findings) {
    if (!finding || typeof finding !== "object") continue;
    const rawKind = String(finding.signature?.kind ?? "error").toLowerCase();
    const spec = CRASH_KIND_MAP[rawKind] ?? CRASH_KIND_MAP.error;
    const runs = Array.isArray(finding.runs) ? finding.runs : [];
    const seededRun = runs.find((r) => r && Number.isInteger(r.seed)) ?? runs[0] ?? null;
    const textForHints = `${finding.title ?? ""} ${finding.signature?.where ?? ""} ${finding.signature?.message ?? ""}`;
    const hints = extractHintsFromText(textForHints);
    const seed = Number.isInteger(seededRun?.seed) ? seededRun.seed : hints.seed;
    const pilot =
      typeof seededRun?.pilot === "string" && seededRun.pilot.trim()
        ? seededRun.pilot.trim()
        : hints.pilot;

    items.push({
      source: `${source}#${finding.key ?? rawKind}`,
      origin: "crashes",
      kind: `crash-${rawKind}`,
      class: spec.cls,
      principle: spec.principle,
      severity: SEVERITY_ORDER.includes(finding.severity) ? finding.severity : spec.severity,
      stage: hints.stage,
      flow: hints.boss ? "boss" : null,
      boss: hints.boss,
      at: null,
      seed,
      pilot,
      where: String(finding.signature?.where ?? "unknown"),
      finding: String(finding.title ?? finding.signature?.message ?? `Crash harvest ${rawKind}`),
      evidence: `${commit} crash-harvest (${finding.count ?? 1}x across ${runs.length || 1} run(s))`,
      worstMs: null,
      totalMs: null,
      frames: null,
      t: null,
      utc: typeof data.started === "string" ? data.started : null,
    });
  }

  return { items };
}

export function dedupeKey(item) {
  const stageKey = item.stage ?? 0;
  return `${stageKey}|${sanitizeClass(item.class)}|${String(item.kind ?? "unknown").toLowerCase()}`;
}

export function dedupeFindings(items) {
  const groups = new Map();
  for (const item of items) {
    const key = dedupeKey(item);
    const existing = groups.get(key);
    if (!existing) {
      groups.set(key, {
        ...item,
        class: sanitizeClass(item.class),
        dedupeKey: key,
        occurrences: 1,
        sources: [item.source],
        findings: [item.finding],
        evidences: [item.evidence],
      });
      continue;
    }
    existing.occurrences += 1;
    if (!existing.sources.includes(item.source)) existing.sources.push(item.source);
    if (!existing.findings.includes(item.finding)) existing.findings.push(item.finding);
    if (!existing.evidences.includes(item.evidence)) existing.evidences.push(item.evidence);
    if (severityRank(item.severity) < severityRank(existing.severity)) {
      existing.severity = item.severity;
    }
    if (item.worstMs !== null && (existing.worstMs === null || item.worstMs > existing.worstMs)) {
      existing.worstMs = item.worstMs;
      existing.finding = item.finding;
      if (item.at) existing.at = item.at;
    }
    if (item.totalMs !== null) {
      existing.totalMs = Number(((existing.totalMs ?? 0) + item.totalMs).toFixed(1));
    }
    if (item.frames !== null) {
      existing.frames = (existing.frames ?? 0) + item.frames;
    }
    if (existing.at === null && item.at !== null) existing.at = item.at;
    if (existing.seed === null && item.seed !== null) existing.seed = item.seed;
    if (existing.pilot === null && item.pilot !== null) existing.pilot = item.pilot;
    if (!existing.boss && item.boss) existing.boss = true;
    if (existing.flow === null && item.flow !== null) existing.flow = item.flow;
  }

  return [...groups.values()]
    .map((group) => ({
      ...group,
      finding:
        group.occurrences > 1 && group.kind === "hitch" && group.worstMs !== null
          ? `Frame hitch burst (${group.occurrences}x): worst ${group.worstMs.toFixed(1)} ms (${group.frames} frames, total ${group.totalMs.toFixed(1)} ms)`
          : group.occurrences > 1
            ? `${group.findings[0]} (+${group.occurrences - 1} more in same bucket)`
            : group.findings[0],
      evidence:
        group.evidences.length <= 2
          ? group.evidences.join("; ")
          : `${group.evidences.slice(0, 2).join("; ")} (+${group.evidences.length - 2} more)`,
    }))
    .sort(
      (a, b) =>
        severityRank(a.severity) - severityRank(b.severity) ||
        (a.stage ?? 99) - (b.stage ?? 99) ||
        a.class.localeCompare(b.class) ||
        a.kind.localeCompare(b.kind),
    );
}

export function buildReproCommand(finding) {
  const steps = ["calm on"];
  const cliFlags = [];

  if (Number.isInteger(finding.seed)) {
    cliFlags.push(`--seed ${finding.seed}`);
    steps.push(`seed ${finding.seed}`);
  }

  const pilotArg = finding.pilot ? String(finding.pilot).replace(/[^a-zA-Z0-9_-]/g, "") : "1";
  steps.push(`pilot ${pilotArg || "1"}`, "wait 60", "pick 1");

  if (Number.isInteger(finding.stage) && finding.stage >= 1 && finding.stage <= 6) {
    steps.push(`stage ${finding.stage}`, "wait 30");
  }

  if (finding.boss || finding.flow === "boss") {
    steps.push("boss", "wait 30");
  }

  if (Array.isArray(finding.at) && finding.at.length >= 3) {
    const x = Number(finding.at[0]).toFixed(1);
    const z = Number(finding.at[2]).toFixed(1);
    steps.push(`warp ${x} ${z}`);
  }

  if (finding.kind === "hitch") {
    steps.push("wait 15", "inspect perf 15", "assert finite", "quit");
  } else {
    steps.push("tick 15", "inspect state", "inspect player", "assert finite", "quit");
  }

  const flagPart = cliFlags.length > 0 ? `${cliFlags.join(" ")} ` : "";
  return `npm run dev:console -- run ${flagPart}"${steps.join("; ")}"`;
}

export function nextLedgerNumber(existingRows) {
  let maxId = 0;
  for (const row of existingRows) {
    const match = /^UF-(\d+)$/.exec(String(row.id ?? ""));
    if (match) {
      const n = Number(match[1]);
      if (n > maxId) maxId = n;
    }
  }
  return maxId + 1;
}

export function formatLedgerId(num) {
  return `UF-${String(num).padStart(2, "0")}`;
}

export function toLedgerRows(
  findings,
  { existingRows = [], today = new Date().toISOString().slice(0, 10), guard = "" } = {},
) {
  const existingKeys = new Set(
    existingRows.map(
      (row) => `${row.class}|${sanitizeCell(row.where)}|${sanitizeCell(row.evidence)}`,
    ),
  );
  let nextNum = nextLedgerNumber(existingRows);
  const appended = [];
  const skipped = [];

  for (const item of findings) {
    const where = sanitizeCell(item.where || "sitting");
    const findingText = sanitizeCell(item.finding || item.kind);
    const evidence = sanitizeCell(item.evidence || item.source);
    const cls = sanitizeClass(item.class);
    const sig = `${cls}|${where}|${evidence}`;
    if (existingKeys.has(sig)) {
      skipped.push(item);
      continue;
    }
    existingKeys.add(sig);
    appended.push({
      id: formatLedgerId(nextNum++),
      principle: /^P\d+$/.test(String(item.principle ?? "")) ? item.principle : "P11",
      class: cls,
      where,
      finding: findingText,
      evidence,
      state: "open",
      guard: sanitizeCell(guard),
      added: today,
    });
  }

  return { appended, skipped };
}

export function serializeLedgerRow(row) {
  return UI_COLUMNS.map((col) => sanitizeCell(row[col] ?? "")).join("\t");
}

export function appendLedgerRows(ledgerPath, rowsToAppend, { dryRun = false } = {}) {
  const target = path.resolve(ledgerPath);
  const exists = existsSync(target);
  const currentText = exists ? readFileSync(target, "utf8") : `${UI_COLUMNS.join("\t")}\n`;
  const existingRows = parseLedger(currentText);
  const lines = rowsToAppend.map(serializeLedgerRow);

  if (!dryRun && lines.length > 0) {
    const prefix = currentText.endsWith("\n") ? currentText : `${currentText}\n`;
    const nextText = `${prefix}${lines.join("\n")}\n`;
    mkdirSync(path.dirname(target), { recursive: true });
    const temp = `${target}.${process.pid}.${randomUUID().slice(0, 8)}.tmp`;
    try {
      writeFileSync(temp, nextText, "utf8");
      renameSync(temp, target);
    } catch (error) {
      rmSync(temp, { force: true });
      throw error;
    }
  }

  return {
    ledgerPath: target,
    dryRun,
    existingCount: existingRows.length,
    appendedCount: lines.length,
    totalAfter: existingRows.length + lines.length,
    lines,
  };
}

export function ingestSitting({
  notesInputs = [],
  verdictsPath = null,
  crashesInputs = [],
  hitchMs = DEFAULT_HITCH_MS,
  ledgerPath = DEFAULT_LEDGER_PATH,
  writeLedger = false,
  dryRun = false,
  today = new Date().toISOString().slice(0, 10),
  guard = "",
} = {}) {
  const rawItems = [];
  const stats = {
    noteFiles: 0,
    noteRows: 0,
    noteMalformed: 0,
    verdictsLoaded: false,
    crashFiles: 0,
    missingInputs: [],
  };

  if (notesInputs.length > 0) {
    const { files, missing } = collectNoteFiles(notesInputs);
    stats.missingInputs.push(...missing);
    stats.noteFiles = files.length;
    for (const file of files) {
      const parsed = parseNotesNdjson(readFileSync(file, "utf8"), { source: file, hitchMs });
      stats.noteRows += parsed.totalRows;
      stats.noteMalformed += parsed.malformed;
      rawItems.push(...parsed.items);
    }
  }

  if (verdictsPath) {
    if (!existsSync(verdictsPath)) {
      stats.missingInputs.push(verdictsPath);
    } else {
      const parsed = parseVerdicts(JSON.parse(readFileSync(verdictsPath, "utf8")), {
        source: verdictsPath,
      });
      stats.verdictsLoaded = true;
      rawItems.push(...parsed.items);
    }
  }

  for (const crashPath of crashesInputs) {
    if (!existsSync(crashPath)) {
      stats.missingInputs.push(crashPath);
      continue;
    }
    const parsed = parseCrashHarvest(JSON.parse(readFileSync(crashPath, "utf8")), {
      source: crashPath,
    });
    stats.crashFiles += 1;
    rawItems.push(...parsed.items);
  }

  const findings = dedupeFindings(rawItems).map((item) => ({
    ...item,
    repro: buildReproCommand(item),
  }));

  let ledger = null;
  if (writeLedger || dryRun) {
    const resolvedLedger = path.resolve(ledgerPath);
    const existingRows = existsSync(resolvedLedger)
      ? parseLedger(readFileSync(resolvedLedger, "utf8"))
      : [];
    const { appended, skipped } = toLedgerRows(findings, { existingRows, today, guard });
    const result = appendLedgerRows(resolvedLedger, appended, { dryRun: dryRun || !writeLedger });
    ledger = {
      ...result,
      appendedRows: appended,
      skippedExisting: skipped.length,
    };
  }

  return {
    rawCount: rawItems.length,
    dedupedCount: findings.length,
    stats,
    findings,
    ledger,
  };
}

export function formatReport(report) {
  const lines = [
    `ingest-sitting: ${report.dedupedCount} finding(s) from ${report.rawCount} raw event(s) (notes=${report.stats.noteFiles} file(s), verdicts=${report.stats.verdictsLoaded ? "yes" : "no"}, crashes=${report.stats.crashFiles} file(s))`,
  ];
  if (report.stats.noteMalformed > 0) {
    lines.push(`  warning: skipped ${report.stats.noteMalformed} malformed NDJSON line(s)`);
  }
  if (report.stats.missingInputs.length > 0) {
    lines.push(`  missing inputs: ${report.stats.missingInputs.join(", ")}`);
  }
  for (let i = 0; i < report.findings.length; i++) {
    const f = report.findings[i];
    const stageTag = f.stage !== null ? `stage ${f.stage}` : "stage ?";
    lines.push(
      `${i + 1}. [${f.severity.toUpperCase()}] (${f.principle}/${f.class}/${f.kind}, ${stageTag}, ${f.occurrences}x) ${f.finding}`,
    );
    lines.push(`   repro: ${f.repro}`);
  }
  if (report.ledger) {
    const mode = report.ledger.dryRun ? "dry-run" : "wrote";
    lines.push(
      `ledger (${mode}): ${report.ledger.appendedCount} row(s) (${report.ledger.skippedExisting} already present) -> ${report.ledger.ledgerPath}`,
    );
    for (const line of report.ledger.lines) {
      lines.push(`  + ${line}`);
    }
  }
  return lines.join("\n");
}

export function usageText() {
  return [
    "Usage: node scripts/ingest-sitting.mjs [options]",
    "",
    "Ingest sitting_notes.gd NDJSON, sitting-kit verdicts.json, and crash-harvest findings.json,",
    "deduplicate by (stage, class, kind), emit dev:console repro commands, and optionally append",
    "structured rows to the handoff UI-FINDINGS.tsv ledger.",
    "",
    "Options:",
    "  --notes <file-or-dir>     sitting_notes.gd NDJSON file or directory (repeatable)",
    "  --verdicts <file>         sitting-kit verdicts.json path",
    "  --crashes <file>          crash-harvest.mjs findings.json path (repeatable)",
    `  --hitch-ms <ms>           hitch threshold in ms (default: ${DEFAULT_HITCH_MS})`,
    `  --ledger <file>           target ledger TSV (default: ${path.relative(REPO_ROOT, DEFAULT_LEDGER_PATH)})`,
    "  --write-ledger            append deduplicated rows to --ledger without clobbering existing rows",
    "  --dry-run                 preview ledger rows and repro commands without writing files",
    "  --today <YYYY-MM-DD>      override added date for ledger rows (default: UTC today)",
    "  --guard <ref>             optional guard test/lint name for appended rows",
    "  --json                    emit machine-readable JSON output",
    "  -h, --help                show this help text",
  ].join("\n");
}

export function parseArgs(argv) {
  const opts = {
    help: false,
    notes: [],
    verdicts: null,
    crashes: [],
    hitchMs: DEFAULT_HITCH_MS,
    ledger: DEFAULT_LEDGER_PATH,
    writeLedger: false,
    dryRun: false,
    today: new Date().toISOString().slice(0, 10),
    guard: "",
    json: false,
  };

  const nextValue = (flag, i) => {
    if (i + 1 >= argv.length || !argv[i + 1]) {
      throw new Error(`${flag} requires a value`);
    }
    return argv[i + 1];
  };

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "-h" || arg === "--help") {
      opts.help = true;
    } else if (arg === "--notes") {
      opts.notes.push(nextValue(arg, i++));
    } else if (arg.startsWith("--notes=")) {
      opts.notes.push(arg.slice("--notes=".length));
    } else if (arg === "--verdicts") {
      opts.verdicts = nextValue(arg, i++);
    } else if (arg.startsWith("--verdicts=")) {
      opts.verdicts = arg.slice("--verdicts=".length);
    } else if (arg === "--crashes") {
      opts.crashes.push(nextValue(arg, i++));
    } else if (arg.startsWith("--crashes=")) {
      opts.crashes.push(arg.slice("--crashes=".length));
    } else if (arg === "--hitch-ms") {
      const raw = nextValue(arg, i++);
      const n = Number(raw);
      if (!Number.isFinite(n) || n <= 0) throw new Error(`--hitch-ms must be > 0 (got ${raw})`);
      opts.hitchMs = n;
    } else if (arg.startsWith("--hitch-ms=")) {
      const raw = arg.slice("--hitch-ms=".length);
      const n = Number(raw);
      if (!Number.isFinite(n) || n <= 0) throw new Error(`--hitch-ms must be > 0 (got ${raw})`);
      opts.hitchMs = n;
    } else if (arg === "--ledger") {
      opts.ledger = nextValue(arg, i++);
    } else if (arg.startsWith("--ledger=")) {
      opts.ledger = arg.slice("--ledger=".length);
    } else if (arg === "--write-ledger") {
      opts.writeLedger = true;
    } else if (arg === "--dry-run") {
      opts.dryRun = true;
    } else if (arg === "--today") {
      const raw = nextValue(arg, i++);
      if (!/^\d{4}-\d{2}-\d{2}$/.test(raw))
        throw new Error(`--today must be YYYY-MM-DD (got ${raw})`);
      opts.today = raw;
    } else if (arg.startsWith("--today=")) {
      const raw = arg.slice("--today=".length);
      if (!/^\d{4}-\d{2}-\d{2}$/.test(raw))
        throw new Error(`--today must be YYYY-MM-DD (got ${raw})`);
      opts.today = raw;
    } else if (arg === "--guard") {
      opts.guard = nextValue(arg, i++);
    } else if (arg.startsWith("--guard=")) {
      opts.guard = arg.slice("--guard=".length);
    } else if (arg === "--json") {
      opts.json = true;
    } else {
      throw new Error(`unknown argument: ${arg}`);
    }
  }

  if (!opts.help && opts.notes.length === 0 && !opts.verdicts && opts.crashes.length === 0) {
    throw new Error("pass at least one of --notes, --verdicts, or --crashes (or --help)");
  }

  return opts;
}

export function main(argv = process.argv.slice(2), log = console.log) {
  const opts = parseArgs(argv);
  if (opts.help) {
    log(usageText());
    return 0;
  }
  const report = ingestSitting({
    notesInputs: opts.notes,
    verdictsPath: opts.verdicts,
    crashesInputs: opts.crashes,
    hitchMs: opts.hitchMs,
    ledgerPath: opts.ledger,
    writeLedger: opts.writeLedger,
    dryRun: opts.dryRun,
    today: opts.today,
    guard: opts.guard,
  });
  if (opts.json) {
    log(JSON.stringify(report, null, 2));
  } else {
    log(formatReport(report));
  }
  if (report.stats.missingInputs.length > 0 && report.rawCount === 0) {
    return 2;
  }
  return 0;
}

if (isMain(import.meta.url)) {
  try {
    process.exitCode = main();
  } catch (error) {
    console.error(`ingest-sitting: ${error?.message ?? error}`);
    process.exitCode = 2;
  }
}
