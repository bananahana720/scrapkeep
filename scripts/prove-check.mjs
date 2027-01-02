#!/usr/bin/env node
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { isMain, parseCliArgs, REPO_ROOT } from "./lib/cli.mjs";
import { gitExec, rangeCommits } from "./lib/git.mjs";
import { addedFunctions, emptied, plantEmpty } from "./lib/plant-empty.mjs";
import { judgeLooks } from "./looked-lines.mjs";
import { parsePlantDirectives } from "./plant-lines.mjs";

const HELP = `node scripts/prove-check.mjs --base <ref> [--node | --lint | --godot | --ask]

Proves that a change to game or tool code has a check. It takes the change out, keeps the tests, and runs the check:
it has to turn red. The change comes back in afterwards, also when a run is stopped with Ctrl-C.

The check is a test this change adds or edits; one that notices is enough. Named ones go first, and the first nine quick ones of them before the others. Is the code covered by an older one, name it in a commit message:
  Check: tests/warden_solid_test.gd
  Check: scripts/sketch-lint.test.mjs
  Check: sketch:lint
Can nothing turn red, because only the look, the speed or the wording of the code changed, say so:
  No-check: only the colour of the lamps
It speaks for the files of its own commit, and for a file it names: "No-check: lamp.gd only the colour".
Park maps and scenes count as code. Changes to comments and to sentences in quotes need neither.

A change to what the player sees also needs somebody who looked at it, or a word on why nobody could:
  Looked: fresh reviewer, idle_loop from the front at a quarter of the speed, both sides of the seam
  Not-looked: this machine cannot draw it
  Not-looked: nothing to see, only a type
It is a claim, so it is printed as one. A change after it needs a new line.

A test that is red only because it calls something the change adds has to notice a planted fault as well: up to three
functions that the change adds do nothing, one after the other. It fails when it notices none and every one it calls by name was tried.
With no such function to empty the test is let through, labelled WEAK, not proven.

  --node    only the checks that run without the game, and the questions whether there is a check and who looked
  --lint    only the sketch lint: on GitHub only the lint job has every file it reads
  --godot   only the checks that run the game
  --ask     run nothing, only say what the commit messages still have to say before the work is handed over`;

const SKETCH = "sketches/core-loop";
// quirk: the measured times are 1.68 times shorter than GitHub's (GITHUB_SLOWNESS in sketch-fast.mjs), so this is 29 s there.
const QUICK_MS = 17_000;
const QUICK_FIRST = 9;
export const MAX_TRIES = 20 + QUICK_FIRST;
export const MAX_TOTAL_MS = 300_000;
// quirk: GitHub's job has 45 minutes, its tests come first, and a job that runs over is cancelled without a word.
export const MAX_STEP_MS = 25 * 60_000;
// quirk: kept aside for the planted faults, or a check that is red for a name alone would pass because the time was gone.
export const PLANTS_MS = 5 * 60_000;
const TIMINGS = "scripts/sketch-fast.timings.json";

export const isGameTest = (file) => /^sketches\/core-loop\/tests\/[^/]+_test\.gd$/.test(file);
export const isNodeTest = (file) => /^scripts\/.+\.test\.(?:mjs|ts)$/.test(file);
export const isGameCode = (file) =>
  /^sketches\/core-loop\/(?!tests\/|addons\/).+\.(?:gd|gdshader|gdshaderinc)$/.test(file);
export const isToolCode = (file) =>
  /^(?:scripts|tools\/cloud)\/.+\.(?:mjs|js|ts|py|sh)$/.test(file) && !isNodeTest(file);
export const isGameData = (file) =>
  /^sketches\/core-loop\/(?:src\/.+\.(?:json|tscn|tres|heights)|assets\/park\/.+\.(?:json|tres|res|bin))$/.test(
    file,
  );
const isGame = (file) => isGameCode(file) || isGameData(file);
const isText = (file) => isGameCode(file) || isToolCode(file);

const QUOTES = String.raw`"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'`;
// quirk: a pattern like /"/ or /a\/\/b/ would otherwise open a quote or a comment that is not there.
const PATTERN = String.raw`(?<=(?:^|[=(,:;!&|?{}[>]|\breturn)\s*)\/(?![/*])(?:\\.|\[(?:\\.|[^\]\\\n])*\]|[^/\\\n[])+\/`;
const HASH = new RegExp(String.raw`"""[\s\S]*?"""|'\'\'[\s\S]*?'\'\'|${QUOTES}|#.*$`, "gm");
const SLASH = new RegExp(
  String.raw`${PATTERN}|\`(?:\\.|\$\{(?:[^{}\`]|\`[^\`]*\`|\{[^{}]*\})*\}|[^\`\\])*\`|${QUOTES}|\/\*[\s\S]*?\*\/|\/\/.*$`,
  "gm",
);
const PLACES = /%[-+0-9.*]*[a-zA-Z%]|\{\w*\}/g;
const SENTENCE = /^[\p{L}\p{N}\s.,!?'’:…()-]*\p{L}\s+\p{L}[\p{L}\p{N}\s.,!?'’:…()-]*$/u;
const KEY_BEFORE =
  /(?:[=!]=|\b(?:get_node|get_node_or_null|has_node|find_child|has|get|case)\s*\(?|[\w\])]\[)\s*$/;
const KEY_AFTER = /^\s*(?:[=!]=|:(?!=)|in\b)/;

// quirk: a quote is words only when it reads as a sentence; its places for values, a path, a key or a shader are code.
const bareQuote = (part, at, whole) => {
  if (/^(?:#|\/\/|\/\*)/.test(part)) return part.includes("\n") ? "\n" : "";
  const inside = part.slice(1, -1);
  if (!/^(?:"(?!"")|'(?!''))/.test(part) || !SENTENCE.test(inside.replace(PLACES, " ")))
    return part;
  const isKey =
    KEY_BEFORE.test(whole.slice(Math.max(0, at - 30), at)) ||
    KEY_AFTER.test(whole.slice(at + part.length, at + part.length + 8));
  return isKey ? part : `"${(inside.match(PLACES) ?? []).join("")}"`;
};

export function bareCode(file, text) {
  let kept = text;
  if (file.endsWith(".sh")) kept = text.replace(/^\s*#(?!!).*$/gm, "");
  else kept = text.replace(/\.(?:gd|py)$/.test(file) ? HASH : SLASH, bareQuote);
  return kept
    .split("\n")
    .map((line) => line.trimEnd())
    .filter(Boolean)
    .join("\n");
}

const CHECK_NAME = /^(?:sketch:lint|(?:\S*\/)?\w+_test(?:\.gd)?|scripts\/\S+\.test\.(?:mjs|ts))$/;

export function readLines(commits) {
  const found = { checks: [], excuses: [] };
  for (const { text, files } of commits) {
    const whys = [];
    for (const [, no, value] of text.matchAll(/^(No-)?[Cc]heck: *(\S.*)$/gm)) {
      const names = value.split(/[\s,]+/).filter(Boolean);
      if (no) whys.push(value.trim());
      else if (names.every((name) => CHECK_NAME.test(name))) found.checks.push(...names);
    }
    found.excuses.push({ why: whys.join("; "), files });
  }
  return found;
}

// quirk: a later commit that says "No-check" about a readme must not speak for the code of an earlier one.
export function excuseFor(file, excuses) {
  const names = (why) => why.split(/[\s,;:"'`()]+/).includes(path.posix.basename(file));
  const named = excuses.find(({ why }) => why && names(why));
  if (named) return named.why;
  const touching = excuses.filter(({ files }) => files.includes(file));
  return touching.length > 0 && touching.every(({ why }) => why) ? touching[0].why : null;
}

export function fullName(name) {
  if (name === "sketch:lint" || isNodeTest(name) || isGameTest(name)) return name;
  const bare = path.posix.basename(name, ".gd");
  return /_test$/.test(bare) ? `${SKETCH}/tests/${bare}.gd` : name;
}

export function planProof(
  files,
  commits,
  { exists = () => true, plants = () => 0, ms = () => 0 } = {},
) {
  const code = files.filter(
    ({ file, old, now }) =>
      isGameData(file) || (isText(file) && bareCode(file, old) !== bareCode(file, now)),
  );
  const isTest = (file) => isGameTest(file) || isNodeTest(file);
  const tests = files.filter(({ file, status }) => isTest(file) && status !== "D");
  const { checks, excuses } = readLines(commits);
  if (code.length === 0) {
    const idle = tests.find(
      ({ file, status }) =>
        status === "A" && isGameTest(file) && plants(file) === 0 && !excuseFor(file, excuses),
    );
    const edited = files.filter(({ file, status }) => isTest(file) && status !== "A");
    if (!idle) return { state: "nothing", tries: [], edited: edited.map(({ file }) => file) };
    return {
      state: "missing",
      tries: [],
      say: `${idle.file} comes with no change to the code, so nothing shows that it can turn red; give it a "# PLANT --plant-… -> [the check]" line`,
    };
  }
  const bare = code.filter(({ file }) => !excuseFor(file, excuses));
  const why = bare.length === 0 ? excuseFor(code[0].file, excuses) : null;
  const all = [...new Set(checks.map(fullName))].filter(
    (name) => name === "sketch:lint" || exists(name),
  );
  // quirk: an older commit may name a test of the tools whose change has since come in by another way, and then nothing can turn it red.
  const fresh = all.filter(
    (name) => !isNodeTest(name) || code.some(({ file }) => isToolCode(file)),
  );
  const named = fresh.length + tests.length > 0 ? fresh : all;
  if (tests.length + named.length === 0) {
    if (why) return { state: "excused", tries: [], say: why };
    const say =
      checks.length > 0
        ? `"Check: ${checks[0]}" names no test`
        : `${bare[0].file} changes and no check comes with it; add a test, or write "Check: <the test that covers it>" or "No-check: ${path.posix.basename(bare[0].file)} <why>" in a commit message`;
    return { state: "missing", tries: [], say };
  }
  const isWanted = code.some(({ file }) => isGame(file)) ? isGameTest : isNodeTest;
  const fitting = tests.filter(({ file }) => isWanted(file));
  const tries = (fitting.length > 0 ? fitting : tests)
    .toSorted(
      (a, b) => Number(b.status === "A") - Number(a.status === "A") || ms(a.file) - ms(b.file),
    )
    .map(({ file }) => file);
  // quirk: one that notices is enough, and a batch names dozens in no order, some of them nine minutes long and played twice.
  // quirk: so a few quick ones go first: few enough that the time for the next one is still there when none notices.
  const quickOnes = named.filter((name) => ms(name) <= QUICK_MS).slice(0, QUICK_FIRST);
  return {
    state: "own",
    code,
    bare,
    why,
    quick: quickOnes,
    tries: [...new Set([...quickOnes, ...named, ...tries])],
  };
}

const few = (files) => {
  const more = files.length > 4 ? ` and ${files.length - 4} more` : "";
  return `${files
    .slice(0, 4)
    .map((file) => path.posix.basename(file))
    .join(", ")}${more}`;
};

export function unnamedBy(source, code) {
  return code
    .map(({ file }) => file)
    .filter((file) => !source.includes(path.posix.parse(file).name));
}

export function judgeRun(run) {
  if (run.timedOut) return "slow";
  if (run.ok) return "green";
  const isLoadFault =
    /Parse Error|Failed to load|Could not (?:preload|find|resolve)|is not a function/;
  if (run.scriptErrors || !run.checks?.length || isLoadFault.test(run.output ?? "")) return "name";
  return "red";
}

// quirk: git writes the files, so baked maps stay whole and a script keeps the right to run.
export function takeOut(root, base, code) {
  const move = (ref, gone) => {
    for (const { file, status } of code)
      if (status === gone) rmSync(path.join(root, file), { force: true });
    const rest = code.filter(({ status }) => status !== gone).map(({ file }) => file);
    if (rest.length > 0)
      // quirk: GitHub's job checks out a part of the tree, and git names a file outside it "not known".
      execFileSync(
        "git",
        ["restore", `--source=${ref}`, "--worktree", "--ignore-skip-worktree-bits", "--", ...rest],
        { cwd: root },
      );
  };
  let isBack = false;
  move(base, "A");
  return () => {
    if (isBack) return;
    isBack = true;
    move("HEAD", "D");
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
    old: isText(file) && status !== "A" ? read(base, file) : "",
    now: isText(file) && status !== "D" ? read("HEAD", file) : "",
  }));
}

// quirk: one play never lasts past the end of the step.
export const playMs = (ownMs, until, now = Date.now()) =>
  Math.max(1000, Math.min(ownMs, until - now));

export async function prove(
  tries,
  { runOne, takeOutChange, log, quick = [], limitMs = MAX_TOTAL_MS, isLate = () => false },
) {
  const seen = [];
  let spent = 0;
  let spentQuick = 0;
  for (const name of tries.slice(0, MAX_TRIES)) {
    // quirk: the quick ones have time of their own, or they would take the turn of a slow one that notices.
    if (spent - spentQuick > limitMs || isLate()) break;
    const putBack = takeOutChange();
    let without;
    try {
      without = await runOne(name);
    } finally {
      putBack();
    }
    spent += without.ms;
    if (quick.includes(name)) spentQuick += without.ms;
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
    if (quick.includes(name)) spentQuick += withIt.ms;
    if (!withIt.ok) {
      log(
        withIt.timedOut
          ? `  ${name} ran out of time with the change, so it proves nothing`
          : `  ${name} is red with the change too, so it proves nothing`,
      );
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

const HALVES = ["node", "lint", "godot"];

// quirk: which job of GitHub plays a check. The node job lacks baked park files, so the lint would be red there for that.
export const halfOf = (name) =>
  isGameTest(name) ? "godot" : name === "sketch:lint" ? "lint" : "node";

async function main(argv) {
  const { values } = parseCliArgs(argv, {
    flags: ["help", "node", "lint", "godot", "ask"],
    values: ["base"],
  });
  if (values.help) {
    console.log(HELP);
    return 0;
  }
  const root = REPO_ROOT;
  const base = gitExec(["merge-base", values.base ?? "origin/t3/trunk", "HEAD"], { cwd: root });
  const files = changedFiles(root, base);
  const commits = rangeCommits(base, { cwd: root });
  const looks =
    values.godot || values.lint
      ? { ok: true, says: [] }
      : judgeLooks(files, rangeCommits(base, { cwd: root, merges: true }), bareCode);
  for (const say of looks.says) console.log(say);
  if (looks.notSeen > 0 && process.env.GITHUB_ACTIONS)
    console.log(`::warning title=Not checked by eye::${looks.notSeen} file(s), see the log`);
  const code = await proveCode(values, { root, base, files, commits });
  return code || (looks.ok ? 0 : 1);
}

async function proveCode(values, { root, base, files, commits }) {
  const timings = JSON.parse(readFileSync(path.join(root, TIMINGS), "utf8")).tests ?? {};
  const plan = planProof(files, commits, {
    exists: (file) => existsSync(path.join(root, file)),
    plants: (file) => parsePlantDirectives(readFileSync(path.join(root, file), "utf8")).length,
    ms: (file) => timings[file.slice(SKETCH.length + 1)] ?? 20_000,
  });
  if (plan.state === "nothing") {
    const { edited } = plan;
    const note =
      edited.length > 0 ? `; tests changed on their own, unproven: ${edited.join(", ")}` : "";
    console.log(`prove-check pass: no game or tool code changes${note}`);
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
  if (values.ask) return 0;
  const isGameTouched = files.some(({ file }) => file.startsWith(`${SKETCH}/`));
  if (values.node && plan.tries.some(isGameTest) && !isGameTouched) {
    console.log("prove-check fail: a change to the tools needs a check that runs without the game");
    return 1;
  }
  const tries = plan.tries.filter((name) =>
    HALVES.some((half) => values[half]) ? values[halfOf(name)] : true,
  );
  if (tries.length === 0) {
    const tools = plan.bare.filter(({ file }) => isToolCode(file)).map(({ file }) => file);
    if (values.node && tools.length > 0)
      console.log(`  no check without the game comes with ${tools.join(", ")}`);
    console.log(`prove-check pass here: ${plan.tries.length} check(s) are proven by another job`);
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
  const { pullTimeoutMs, runGodot } = tries.some(isGameTest)
    ? await import("./sketch-fast.mjs")
    : {};
  let until = Date.now() + MAX_STEP_MS - PLANTS_MS;
  const runOne = (name) => {
    if (name === "sketch:lint")
      return runNode(
        root,
        ["scripts/sketch-lint.mjs", "--sketch", "core-loop", "--skip-model-check"],
        60_000,
      );
    if (!isGameTest(name)) return runNode(root, ["--test", "--test-reporter=tap", name], 60_000);
    const source = readFileSync(path.join(root, name), "utf8");
    return runGodot(
      path.join(root, SKETCH),
      name.slice(SKETCH.length + 1),
      playMs(pullTimeoutMs(source), until),
    );
  };
  const { isProven, isWeak, seen, spent } = await prove(tries, {
    runOne,
    takeOutChange: () => (putBack = takeOut(root, base, plan.code)),
    log: console.log,
    quick: plan.quick,
    isLate: () => Date.now() > until,
  });
  until += PLANTS_MS;
  const seconds = Math.round(spent / 1000);
  if (isProven) {
    const { name } = seen.find((row) => row.proven);
    const source = name === "sketch:lint" ? "" : readFileSync(path.join(root, name), "utf8");
    const rest = unnamedBy(source, plan.bare);
    if (rest.length > 0) console.log(`  ${name} does not name ${few(rest)}: not proven one by one`);
    console.log(`prove-check pass in ${seconds} s`);
    return 0;
  }
  const weakest = seen.find((row) => row.isWeak);
  const weakSource =
    weakest && weakest.name !== "sketch:lint"
      ? readFileSync(path.join(root, weakest.name), "utf8")
      : "";
  if (plan.why && !isWeak) {
    console.log(`prove-check pass: No-check: ${plan.why}`);
    return 0;
  }
  const answer = isWeak
    ? await plantEmpty(weakest.name, addedFunctions(plan.code, weakSource), {
        runOne,
        plant: ({ file, name }) => {
          const whole = path.join(root, file);
          const text = readFileSync(whole, "utf8");
          writeFileSync(whole, emptied(file, text, name));
          return (putBack = () => writeFileSync(whole, text));
        },
        log: console.log,
        limitMs: until - Date.now(),
      })
    : "none";
  if (answer === "red") {
    console.log("prove-check pass: the check notices a planted fault");
    return 0;
  }
  if (answer === "deaf") {
    console.log(
      `prove-check fail: ${weakest.name} calls what the change adds, but stays green when that does nothing. Let it look at what comes out, or name the check that notices in a "Check:" line`,
    );
    return 1;
  }
  if (isWeak) {
    const say =
      "weak check, not a proof: the test is red without the change only because it calls something the change adds. Let it look at what the player or the tool gets";
    console.log(`prove-check WEAK in ${seconds} s: ${say}`);
    if (process.env.GITHUB_ACTIONS) console.log(`::warning title=Weak check::${say}`);
    return 0;
  }
  const left = tries.length - seen.length;
  if (left > 0)
    console.log(
      `  ${left} more not tried; put the one that notices in a "Check:" line, those go first`,
    );
  console.log(
    `prove-check fail in ${seconds} s: with the change taken out, nothing turns red. Make the test notice it, or write "No-check: <why>" in a commit message`,
  );
  return 1;
}

if (isMain(import.meta.url)) main(process.argv.slice(2)).then((code) => process.exit(code));
