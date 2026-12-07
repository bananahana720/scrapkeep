#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";

import { REPO_ROOT, isMain, parseCliArgs, writeReceiptOutput } from "../lib/cli.mjs";
import { applyBaseline } from "../sketch-lint.mjs";
import { SOURCES, lintFile, parseBoundKeys, parseNames } from "../sketch-lint-words.mjs";
import { withoutTeardownNoise } from "../sketch-smoke.mjs";
import { cleanHead, root } from "./clean-head.mjs";
import { parseSmokeLog } from "./shard.mjs";
import { COMMIT, commitsMatch } from "./test-suite-receipt.mjs";

export const BUDGET_TESTS = ["ui_word_budget_test", "ui_word_budget_first_find_test"];
export const PLANT_PATH = "sketches/core-loop/src/ui/_planted_label.gd";
export const PLANT_CODE =
  'func _show_metric(label: Label) -> void:\n\tlabel.text = "Speed: 24 m/s"\n';

export function gradeLintOutput(status, output) {
  const text = String(output ?? "");
  const passLine = /^sketch-lint pass: 0 findings\b/m.test(text);
  if (status === 0 && passLine) {
    const wordsLine = /^words: (\d+) player strings read\b/m.exec(text);
    return {
      ok: true,
      stringsRead: wordsLine ? Number(wordsLine[1]) : null,
      reason: null,
    };
  }
  const summary = text
    .split("\n")
    .map((l) => l.trim())
    .filter(Boolean)
    .find((l) => l.startsWith("sketch-lint fail:") || /^[A-Z]\w* /.test(l));
  return {
    ok: false,
    stringsRead: null,
    reason: `sketch-lint failed (exit ${status})${summary ? `: ${summary.slice(0, 140)}` : ""}`,
  };
}

export function gradeBudgetLog(
  test,
  logText,
  { runnerOk = true, platform = process.platform } = {},
) {
  const cleaned = withoutTeardownNoise(String(logText ?? ""), platform);
  const lines = cleaned.split("\n");
  const failedLines = lines.filter((l) => l.trimEnd().endsWith("-> FAIL"));
  const errorLines = lines.filter((l) => /^(?:\s*SCRIPT ERROR|ERROR)\b/.test(l));
  const verdictLine = lines.find((l) => new RegExp(`^${test}: PASS\\b`).test(l)) ?? null;
  const verdictPass = Boolean(verdictLine);
  const verdictSkipped = verdictLine ? /\bskipped\b/i.test(verdictLine) : false;
  const budgetLine = lines.find(
    (l) => l.startsWith("[word budget]") && l.trimEnd().endsWith("-> PASS"),
  );
  const wordsMatch = budgetLine ? /\b(\d+) HUD words\b/.exec(budgetLine) : null;
  const words = wordsMatch ? Number(wordsMatch[1]) : null;
  const ok =
    Boolean(runnerOk) &&
    verdictPass &&
    !verdictSkipped &&
    Boolean(budgetLine) &&
    failedLines.length === 0 &&
    errorLines.length === 0;
  let reason = null;
  if (!ok) {
    if (errorLines.length) reason = `${test}: ${errorLines[0].trim().slice(0, 120)}`;
    else if (failedLines.length) reason = `${test}: ${failedLines[0].slice(0, 120)}`;
    else if (!verdictPass) reason = `${test}: no PASS verdict line`;
    else if (verdictSkipped) reason = `${test}: verdict reports skipped checks`;
    else if (!budgetLine) reason = `${test}: no [word budget] PASS line`;
    else reason = `${test}: runner reported failure`;
  }
  return { ok, test, words, reason };
}

export function runPlantedWordLint(cwd = root) {
  const sketchDir = path.join(cwd, "sketches", "core-loop");
  const namesJson = path.join(cwd, "scripts", "sketch-lint-names.json");
  const names = readFileSync(
    existsSync(namesJson) ? namesJson : path.join(sketchDir, "design-v3", "NAMES.md"),
    "utf8",
  );
  const bindings = readFileSync(path.join(sketchDir, "src", "core", "bindings.gd"), "utf8");
  const baselineFile = path.join(cwd, "scripts", "sketch-lint.baseline.json");
  const baseline = existsSync(baselineFile) ? JSON.parse(readFileSync(baselineFile, "utf8")) : {};
  const uiSource = SOURCES.find((s) => s.read === "ui");
  if (!uiSource) throw new Error("sketch-lint-words SOURCES has no ui source");
  const bans = parseNames(names);
  const keys = parseBoundKeys(bindings);
  const raw = lintFile(PLANT_PATH, PLANT_CODE, uiSource, { bans, keys });
  const afterBaseline = applyBaseline(raw.findings, baseline, () => true);
  const findings = afterBaseline.filter((item) => item.path === PLANT_PATH);
  const caught = findings.some((item) => item.rule === "W6");
  return { caught, findings };
}

export function runSketchLint(cwd = root) {
  const res = spawnSync(
    process.execPath,
    [path.join(cwd, "scripts", "sketch-lint.mjs"), "--sketch", "core-loop"],
    { cwd, encoding: "utf8", maxBuffer: 1 << 24 },
  );
  return {
    status: res.status ?? 1,
    output: `${res.stdout ?? ""}${res.stderr ?? ""}`,
  };
}

export function runWordBudgetTests(cwd = root) {
  const logsDir = mkdtempSync(path.join(os.tmpdir(), "words-on-screen-"));
  try {
    const args = [path.join(cwd, "scripts", "sketch-smoke.mjs"), "--sketch", "core-loop"];
    for (const test of BUDGET_TESTS) args.push("--test", test);
    const res = spawnSync(process.execPath, args, {
      cwd,
      env: { ...process.env, SMOKE_LOG_DIR: logsDir },
      encoding: "utf8",
      maxBuffer: 1 << 26,
    });
    const parsed = parseSmokeLog(String(res.stdout ?? ""));
    const byTest = new Map(parsed.map((row) => [row.test, row]));
    const runs = {};
    for (const test of BUDGET_TESTS) {
      const file = path.join(logsDir, `${test}.log`);
      const log = existsSync(file)
        ? readFileSync(file, "utf8")
        : `runner exit ${res.status}, no ${test}.log`;
      const row = byTest.get(test);
      runs[test] = {
        ok: res.status === 0 && (row ? row.ok : existsSync(file)),
        log,
      };
    }
    return { status: res.status ?? 1, runs };
  } finally {
    rmSync(logsDir, { recursive: true, force: true });
  }
}

export function buildReceipt({ lint, budget, plant, head, platform = process.platform }) {
  const lintGrade = gradeLintOutput(lint?.status ?? 1, lint?.output ?? "");
  const budgetGrades = BUDGET_TESTS.map((test) => {
    const entry = budget?.runs?.[test];
    return gradeBudgetLog(test, entry?.log ?? "", {
      runnerOk: Boolean(entry?.ok),
      platform,
    });
  });
  const plantCaught = Boolean(plant?.caught);
  const budgetOk = budgetGrades.every((g) => g.ok);
  const pass = lintGrade.ok && budgetOk && plantCaught;
  const parts = [];
  if (lintGrade.ok) {
    parts.push(
      `sketch-lint pass (0 findings${lintGrade.stringsRead !== null ? `, ${lintGrade.stringsRead} strings` : ""})`,
    );
  } else {
    parts.push(lintGrade.reason);
  }
  const budgetSummary = budgetGrades.map((g) =>
    g.ok ? `${g.test} PASS${g.words !== null ? ` (${g.words} HUD words)` : ""}` : g.reason,
  );
  parts.push(budgetSummary.join("; "));
  parts.push(
    plantCaught
      ? 'plant: W6 flagged planted label "Speed: 24 m/s"'
      : 'plant: planted label "Speed: 24 m/s" was not flagged by W6',
  );
  return { head, pass, measured: parts.join("; "), plant_caught: plantCaught };
}

export function gradeFilmReport(report, head) {
  if (!report || typeof report !== "object" || Array.isArray(report)) {
    return { ok: false, reason: "first-timer film report missing" };
  }
  if (!commitsMatch(report.head, head)) {
    return {
      ok: false,
      reason: `first-timer film head ${String(report.head).slice(0, 12)} does not match ${head.slice(0, 12)}`,
    };
  }
  const openCount = Array.isArray(report.findings)
    ? report.findings.filter((f) => ["blocker", "major", "minor"].includes(f.grade ?? f.severity))
        .length
    : Number(report.open_findings ?? 0);
  const ok = report.pass === true && openCount === 0;
  return {
    ok,
    reason: ok ? null : `first-timer film open findings=${openCount} pass=${Boolean(report.pass)}`,
  };
}

export function gradeControlFilmReport(report, head) {
  if (!report || typeof report !== "object" || Array.isArray(report)) {
    return { ok: false, plantCaught: false, reason: "control film report missing" };
  }
  if (!commitsMatch(report.head, head)) {
    return {
      ok: false,
      plantCaught: false,
      reason: `control film head ${String(report.head).slice(0, 12)} does not match ${head.slice(0, 12)}`,
    };
  }
  const caught = report.plant_caught === true || report.caught === true;
  return {
    ok: caught,
    plantCaught: caught,
    reason: caught ? null : "planted objective control film fault was not caught",
  };
}

export function buildAlphaReceipt({
  lint,
  budget,
  plant,
  filmReport,
  controlFilmReport,
  head,
  platform = process.platform,
}) {
  const base = buildReceipt({ lint, budget, plant, head, platform });
  const film = gradeFilmReport(filmReport, head);
  const control = gradeControlFilmReport(controlFilmReport, head);
  const plantCaught = base.plant_caught && control.plantCaught;
  const pass = base.pass && film.ok && plantCaught;
  const extras = [];
  if (film.ok) extras.push("first-timer GPU film PASS");
  else extras.push(film.reason);
  if (control.plantCaught) extras.push("control plant-objective film caught");
  else extras.push(control.reason);
  return {
    head,
    pass,
    measured: `${base.measured}; ${extras.join("; ")}`,
    plant_caught: plantCaught,
  };
}

export function produce({
  cwd = root,
  head = null,
  alpha = false,
  filmPath = null,
  controlFilmPath = null,
  runLint = runSketchLint,
  runBudget = runWordBudgetTests,
  runPlant = runPlantedWordLint,
  platform = process.platform,
} = {}) {
  const resolvedHead = cleanHead(cwd);
  if (head !== null && !commitsMatch(resolvedHead, head)) {
    throw new Error(
      `--head ${head} does not match clean checkout HEAD ${resolvedHead.slice(0, 12)}`,
    );
  }
  const lint = runLint(cwd);
  const budget = runBudget(cwd);
  const plant = runPlant(cwd);
  if (!alpha && !filmPath && !controlFilmPath) {
    return buildReceipt({ lint, budget, plant, head: resolvedHead, platform });
  }
  if (!filmPath || !controlFilmPath) {
    throw new Error("--film and --control-film are required with --alpha");
  }
  return buildAlphaReceipt({
    lint,
    budget,
    plant,
    filmReport: JSON.parse(readFileSync(filmPath, "utf8")),
    controlFilmReport: JSON.parse(readFileSync(controlFilmPath, "utf8")),
    head: resolvedHead,
    platform,
  });
}

export function parseArgs(argv) {
  const { values } = parseCliArgs(argv, {
    flags: ["alpha"],
    values: ["out", "head", "film", "control-film"],
  });
  if (values.head && !COMMIT.test(values.head)) {
    throw new Error(`--head requires 7 to 40 lowercase hex characters; got "${values.head}"`);
  }
  if (values.alpha && (!values.film || !values["control-film"])) {
    throw new Error("--alpha requires --film <file> and --control-film <file>");
  }
  return {
    alpha: values.alpha,
    out: values.out ?? null,
    head: values.head ?? null,
    filmPath: values.film ?? null,
    controlFilmPath: values["control-film"] ?? null,
  };
}

function main(argv) {
  let args;
  let receipt;
  try {
    args = parseArgs(argv);
    receipt = produce(args);
  } catch (e) {
    console.error(String(e?.message ?? e));
    return 2;
  }
  return writeReceiptOutput(receipt, args.out);
}

if (isMain(import.meta.url)) {
  process.exit(main(process.argv.slice(2)));
}
