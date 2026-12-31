#!/usr/bin/env node

import { spawn, spawnSync } from "node:child_process";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";

export const PYTHON_CHECKER_SCRIPT = path.join(REPO_ROOT, "scripts", "lib", "python-check.py");

function runPythonChecker(args, { input, pythonBin = "python3" } = {}) {
  const ran = spawnSync(pythonBin, ["-I", PYTHON_CHECKER_SCRIPT, ...args], {
    encoding: "utf8",
    input,
    maxBuffer: 32 * 1024 * 1024,
  });
  if (ran.error) {
    throw new Error(`check-python failed to start ${pythonBin}: ${ran.error.message}`);
  }
  if (ran.status !== 0) {
    throw new Error(
      `check-python exited ${ran.status}: ${String(ran.stderr ?? ran.stdout ?? "").trim()}`,
    );
  }
  return JSON.parse(ran.stdout);
}

export function checkPython(root = REPO_ROOT, { pythonBin = "python3" } = {}) {
  return runPythonChecker([path.resolve(root)], { pythonBin });
}

export function checkPythonAsync(root = REPO_ROOT, { pythonBin = "python3" } = {}) {
  return new Promise((resolve, reject) => {
    const child = spawn(pythonBin, ["-I", PYTHON_CHECKER_SCRIPT, path.resolve(root)], {
      stdio: ["ignore", "pipe", "pipe"],
    });
    const stdout = [];
    const stderr = [];
    child.stdout.on("data", (chunk) => stdout.push(chunk));
    child.stderr.on("data", (chunk) => stderr.push(chunk));
    child.once("error", (err) => {
      reject(new Error(`check-python failed to start ${pythonBin}: ${err.message}`));
    });
    child.once("close", (code) => {
      const outText = Buffer.concat(stdout).toString("utf8");
      const errText = Buffer.concat(stderr).toString("utf8");
      if (code !== 0) {
        reject(new Error(`check-python exited ${code}: ${(errText || outText).trim()}`));
        return;
      }
      try {
        resolve(JSON.parse(outText));
      } catch (err) {
        reject(new Error(`check-python returned invalid JSON: ${err.message}`));
      }
    });
  });
}

export function checkPythonSource(source, relPath = "input.py", { pythonBin = "python3" } = {}) {
  return runPythonChecker(["--stdin", relPath], { input: source, pythonBin }).findings;
}

export function checkPythonBatch(items, { pythonBin = "python3" } = {}) {
  return runPythonChecker(["--stdin-batch"], {
    input: JSON.stringify(items),
    pythonBin,
  }).results;
}

export function formatPythonFindings(findings) {
  return findings.map((f) => `[${f.rule}] ${f.file}:${f.line} — ${f.message}`).join("\n");
}

if (isMain(import.meta.url)) {
  const { values } = parseCliArgs(process.argv.slice(2), {
    flags: ["json"],
    values: ["root"],
  });
  const root = path.resolve(values.root ?? REPO_ROOT);
  const result = checkPython(root);
  if (values.json) {
    console.log(JSON.stringify(result, null, 2));
    if (result.findings.length > 0) process.exitCode = 1;
  } else if (result.findings.length > 0) {
    console.error(`check-python failed (${result.findings.length} finding(s)):`);
    console.error(formatPythonFindings(result.findings));
    process.exitCode = 1;
  } else {
    console.log(`Python checks passed: ${result.checkedFiles} .py files (P1-P5).`);
  }
}
