#!/usr/bin/env node
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { isMain, parseCliArgs, REPO_ROOT } from "./lib/cli.mjs";
import { gitExec, rangeMessages } from "./lib/git.mjs";
import { parsePlantDirectives } from "./plant-lines.mjs";

const HELP = `node scripts/prove-check.mjs --base <ref> [--node | --godot]

Proves that a change to game or tool code has a check. It takes the change out, keeps the tests, and runs the check:
it has to turn red. The change comes back in afterwards, also when a run is stopped with Ctrl-C.

The check is a test this change adds or edits; one that notices is enough. Is the code covered by an older one, name it in a commit message:
  Check: tests/warden_solid_test.gd
  Check: scripts/sketch-lint.test.mjs
  Check: sketch:lint
Can nothing turn red, because only the look, the speed or the wording of the code changed, say so:
  No-check: only the colour of the lamps
Changes to comments and to sentences in quotes need neither.
A test that is red only because it calls something the change adds is let through, labelled WEAK, not proven.

  --node    only the checks that run without the game, and the question whether there is a check at all
  --godot   only the checks that run the game`;

const SKETCH = "sketches/core-loop";
export const MAX_TRIES = 6;
export const MAX_TOTAL_MS = 300_000;
const TIMINGS = "scripts/sketch-fast.timings.json";

export const isGameTest = (file) => /^sketches\/core-loop\/tests\/[^/]+_test\.gd$/.test(file);
export const isNodeTest = (file) => /^scripts\/.+\.test\.mjs$/.test(file);
export const isGameCode = (file) =>
  /^sketches\/core-loop\/(?!tests\/|addons\/).+\.(?:gd|gdshader|gdshaderinc)$/.test(file);
export const isToolCode = (file) =>
  /^scripts\/.+\.(?:mjs|js|py|sh)$/.test(file) && !isNodeTest(file);
const isCode = (file) => isGameCode(file) || isToolCode(file);

const GD_PARTS = /"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|#.*$/gm;
const PLACES = /%[-+0-9.*]*[a-zA-Z%]|\{\w*\}/g;
const SENTENCE = /^[\p{L}\p{N}\s.,!?'’:…()-]*\p{L}\s+\p{L}[\p{L}\p{N}\s.,!?'’:…()-]*$/u;

// quirk: a quote is words only when it reads as a sentence; its places for values, a path or a shader are code.
const bareQuote = (part) => {
  if (part.startsWith("#")) return "";
  const inside = part.slice(1, -1);
  if (part.startsWith('"""') || !SENTENCE.test(inside.replace(PLACES, " "))) return part;
  return `"${(inside.match(PLACES) ?? []).join("")}"`;
};

export function bareCode(file, text) {
  const isLineComment = /\.(?:py|sh)$/.test(file) ? /^\s*#(?!!)/ : /^\s*\/\//;
  const kept = file.endsWith(".gd") ? text.replace(GD_PARTS, bareQuote) : text;
  return kept
    .split("\n")
    .map((line) => line.trimEnd())
    .filter((line) => line && !(isLineComment.test(line) && !file.endsWith(".gd")))
    .join("\n");
}

const CHECK_NAME = /^(?:sketch:lint|(?:\S*\/)?\w+_test(?:\.gd)?|scripts\/\S+\.test\.mjs)$/;

export function readLines(messages) {
  const found = { checks: [], why: null };
  for (const text of messages)
    for (const [, no, value] of text.matchAll(/^(No-)?[Cc]heck: *(\S.*)$/gm)) {
      const names = value.split(/[\s,]+/).filter(Boolean);
      if (no) found.why ??= value.trim();
      else if (names.every((name) => CHECK_NAME.test(name))) found.checks.push(...names);
    }
  return found;
}

export function fullName(name) {
  if (name === "sketch:lint" || isNodeTest(name) || isGameTest(name)) return name;
  const bare = path.posix.basename(name, ".gd");
  return /_test$/.test(bare) ? `${SKETCH}/tests/${bare}.gd` : name;
}

export function planProof(
  files,
  messages,
  { exists = () => true, plants = () => 0, ms = () => 0 } = {},
) {
  const code = files.filter(
    ({ file, old, now }) => isCode(file) && bareCode(file, old) !== bareCode(file, now),
  );
  const tests = files.filter(
    ({ file, status }) => (isGameTest(file) || isNodeTest(file)) && status !== "D",
  );
  const { checks, why } = readLines(messages);
  if (code.length === 0) {
    const idle = tests.filter(
      ({ file, status }) => status === "A" && isGameTest(file) && plants(file) === 0,
    );
    if (idle.length === 0 || why) return { state: "nothing", code: [], tries: [] };
    return {
      state: "missing",
      code: [],
      tries: [],
      say: `${idle[0].file} comes with no change to the code, so nothing shows that it can turn red; give it a "# PLANT --plant-… -> [the check]" line`,
    };
  }
  const named = [...new Set(checks.map(fullName))].filter(
    (name) => name === "sketch:lint" || exists(name),
  );
  if (named.length === 0 && tests.length === 0) {
    if (why) return { state: "excused", code, tries: [], say: why };
    if (checks.length > 0)
      return { state: "missing", code, tries: [], say: `"Check: ${checks[0]}" names no test` };
  }
  if (tests.length + named.length === 0)
    return {
      state: "missing",
      code,
      tries: [],
      say: `${code[0].file} changes and no check comes with it; add a test, or write "Check: <the test that covers it>" or "No-check: <why>" in a commit message`,
    };
  const order = { A: 0 };
  const isWanted = code.some(({ file }) => isGameCode(file)) ? isGameTest : isNodeTest;
  const fitting = tests.filter(({ file }) => isWanted(file));
  const tries = (fitting.length > 0 ? fitting : tests)
    .toSorted((a, b) => (order[a.status] ?? 1) - (order[b.status] ?? 1) || ms(a.file) - ms(b.file))
    .map(({ file }) => file);
  return { state: "own", code, why, tries: [...new Set([...named, ...tries])] };
}

export function judgeRun(run) {
  if (run.timedOut) return "slow";
  if (run.ok) return "green";
  const isLoadFault =
    /Parse Error|Failed to load|Could not (?:preload|find|resolve)|is not a function/;
  if (run.scriptErrors || !run.checks?.length || isLoadFault.test(run.output ?? "")) return "name";
  return "red";
}

function takeOut(root, code) {
  for (const { file, status, old } of code) {
    const full = path.join(root, file);
    if (status === "A") rmSync(full, { force: true });
    else {
      mkdirSync(path.dirname(full), { recursive: true });
      writeFileSync(full, old);
    }
  }
  let isBack = false;
  return () => {
    if (isBack) return;
    isBack = true;
    for (const { file, status, now } of code)
      if (status === "D") rmSync(path.join(root, file), { force: true });
      else {
        mkdirSync(path.dirname(path.join(root, file)), { recursive: true });
        writeFileSync(path.join(root, file), now);
      }
  };
}

const runNode = (root, args, timeout) => {
  const started = Date.now();
  const run = spawnSync(process.execPath, args, { cwd: root, encoding: "utf8", timeout });
  const output = `${run.stdout}${run.stderr}`;
  return {
    ok: run.status === 0,
    timedOut: run.error?.code === "ETIMEDOUT",
    scriptErrors: /ERR_MODULE_NOT_FOUND|does not provide an export named|Cannot find module/.test(
      output,
    ),
    output,
    checks: [...output.matchAll(/^\s*not ok \d+ - (.*)$/gm)].map((match) => match[1]),
    ms: Date.now() - started,
  };
};

function changedFiles(root, base) {
  const rows = gitExec(["diff", "--name-status", "--no-renames", base, "HEAD"], { cwd: root })
    .split("\n")
    .filter(Boolean)
    .map((line) => line.split("\t"));
  const read = (ref, file) => gitExec(["show", `${ref}:${file}`], { cwd: root, trim: false });
  return rows.map(([status, file]) => ({
    status,
    file,
    old: isCode(file) && status !== "A" ? read(base, file) : "",
    now: isCode(file) && status !== "D" ? read("HEAD", file) : "",
  }));
}

export async function prove(tries, { runOne, takeOutChange, log, limitMs = MAX_TOTAL_MS }) {
  const seen = [];
  let spent = 0;
  for (const name of tries.slice(0, MAX_TRIES)) {
    if (spent > limitMs) break;
    const putBack = takeOutChange();
    let without;
    try {
      without = await runOne(name);
    } finally {
      putBack();
    }
    spent += without.ms;
    const verdict = judgeRun(without);
    const red = without.checks?.length ? `: ${without.checks.slice(0, 2).join("; ")}` : "";
    if (verdict === "green" || verdict === "slow") {
      const what =
        verdict === "slow" ? "ran out of time" : "does not notice when the change is taken out";
      log(`  ${name} ${what} (${Math.round(without.ms / 1000)} s)`);
      seen.push({ name, proven: false });
      continue;
    }
    const withIt = await runOne(name);
    spent += withIt.ms;
    if (!withIt.ok) {
      log(`  ${name} is red with the change too, so it proves nothing`);
      seen.push({ name, proven: false });
      continue;
    }
    const isWeak = verdict === "name";
    log(
      `  ${isWeak ? "WEAK: " : ""}${name} turns red without the change${isWeak ? ", but only because it asks for something the change adds" : red} (${Math.round(without.ms / 1000)} s)`,
    );
    seen.push({ name, proven: !isWeak, isWeak });
    if (!isWeak) break;
  }
  const isProven = seen.some((row) => row.proven);
  const isWeak = !isProven && seen.some((row) => row.isWeak);
  return { isProven, isWeak, seen, spent };
}

async function main(argv) {
  const { values } = parseCliArgs(argv, { flags: ["help", "node", "godot"], values: ["base"] });
  if (values.help) {
    console.log(HELP);
    return 0;
  }
  const root = REPO_ROOT;
  const base = gitExec(["merge-base", values.base ?? "origin/t3/trunk", "HEAD"], { cwd: root });
  const files = changedFiles(root, base);
  const messages = rangeMessages(base, { cwd: root });
  const timings = JSON.parse(readFileSync(path.join(root, TIMINGS), "utf8")).tests ?? {};
  const plan = planProof(files, messages, {
    exists: (file) => existsSync(path.join(root, file)),
    plants: (file) => parsePlantDirectives(readFileSync(path.join(root, file), "utf8")).length,
    ms: (file) => timings[file.slice(SKETCH.length + 1)] ?? 20_000,
  });
  if (plan.state === "nothing") {
    console.log("prove-check pass: no game or tool code changes");
    return 0;
  }
  if (plan.state === "missing") {
    console.log(`prove-check fail: ${plan.say}`);
    return 1;
  }
  if (plan.state === "excused") {
    console.log(`prove-check pass: No-check: ${plan.say}`);
    return 0;
  }
  const isGame = (name) => isGameTest(name);
  const isGameTouched = files.some(({ file }) => file.startsWith(`${SKETCH}/`));
  if (values.node && plan.tries.some(isGame) && !isGameTouched) {
    console.log("prove-check fail: a change to the tools needs a check that runs without the game");
    return 1;
  }
  const tries = plan.tries.filter((name) =>
    values.node ? !isGame(name) : values.godot ? isGame(name) : true,
  );
  if (tries.length === 0) {
    console.log(
      `prove-check pass here: ${plan.tries.length} check(s) are proven by the other half`,
    );
    return 0;
  }
  const dirty = execFileSync(
    "git",
    ["status", "--porcelain", "--", ...plan.code.map(({ file }) => file)],
    {
      cwd: root,
      encoding: "utf8",
    },
  );
  if (dirty) {
    console.log("prove-check fail: commit your changes first, they would be overwritten");
    return 2;
  }
  let putBack = () => {};
  const stop = () => {
    putBack();
    process.exit(130);
  };
  process.on("SIGINT", stop);
  process.on("SIGTERM", stop);
  const { runGodot } = tries.some(isGame) ? await import("./sketch-fast.mjs") : {};
  const { testTimeoutMs } = tries.some(isGame) ? await import("./sketch-smoke.mjs") : {};
  const runOne = (name) => {
    if (name === "sketch:lint")
      return runNode(
        root,
        ["scripts/sketch-lint.mjs", "--sketch", "core-loop", "--skip-model-check"],
        60_000,
      );
    if (!isGame(name)) return runNode(root, ["--test", "--test-reporter=tap", name], 60_000);
    const source = readFileSync(path.join(root, name), "utf8");
    return runGodot(
      path.join(root, SKETCH),
      name.slice(SKETCH.length + 1),
      testTimeoutMs(source, 1),
    );
  };
  const { isProven, isWeak, spent } = await prove(tries, {
    runOne,
    takeOutChange: () => (putBack = takeOut(root, plan.code)),
    log: console.log,
  });
  const seconds = Math.round(spent / 1000);
  if (isProven) {
    console.log(`prove-check pass in ${seconds} s`);
    return 0;
  }
  if (plan.why && !isWeak) {
    console.log(`prove-check pass: No-check: ${plan.why}`);
    return 0;
  }
  if (isWeak) {
    const say =
      "weak check, not a proof: the test is red without the change only because it calls something the change adds. Let it look at what the player or the tool gets";
    console.log(`prove-check WEAK in ${seconds} s: ${say}`);
    if (process.env.GITHUB_ACTIONS) console.log(`::warning title=Weak check::${say}`);
    return 0;
  }
  console.log(
    `prove-check fail in ${seconds} s: with the change taken out, nothing turns red. Make the test notice it, or write "No-check: <why>" in a commit message`,
  );
  return 1;
}

if (isMain(import.meta.url)) main(process.argv.slice(2)).then((code) => process.exit(code));
