import { spawnSync } from "node:child_process";
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { spawnCollect } from "./sketch-smoke.mjs";
import {
  ROOT_FILES_ALLOWED,
  SKILL_LINK,
  bridgeFindings,
  carriedPrs,
  checkLabels,
  checksRemoved,
  hygieneFindings,
  mergedBranch,
  placeholderIncrease,
  removedChecks,
} from "./lib/fast-diff-checks.mjs";
import {
  BATCH_MAX_MS,
  BATCH_MAX_TESTS,
  BATCH_TEST_MAX_MS,
  IMPORT_TRIES,
  batchable,
  batchableText,
  countChecks,
  evaluateBatchOutput,
  globToRegExp,
  importWithRetry,
  isBot,
  isSolo,
  judge,
  linuxLeakLines,
  matchesGlob,
  runGodotBatch,
  scriptErrorCount,
  splitBatch,
  takeBatchPacked,
  testFixedFps,
  testTimeoutMs,
} from "./lib/godot-test-runner.mjs";
import { codeOf, judgedKind } from "./lib/comment-lines.mjs";
import { acquireMachine } from "./lib/machine-lock.mjs";
import { killGroup, runProcess } from "./lib/proc.mjs";
import { runnerReceiptBaseName, runnerReceiptPath, writeJsonReceipt } from "./lib/receipt.mjs";
import {
  mainRedLedger,
  printedLabel,
  readLedger,
  readMainReds,
  runFailure,
} from "./known-failing.mjs";
import { checkImportStamp, godotIdentity, writeImportStamp } from "./import-stamp.mjs";
import { resolveGodotBinary, withScratchGodotEnv } from "./godot-home.mjs";
import { discoverTestFiles, shuffleFiles } from "./ci/node-tests.mjs";
import { packDurationShards } from "./ci/shard-plan.mjs";
import { diffTokenStreams, lexGd } from "./token-diff.mjs";
import { git, gitOptional } from "./lib/git.mjs";
import { flagValue, isMain } from "./lib/cli.mjs";

const binary = resolveGodotBinary();

export {
  BATCH_MAX_MS,
  BATCH_MAX_TESTS,
  BATCH_TEST_MAX_MS,
  ROOT_FILES_ALLOWED,
  SKILL_LINK,
  batchable,
  bridgeFindings,
  carriedPrs,
  checkLabels,
  checksRemoved,
  hygieneFindings,
  mergedBranch,
  placeholderIncrease,
  removedChecks,
  splitBatch,
  takeBatchPacked,
};

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
export const SKETCH = "sketches/core-loop";
const TIMINGS_FILE = path.join(root, "scripts", "sketch-fast.timings.json");
const RECEIPT_SCHEMA = "scrapkeep-fast-receipt/1";
export const DEFAULT_ESTIMATE_MS = 180_000;
export const UNKNOWN_BOT_NAME = /^(bot_.*|.*_sweep_.*)\.gd$/;
export const HUB_TESTS = 25;
const SOURCE_READER = "res://tests/support/source_scan.gd";
const FOLDER_SCAN = /\.(?:sources|matching|captures)\s*\(|&?["'](?:sources|matching|captures)["']/;
const FOLDER_LISTER = new RegExp(
  `\\bDirAccess\\s*\\.\\s*(?:open|get_files_at|get_directories_at)\\s*\\(|${FOLDER_SCAN.source}`,
);
const SCANNED_SCRIPT = /^(?:src|tools)\/.+\.gd$/;
const STAND_IN_FILE = /^tests\/(?:doubles|support)\/[^/]+\.gd$/;
const TOP_FUNC = /^(?:static\s+|@[a-z0-9_]+(?:\([^)]*\))?\s+)*func\s+([A-Za-z_]\w*)/gm;
const RES_EXTENDS = /^extends\s+["']res:\/\/([^"']+)["']/m;
const INNER_CLASS = /^class\s+[A-Za-z_]\w*(?:\s+extends\s+["']res:\/\/([^"']+)["'])?/;
const CALLED = /\.([A-Za-z]\w*)\s*\(/g;
export const CANARY_COUNT = 4;
export const ALWAYS = [
  "tests/unit_suite_test.gd",
  "tests/new_world_cost_test.gd",
  "tests/colour_meanings_test.gd",
  "tests/app_shell_test.gd",
  "tests/identity_value_lint_test.gd",
  "tests/asset_registry_test.gd",
  "tests/test_tool_owners_test.gd",
  "tests/every_script_compiles_test.gd",
];
export const PATH_RULES = [
  {
    name: "park data",
    match: /(^|\/)parks?\/|(^|\/)park_[^/]*$/,
    tests: [
      "tests/park_park_*",
      "tests/park_bake_fresh_test.gd",
      "tests/park_bake_spike_test.gd",
      "tests/park_graph_test.gd",
      "tests/park_regions_test.gd",
      "tests/park_anchor_span_test.gd",
      "tests/park_field_posts_test.gd",
      "tests/park_dressing_pin_test.gd",
      "tests/park_props_test.gd",
      "tests/park_schema_test.gd",
      "tests/spillway_finds_test.gd",
    ],
  },
  {
    name: "asset registry and model kits",
    match: /^assets\/.*\.(?:glb|png|jpg|jpeg|webp|hdr|json)$|^assets\/registry\.d\//,
    tests: [
      "tests/asset_registry_test.gd",
      "tests/dress_mds_assets_test.gd",
      "tests/dress_mdm_assets_test.gd",
    ],
  },
  {
    name: "map standard",
    match: /(^|\/)parks?\/|(^|\/)park_[^/]*$/,
    tests: [
      "tests/park_landmark_sight_test.gd",
      "tests/site_markers_test.gd",
      "tests/park_fight_bowl_test.gd",
      "tests/park_feature_census_test.gd",
      "tests/park_breath_test.gd",
      "tests/park_rhythm_test.gd",
      "tests/handover_rows_test.gd",
      "tests/park_scrap_lines_test.gd",
      "tests/park_scrap_trail_test.gd",
      "tests/dam_incline_yard_test.gd",
    ],
  },
  {
    name: "bot driver parts",
    match: /^tools\/bot_[a-z0-9_]+\.gd$/,
    tests: ["tests/skill_band_test.gd", "tests/matchup_lab_driver_test.gd"],
  },
  {
    name: "bot tree picks",
    match: /^tools\/bot_tree_picks\.gd$/,
    tests: [
      "tests/late_offer_test.gd",
      "tests/tree_bot_test.gd",
      "tests/tree_bot_later_seeds_test.gd",
      "tests/bot_cadence_band_test.gd",
      "tests/seed_replay_test.gd",
    ],
  },
];
export const NODE_PATH_RULES = [
  {
    name: "park prop far meshes",
    match: /(^|\/)park\/props\/|^tools\/model_audit\.py$/,
    tests: ["scripts/far-faults.test.mjs"],
  },
  {
    name: "asset budget audit",
    match:
      /^(tools\/budget_audit\.mjs|assets\/asset_budgets\.json|assets\/registry\.json)$|^assets\/models\//,
    tests: ["scripts/budget-audit.test.mjs"],
  },
  {
    name: "palette",
    match:
      /^(src\/core\/palette\.gd|tools\/blender\/common\.py|tools\/blender\/park\/props\/kit\.py|tools\/palette_gd\.py|tools\/icons\/)/,
    tests: ["scripts/palette-gd.test.mjs", "tests/palette-kit.test.js"],
  },
  {
    name: "asset registry refs",
    match:
      /^assets\/registry(?:\.d\/|\.json$)|^tools\/fold_registry\.py$|^src\/(?:boss|build|combat|presentation|world)\/.+\.gd$/,
    tests: ["scripts/registry-refs.test.mjs"],
  },
  {
    name: "teardown noise",
    match: /^tests\/support\/teardown_noise\.gd$/,
    tests: ["scripts/lib/godot-test-runner.test.mjs"],
  },
];

export function nodeTestsForPaths(paths, rules = NODE_PATH_RULES) {
  return [
    ...new Set(
      rules
        .filter((rule) => paths.some((file) => rule.match.test(file)))
        .flatMap((rule) => rule.tests),
    ),
  ].sort();
}

export const SHARD_RULES = [
  {
    name: "movement, boss, posture or damage",
    match: /^src\/(movement|boss)\/|posture|damage/,
    tests: ["tests/posture_bands_reactor_test.gd", "tests/alpha_posture_bands_*"],
  },
];
const TEXT_EXTENSIONS = new Set([".gd", ".tscn", ".tres", ".godot", ".cfg", ".json", ".gdshader"]);

export function normalizeTestPattern(pattern) {
  return String(pattern)
    .replace(/^res:\/\//, "")
    .replace(/^sketches\/core-loop\//, "")
    .replace(/^tests\//, "")
    .replace(/\.gd$/, "");
}

export function resolveNamedTests(allTests, patterns) {
  const normalized = patterns.map(normalizeTestPattern);
  return allTests
    .filter((rel) => {
      const name = path.posix.basename(rel, ".gd");
      return normalized.some((glob) => matchesGlob(glob, name));
    })
    .sort();
}

export function unmatchedTestPatterns(allTests, patterns) {
  return patterns.filter((pattern) => resolveNamedTests(allTests, [pattern]).length === 0);
}

export function parseArgs(argv) {
  const options = {
    base: "origin/main",
    budgetS: 900,
    dryRun: false,
    receipt: "fast",
    width: null,
    baseCheck: true,
    batch: true,
    shuffle: false,
    seed: null,
    ciGodotOnly: false,
    shard: null,
    pre: [],
    tests: [],
  };
  let explicitBaseCheck = null;
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--base") options.base = flagValue(argv, ++i, "a value, a ref such as origin/main");
    else if (arg === "--budget")
      options.budgetS = Number(flagValue(argv, ++i, "a value, seconds such as 900"));
    else if (arg === "--dry-run") options.dryRun = true;
    else if (arg === "--receipt")
      options.receipt = flagValue(argv, ++i, "a value, a label such as fast");
    else if (arg === "--width")
      options.width = Number(flagValue(argv, ++i, "a value, a lane count such as 4"));
    else if (arg === "--base-check") explicitBaseCheck = true;
    else if (arg === "--no-base-check") explicitBaseCheck = false;
    else if (arg === "--no-batch") options.batch = false;
    else if (arg === "--shuffle") options.shuffle = true;
    else if (arg === "--ci-godot-only") options.ciGodotOnly = true;
    else if (arg === "--shard") {
      if (i + 1 >= argv.length) throw new Error("--shard requires INDEX/TOTAL");
      const raw = argv[++i];
      if (!/^\d+\/\d+$/.test(raw)) {
        throw new Error(`--shard must be INDEX/TOTAL (for example 1/2); got "${raw}"`);
      }
      const [index, total] = raw.split("/").map(Number);
      if (
        !Number.isSafeInteger(index) ||
        !Number.isSafeInteger(total) ||
        index < 1 ||
        total < 1 ||
        index > total
      ) {
        throw new Error(`--shard ${raw} out of range`);
      }
      options.shard = { index, total };
    } else if (arg === "--test") {
      options.tests.push(flagValue(argv, ++i, "a test name or glob"));
    } else if (arg === "--seed") {
      if (i + 1 >= argv.length) throw new Error("--seed requires a value");
      const raw = argv[++i];
      if (raw.trim() === "" || !Number.isFinite(Number(raw))) {
        throw new Error(`--seed must be a finite number; got "${raw}"`);
      }
      options.seed = Math.trunc(Number(raw)) >>> 0;
    } else if (arg === "--pre")
      options.pre.push(flagValue(argv, ++i, "a value, a PR number such as 1283").replace(/^#/, ""));
    else {
      throw new Error(
        `unknown argument "${arg}"; pass each flag and each value as its own argument, ` +
          "one --test <name> per test",
      );
    }
  }
  options.baseCheck = explicitBaseCheck ?? options.tests.length === 0;
  if (!Number.isFinite(options.budgetS) || options.budgetS <= 0)
    throw new Error("--budget needs seconds above zero");
  if (options.width !== null && (!Number.isSafeInteger(options.width) || options.width < 1))
    throw new Error("--width must be a positive integer");
  if (options.pre.some((pr) => !/^\d+$/.test(pr))) throw new Error("--pre takes PR numbers");
  return options;
}

export function classify(paths) {
  const out = { godot: [], node: [], docs: [], other: [] };
  const prefix = SKETCH + "/";
  for (const file of paths) {
    if (file.startsWith(prefix)) out.godot.push(file.slice(prefix.length).replace(/\.uid$/, ""));
    else if (/\.(mjs|js)$/.test(file) && /^(scripts|tests|tools|server)\//.test(file))
      out.node.push(file);
    else if (file.endsWith(".md")) out.docs.push(file);
    else out.other.push(file);
  }
  out.godot = [...new Set(out.godot)];
  return out;
}

export function isTopLevelTest(rel) {
  return /^tests\/[^/]+\.gd$/.test(rel);
}

function walk(directory, base, out) {
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    if (entry.name.startsWith(".")) continue;
    const full = path.join(directory, entry.name);
    if (entry.isDirectory()) walk(full, base, out);
    else if (TEXT_EXTENSIONS.has(path.extname(entry.name)))
      out.push(path.relative(base, full).split(path.sep).join("/"));
  }
  return out;
}

function sketchFiles(sketchDir) {
  const files = new Map();
  for (const rel of walk(sketchDir, sketchDir, []))
    files.set(rel, readFileSync(path.join(sketchDir, rel), "utf8"));
  return files;
}

export function buildIndex(sketchDir) {
  return indexFromFiles(sketchFiles(sketchDir));
}

function codeOfFile(rel, text) {
  const kind = judgedKind(rel);
  return kind ? codeOf(text, kind, rel) : text;
}

function indexOf(files) {
  return {
    files,
    tests: [...files.keys()].filter(isTopLevelTest).sort(),
    names: null,
    standIns: null,
  };
}

export function indexFromFiles(files) {
  return indexOf(new Map([...files].map(([rel, text]) => [rel, codeOfFile(rel, text)])));
}

function holders(map, key, file) {
  if (!map.has(key)) map.set(key, new Set());
  map.get(key).add(file);
}

function namesOf(index) {
  if (index.names) return index.names;
  const paths = new Map();
  const quoted = new Map();
  const tails = new Map();
  for (const [file, text] of index.files) {
    for (let at = text.indexOf("res://"); at !== -1; at = text.indexOf("res://", at + 1))
      for (let end = at + "res://".length; ; end++) {
        const ch = text[end] ?? "";
        if (!/[\w.]/.test(ch)) holders(paths, text.slice(at, end), file);
        if (ch === "" || /[\s"'`()[\]{},;]/.test(ch)) break;
      }
    if (!file.endsWith(".gd")) continue;
    for (const quote of ['"', "'"]) {
      const pieces = text.split(quote);
      pieces.slice(0, -1).forEach((piece, at) => {
        if (at > 0) holders(quoted, piece, file);
        const slash = piece.lastIndexOf("/");
        if (slash !== -1) holders(tails, piece.slice(slash + 1), file);
      });
    }
  }
  index.names = { paths, quoted, tails };
  return index.names;
}

export function referrers(index, rel) {
  return [...(namesOf(index).paths.get(`res://${rel}`) ?? [])].filter((file) => file !== rel);
}

function stemTests(index, rel) {
  const stem = path.posix.basename(rel).replace(/\.[^.]+$/, "");
  if (stem.length < 4) return [];
  return index.tests.filter((test) => path.posix.basename(test).startsWith(stem + "_"));
}

function expand(index, globs) {
  const patterns = globs.map(globToRegExp);
  return index.tests.filter((test) => patterns.some((pattern) => pattern.test(test)));
}

function loaders(index, rel) {
  const { quoted, tails } = namesOf(index);
  const dir = `res://${path.posix.dirname(rel)}`;
  const base = path.posix.basename(rel);
  const top = `res://${rel.split("/")[0]}/`;
  const listing = [...(quoted.get(dir) ?? []), ...(quoted.get(`${dir}/`) ?? [])].filter((file) =>
    FOLDER_LISTER.test(index.files.get(file)),
  );
  const named = [...(quoted.get(base) ?? []), ...(tails.get(base) ?? [])].filter((file) =>
    index.files.get(file).includes(top),
  );
  const found = new Set([...referrers(index, rel), ...listing, ...named]);
  found.delete(rel);
  return found;
}

export function folderGuards(index) {
  const queue = [...index.files.keys()].filter((rel) => {
    if (!/^tests\/.+\.gd$/.test(rel) || `res://${rel}` === SOURCE_READER) return false;
    const text = index.files.get(rel);
    return text.includes(path.posix.basename(SOURCE_READER)) && FOLDER_SCAN.test(text);
  });
  const reached = new Set(queue);
  while (queue.length > 0)
    for (const file of loaders(index, queue.shift()))
      if (!reached.has(file)) {
        reached.add(file);
        queue.push(file);
      }
  const guards = [...reached].filter(isTopLevelTest).sort();
  if (guards.length === 0)
    throw new Error(
      `no top-level test scans folders through ${SOURCE_READER}, so a changed script would run no folder guard`,
    );
  return guards;
}

function lineage(index, text, parent) {
  const methods = new Set([...text.matchAll(TOP_FUNC)].map((match) => match[1]));
  const chain = [];
  let at = parent;
  while (at && index.files.has(at) && !chain.includes(at)) {
    chain.push(at);
    const own = index.files.get(at);
    for (const match of own.matchAll(TOP_FUNC)) methods.add(match[1]);
    at = RES_EXTENDS.exec(own)?.[1];
  }
  return { methods, chain };
}

function classBodies(text) {
  const inner = [];
  let open = null;
  for (const line of text.split("\n")) {
    const opened = INNER_CLASS.exec(line);
    if (opened) inner.push((open = { lines: [], parent: opened[1] }));
    else if (open && (line.trim() === "" || /^\s/.test(line)))
      open.lines.push(line.replace(/^\t/, ""));
    else open = null;
  }
  return [
    { text, parent: RES_EXTENDS.exec(text)?.[1] },
    ...inner.map(({ lines, parent }) => {
      const body = lines.join("\n");
      return { text: body, parent: parent ?? RES_EXTENDS.exec(body)?.[1] };
    }),
  ];
}

function standIns(index) {
  if (index.standIns) return index.standIns;
  const scripts = [...index.files.keys()].filter((rel) => SCANNED_SCRIPT.test(rel));
  const methodsOf = new Map(
    scripts.map((rel) => {
      const text = index.files.get(rel);
      return [rel, lineage(index, text, RES_EXTENDS.exec(text)?.[1]).methods];
    }),
  );
  const found = [];
  for (const [file, text] of index.files) {
    if (!STAND_IN_FILE.test(file)) continue;
    let tests = null;
    for (const body of classBodies(text)) {
      const { methods, chain } = lineage(index, body.text, body.parent);
      const shown = [...methods].filter((name) => !name.startsWith("_"));
      const fakes = scripts.filter(
        (rel) =>
          chain.includes(rel) ||
          (shown.length >= 2 && shown.every((name) => methodsOf.get(rel).has(name))),
      );
      if (fakes.length === 0) continue;
      if (!tests) {
        const reached = new Set([file]);
        const queue = [file];
        while (queue.length > 0)
          for (const next of referrers(index, queue.shift()))
            if (!reached.has(next)) {
              reached.add(next);
              queue.push(next);
            }
        tests = [...reached].filter(isTopLevelTest).sort();
      }
      found.push({
        file,
        methods,
        faked: new Set(fakes.flatMap((rel) => [...methodsOf.get(rel)])),
        tests,
      });
    }
  }
  if (found.length === 0)
    throw new Error(
      "no class body under tests/doubles or tests/support fakes a src or tools script, so a newly called method would pick no stand-in test",
    );
  index.standIns = found;
  return found;
}

function calledNames(text) {
  return new Set([...text.matchAll(CALLED)].map((match) => match[1]));
}

function runsAsBefore(before, after) {
  const lines = (text) =>
    text
      .split("\n")
      .map((line) => line.trimEnd())
      .filter((line) => line !== "")
      .join("\n");
  return (
    lines(before) === lines(after) &&
    !diffTokenStreams(lexGd(before), lexGd(after)).changed &&
    [isBot, isSolo, testTimeoutMs, testFixedFps, batchableText].every(
      (read) => read(before) === read(after),
    )
  );
}

export function baseTexts(diffBase, rels, options = {}) {
  const texts = new Map();
  if (rels.length === 0) return texts;
  const diff = git(
    [
      "-c",
      "diff.suppressBlankEmpty=false",
      "-c",
      "core.quotePath=false",
      "diff",
      "--no-renames",
      "--no-ext-diff",
      "--no-textconv",
      "--no-color",
      "--src-prefix=a/",
      "--dst-prefix=b/",
      "-U999999",
      diffBase,
      "HEAD",
      "--",
      ...rels.map((rel) => `${SKETCH}/${rel}`),
    ],
    { ...options, trim: false },
  );
  let entry = null;
  const close = () => {
    if (!entry?.lines || !entry.based || entry.rel === null) return;
    const text = entry.lines.join("\n") + (entry.open || entry.lines.length === 0 ? "" : "\n");
    texts.set(entry.rel, codeOfFile(entry.rel, text));
  };
  for (const line of diff === "" ? [] : diff.replace(/\n$/, "").split("\n")) {
    if (line.startsWith("diff --git ")) {
      close();
      entry = { rel: null, based: true, lines: null, last: "", open: false };
    } else if (entry === null) {
      throw new Error(`git diff printed ${JSON.stringify(line)} before any file header`);
    } else if (entry.lines === null) {
      if (line === "--- /dev/null") entry.based = false;
      else if (line.startsWith("+++ b/")) {
        const file = line.slice("+++ b/".length).replace(/\t$/, "");
        if (!file.startsWith(`${SKETCH}/`))
          throw new Error(`git diff named ${file}, which is not under ${SKETCH}/`);
        entry.rel = file.slice(SKETCH.length + 1);
      } else if (line.startsWith("@@ ")) entry.lines = [];
    } else if (line.startsWith(" ") || line.startsWith("-")) {
      entry.lines.push(line.slice(1));
      entry.last = line[0];
    } else if (line.startsWith("+")) entry.last = "+";
    else if (line.startsWith("\\")) entry.open ||= entry.last !== "+";
    else
      throw new Error(
        `git diff printed ${JSON.stringify(line)} inside the hunk of ${entry.rel ?? "a file"}, so its base text cannot be read`,
      );
  }
  close();
  return texts;
}

export function commentReaders(files) {
  const tests = [...files.keys()].filter((rel) => /^tests\/.+\.gd$/.test(rel)).sort();
  if (tests.length === 0) throw new Error("the tree holds no tests/*.gd file to measure");
  const known = { paths: new Set(), quoted: new Set(), tails: new Set() };
  for (const rel of files.keys()) {
    const dir = `res://${path.posix.dirname(rel)}`;
    known.paths.add(`res://${rel}`);
    known.quoted.add(path.posix.basename(rel)).add(dir).add(`${dir}/`);
    known.tails.add(path.posix.basename(rel));
  }
  const own = (file, name) => name === `res://${file}` || name === path.posix.basename(file);
  const read = (index) => {
    const named = new Map(tests.map((test) => [test, new Set()]));
    for (const [kind, map] of Object.entries(namesOf(index)))
      for (const [name, holders] of map)
        if (known[kind].has(name))
          for (const file of holders) if (!own(file, name)) named.get(file)?.add(name);
    return { named, guards: new Set(folderGuards(index)) };
  };
  const asIs = read(indexOf(files));
  const code = read(indexFromFiles(files));
  return tests.map((test) => {
    const before = asIs.named.get(test);
    const after = code.named.get(test);
    return {
      test,
      lost: [...before].filter((name) => !after.has(name)).sort(),
      gained: [...after].filter((name) => !before.has(name)).sort(),
      batch: [batchableText(files.get(test)), batchable(files.get(test), test)],
      guard: [asIs.guards.has(test), code.guards.has(test)],
    };
  });
}

export function commentReadersReport(rows) {
  const lines = [];
  let differ = 0;
  for (const row of rows) {
    const names = row.lost.length + row.gained.length === 0;
    const same = names && row.batch[0] === row.batch[1] && row.guard[0] === row.guard[1];
    if (!same) differ++;
    lines.push(
      `${same ? "same" : "DIFFERS"} ${row.test} names ${names ? "same" : "differ"} batch ${row.batch.join("/")} guard ${row.guard.join("/")}`,
      ...row.lost.map((name) => `  - ${name}`),
      ...row.gained.map((name) => `  + ${name}`),
    );
  }
  lines.push(
    `comment readers: ${differ} of ${rows.length} tests read differently once their comments are gone`,
  );
  return { lines, differ };
}

function testsReaching(index, test) {
  const reached = new Set([test]);
  const queue = [test];
  while (queue.length > 0)
    for (const reader of referrers(index, queue.shift()).filter(isTopLevelTest))
      if (!reached.has(reader)) {
        reached.add(reader);
        queue.push(reader);
      }
  reached.delete(test);
  return reached;
}

export function selectTests(index, changed, { hub = HUB_TESTS, before = new Map() } = {}) {
  const picked = new Map();
  const hubs = [];
  const unmapped = [];
  const shards = new Map();
  const same = [];
  let guards = null;
  const add = (test, tier, why) => {
    const prior = picked.get(test);
    if (!prior || prior.tier > tier) picked.set(test, { tier, why });
  };
  if (changed.length > 0)
    for (const test of expand(index, ALWAYS)) add(test, 0, "always (content pins)");
  for (const rel of changed) {
    if (
      isTopLevelTest(rel) &&
      before.has(rel) &&
      index.files.has(rel) &&
      runsAsBefore(before.get(rel), index.files.get(rel))
    ) {
      same.push(rel);
      for (const test of testsReaching(index, rel)) add(test, 1, `reaches the changed test ${rel}`);
      continue;
    }
    for (const rule of PATH_RULES)
      if (rule.match.test(rel))
        for (const test of expand(index, rule.tests)) add(test, 0, `${rule.name}: ${rel}`);
    if (SCANNED_SCRIPT.test(rel))
      for (const test of (guards ??= folderGuards(index))) add(test, 0, `folder guard: ${rel}`);
    for (const rule of SHARD_RULES)
      if (rule.match.test(rel))
        for (const test of expand(index, rule.tests))
          if (!shards.has(test)) shards.set(test, `${rule.name}: ${rel}`);
    if (isTopLevelTest(rel)) {
      if (index.files.has(rel)) add(rel, 0, "changed");
      for (const test of testsReaching(index, rel)) add(test, 1, `reaches the changed test ${rel}`);
      continue;
    }
    const first = referrers(index, rel);
    const direct = first.filter(isTopLevelTest);
    for (const test of direct) {
      add(test, index.files.get(test).includes(SOURCE_READER) ? 0 : 1, `names ${rel}`);
      for (const reader of testsReaching(index, test))
        add(reader, 1, `reaches ${test}, which names ${rel}`);
    }
    for (const test of stemTests(index, rel)) add(test, 1, `named after ${rel}`);
    if (direct.length > hub) hubs.push(rel);
    let reached = direct.length;
    for (const middle of first) {
      if (isTopLevelTest(middle)) continue;
      const second = referrers(index, middle).filter(isTopLevelTest);
      if (second.length > hub) continue;
      for (const test of second) add(test, 2, `names ${middle}, which names ${rel}`);
      reached += second.length;
    }
    if (
      reached === 0 &&
      stemTests(index, rel).length === 0 &&
      !PATH_RULES.some((rule) => rule.match.test(rel))
    )
      unmapped.push(rel);
    if (!before.has(rel) || !index.files.has(rel)) continue;
    const called = calledNames(before.get(rel));
    const fresh = [...calledNames(index.files.get(rel))].filter((name) => !called.has(name));
    if (fresh.length === 0) continue;
    for (const standIn of standIns(index))
      for (const name of fresh)
        if (standIn.faked.has(name) && !standIn.methods.has(name))
          for (const test of standIn.tests)
            add(test, 2, `${rel} newly calls ${name}, which the stand-in ${standIn.file} lacks`);
  }
  for (const test of shards.keys()) picked.delete(test);
  return { picked, hubs, unmapped, shards, same };
}

export function canaries(index, timings, count = CANARY_COUNT) {
  const whole = new Set(referrers(index, "src/game.gd").filter(isTopLevelTest));
  return Object.entries(timings)
    .filter(([test]) => whole.has(test))
    .sort((a, b) => a[1] - b[1] || a[0].localeCompare(b[0]))
    .slice(0, count)
    .map(([test]) => test);
}

export function estimate(timings, test) {
  return timings[test] ?? DEFAULT_ESTIMATE_MS;
}

export function plan({
  picked,
  timings,
  budgetMs,
  width,
  solo = () => false,
  bots: knownBots = () => false,
  allowBots = false,
}) {
  const bots = (test) =>
    !allowBots &&
    (knownBots(test) ||
      (timings[test] === undefined && UNKNOWN_BOT_NAME.test(path.posix.basename(test))));
  const rows = [...picked].map(([test, row]) => ({ test, ...row, ms: estimate(timings, test) }));
  const botRows = rows.filter((row) => bots(row.test));
  const runnable = rows
    .filter((row) => !bots(row.test))
    .sort((a, b) => a.tier - b.tier || a.ms - b.ms || a.test.localeCompare(b.test));
  const kept = [];
  const deferred = [];
  let spent = 0;
  for (const row of runnable) {
    const cost = solo(row.test) ? row.ms : row.ms / width;
    if (row.tier === 0 || spent + cost <= budgetMs) {
      kept.push(row);
      spent += cost;
    } else deferred.push(row);
  }
  const parallelOrder = (a, b) =>
    a.tier === 0 && b.tier !== 0
      ? -1
      : b.tier === 0 && a.tier !== 0
        ? 1
        : b.ms - a.ms || a.test.localeCompare(b.test);
  const soloOrder = (a, b) =>
    a.tier === 0 && b.tier !== 0
      ? -1
      : b.tier === 0 && a.tier !== 0
        ? 1
        : a.ms - b.ms || a.test.localeCompare(b.test);
  return {
    parallel: kept.filter((row) => !solo(row.test)).sort(parallelOrder),
    solo: kept.filter((row) => solo(row.test)).sort(soloOrder),
    deferred,
    bots: botRows.map((row) => row.test).sort(),
    estimateMs: Math.round(spent),
  };
}

function sliceShardRows(rows, index, total) {
  if (total === 1) return [...rows];
  const packed = packDurationShards(
    rows.map((row) => ({ name: row.test, ms: row.ms })),
    total,
  );
  const keep = new Set(packed[index - 1].tests);
  return rows.filter((row) => keep.has(row.test));
}

export function shardLanePlan(lanePlan, shard, width = 1) {
  if (!shard) return lanePlan;
  const { index, total } = shard;
  if (
    !Number.isInteger(total) ||
    total < 1 ||
    !Number.isInteger(index) ||
    index < 1 ||
    index > total
  ) {
    throw new Error(`--shard ${index}/${total} out of range`);
  }
  const parallel = sliceShardRows(lanePlan.parallel, index, total);
  const solo = sliceShardRows(lanePlan.solo, index, total);
  const parallelMs = parallel.reduce((sum, row) => sum + row.ms, 0);
  const soloMs = solo.reduce((sum, row) => sum + row.ms, 0);
  return {
    ...lanePlan,
    parallel,
    solo,
    estimateMs: Math.round(parallelMs / Math.max(1, width) + soloMs),
  };
}

export function shouldRunBoot(options) {
  if (options.tests.length > 0) return false;
  if (options.shard && options.shard.index !== 1) return false;
  return true;
}

export function classifyFailure({
  rerunOk,
  baseOk,
  headChecks = [],
  baseChecks = [],
  baseCached = false,
}) {
  if (rerunOk) return { kind: "flaky", newChecks: [] };
  if (baseOk === false) {
    if (baseCached && headChecks.length === 0) return { kind: "pr-red", newChecks: [] };
    const base = new Set(baseChecks);
    const newChecks = headChecks.filter((check) => !base.has(check));
    return newChecks.length > 0
      ? { kind: "pr-red", newChecks }
      : { kind: "base-red", newChecks: [] };
  }
  return { kind: "pr-red", newChecks: [] };
}

export const LEDGER_FLAKE_RUNS = 3;

export function ledgerFlakes(rows) {
  return new Set(rows.filter((row) => row.kind === "flake").map((row) => row.test));
}

export function settleLedgerFlake(verdict, runs) {
  if (runs.some((run) => run.killed)) return { kind: "stopped", newChecks: [] };
  if (runs.some((run) => run.ok)) return { kind: "flaky", newChecks: [], ledger: true };
  return { ...verdict, ledgerRuns: runs.length };
}

export function failingChecks(output) {
  return [
    ...new Set(
      output
        .replace(/\r/g, "")
        .split("\n")
        .filter((line) => line.includes("-> FAIL"))
        .map((line) => printedLabel(line.trimStart()) ?? line.replace(/->\s*FAIL.*$/, "").trim()),
    ),
  ].sort();
}

export function nodeTestsFor(changedNode, allNodeTests, readText) {
  const picked = new Set();
  for (const file of changedNode) if (/\.test\.(mjs|js)$/.test(file)) picked.add(file);
  const modules = changedNode
    .filter((file) => !/\.test\.(mjs|js)$/.test(file))
    .map((file) => path.posix.basename(file));
  if (modules.length === 0) return [...picked].sort();
  for (const test of allNodeTests) {
    const text = readText(test);
    if (modules.some((name) => text.includes("/" + name + '"') || text.includes("/" + name + "'")))
      picked.add(test);
  }
  return [...picked].sort();
}

export function selectStage1NodeTests({
  changedNode,
  changedGodot,
  allNodeTests,
  readText,
  ciGodotOnly = false,
  coveredByCi = [],
  isPrimaryShard = true,
}) {
  if (ciGodotOnly && !isPrimaryShard) return [];
  const pathNodeTests = nodeTestsForPaths(changedGodot);
  if (changedNode.length === 0 && pathNodeTests.length === 0) return [];
  const combined = [
    ...new Set([...nodeTestsFor(changedNode, allNodeTests, readText), ...pathNodeTests]),
  ].sort();
  if (!ciGodotOnly) return combined;
  const covered = new Set(coveredByCi);
  return combined.filter((file) => !covered.has(file));
}

function readTimings() {
  try {
    return JSON.parse(readFileSync(TIMINGS_FILE, "utf8")).tests ?? {};
  } catch {
    return {};
  }
}

export function timingsFromReceipt(receipt) {
  const tests = {};
  for (const row of receipt.results ?? []) {
    if (!row.ok) continue;
    const text = String(row.test ?? row.label ?? "");
    const match = /(?:^|res:\/\/)(tests\/[^ ]+\.gd)$/.exec(text);
    const name = match ? match[1] : /^[a-z0-9_]+$/.test(text) ? `tests/${text}.gd` : null;
    const ms = Number.isFinite(row.ms)
      ? row.ms
      : Number.isFinite(row.seconds)
        ? row.seconds * 1000
        : 0;
    if (name && ms > 0) tests[name] = Math.round(ms);
  }
  return tests;
}

async function spawnText(command, args, { cwd = root, timeoutMs = 120_000 } = {}) {
  const res = await runProcess(command, args, { cwd, timeoutMs, killGraceMs: 5_000 });
  return {
    status: res.exit,
    stdout: res.stdout,
    stderr: res.error ? res.stderr + String(res.error.message ?? res.error) : res.stderr,
    ms: res.ms,
  };
}

async function placeholderRowsAsync(sketchDir) {
  const result = await spawnText(
    process.execPath,
    [path.join(root, "scripts", "placeholder-gate.mjs"), "--project", sketchDir, "--json"],
    { timeoutMs: 120_000 },
  );
  try {
    return JSON.parse(result.stdout);
  } catch {
    throw new Error(
      `placeholder-gate gave no JSON for ${sketchDir}: ${(result.stderr || "").slice(0, 400)}`,
    );
  }
}

export function seedBaseGodot(headSketchDir, baseSketchDir, platform = process.platform) {
  const src = path.join(headSketchDir, ".godot");
  const dst = path.join(baseSketchDir, ".godot");
  if (!existsSync(src) || existsSync(dst)) return false;
  try {
    let copied = false;
    if (platform === "linux") {
      copied =
        spawnSync("cp", ["-a", "--reflink=auto", src, dst], { stdio: "ignore" }).status === 0;
    } else if (platform === "darwin") {
      copied = spawnSync("cp", ["-Rc", src, dst], { stdio: "ignore" }).status === 0;
    }
    if (!copied) cpSync(src, dst, { recursive: true });
    rmSync(path.join(dst, "scrapkeep-import.json"), { force: true });
    return true;
  } catch {
    rmSync(dst, { recursive: true, force: true });
    return false;
  }
}

export const LOG_HEAD_LINES = 200;
export const LOG_TAIL_LINES = 2000;

export function cappedLog(output, head = LOG_HEAD_LINES, tail = LOG_TAIL_LINES) {
  const lines = String(output ?? "").split("\n");
  if (lines.at(-1) === "") lines.pop();
  if (lines.length <= head + tail) return lines.join("\n");
  return [
    ...lines.slice(0, head),
    `[sketch:fast cut ${lines.length - head - tail} lines here; ${lines.length} lines printed]`,
    ...lines.slice(lines.length - tail),
  ].join("\n");
}

export function failedRunLog({
  test,
  where,
  attempt,
  head,
  exit,
  signal,
  timedOut,
  ms,
  reason,
  output,
}) {
  const facts = [
    `test: ${test}`,
    `ran on: ${where === "base" ? "the merge base" : "the head"} (${head}), run ${attempt} there`,
    `exit: ${exit ?? "none"}${signal ? `, signal ${signal}` : ""}${timedOut ? ", stopped at its time limit" : ""}`,
    `seconds: ${(ms / 1000).toFixed(1)}`,
    `reason: ${reason}`,
  ];
  return `${facts.join("\n")}\n--- stdout and stderr ---\n${cappedLog(output)}\n`;
}

export function failedRunLogName(test, where, attempt) {
  return `${test
    .replace(/^tests\//, "")
    .replace(/\.gd$/, "")
    .replaceAll("/", "__")}.${where}-${attempt}.log`;
}

export function redRunKeeper({ records, directory, root, head, base, log }) {
  const attempts = new Map();
  return (where) =>
    ({ output, ...run }) => {
      if (run.ok || run.killed) return run;
      const key = `${run.test} ${where}`;
      const attempt = (attempts.get(key) ?? 0) + 1;
      attempts.set(key, attempt);
      const file = path.join(directory, failedRunLogName(run.test, where, attempt));
      const kept = {
        test: run.test,
        where,
        attempt,
        exit: run.exit,
        signal: run.signal,
        timed_out: run.timedOut,
        ms: run.ms,
        reason: run.reason,
        log: null,
      };
      try {
        mkdirSync(path.dirname(file), { recursive: true });
        writeFileSync(
          file,
          failedRunLog({ ...run, where, attempt, head: where === "base" ? base : head, output }),
        );
        kept.log = path.relative(root, file);
        log(`  log of this red run of ${run.test}: ${kept.log}`);
      } catch (error) {
        log(
          `  log of this red run of ${run.test} not written (${error.message}); the verdict still stands`,
        );
      }
      records.push(kept);
      return run;
    };
}

const TESTS_STAGE_PARTS = new Set(["parallel lanes", "solo tests"]);

export function longestStages(stages, count = 3) {
  if (!Array.isArray(stages) || stages.length === 0)
    throw new TypeError("longestStages needs the receipt's stage rows; got none");
  for (const row of stages)
    if (typeof row?.name !== "string" || !Number.isFinite(row.stage_ms))
      throw new TypeError(
        `longestStages: a stage row has no name or no stage_ms: ${JSON.stringify(row)}`,
      );
  const split = stages.some((row) => TESTS_STAGE_PARTS.has(row.name));
  return `longest stages: ${stages
    .filter((row) => !(split && row.name === "tests"))
    .sort((a, b) => b.stage_ms - a.stage_ms)
    .slice(0, count)
    .map((row) => `${row.name} ${(row.stage_ms / 1000).toFixed(1)}s`)
    .join(", ")}`;
}

const SHA = /^[0-9a-f]{40}$/;

export function nothingCompared({ head, comparedTo, base, pre = [], namedMode, baseCheck }) {
  if (!SHA.test(head ?? "") || !SHA.test(comparedTo ?? ""))
    throw new TypeError(
      `nothingCompared needs the full SHA of the head and of the commit it compares against; got "${head}" and "${comparedTo}"`,
    );
  if (typeof base !== "string" || base === "")
    throw new TypeError("nothingCompared needs the --base ref");
  if (typeof namedMode !== "boolean" || typeof baseCheck !== "boolean")
    throw new TypeError("nothingCompared needs namedMode and baseCheck as true or false");
  if (namedMode && !baseCheck)
    return `Nothing compared: --test without --base-check runs the named tests on the head ${head.slice(0, 8)} alone and checks out no base, so a test red on the head gets no base verdict.`;
  if (comparedTo !== head) return null;
  const plus = pre.length ? ` plus ${pre.map((pr) => "#" + pr).join(", ")}` : "";
  return `Nothing compared: ${base}${plus} already contains the head ${head.slice(0, 8)}, so the commit it compares against is the head itself: no file counts as changed and a test red on the head is red on that base too.`;
}

export function receiptBaseName(label, head, startedAt) {
  return runnerReceiptBaseName(label, head, startedAt);
}

export function signalReason(signal) {
  if (!signal || signal === "SIGKILL")
    return "killed by a signal before its time limit (often the container's memory limit; see dmesg)";
  return `ended on ${signal} before its time limit (a crash in the engine or the test; the kept log has the backtrace)`;
}

const running = new Set();

function fixedFpsFor(sketchDir, test) {
  try {
    return testFixedFps(sourceOf(sketchDir, test));
  } catch {
    return null;
  }
}

async function runGodot(sketchDir, test, timeoutMs, onChild = () => {}, fixedFps = null) {
  const started = Date.now();
  const fps = fixedFps ?? fixedFpsFor(sketchDir, test);
  const fpsArgs = fps ? ["--fixed-fps", String(fps)] : [];
  let spawned = null;
  let res;
  try {
    res = await withScratchGodotEnv(
      (env) =>
        runProcess(
          binary,
          ["--headless", ...fpsArgs, "--path", sketchDir, "--script", "res://" + test],
          {
            env,
            timeoutMs,
            onChild: (child) => {
              spawned = child;
              running.add(child);
              onChild(child);
            },
          },
        ),
      { prefix: "sketch-fast-", dirs: null },
    );
  } finally {
    if (spawned) running.delete(spawned);
  }
  return godotRun(test, res, { started, killed: spawned?.killedByLane === true });
}

export function godotRun(test, res, { started, killed, platform = process.platform }) {
  const verdict = judge({ test: "res://" + test, status: res.exit, output: res.output, platform });
  const reason =
    res.exit === null && !res.timedOut && !killed ? signalReason(res.signal) : verdict.reason;
  return {
    test,
    ok: verdict.ok,
    exit: res.exit,
    signal: res.signal ?? null,
    ms: Date.now() - started,
    reason,
    checks: failingChecks(res.output),
    passes: countChecks(res.output).passes,
    tail: res.output.split("\n").slice(-30).join("\n"),
    killed,
    timedOut: res.timedOut,
    output: res.output,
    linuxLeak: verdict.linuxLeak,
    failure: verdict.ok ? null : runFailure(test, res.output, platform),
  };
}

export function interpretBatchOutput(
  output,
  tests,
  { code = 0, signal = null, killed = false, platform = process.platform } = {},
) {
  const parsed = evaluateBatchOutput(output, tests, { code, signal, platform });
  const errorInBatch = [
    ...parsed.done,
    ...(parsed.cut === null ? [] : [{ test: parsed.cut, output: parsed.cutOutput }]),
  ].some((row) => runFailure(row.test, row.output, platform).errorLine);
  const runs = parsed.done.map((row) => {
    const verdict = judge({
      test: "res://" + row.test,
      status: row.exit,
      output: row.output,
      platform,
    });
    return {
      test: row.test,
      ok: verdict.ok,
      exit: row.exit,
      signal: null,
      ms: row.ms,
      reason: verdict.reason,
      checks: failingChecks(row.output),
      passes: countChecks(row.output).passes,
      tail: row.output.split("\n").slice(-30).join("\n"),
      killed: false,
      timedOut: false,
      output: row.output,
      batched: true,
      failure: verdict.ok
        ? null
        : { ...runFailure(row.test, row.output, platform), errorLine: errorInBatch },
    };
  });
  const earlier = {};
  if (parsed.cut !== null)
    earlier[parsed.cut] = [
      {
        test: parsed.cut,
        ok: false,
        exit: null,
        signal,
        reason: "the warm batch ended while it ran",
        batched: true,
        failure: null,
        discarded:
          "the warm batch ended while it ran, before its BATCH END line, so this run cannot speak for the test",
      },
    ];
  if (parsed.tainted) {
    const why = parsed.outsideError
      ? "an error line outside every test's part"
      : "an unexpected exit";
    for (const { output: _output, ...run } of runs)
      earlier[run.test] = [
        {
          ...run,
          failure: run.failure && { ...run.failure, errorLine: true },
          discarded: `its warm batch was discarded (${why}), so this run cannot speak for the test`,
        },
      ];
    return {
      runs: [],
      unfinished: [...tests],
      earlier,
      killed,
      outsideError: parsed.outsideError,
      unexpectedExit: parsed.unexpectedExit,
    };
  }
  return {
    runs,
    unfinished: parsed.cut ? [parsed.cut, ...parsed.rest] : parsed.rest,
    earlier,
    killed,
    outsideError: false,
    unexpectedExit: false,
    linuxLeak: parsed.linuxLeak,
  };
}

export function requeuedRows(rows, batch) {
  return batch.unfinished.map((test) => {
    const row = rows.find((candidate) => candidate.test === test);
    if (!row) throw new Error(`requeuedRows: ${test} came back from a batch it was not in`);
    return {
      ...row,
      alone: true,
      earlier: [...(row.earlier ?? []), ...(batch.earlier[test] ?? [])],
    };
  });
}

export function runsToSettle(earlier, first, confirmed) {
  if (!Array.isArray(earlier) || !Array.isArray(confirmed?.reruns))
    throw new TypeError("runsToSettle needs the earlier runs and confirm's reruns as arrays");
  return [...earlier, first, ...confirmed.reruns];
}

async function runBatch(sketchDir, tests, timeoutMs, onChild = () => {}, fixedFps = null) {
  let spawned = null;
  let batch;
  try {
    batch = await runGodotBatch({
      binary,
      sketchDir,
      tests,
      timeoutMs,
      fixedFps,
      prefix: "sketch-fast-",
      onChild: (child) => {
        spawned = child;
        running.add(child);
        onChild(child);
      },
    });
  } finally {
    if (spawned) running.delete(spawned);
  }
  return interpretBatchOutput(batch.output, tests, {
    code: batch.code,
    signal: batch.signal,
    killed: spawned?.killedByLane === true,
  });
}

async function runBoot(sketchDir, timeoutMs = 180_000) {
  const started = Date.now();
  let spawned = null;
  let res;
  try {
    res = await withScratchGodotEnv(
      (env) =>
        runProcess(binary, ["--headless", "--path", sketchDir, "--quit-after", "300"], {
          env,
          timeoutMs,
          onChild: (child) => {
            spawned = child;
            running.add(child);
          },
        }),
      { prefix: "sketch-fast-", dirs: null },
    );
  } finally {
    if (spawned) running.delete(spawned);
  }
  const verdict = judge({ status: res.exit, output: res.output });
  return {
    ok: verdict.ok,
    status: res.exit,
    signal: res.signal ?? null,
    ms: Date.now() - started,
    reason: verdict.reason,
    output: res.output,
    killed: spawned?.killedByLane === true,
    timedOut: res.timedOut,
  };
}

export async function runBootTask({ inLane, shouldStop, run, onStop, stage }) {
  return inLane(async () => {
    if (shouldStop()) return { ok: true, killed: true };
    const boot = await run();
    if (boot.killed) return { ok: true, killed: true };
    const ok = stage("boot", boot.ok, { note: boot.reason ?? "300 frames" }, boot.ms);
    if (!ok) onStop();
    return { ok, killed: false };
  });
}

function stopChild(child) {
  child.killedByLane = true;
  killGroup(child, "SIGKILL");
}

function stopRunning() {
  for (const child of running) stopChild(child);
}

export function defaultWidth(cpus = os.cpus().length, load = os.loadavg()[0], env = process.env) {
  if (env?.CI === "true" || env?.GITHUB_ACTIONS === "true") {
    return Math.min(16, Math.max(2, cpus));
  }
  return Math.min(16, Math.max(2, Math.round(cpus - load)));
}

export function lanePool(width) {
  let free = width;
  const waiters = [];
  return async (task) => {
    if (free > 0) free--;
    else await new Promise((resolve) => waiters.push(resolve));
    try {
      return await task();
    } finally {
      const next = waiters.shift();
      if (next) next();
      else free++;
    }
  };
}

export function cacheableBaseRun(run) {
  return run.exit !== null && !run.killed && !run.timedOut;
}

export function settleBaseEntry(prior, run) {
  if (run.ok) return { ok: true, checks: [] };
  const same =
    prior &&
    prior.ok === false &&
    prior.checks.length > 0 &&
    prior.checks.length === run.checks.length &&
    prior.checks.every((check, i) => check === run.checks[i]);
  return { ok: false, checks: run.checks, confirmed: Boolean(same) };
}

export function trustedBaseEntry(entry) {
  return Boolean(entry) && (entry.ok === true || entry.confirmed === true);
}

export function usableBaseRun(rerun, baseRun) {
  if (!baseRun || baseRun.killed) return null;
  if ((baseRun.timedOut || baseRun.exit === null) && !rerun.timedOut) {
    const signal = baseRun.signal;
    const sameSignal =
      Boolean(signal) &&
      signal !== "SIGKILL" &&
      rerun.signal === signal &&
      !baseRun.timedOut &&
      !rerun.killed;
    const head = [...(rerun.checks ?? [])].sort();
    const base = [...(baseRun.checks ?? [])].sort();
    const sameChecks = head.length === base.length && head.every((check, i) => check === base[i]);
    const samePasses = rerun.passes === baseRun.passes;
    return sameSignal && sameChecks && samePasses ? baseRun : null;
  }
  return baseRun;
}

async function importAsync(args) {
  const res = await withScratchGodotEnv(
    (env) =>
      runProcess(binary, [...args, "--import"], { env, stdio: "ignore", timeoutMs: 180_000 }),
    { prefix: "sketch-fast-", homeOnly: true },
  );
  return res.exit;
}

function sourceOf(sketchDir, test) {
  return readFileSync(path.join(sketchDir, test), "utf8");
}

async function main() {
  let options;
  try {
    options = parseArgs(process.argv.slice(2));
  } catch (error) {
    console.error(`sketch:fast: ${error.message}`);
    process.exit(2);
  }
  const startedAt = new Date().toISOString();
  const started = Date.now();
  const sketchDir = path.join(root, SKETCH);
  const namedMode = options.tests.length > 0;
  const headSha = git(["rev-parse", "HEAD"]);
  const mergeBase =
    namedMode && !options.baseCheck ? headSha : git(["merge-base", options.base, "HEAD"]);
  for (const pr of options.pre) {
    git(["fetch", "-q", "origin", `+refs/pull/${pr}/head:refs/remotes/pr/${pr}`]);
    if (gitOptional(["merge-base", "--is-ancestor", `refs/remotes/pr/${pr}`, "HEAD"]) === null) {
      console.error(
        `--pre ${pr}: the head does not contain PR #${pr} at its current head. Merge it first: git merge --no-edit refs/remotes/pr/${pr}`,
      );
      process.exit(2);
    }
  }
  const receipt = {
    schema: RECEIPT_SCHEMA,
    label: options.receipt,
    head: headSha,
    base: options.base,
    merge_base: mergeBase,
    started_at: startedAt,
    stages: [],
    ok: true,
  };
  const receiptDirectory = path.join(root, "artifacts", "local", "receipts");
  const receiptName = receiptBaseName(options.receipt, receipt.head, startedAt);
  const log = (line) => console.log(line);
  let mark = started;
  const timing = (name, ok, detail, stageMs) => {
    receipt.stages.push({ name, ok, ms: Date.now() - started, stage_ms: stageMs, ...detail });
    mark = Date.now();
  };
  const stage = (name, ok, detail = {}, stageMs = Date.now() - mark) => {
    timing(name, ok, detail, stageMs);
    log(`${ok ? "PASS" : "FAIL"} ${name}${detail.note ? ` (${detail.note})` : ""}`);
    if (!ok) receipt.ok = false;
    return ok;
  };
  let baseTree = null;
  const removeBaseTree = () => {
    const target = baseTree;
    baseTree = null;
    if (target) gitOptional(["worktree", "remove", "--force", target]);
  };
  process.once("exit", removeBaseTree);
  for (const signal of ["SIGINT", "SIGTERM"]) {
    const onSignal = () => {
      stopRunning();
      removeBaseTree();
      process.removeListener(signal, onSignal);
      process.kill(process.pid, signal);
    };
    process.on(signal, onSignal);
  }
  const baseDir = () => {
    if (baseTree) return baseTree;
    const checkoutStarted = Date.now();
    baseTree = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-base-"));
    rmSync(baseTree, { recursive: true, force: true });
    git(["worktree", "add", "--detach", baseTree, mergeBase]);
    for (const pr of options.pre)
      git(
        [
          "-c",
          "user.name=sketch-fast",
          "-c",
          "user.email=sketch-fast@localhost",
          "merge",
          "-q",
          "--no-edit",
          `refs/remotes/pr/${pr}`,
        ],
        { cwd: baseTree },
      );
    timing(
      "base checkout",
      true,
      { note: `git worktree add of ${mergeBase.slice(0, 8)}` },
      Date.now() - checkoutStarted,
    );
    return baseTree;
  };
  const diffBase =
    options.pre.length > 0 ? git(["rev-parse", "HEAD"], { cwd: baseDir() }) : mergeBase;
  const changedPaths = namedMode
    ? []
    : git(["diff", "--name-only", diffBase, "HEAD"]).split("\n").filter(Boolean);
  const changed = classify(changedPaths);
  receipt.diff_base = diffBase;
  receipt.nothing_compared = nothingCompared({
    head: headSha,
    comparedTo: diffBase,
    base: options.base,
    pre: options.pre,
    namedMode,
    baseCheck: options.baseCheck,
  });
  if (receipt.nothing_compared) log(`sketch:fast: ${receipt.nothing_compared}`);
  receipt.pre = options.pre;
  receipt.changed = changedPaths.length;
  if (options.ciGodotOnly) receipt.ci_godot_only = true;
  if (options.shard) receipt.shard = options.shard;
  if (namedMode) receipt.named_tests = options.tests;
  const finish = (code) => {
    receipt.wall_ms = Date.now() - started;
    const file = writeJsonReceipt(
      runnerReceiptPath(root, options.receipt, receipt.head, startedAt),
      receipt,
    );
    log(`receipt ${file}`);
    log(
      `sketch:fast ${receipt.ok ? "pass" : "fail"} in ${Math.round(receipt.wall_ms / 1000)}s on ${receipt.head.slice(0, 8)} (merge base ${mergeBase.slice(0, 8)}). Fast lane only: the staging full gate and red team still judge the wave.${receipt.nothing_compared ? ` ${receipt.nothing_compared}` : ""}`,
    );
    log(longestStages(receipt.stages));
    if (receipt.main_red?.line) log(receipt.main_red.line);
    process.exit(code ?? (receipt.ok ? 0 : 1));
  };

  if (namedMode) {
    log(`sketch:fast: --test filter (${options.tests.join(", ")})`);
  } else {
    log(
      `sketch:fast: ${changedPaths.length} changed paths (${changed.godot.length} sketch, ${changed.node.length} node, ${changed.docs.length} docs) since ${diffBase.slice(0, 8)}${options.pre.length ? ` (merge base plus ${options.pre.map((pr) => "#" + pr).join(", ")})` : ""}`,
    );

    const baseTop = new Set(git(["ls-tree", "--name-only", diffBase]).split("\n").filter(Boolean));
    const hygiene = [
      ...hygieneFindings(
        git(["diff", "--raw", "--no-abbrev", "--diff-filter=A", diffBase, "HEAD"]).split("\n"),
        baseTop,
      ),
      ...bridgeFindings(
        gitOptional(["show", "HEAD:sketches/core-loop/project.godot"], { trim: false }) ?? "",
      ),
    ];
    if (
      !stage("tree hygiene", hygiene.length === 0, {
        note: hygiene.length
          ? hygiene.slice(0, 5).join("; ")
          : "no symlink, root file or new top-level folder",
        findings: hygiene,
      }) &&
      !options.dryRun
    )
      finish();
    const show = (ref, file) => gitOptional(["show", `${ref}:${file}`], { trim: false });
    receipt.checks_removed = checksRemoved(
      git(["diff", "--name-status", "-M", diffBase, "HEAD"]).split("\n"),
      show,
      diffBase,
      "HEAD",
    );
    for (const row of receipt.checks_removed)
      log(
        `  checks removed from ${row.test}: ${row.labels.map((label) => `"${label}"`).join(", ")}`,
      );
    if (receipt.checks_removed.length > 0)
      log("  name each removed check in the pull request and say what now covers it");
    const deepSweepPromise = options.ciGodotOnly
      ? null
      : spawnText(
          process.execPath,
          [path.join(root, "scripts", "deep-sweep.mjs"), "--base", mergeBase, "--head", "HEAD"],
          { timeoutMs: 60_000 },
        );
    const merges = git([
      "rev-list",
      "--first-parent",
      "--merges",
      "--parents",
      `${mergeBase}..HEAD`,
    ])
      .split("\n")
      .filter(Boolean)
      .map((line) => line.split(" "))
      .filter(
        ([, , second]) =>
          second && gitOptional(["merge-base", "--is-ancestor", second, mergeBase]) === null,
      )
      .map(([merge, , carried]) => ({
        merge,
        carried,
        subject: git(["log", "-1", "--format=%s", merge]),
      }));
    const recordDeepSweep = async () => {
      if (!deepSweepPromise) return;
      const swept = await deepSweepPromise;
      receipt.deep_sweep =
        swept.status === 0
          ? Object.fromEntries(
              [...swept.stdout.matchAll(/^## (D\d) .*\((\d+)\)$/gm)].map((m) => [
                m[1],
                Number(m[2]),
              ]),
            )
          : null;
      if (receipt.deep_sweep === null) log("  deep sweep did not run");
      else if (Object.values(receipt.deep_sweep).some((n) => n > 0))
        log(
          `  deep sweep leads on this branch: ${Object.entries(receipt.deep_sweep)
            .filter(([, n]) => n > 0)
            .map(([rule, n]) => `${rule} ${n}`)
            .join(", ")} (node scripts/deep-sweep.mjs --base ${mergeBase.slice(0, 10)} lists them)`,
        );
    };
    if (merges.length > 0) {
      const heads = { prHeads: new Map(), branchHeads: new Map() };
      const remote = gitOptional(["ls-remote", "origin", "refs/pull/*/head", "refs/heads/*"], {
        timeout: 60_000,
      });
      for (const line of (remote ?? "").split("\n")) {
        const pull = /^([0-9a-f]{40})\trefs\/pull\/(\d+)\/head$/.exec(line);
        if (pull) heads.prHeads.set(pull[2], pull[1]);
        const branch = /^([0-9a-f]{40})\trefs\/heads\/(.+)$/.exec(line);
        if (branch) heads.branchHeads.set(branch[2], branch[1]);
      }
      const isAncestor = (sha) => {
        gitOptional(["fetch", "-q", "origin", sha]);
        return gitOptional(["merge-base", "--is-ancestor", sha, "HEAD"]) !== null;
      };
      const carried = carriedPrs(merges, heads, isAncestor);
      receipt.carried = carried;
      const label = (row) =>
        row.prs.length
          ? row.prs.map((pr) => "#" + pr).join(", ")
          : (row.branch ?? "an unnamed branch");
      for (const row of carried)
        log(
          `  carries ${label(row)} at ${row.carried.slice(0, 8)}${row.stale ? ` (stale: its head is now ${row.head.slice(0, 8)})` : ""}${row.subject && !row.branch ? ` (${row.subject})` : ""}`,
        );
      const stale = carried.filter((row) => row.stale);
      if (
        !stage("carried branches current", stale.length === 0, {
          note: stale.length
            ? stale
                .map(
                  (row) =>
                    `${label(row)} carried at ${row.carried.slice(0, 8)}, now ${row.head.slice(0, 8)}`,
                )
                .join("; ")
            : `${carried.length} merges, none stale`,
        }) &&
        !options.dryRun
      ) {
        await recordDeepSweep();
        log("  merge each stale branch's current head into the PR (or drop the carry), then rerun");
        finish();
      }
    }
    await recordDeepSweep();
  }

  const index = buildIndex(sketchDir);
  const timings = readTimings();
  const width = options.width ?? defaultWidth();
  let selection;
  let lanePlan;
  if (namedMode) {
    const unmatched = unmatchedTestPatterns(index.tests, options.tests);
    if (unmatched.length > 0) {
      console.error(`sketch:fast: no tests/*.gd matched ${unmatched.join(", ")}`);
      process.exit(2);
    }
    const matched = resolveNamedTests(index.tests, options.tests);
    const picked = new Map(matched.map((test) => [test, { tier: 0, why: "named (--test)" }]));
    selection = { picked, hubs: [], unmapped: [], shards: new Map(), same: [] };
    lanePlan = plan({
      picked: selection.picked,
      timings,
      budgetMs: Infinity,
      width,
      solo: (test) => isSolo(sourceOf(sketchDir, test)),
      bots: () => false,
      allowBots: true,
    });
  } else {
    selection = selectTests(index, changed.godot, {
      before: baseTexts(
        diffBase,
        changed.godot.filter(
          (rel) => (SCANNED_SCRIPT.test(rel) || isTopLevelTest(rel)) && index.files.has(rel),
        ),
      ),
    });
    if (changed.godot.length > 0)
      for (const test of canaries(index, timings))
        if (!selection.picked.has(test)) selection.picked.set(test, { tier: 3, why: "canary" });
    lanePlan = plan({
      picked: selection.picked,
      timings,
      budgetMs: options.budgetS * 1000,
      width,
      solo: (test) => isSolo(sourceOf(sketchDir, test)),
      bots: (test) => isBot(sourceOf(sketchDir, test)),
    });
  }
  if (options.shard) {
    lanePlan = shardLanePlan(lanePlan, options.shard, width);
    receipt.shard = {
      ...options.shard,
      parallel: lanePlan.parallel.length,
      solo: lanePlan.solo.length,
    };
  }
  receipt.selection = {
    hubs: selection.hubs,
    unmapped: selection.unmapped,
    code_unchanged: selection.same.filter(
      (test) => !selection.picked.has(test) && !selection.shards.has(test),
    ),
    tests: Object.fromEntries([...selection.picked].map(([test, row]) => [test, row])),
    deferred_to_full_gate: lanePlan.deferred.map((row) => row.test),
    bot_shards: [...new Set([...lanePlan.bots, ...selection.shards.keys()])].sort(),
    shard_reasons: Object.fromEntries(selection.shards),
    estimate_ms: lanePlan.estimateMs,
  };
  log(
    `selected ${lanePlan.parallel.length + lanePlan.solo.length} tests (${lanePlan.solo.length} solo)${options.shard ? ` [shard ${options.shard.index}/${options.shard.total}]` : ""}, about ${Math.round(lanePlan.estimateMs / 1000)}s at width ${width}; ${lanePlan.deferred.length} past the budget go to the staging full gate; ${receipt.selection.bot_shards.length} for the bot shards`,
  );
  if (selection.hubs.length > 0)
    log(
      `hub files changed (each named by more than ${HUB_TESTS} tests): ${selection.hubs.join(", ")}`,
    );
  if (selection.unmapped.length > 0)
    log(
      `no test names: ${selection.unmapped.slice(0, 8).join(", ")}${selection.unmapped.length > 8 ? ", ..." : ""}`,
    );
  if (receipt.selection.code_unchanged.length > 0)
    log(
      `${receipt.selection.code_unchanged.length} changed tests run as on the base (same code and smoke header), not run: ${receipt.selection.code_unchanged.join(", ")}`,
    );
  if (options.dryRun) {
    for (const row of [...lanePlan.parallel, ...lanePlan.solo])
      log(`  ${(row.ms / 1000).toFixed(1)}s t${row.tier} ${row.test} (${row.why})`);
    for (const row of lanePlan.deferred) log(`  deferred t${row.tier} ${row.test}`);
    for (const test of receipt.selection.bot_shards)
      log(
        `  bot shard ${test}${selection.shards.has(test) ? ` (${selection.shards.get(test)})` : ""}`,
      );
    process.exit(0);
  }

  let lint = null;
  let placeholderPair = null;
  let docs = null;
  let node = null;
  let nodeTests = [];
  if (!namedMode) {
    const isPrimaryShard = !options.shard || options.shard.index === 1;
    const pathNodeTests = nodeTestsForPaths(changed.godot);
    if (changed.node.length > 0 || pathNodeTests.length > 0) {
      const all = git(["ls-files", "*.test.mjs", "*.test.js"])
        .split("\n")
        .filter((file) => file && !file.startsWith(SKETCH) && !file.includes("node_modules"));
      let coveredByCi = [];
      if (options.ciGodotOnly) {
        try {
          coveredByCi = discoverTestFiles(root);
        } catch {
          coveredByCi = [];
        }
      }
      nodeTests = selectStage1NodeTests({
        changedNode: changed.node,
        changedGodot: changed.godot,
        allNodeTests: all,
        readText: (file) => readFileSync(path.join(root, file), "utf8"),
        ciGodotOnly: options.ciGodotOnly,
        coveredByCi,
        isPrimaryShard,
      });
    }
    const baseSketchForPlaceholders =
      changed.godot.length > 0 && (!options.ciGodotOnly || isPrimaryShard)
        ? path.join(baseDir(), SKETCH)
        : null;
    const checksStarted = Date.now();
    [lint, placeholderPair, docs, node] = await Promise.all([
      options.ciGodotOnly
        ? Promise.resolve(null)
        : spawnText(process.execPath, [
            path.join(root, "scripts", "sketch-lint.mjs"),
            "--sketch",
            "core-loop",
            "--base",
            mergeBase,
          ]),
      baseSketchForPlaceholders
        ? Promise.all([
            placeholderRowsAsync(baseSketchForPlaceholders),
            placeholderRowsAsync(sketchDir),
          ]).then((rows) => ({ rows, ms: Date.now() - checksStarted }))
        : Promise.resolve(null),
      !options.ciGodotOnly && changed.docs.length > 0
        ? spawnText(process.execPath, [path.join(root, "scripts", "check-docs.mjs")])
        : Promise.resolve(null),
      nodeTests.length > 0
        ? spawnText(process.execPath, ["--test", ...nodeTests], { cwd: root, timeoutMs: 300_000 })
        : Promise.resolve(null),
    ]);
  }
  if (
    lint &&
    !stage(
      "sketch-lint",
      lint.status === 0,
      { note: (lint.stdout || "").trim().split("\n").pop() },
      lint.ms,
    )
  ) {
    log(lint.stdout + lint.stderr);
    finish();
  }
  if (placeholderPair) {
    const grew = placeholderIncrease(placeholderPair.rows[0], placeholderPair.rows[1]);
    if (
      !stage(
        "placeholders no higher than base",
        grew.length === 0,
        { note: grew.length ? grew.slice(0, 5).join("; ") : "no group grew", grew },
        placeholderPair.ms,
      )
    )
      finish();
  }
  if (docs) {
    if (
      !stage(
        "check:docs",
        docs.status === 0,
        { note: (docs.stdout || "").trim().split("\n")[0] },
        docs.ms,
      )
    ) {
      log(docs.stdout + docs.stderr);
      finish();
    }
  }
  if (node) {
    if (
      !stage(
        "node tests",
        node.status === 0,
        { note: nodeTests.join(" "), tests: nodeTests },
        node.ms,
      )
    ) {
      log(
        (node.stdout || "")
          .split("\n")
          .filter((line) => /^not ok|error:|location:/.test(line.trim()))
          .slice(0, 40)
          .join("\n"),
      );
      finish();
    }
  }
  if (
    !namedMode &&
    lanePlan.parallel.length + lanePlan.solo.length === 0 &&
    changed.godot.length === 0
  ) {
    stage("godot", true, { note: "no sketch change" });
    finish();
  }

  const runBootHere = shouldRunBoot(options);
  if (!runBootHere && lanePlan.parallel.length + lanePlan.solo.length === 0) {
    stage("tests", true, {
      note: options.shard
        ? `0 run (shard ${options.shard.index}/${options.shard.total} empty)`
        : "0 run",
    });
    finish();
  }
  if (!binary || !existsSync(binary)) {
    console.error(`Godot binary not found${binary ? ` at ${binary}` : ""}; set GODOT_BIN`);
    stage("godot", false, { note: "no Godot binary, so no test ran" });
    finish(2);
  }
  const slotWaitMs = await acquireMachine();
  timing("machine slot", true, { note: "wait for a free machine slot" }, slotWaitMs);
  const base = ["--headless", "--path", sketchDir];
  const stampOk =
    process.env.SMOKE_FORCE_IMPORT !== "1" &&
    checkImportStamp(root, SKETCH, { godot: godotIdentity(binary) }).ok;
  if (stampOk) {
    stage("import", true, { note: "cached (stamp matches HEAD)" });
  } else {
    const imported = await importWithRetry(
      SKETCH,
      base,
      async (job) => {
        const t = Date.now();
        const result = await withScratchGodotEnv(
          (env) => spawnCollect(binary, job.args, { timeoutMs: 180_000, env }),
          { prefix: "sketch-fast-", homeOnly: true },
        );
        return {
          label: job.label,
          exit: result.status,
          signal: result.signal ?? null,
          scriptErrors: scriptErrorCount(result.output),
          ok: result.status === 0,
          ms: Date.now() - t,
        };
      },
      log,
    );
    if (
      !stage("import", imported.ok, {
        note: imported.tries
          .map((row) => `${row.outcome} exit=${row.exit ?? row.signal}`)
          .join(", "),
      })
    )
      finish();
    writeImportStamp(root, SKETCH, { godot: godotIdentity(binary) });
  }
  const results = [];
  const flaky = [];
  const ledgerFlaky = [];
  const flakeRows = ledgerFlakes((await readLedger(root))?.rows ?? []);
  const mainRed = mainRedLedger(
    options.baseCheck ? [] : readMainReds(options.base, { cwd: root, log }),
    { log },
  );
  const baseRed = [];
  const linuxLeaks = [];
  let prRed = null;
  let bootFailed = false;
  const shouldStop = () => Boolean(prRed || bootFailed);
  const inLane = lanePool(width);
  const stopped = (test) => ({
    test,
    ok: false,
    exit: null,
    ms: 0,
    reason: "lane stopped",
    checks: [],
    tail: "",
    killed: true,
    timedOut: false,
  });
  receipt.failed_runs = [];
  const keepRed = redRunKeeper({
    records: receipt.failed_runs,
    directory: path.join(receiptDirectory, `${receiptName}-logs`),
    root,
    head: receipt.head,
    base: diffBase,
    log,
  });
  const godot = (dir, test, timeoutMs, onChild, skip = () => false) =>
    inLane(() =>
      shouldStop() || skip()
        ? stopped(test)
        : runGodot(dir, test, timeoutMs, onChild).then(
            keepRed(dir === sketchDir ? "head" : "base"),
          ),
    );

  const baseTreeId = git(["rev-parse", `${diffBase}^{tree}`]);
  const baseCacheFile = path.join(
    path.resolve(root, git(["rev-parse", "--git-common-dir"])),
    "sketch-fast",
    `base-runs-${baseTreeId.slice(0, 12)}.json`,
  );
  const binaryId = godotIdentity(binary) ?? "";
  const readBaseCache = () => {
    try {
      const stored = JSON.parse(readFileSync(baseCacheFile, "utf8"));
      return stored.binary === binaryId ? (stored.tests ?? {}) : {};
    } catch {
      return {};
    }
  };
  const baseCache = readBaseCache();
  let baseImport = null;
  async function onBase(test, timeoutMs, cancel = { cancelled: false }) {
    if (!options.baseCheck) return null;
    if (trustedBaseEntry(baseCache[test])) {
      log(`  ${test} on the merge base: cached (${baseCache[test].ok ? "green" : "red"})`);
      return { ...baseCache[test], cached: true };
    }
    const baseSketch = path.join(baseDir(), SKETCH);
    if (!existsSync(path.join(baseSketch, test))) return null;
    if (cancel.cancelled || shouldStop()) return null;
    if (!baseImport) {
      const importStarted = Date.now();
      baseImport = inLane(async () => {
        if (shouldStop()) return false;
        seedBaseGodot(sketchDir, baseSketch);
        const args = ["--headless", "--path", baseSketch];
        for (let attempt = 1; attempt <= IMPORT_TRIES; attempt++) {
          if (shouldStop()) return false;
          if ((await importAsync(args)) === 0) return true;
          if (attempt < IMPORT_TRIES)
            log(`${SKETCH} (base) import try ${attempt} of ${IMPORT_TRIES} failed; trying again`);
        }
        return false;
      }).then((imported) => {
        timing(
          "base import",
          imported,
          { note: "a free lane, then the merge base's Godot import" },
          Date.now() - importStarted,
        );
        return imported;
      });
    }
    if (!(await baseImport)) {
      log(`  ${test} on the merge base: no verdict (the base import failed ${IMPORT_TRIES} times)`);
      return null;
    }
    if (cancel.cancelled) return null;
    log(`  running ${test} on the merge base`);
    const run = await godot(
      baseSketch,
      test,
      timeoutMs,
      (child) => {
        cancel.child = child;
        if (cancel.cancelled) stopChild(child);
      },
      () => cancel.cancelled,
    );
    if (cacheableBaseRun(run)) {
      const disk = readBaseCache();
      baseCache[test] = settleBaseEntry(disk[test] ?? baseCache[test], run);
      const merged = { ...disk, ...baseCache };
      try {
        mkdirSync(path.dirname(baseCacheFile), { recursive: true });
        const temp = `${baseCacheFile}.${process.pid}.tmp`;
        writeFileSync(
          temp,
          JSON.stringify({ binary: binaryId, tree: baseTreeId, tests: merged }, null, 2) + "\n",
        );
        renameSync(temp, baseCacheFile);
      } catch (error) {
        log(`  base verdict cache not written (${error.message}); the verdict still stands`);
      }
    }
    return run;
  }

  async function confirm(first) {
    const source = sourceOf(sketchDir, first.test);
    const timeoutMs = testTimeoutMs(source);
    let rerun;
    let baseRun = null;
    if (isSolo(source)) {
      log(`  rerunning ${first.test} alone (${first.reason})`);
      rerun = await godot(sketchDir, first.test, timeoutMs);
      if (!rerun.ok) baseRun = await onBase(first.test, timeoutMs);
    } else {
      log(`  rerunning ${first.test} on the head and the merge base (${first.reason})`);
      const cancel = { cancelled: false, child: null };
      const pending = godot(sketchDir, first.test, timeoutMs);
      const basePending = onBase(first.test, timeoutMs, cancel);
      rerun = await pending;
      if (rerun.ok) {
        cancel.cancelled = true;
        if (cancel.child) stopChild(cancel.child);
      }
      baseRun = await basePending;
    }
    if (rerun.killed) return { kind: "stopped", newChecks: [], reruns: [rerun] };
    baseRun = usableBaseRun(rerun, baseRun);
    const baseOk = rerun.ok || !baseRun ? null : baseRun.ok;
    const baseChecks = rerun.ok || !baseRun ? [] : baseRun.checks;
    const verdict = classifyFailure({
      rerunOk: rerun.ok,
      baseOk,
      headChecks: rerun.checks,
      baseChecks,
      baseCached: Boolean(baseRun?.cached),
    });
    if (verdict.kind !== "pr-red" || !flakeRows.has(path.posix.basename(first.test, ".gd")))
      return { ...verdict, reruns: [rerun] };
    const more = [];
    while (more.length < LEDGER_FLAKE_RUNS && !more.some((run) => run.ok || run.killed)) {
      log(
        `  ${first.test} has a flake row in the known-failing ledger: head run ${more.length + 1} of up to ${LEDGER_FLAKE_RUNS} more`,
      );
      more.push(await godot(sketchDir, first.test, timeoutMs));
    }
    return { ...settleLedgerFlake(verdict, more), reruns: [rerun, ...more] };
  }

  async function handle(result, earlier = []) {
    results.push({
      test: result.test,
      ok: result.ok,
      exit: result.exit,
      signal: result.signal ?? null,
      failing: (result.checks ?? []).length,
      ms: result.ms,
      reason: result.reason,
    });
    log(
      `${result.ok ? "PASS" : "FAIL"} ${result.test} exit=${result.exit} ${(result.ms / 1000).toFixed(1)}s`,
    );
    if (result.linuxLeak) linuxLeaks.push([result.test]);
    if (result.ok) mainRed.passed(result.test);
    if (result.ok || result.killed) return;
    const confirmed = await confirm(result);
    const { kind, newChecks, ledger, ledgerRuns } = mainRed.settle(
      result.test,
      confirmed,
      runsToSettle(earlier, result, confirmed),
    );
    log(
      `  ${result.test}: ${kind}${ledger ? " (a known-failing ledger flake: green on a later head run)" : ""}${newChecks.length ? ` (new failing checks: ${newChecks.join("; ")})` : ""}`,
    );
    if (kind === "stopped" || kind === "main-red") return;
    if (kind === "flaky") {
      flaky.push(result.test);
      if (ledger) ledgerFlaky.push(result.test);
    } else if (kind === "base-red") baseRed.push(result.test);
    else if (!prRed) {
      const reason = newChecks.length
        ? `fails checks the base passes: ${newChecks.join("; ")}`
        : result.reason;
      prRed = {
        test: result.test,
        reason: ledgerRuns
          ? `${reason}; listed as a flake in the known-failing ledger, but red on all ${ledgerRuns + 2} head runs`
          : reason,
        tail: result.tail,
      };
      stopRunning();
    }
  }

  const shuffleSeed = options.shuffle ? (options.seed ?? (Date.now() & 0xffffffff) >>> 0) : null;
  if (options.shuffle) {
    log(
      `sketch:fast shuffling ${lanePlan.parallel.length} parallel tests with seed=${shuffleSeed}`,
    );
  }
  const queue = options.shuffle
    ? shuffleFiles(lanePlan.parallel, shuffleSeed)
    : [...lanePlan.parallel];
  receipt.batch = { on: options.batch, batches: 0, tests: 0, reruns: [] };
  const canBatch = (row) =>
    options.batch &&
    !row.alone &&
    row.ms <= BATCH_TEST_MAX_MS &&
    batchable(sourceOf(sketchDir, row.test), row.test);
  async function runBatched(rows, fixedFps = null) {
    const tests = rows.map((row) => row.test);
    const timeoutMs = rows.reduce(
      (sum, row) => sum + testTimeoutMs(sourceOf(sketchDir, row.test)),
      0,
    );
    const batch = await inLane(() =>
      shouldStop()
        ? { runs: [], unfinished: [], killed: true }
        : runBatch(sketchDir, tests, timeoutMs, () => {}, fixedFps),
    );
    receipt.batch.batches++;
    receipt.batch.tests += batch.runs.length;
    if (batch.linuxLeak) linuxLeaks.push(tests);
    if (!batch.killed && (batch.outsideError || batch.unexpectedExit)) {
      log(
        `  warm batch hit ${batch.outsideError ? "an outside-batch error" : "an unexpected exit"}; rerunning ${batch.unfinished.length} test(s) alone`,
      );
    }
    for (const run of batch.runs) {
      if (shouldStop()) return;
      if (run.ok) {
        await handle(run);
        continue;
      }
      const batched = keepRed("batch")(run);
      log(`  ${run.test} red in a warm batch (${run.reason}); rerunning it alone`);
      const alone = await godot(sketchDir, run.test, testTimeoutMs(sourceOf(sketchDir, run.test)));
      receipt.batch.reruns.push({ test: run.test, batch_reason: run.reason, alone_ok: alone.ok });
      await handle(alone, [batched]);
    }
    if (!batch.killed && !shouldStop()) queue.unshift(...requeuedRows(rows, batch));
  }
  async function worker() {
    while (queue.length > 0 && !shouldStop()) {
      const firstFps = fixedFpsFor(sketchDir, queue[0].test);
      const rows = takeBatchPacked(
        queue,
        (row) => canBatch(row) && fixedFpsFor(sketchDir, row.test) === firstFps,
      );
      if (rows.length > 1) {
        await runBatched(rows, firstFps);
        continue;
      }
      const row = rows[0] ?? queue.shift();
      const result = await godot(sketchDir, row.test, testTimeoutMs(sourceOf(sketchDir, row.test)));
      await handle(result, row.earlier ?? []);
    }
  }
  const bootPromise = runBootHere
    ? runBootTask({
        inLane,
        shouldStop,
        run: () => runBoot(sketchDir),
        onStop: () => {
          bootFailed = true;
          stopRunning();
        },
        stage,
      })
    : Promise.resolve({ ok: true, killed: false });
  const testsStarted = Date.now();
  await Promise.all([
    bootPromise,
    ...Array.from({ length: Math.min(width, queue.length) }, worker),
  ]);
  const lanesEnded = Date.now();
  timing(
    "parallel lanes",
    !prRed && !bootFailed,
    { note: `${width} lanes: the boot and the parallel tests with their reruns and base runs` },
    lanesEnded - testsStarted,
  );
  if (bootFailed) finish();
  for (const row of lanePlan.solo) {
    if (shouldStop()) break;
    await handle(
      await runGodot(sketchDir, row.test, testTimeoutMs(sourceOf(sketchDir, row.test))).then(
        keepRed("head"),
      ),
    );
  }
  timing(
    "solo tests",
    !prRed,
    { note: `${lanePlan.solo.length} tests one at a time, each with its reruns and base run` },
    Date.now() - lanesEnded,
  );
  receipt.results = results;
  receipt.flaky = flaky;
  receipt.ledger_flaky = ledgerFlaky;
  receipt.base_red = baseRed;
  receipt.main_red = mainRed.report(prRed ? [prRed.test] : []);
  if (prRed) {
    log(prRed.tail);
    stage(
      "tests",
      false,
      { note: `${prRed.test} is the PR's red: ${prRed.reason}`, pr_red: prRed.test },
      Date.now() - testsStarted,
    );
  } else {
    stage(
      "tests",
      !receipt.main_red.only_known_reds,
      {
        note: `${results.length} run, ${flaky.length} flaky, ${baseRed.length} base-red, ${receipt.main_red.known.length} known red on main`,
      },
      Date.now() - testsStarted,
    );
  }
  if (flaky.length)
    log(`flaky (red then green on rerun; make deterministic, never skip): ${flaky.join(", ")}`);
  if (baseRed.length)
    log(`base-red (red on the merge base too; not this PR): ${baseRed.join(", ")}`);
  receipt.linux_leaks = linuxLeaks;
  for (const line of linuxLeakLines(linuxLeaks)) log(line);
  if (receipt.selection.bot_shards.length)
    log(
      `bot shards to run: ${receipt.selection.bot_shards.map((test) => path.posix.basename(test, ".gd")).join(" ")}`,
    );
  if (lanePlan.deferred.length)
    log(`past the budget, for the staging full gate: ${lanePlan.deferred.length} tests`);
  finish();
}

if (isMain(import.meta.url)) {
  if (process.argv[2] === "--fold-timings") {
    const files = process.argv.slice(3);
    if (files.length === 0)
      throw new Error(
        "--fold-timings takes one or more receipt files (smoke, fast lane or gate shard.json)",
      );
    const receipts = files.map((file) => JSON.parse(readFileSync(file, "utf8")));
    const tests = Object.assign({}, readTimings(), ...receipts.map(timingsFromReceipt));
    const source =
      receipts.length === 1
        ? `${receipts[0].label ?? receipts[0].title ?? files[0]} ${receipts[0].head ?? ""}`.trim()
        : `${receipts.length} receipts on ${[...new Set(receipts.map((receipt) => String(receipt.head ?? "").slice(0, 8)))].join(", ")} (passing tests only; older rows kept)`;
    writeFileSync(
      TIMINGS_FILE,
      JSON.stringify({ source, tests: Object.fromEntries(Object.entries(tests).sort()) }, null, 2) +
        "\n",
    );
    console.log(
      `sketch:fast timings: ${Object.keys(tests).length} tests after ${files.length} receipt${files.length === 1 ? "" : "s"}`,
    );
  } else if (process.argv[2] === "--comment-readers") {
    try {
      if (process.argv.length > 3) throw new Error("it takes no other argument");
      const report = commentReadersReport(commentReaders(sketchFiles(path.join(root, SKETCH))));
      for (const line of report.lines) console.log(line);
      process.exitCode = report.differ === 0 ? 0 : 1;
    } catch (error) {
      console.error(`sketch:fast --comment-readers: ${error.message}`);
      process.exitCode = 2;
    }
  } else main();
}
