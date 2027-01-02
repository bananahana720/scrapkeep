import { execFileSync, spawn, spawnSync } from "node:child_process";
import { createInterface } from "node:readline";
import { createHash } from "node:crypto";
import {
  cpSync,
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  statSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  BATCH_MAX_MS,
  BATCH_MAX_TESTS,
  BATCH_TEST_MAX_MS,
  batchable,
  countChecks,
  acquireMachine,
  binary,
  testEngine,
  IMPORT_TRIES,
  importWithRetry,
  spawnCollect,
  scriptErrorCount,
  stopOnScriptError,
  plantedScriptErrors,
  settleScriptErrors,
  leakedAtExit,
  leakLine,
  finishBatch,
  isBot,
  isSolo,
  judge,
  matchesGlob,
  expiredLine,
  expiredQuarantine,
  quarantineNote,
  quarantineRecord,
  readQuarantineEntries,
  skipLines,
  splitBatch,
  takeBatch,
  takeBatchPacked,
  testFixedFps,
  testTimeoutMs,
  batchTimeoutMs,
} from "./sketch-smoke.mjs";
import { noVerdictLine } from "./lib/no-verdict.mjs";
import { sayRed } from "./lib/say-red.mjs";
import { isNamed, judgePlantRun, parsePlantDirectives, unreadPlant } from "./plant-lines.mjs";
import { findLedgerXpasses, readLedger, xpassLines } from "./known-failing.mjs";
import { parseKnownFailingTsv } from "./ledger-audit.mjs";
import {
  checkLedger as checkUiLedger,
  checkPrinciples as checkUiPrinciples,
  parseLedger as parseUiLedger,
} from "./ui-audit.mjs";
import { checkImportStamp, godotIdentity, writeImportStamp } from "./import-stamp.mjs";
import { packDurationShards } from "./ci/shard-plan.mjs";
import { ENGINE_TESTS, discoverCiTestFiles, shuffleFiles } from "./ci/node-tests.mjs";
import { REPO_ROOT, isMain, writeJsonAtomic } from "./lib/cli.mjs";
import { globToRegExp, walkFiles } from "./lib/fs-walk.mjs";
import { gitExec, gitOptional, gitRun } from "./lib/git.mjs";
import { userDataEnv } from "./lib/godot-runtime.mjs";
import { CORES, enterQueue, queueTicket } from "./lib/queue.mjs";
import { CONTRACT_PACKS, matchContractPacks, normalizeContractPath } from "./ci/contract-packs.mjs";
import {
  changedParts,
  deadGuards,
  functionsOf,
  rankTests,
  readTests,
  unfoundTests,
} from "./ci/change-fit.mjs";

export {
  BATCH_MAX_MS,
  BATCH_MAX_TESTS,
  BATCH_TEST_MAX_MS,
  CONTRACT_PACKS,
  batchable,
  matchContractPacks,
  splitBatch,
  takeBatch,
  takeBatchPacked,
};

const root = REPO_ROOT;
export const SKETCH = "sketches/core-loop";
const TIMINGS_FILE = path.join(root, "scripts", "sketch-fast.timings.json");
const RECEIPT_SCHEMA = "scrapkeep-fast-receipt/1";
export const DEFAULT_ESTIMATE_MS = 180_000;
export const UNKNOWN_BOT_NAME = /^(bot_.*|.*_sweep_.*)\.gd$/;
export const HUB_TESTS = 25;
export const CANARY_COUNT = 4;
// quirk: the tests that fit the change best run whatever else is asked for: the first few always, more while their time lasts.
export const FIT_ALWAYS = 5;
export const FIT_BUDGET_MS = 60_000;
export const FIT_MAX_MS = 150_000;
export const FIT_UNTIMED_MS = 20_000;
export const COVER_PLANT_MS = 90_000;

export const GITHUB_SLOWNESS = 1.68;

const NO_ENGINE = "starts no engine";
const VALUED = ["--base", "--budget", "--receipt", "--width", "--seed", "--pre"];
const QUICK = ["--dry-run", "--list", "--guards-only"];

// quirk: a run with no change to the game and no test starts no engine, and one with nothing committed is refused (2).
// quirk: Both used to wait their turn for minutes to say so. The look fetches for --pre, so that one just waits.
export function needsPlace(argv, look) {
  if (argv.some((arg) => QUICK.includes(arg))) return false;
  if (argv.includes("--pre")) return true;
  const { status, stdout } = look(["--dry-run", ...argv]);
  return !(status === 2 || (status === 0 && String(stdout).split("\n").includes(NO_ENGINE)));
}

// quirk: the recorded times are the PC's, so a pull request's budget in GitHub's seconds holds fewer of them.
export const budgetMsOf = ({ budgetS, ciGodotOnly }) =>
  (budgetS * 1000) / (ciGodotOnly ? GITHUB_SLOWNESS : 1);
export const NEW_TEST_MAX_MS = 60_000;
// quirk: the minute is the PC's; GitHub's machines take longer over the same test.
export const newTestLimitMs = ({ ciGodotOnly }) =>
  NEW_TEST_MAX_MS * (ciGodotOnly ? GITHUB_SLOWNESS : 1);
export const PULL_LONG_MS = 360_000;
export const PULL_LIMIT_MS = 900_000;
const HELP = `Usage: npm run sketch:fast [-- <flags>]

Runs the Godot tests, the lint and the docs checks that what you changed calls for.

  --base <ref>       what you changed is what differs from this commit (default origin/t3/trunk)
  --test <name>      run this test and no other; may be given more than once, * is a wildcard
  --list             print the tests a hand-in needs and start nothing
  --dry-run          print the plan and start nothing
  --guards-only      only check that each changed test says what it guards; exit 1 if one does not (3 s, no game).
                     With --owe also name the tests that get a machine of their own, by the same plan as the run
  --budget <s>       seconds the run may take (default 900)
  --width <n>        how many games run at once
  --shard <i>/<n>    run one part of n
  --shuffle          run in another order; --seed <number> repeats one
  --no-batch         one game for each test
  --base-check       also run a red test at the base; --no-base-check never does
  --receipt <name>   name of the result file (default fast)
  --ci-godot-only    leave the Node stages to CI
  --joined           a batch of finished pull requests: a slow new test is named, not red
  --owe <file>       write the tests that still need a full run into this file; only for a caller that plays it next
  --full <file>      play the tests of that file alone and to their end; exit 1 or 124 if one does not pass,
                     but a test that fails the same checks at the base is named and not counted
  --pre <number>     also the tests of this pull request
  --fold-timings <receipt.json ...>   take test times from receipts

The tests that share the most rare words with the changed functions run first. A test they would not lead to names
what it guards near its top:  # guards: src/combat/warden.gd on_struck
A new test has ${NEW_TEST_MAX_MS / 1000} s; a slower one says why near its top:  # slow: <why>`;

export const ALWAYS = [
  "tests/save_fuzz_test.gd",
  "tests/unit_suite_test.gd",
  "tests/new_world_cost_test.gd",
  "tests/colour_meanings_test.gd",
  "tests/app_shell_test.gd",
  "tests/identity_value_lint_test.gd",
  "tests/asset_registry_test.gd",
  "tests/presentation_random_lint_test.gd",
  "tests/handling_numbers_test.gd",
  "tests/handling_hits_test.gd",
];
export const PATH_RULES = [
  {
    name: "park data",
    match: /^(?!tests\/|tools\/blender\/)(?:.*\/)?(?:parks?\/|park_[^/]*$)/,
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
      "tests/spillway_finds_test.gd",
    ],
  },
  {
    name: "jobs and locks",
    match: /(^|\/)lock_rows\.gd$|^src\/world\/park\/park_\w+\.json$|^src\/core\/park_defs\.gd$/,
    tests: ["tests/park_jobs_test.gd", "tests/stage_locks_test.gd"],
  },
  {
    // quirk: a hump laid in front of a cage leaves the cage's own data untouched.
    name: "cages after a bake",
    match: /^src\/world\/park\/park_\w+\.json$|^tools\/blender\/park\/|^assets\/park\//,
    tests: ["tests/park_rescue_test.gd", "tests/counterweight_rescue_test.gd"],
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
    name: "packed surface scans",
    match: /^assets\/textures\/surfaces\//,
    tests: ["tests/world_surface_test.gd"],
  },
  {
    // quirk: an anchor's solid boxes were measured from its model and live in a table of their own.
    name: "anchor solids",
    match: /^assets\/models\/park\/anchor_[^/]+\.glb$|^src\/world\/park\/anchors\//,
    tests: ["tests/park_anchors_test.gd"],
  },
  {
    // quirk: a machine's shadow has a shape of its own, made from the model by tools/machine_shadow_bake.gd.
    name: "machine shadows",
    match: /^assets\/models\/machines\/[^/]+\.(?:glb|res)$|^tools\/machine_shadow_bake\.gd$/,
    tests: ["tests/machine_shadow_test.gd"],
  },
  {
    name: "isle tip solid",
    match: /^assets\/models\/park\/landmark_sky_island(?:_tip)?\.glb$/,
    tests: ["tests/isle_tip_solid_test.gd"],
  },
  {
    name: "map standard",
    match: /^(?!tests\/|tools\/blender\/)(?:.*\/)?(?:parks?\/|park_[^/]*$)/,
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
    name: "colour accessibility",
    match: /^src\/ui\/|^src\/core\/(?:palette|colour_meanings|event_kinds)\.gd$/,
    tests: ["tests/colour_cvd_test.gd"],
  },
  {
    name: "save store compatibility",
    match: /^src\/(?:core|ui)\/(?:[^/]*store[^/]*|profile|ui_profile|run_state)\.gd$/,
    tests: ["tests/profile_store_test.gd", "tests/historical_save_properties_test.gd"],
  },
  {
    name: "test batch reset",
    match: /^tools\/test_batch_driver\.gd$/,
    tests: ["tests/test_batch_reset_test.gd"],
  },
  {
    name: "radio take manifests",
    match: /^assets\/music_ace\/take_[^/]+\/manifest\.json$/,
    tests: ["tests/radio_take_grid_test.gd"],
  },
  {
    name: "music pack manifests",
    match: /^assets\/music_ace\/[^/]+\/manifest\.json$/,
    tests: ["tests/ace_pack_mark_test.gd", "tests/ace_tracks_test.gd"],
  },
  {
    name: "momentum and contact",
    match: /^src\/(?:movement|combat)\//,
    tests: [
      "tests/boss_momentum_test.gd",
      "tests/hit_stop_ticks_test.gd",
      "tests/contact_order_test.gd",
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
      /^(src\/core\/palette\.gd|tools\/blender\/common\.py|tools\/palette_gd\.py|tools\/icons\/)/,
    tests: ["scripts/palette-gd.test.mjs"],
  },
  {
    name: "music checks",
    match:
      /^(design-v3\/score\/(check_mix|check_score|themes)|tools\/ace\/(grid_check|key_check|pack_grid|recut_real_bars|cut_layers|package_phase_tracks|package_mark|maker_mark|cut_stingers|spillway_stingers))(_test)?\.py$|^tools\/ace\/package_core_packs\.py$|^assets\/audio\/stingers\//,
    tests: ["scripts/music-checks.test.mjs"],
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
    tests: ["tests/alpha_posture_bands_*"],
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

export function parseArgs(argv) {
  const options = {
    base: "origin/t3/trunk",
    budgetS: 900,
    dryRun: false,
    list: false,
    receipt: "fast",
    width: null,
    baseCheck: true,
    batch: true,
    shuffle: false,
    seed: null,
    ciGodotOnly: false,
    joined: false,
    shard: null,
    pre: [],
    tests: [],
    owe: null,
    full: null,
  };
  let explicitBaseCheck = null;
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (VALUED.includes(arg) && (argv[i + 1] ?? "--").startsWith("--"))
      throw new Error(`${arg} requires a value`);
    if (arg === "--base" && argv[i + 1]) options.base = argv[++i];
    else if (arg === "--budget" && argv[i + 1]) options.budgetS = Number(argv[++i]);
    else if (arg === "--dry-run") options.dryRun = true;
    else if (arg === "--guards-only") options.guardsOnly = options.ciGodotOnly = true;
    else if (arg === "--list") options.list = true;
    else if (arg === "--receipt" && argv[i + 1]) options.receipt = argv[++i];
    else if (arg === "--width" && argv[i + 1]) options.width = Number(argv[++i]);
    else if (arg === "--owe" || arg === "--full") {
      if (!argv[i + 1] || argv[i + 1].startsWith("-")) throw new Error(`${arg} requires a file`);
      options[arg.slice(2)] = argv[++i];
    } else if (arg === "--base-check") explicitBaseCheck = true;
    else if (arg === "--no-base-check") explicitBaseCheck = false;
    else if (arg === "--no-batch") options.batch = false;
    else if (arg === "--shuffle") options.shuffle = true;
    else if (arg === "--ci-godot-only") options.ciGodotOnly = true;
    else if (arg === "--joined") options.joined = true;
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
      if (i + 1 >= argv.length || !argv[i + 1] || argv[i + 1].startsWith("-")) {
        throw new Error("--test requires a test name or glob");
      }
      options.tests.push(argv[++i]);
    } else if (arg === "--seed") {
      if (i + 1 >= argv.length) throw new Error("--seed requires a value");
      const raw = argv[++i];
      if (raw.trim() === "" || !Number.isFinite(Number(raw))) {
        throw new Error(`--seed must be a finite number; got "${raw}"`);
      }
      options.seed = Math.trunc(Number(raw)) >>> 0;
    } else if (arg === "--pre" && argv[i + 1]) options.pre.push(argv[++i].replace(/^#/, ""));
  }
  options.baseCheck = explicitBaseCheck ?? options.tests.length === 0;
  if (!Number.isFinite(options.budgetS) || options.budgetS <= 0)
    throw new Error("--budget needs seconds above zero");
  if (options.width !== null && (!Number.isSafeInteger(options.width) || options.width < 1))
    throw new Error("--width must be a positive integer");
  if (options.pre.some((pr) => !/^\d+$/.test(pr))) throw new Error("--pre takes PR numbers");
  if (options.guardsOnly && (options.tests.length > 0 || options.shard || options.full))
    throw new Error("--guards-only plays no game, so it takes no --test, --shard or --full");
  return options;
}

export function classify(paths) {
  const out = { godot: [], node: [], docs: [], other: [] };
  const prefix = SKETCH + "/";
  for (const file of paths) {
    if (file.startsWith(prefix)) out.godot.push(file.slice(prefix.length).replace(/\.uid$/, ""));
    else if (/\.(mjs|js)$/.test(file) && /^(scripts|tests|tools)\//.test(file)) out.node.push(file);
    else if (file.endsWith(".md")) out.docs.push(file);
    else out.other.push(file);
  }
  out.godot = [...new Set(out.godot)];
  return out;
}

export function isTopLevelTest(rel) {
  return /^tests\/[^/]+\.gd$/.test(rel);
}

export function buildIndex(sketchDir) {
  const files = new Map();
  for (const { rel, full } of walkFiles(sketchDir, {
    extensions: TEXT_EXTENSIONS,
    skipHidden: true,
  }))
    files.set(rel, readFileSync(full, "utf8"));
  return indexFromFiles(files);
}

const RES_REF_RE = /res:\/\/([\w./-]+)/g;
const INDEXABLE_REL_RE = /^[\w./-]+$/;
const reverseReferrers = new WeakMap();

function getReverseReferrers(index) {
  let reverse = reverseReferrers.get(index);
  if (reverse) return reverse;
  reverse = new Map();
  for (const [file, text] of index.files) {
    if (!text.includes("res://")) continue;
    const seen = new Set();
    RES_REF_RE.lastIndex = 0;
    for (;;) {
      const match = RES_REF_RE.exec(text);
      if (match === null) break;
      const target = match[1];
      if (target === file || seen.has(target)) continue;
      seen.add(target);
      let list = reverse.get(target);
      if (!list) {
        list = [];
        reverse.set(target, list);
      }
      list.push(file);
    }
  }
  reverseReferrers.set(index, reverse);
  return reverse;
}

export function indexFromFiles(files) {
  const tests = [...files.keys()].filter(isTopLevelTest).sort();
  return { files, tests, cache: new Map() };
}

export function referrers(index, rel) {
  if (index.cache.has(rel)) return index.cache.get(rel);
  let found;
  if (INDEXABLE_REL_RE.test(rel)) {
    found = getReverseReferrers(index).get(rel) ?? [];
  } else {
    const needle = "res://" + rel;
    found = [];
    for (const [file, text] of index.files) {
      if (file === rel) continue;
      let at = text.indexOf(needle);
      while (at >= 0) {
        if (!/[\w.]/.test(text[at + needle.length] ?? "")) {
          found.push(file);
          break;
        }
        at = text.indexOf(needle, at + 1);
      }
    }
  }
  index.cache.set(rel, found);
  return found;
}

function stemTests(index, rel) {
  const stem = path.posix.basename(rel).replace(/\.[^.]+$/, "");
  if (stem.length < 4) return [];
  return index.tests.filter((test) => path.posix.basename(test).startsWith(stem + "_"));
}

function expand(index, globs) {
  const compiled = globs.map((glob) => globToRegExp(glob));
  return index.tests.filter((test) => compiled.some((rx) => rx.test(test)));
}

// quirk: a test names a park by its map name or by its place in the line of stages, which only park_defs.gd knows.
export function parksNamed(index) {
  const rows =
    /const PARKS := \[([\s\S]*?)\n\]/.exec(index.files.get("src/core/park_defs.gd") ?? "")?.[1] ??
    "";
  return [...rows.matchAll(/"map":\s*"(park_(\w+))"/g)].map(([, map, short], at) => ({
    map,
    owns: new RegExp(`(^|/)(park_)?${short}([._][^/]*)?$`),
    named: new RegExp(
      `\\b${map}\\b|\\bSTAGE\\s*:?=\\s*${at + 1}\\b|\\benter_stage\\(\\s*${at + 1}\\b`,
    ),
  }));
}

// quirk: what a hand-over needs besides the normal pick. Too long to run on every change, so only --list asks for it.
function handInTests(index, changed, hub, hubs) {
  const rows = [];
  const matching = (pattern) => index.tests.filter((test) => pattern.test(index.files.get(test)));
  for (const { map, owns, named } of parksNamed(index))
    if (changed.some((rel) => !isTopLevelTest(rel) && owns.test(rel)))
      rows.push(...matching(named).map((test) => [test, `names ${map}`]));
  for (const rel of changed) {
    const klass = /^(?:@\w+\s+)*class_name\s+(\w+)/m.exec(index.files.get(rel) ?? "")?.[1];
    if (!klass || isTopLevelTest(rel)) continue;
    const found = matching(new RegExp(`\\b${klass}\\b`));
    if (found.length <= hub) rows.push(...found.map((test) => [test, `names ${klass}`]));
    else if (!hubs.includes(rel)) hubs.push(rel);
  }
  return rows;
}

export function selectTests(
  index,
  changed,
  { hub = HUB_TESTS, handIn = false, contractPacks = CONTRACT_PACKS } = {},
) {
  const picked = new Map();
  const hubs = [];
  const unmapped = [];
  const shards = new Map();
  const add = (test, tier, why, { required = false, packId = null } = {}) => {
    const prior = picked.get(test);
    if (!prior) {
      const entry = { tier, why };
      if (required) entry.required = true;
      if (packId) entry.contractPacks = [packId];
      picked.set(test, entry);
      return;
    }
    const nextTier = Math.min(prior.tier, tier);
    const nextRequired = Boolean(prior.required || required);
    const preferNewWhy =
      (required && !prior.required) || (required === Boolean(prior.required) && tier < prior.tier);
    const entry = {
      tier: nextTier,
      why: preferNewWhy ? why : prior.why,
    };
    if (nextRequired) entry.required = true;
    const mergedPacks = packId
      ? [...new Set([...(prior.contractPacks ?? []), packId])].sort()
      : prior.contractPacks;
    if (mergedPacks && mergedPacks.length > 0) entry.contractPacks = mergedPacks;
    picked.set(test, entry);
  };
  if (changed.length > 0)
    for (const test of expand(index, ALWAYS)) add(test, 0, "always (content pins)");
  const triggeredPacks = matchContractPacks(changed, contractPacks);
  const packMatched = new Set(triggeredPacks.flatMap((entry) => entry.matchedPaths));
  for (const entry of triggeredPacks) {
    const packTier = entry.required === true ? 0 : 1;
    for (const test of expand(index, entry.tests)) {
      add(test, packTier, `contract ${entry.id} (${entry.name}): ${entry.matchedPaths[0]}`, {
        required: entry.required === true,
        packId: entry.id,
      });
    }
  }
  for (const rel of changed) {
    for (const rule of PATH_RULES)
      if (rule.match.test(rel))
        for (const test of expand(index, rule.tests)) add(test, 0, `${rule.name}: ${rel}`);
    for (const rule of SHARD_RULES)
      if (rule.match.test(rel))
        for (const test of expand(index, rule.tests))
          if (!shards.has(test)) shards.set(test, `${rule.name}: ${rel}`);
    if (isTopLevelTest(rel)) {
      if (index.files.has(rel)) add(rel, 0, "changed");
      const reached = new Set([rel]);
      const queue = [rel];
      while (queue.length > 0) {
        for (const test of referrers(index, queue.shift()).filter(isTopLevelTest)) {
          if (reached.has(test)) continue;
          reached.add(test);
          queue.push(test);
          add(test, 1, `reaches the changed test ${rel}`);
        }
      }
      continue;
    }
    const first = referrers(index, rel);
    const direct = first.filter(isTopLevelTest);
    // quirk: a hand-in list leaves out the files half the suite names; the full run has those.
    if (!handIn || direct.length <= hub) for (const test of direct) add(test, 1, `names ${rel}`);
    for (const test of stemTests(index, rel)) add(test, 1, `named after ${rel}`);
    if (direct.length > hub) hubs.push(rel);
    let reached = direct.length;
    for (const middle of first) {
      if (isTopLevelTest(middle)) continue;
      const second = referrers(index, middle).filter(isTopLevelTest);
      if (second.length > hub) continue;
      if (!handIn) for (const test of second) add(test, 2, `names ${middle}, which names ${rel}`);
      reached += second.length;
    }
    if (
      reached === 0 &&
      stemTests(index, rel).length === 0 &&
      !PATH_RULES.some((rule) => rule.match.test(rel)) &&
      !packMatched.has(normalizeContractPath(rel))
    )
      unmapped.push(rel);
  }
  if (handIn) for (const [test, why] of handInTests(index, changed, hub, hubs)) add(test, 2, why);
  for (const test of shards.keys()) {
    if (picked.get(test)?.required !== true) picked.delete(test);
  }
  return { picked, hubs, unmapped, shards, contractPacks: triggeredPacks };
}

export function canaries(index, timings, count = CANARY_COUNT) {
  const whole = new Set(referrers(index, "src/game.gd").filter(isTopLevelTest));
  return Object.entries(timings)
    .filter(([test]) => whole.has(test))
    .sort((a, b) => a[1] - b[1] || a[0].localeCompare(b[0]))
    .slice(0, count)
    .map(([test]) => test);
}

// quirk: chosen by git history of 46 repairs with a test: the shortest first ran the right test for 18, the best fit for 33.
export function addFitting(
  picked,
  ranked,
  { timings, width, solo = () => false, bots = () => false },
) {
  let spent = 0;
  let count = 0;
  for (const { test } of ranked) {
    if (bots(test)) continue;
    const ms = timings[test] ?? FIT_UNTIMED_MS;
    if (ms > FIT_MAX_MS) continue;
    const cost = solo(test) ? ms : ms / width;
    if (count >= FIT_ALWAYS && spent + cost > FIT_BUDGET_MS) continue;
    count += 1;
    spent += cost;
    const prior = picked.get(test);
    picked.set(test, {
      tier: 2,
      ...prior,
      fits: count,
      // quirk: plan() never leaves out a changed test, and it knows one only by this word.
      why:
        prior?.required || prior?.why === "changed"
          ? prior.why
          : `fits the change best, place ${count}`,
    });
  }
  return count;
}

export function estimate(timings, test) {
  return timings[test] ?? DEFAULT_ESTIMATE_MS;
}

const BROKEN_OFF_SHARE = 0.01;
const LONG_HEADER_RE = /^# smoke:.*\btimeout=(\d+)s/m;

export function pullTimeoutMs(source, timedMs, env = process.env) {
  const limit = testTimeoutMs(source, 1, timedMs, env);
  return isBot(source) || env.SMOKE_LONG_LIMITS === "1" ? limit : Math.min(PULL_LIMIT_MS, limit);
}

const pullChoiceMs = (source, timedMs) =>
  isBot(source)
    ? testTimeoutMs(source, 1, timedMs, {})
    : Math.min(PULL_LONG_MS, testTimeoutMs(source, 1, timedMs, {}));

export function outlastsPull(source, timedMs, limitMs = pullChoiceMs(source, timedMs)) {
  const asked = Number(LONG_HEADER_RE.exec(source)?.[1] ?? 0) * 1000;
  return timedMs === undefined || timedMs < asked * BROKEN_OFF_SHARE
    ? asked > limitMs
    : timedMs * GITHUB_SLOWNESS > limitMs;
}

export function plan({
  picked,
  timings,
  budgetMs,
  width,
  solo = () => false,
  bots: knownBots = () => false,
  allowBots = false,
  tooLong = () => false,
  apart = () => false,
}) {
  const bots = (row) =>
    row.required !== true &&
    !allowBots &&
    (knownBots(row.test) ||
      (timings[row.test] === undefined && UNKNOWN_BOT_NAME.test(path.posix.basename(row.test))));
  const priorityRank = (row) => (row.required === true ? 0 : row.fits ? 1 : row.tier === 0 ? 2 : 3);
  const rows = [...picked].map(([test, row]) => ({ test, ...row, ms: estimate(timings, test) }));
  const botRows = rows.filter((row) => bots(row));
  // quirk: a test no pull request has the time for would end without a verdict each time; the full run has it.
  const longRows = rows.filter(
    (row) => !bots(row) && !row.required && row.why !== "changed" && tooLong(row.test),
  );
  // quirk: a changed test is never left out; one that outlasts this run is handed to a machine of its own.
  const aloneRows = rows.filter(
    (row) => !bots(row) && !row.required && row.why === "changed" && apart(row.test),
  );
  const runnable = rows
    .filter((row) => !bots(row) && !longRows.includes(row) && !aloneRows.includes(row))
    .sort(
      (a, b) =>
        priorityRank(a) - priorityRank(b) ||
        (a.fits ?? 0) - (b.fits ?? 0) ||
        a.tier - b.tier ||
        a.ms - b.ms ||
        a.test.localeCompare(b.test),
    );
  const kept = [];
  const deferred = [...longRows];
  let spent = 0;
  let budgetSpent = 0;
  for (const row of runnable) {
    const cost = solo(row.test) ? row.ms : row.ms / width;
    const isRequired = row.required === true;
    const isPinned = isRequired || Boolean(row.fits) || row.tier === 0;
    const chargesBudget = !(isRequired || row.fits) || timings[row.test] !== undefined;
    if (isPinned || budgetSpent + cost <= budgetMs) {
      kept.push(row);
      spent += cost;
      if (chargesBudget) budgetSpent += cost;
    } else deferred.push(row);
  }
  const parallelOrder = (a, b) =>
    priorityRank(a) - priorityRank(b) || b.ms - a.ms || a.test.localeCompare(b.test);
  const soloOrder = (a, b) =>
    priorityRank(a) - priorityRank(b) || a.ms - b.ms || a.test.localeCompare(b.test);
  return {
    parallel: kept.filter((row) => !solo(row.test)).sort(parallelOrder),
    solo: kept.filter((row) => solo(row.test)).sort(soloOrder),
    deferred,
    alone: aloneRows.map((row) => row.test).sort(),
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

function plantJobKey(job) {
  return JSON.stringify([job.test, job.args ?? []]);
}

function plantEstimateMs(timings, test) {
  const raw = estimate(timings ?? {}, test);
  return Number.isFinite(raw) && raw > 0 ? raw : DEFAULT_ESTIMATE_MS;
}

export function dedupePlantJobs(jobs) {
  const byKey = new Map();
  for (const job of jobs) {
    const args = [...(job.args ?? [])];
    const key = plantJobKey({ test: job.test, args });
    const incomingChecks = job.checks ?? [];
    const existing = byKey.get(key);
    if (!existing) {
      const checks = [];
      for (const check of incomingChecks) {
        if (!checks.includes(check)) checks.push(check);
      }
      byKey.set(key, {
        ...job,
        args,
        flag: job.flag ?? args.join(" "),
        checks,
      });
    } else {
      for (const check of incomingChecks) {
        if (!existing.checks.includes(check)) existing.checks.push(check);
      }
    }
  }
  return [...byKey.values()];
}

export function shardPlantJobs(jobs, shard = null, timings = {}) {
  const deduped = dedupePlantJobs(jobs);
  if (shard) {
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
  }
  if (deduped.length === 0) return [];
  const total = shard ? shard.total : 1;
  const index = shard ? shard.index : 1;
  const byKey = new Map(deduped.map((job) => [plantJobKey(job), job]));
  const packed = packDurationShards(
    deduped.map((job) => ({ name: plantJobKey(job), ms: plantEstimateMs(timings, job.test) })),
    total,
  );
  return packed[index - 1].tests.map((key) => byKey.get(key));
}

export function plantNote(rows) {
  const dead = rows.filter((row) => row.was_dead).length;
  return `${rows.length - dead} plant${rows.length - dead === 1 ? "" : "s"} caught${dead ? `, ${dead} dead before this change` : ""}`;
}

export function coveringPlants(picked, plantsOf, timings) {
  let left = COVER_PLANT_MS;
  const first = [...picked]
    .filter(([test, row]) => row.fits <= FIT_ALWAYS && timings[test] !== undefined)
    .sort((a, b) => timings[a[0]] - timings[b[0]]);
  return first.flatMap(([test]) => {
    const cost = plantsOf(test) * timings[test];
    if (cost === 0 || cost > left) return [];
    left -= cost;
    return [test];
  });
}

export function undeclaredPlants(source, base = "") {
  const asked = (text) =>
    new Set([...text.matchAll(/plant_active\("(--plant[\w-]*)"\)/g)].map((match) => match[1]));
  const declared = new Set(parsePlantDirectives(source).flatMap((row) => row.args ?? []));
  const before = asked(base);
  return [...asked(source)].filter((flag) => !declared.has(flag) && !before.has(flag));
}

export function collectPlantWork(tests, readSource, { shard = null, timings = {} } = {}) {
  const rawJobs = [];
  const unread = [];
  for (const test of [...new Set(tests)].sort()) {
    const source = readSource(test);
    if (source == null) continue;
    for (const directive of parsePlantDirectives(source)) {
      if (directive.problem) {
        unread.push(`${SKETCH}/${test}:${directive.line} ${unreadPlant(directive)}`);
      } else {
        rawJobs.push({ test, flag: directive.args.join(" "), ...directive });
      }
    }
  }
  const allJobs = dedupePlantJobs(rawJobs);
  const jobs = shardPlantJobs(allJobs, shard, timings);
  const checkUnreadHere = !shard || shard.index === 1;
  return {
    allJobs,
    jobs,
    unread: checkUnreadHere ? unread : [],
  };
}

export function shouldSkipEmptyShard({ runBootHere, testCount, plantCount, unreadCount = 0 }) {
  return !runBootHere && testCount === 0 && plantCount === 0 && unreadCount === 0;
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

// quirk: a script error seen before the stop is still a red.
export const noVerdictRun = (run) => Boolean(run.timedOut) && !run.scriptErrors;

// quirk: one long test told over several files is played whole or not at all: a green half would hide the other one.
export function shareFiles(texts) {
  const shares = new Set();
  for (const [test, text] of texts) {
    const head = /^extends "res:\/\/(tests\/\w+_test\.gd)"/m.exec(text)?.[1];
    if (head) shares.add(head).add(test);
  }
  return shares;
}

// quirk: a test too long for a pull request ends without a verdict or is never started. When its "# guards:" line names a
// quirk: function this change touches, nothing else stands in for it, so the change owes it a run to its end.
export function guardedButUnplayed({ known, parts, played, isOwed }) {
  return known.rows
    .filter(
      ({ test, guards }) =>
        !played.has(test) &&
        isOwed(test) &&
        guards.some((one) => parts.some(({ rel, name }) => rel === one.rel && name === one.name)),
    )
    .map(({ test }) => test);
}

// quirk: the list holds only what this machine saw on this commit, so nobody can claim a full run that never was.
export function readOwed(text, head) {
  const owed = JSON.parse(text);
  if (owed.head !== head)
    throw new Error(`the list of owed full runs is for ${owed.head}, and this is ${head}`);
  if (!Array.isArray(owed.tests) || owed.tests.some((test) => !isTopLevelTest(String(test))))
    throw new Error("the list of owed full runs names no tests");
  return owed.tests;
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

// quirk: where a full run follows, a second try beside other games only loses time: in 56 jobs it ended 0 of 15 tests.
export const oneStopIsFinal = ({ full = null, owe = null }) => full !== null || owe !== null;

export async function confirmFailure({
  first,
  baseCheck = true,
  stoppedIsFinal = false,
  rerunHead,
  runOnBase,
  isLedgerFlake = false,
  rerunLedgerFlake = rerunHead,
}) {
  if (first.scriptErrors) return { kind: "pr-red", newChecks: [], rerun: first };
  if (stoppedIsFinal && noVerdictRun(first))
    return { kind: "no-verdict", newChecks: [], rerun: first };
  const rerun = await rerunHead();
  if (rerun.killed) return { kind: "stopped", newChecks: [], rerun };
  if (rerun.scriptErrors) return { kind: "pr-red", newChecks: [], rerun };
  if (noVerdictRun(rerun)) return { kind: "no-verdict", newChecks: [], rerun };
  let baseRun = null;
  if (!rerun.ok && baseCheck) baseRun = await runOnBase();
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
  if (verdict.kind !== "pr-red" || !isLedgerFlake) return { ...verdict, rerun };
  const more = [];
  while (more.length < LEDGER_FLAKE_RUNS && !more.some((run) => run.ok || run.killed)) {
    more.push(await rerunLedgerFlake(more.length + 1));
  }
  return { ...settleLedgerFlake(verdict, more), rerun };
}

const CHECK_LABEL = /^\s*\[([^\]]+)\]/;
const ENDED = /-> (?:PASS|FAIL)|^(?:SKIP|XFAIL|XPASS) |^(?:\s*at: |ERROR:|WARNING:|SCRIPT ERROR:)/;

// quirk: what a check measured may run over several lines; its name stands on the first and "-> FAIL" on the last.
function startOf(lines, at) {
  for (let i = at; i >= 0; i--) {
    if (i < at && ENDED.test(lines[i])) break;
    if (CHECK_LABEL.test(lines[i])) return i;
  }
  return -1;
}

function labelOf(lines, at) {
  const start = startOf(lines, at);
  if (start >= 0) return CHECK_LABEL.exec(lines[start])[1];
  return lines[at].replace(/->\s*FAIL.*$/, "").trim();
}

// quirk: Godot names an unnamed node by a counter ("@Node3D@8317") that differs in every run; a second one is counted.
export function failingChecks(output) {
  const labels = new Set(
    output
      .replace(/\r/g, "")
      .split("\n")
      .flatMap((line, at, lines) => (line.includes("-> FAIL") ? [labelOf(lines, at)] : [])),
  );
  const seen = new Map();
  return [...labels]
    .map((label) => {
      const name = label.replace(/(@\w+@)\d+/g, "$1");
      if (name === label) return label;
      seen.set(name, (seen.get(name) ?? 0) + 1);
      return seen.get(name) === 1 ? name : `${name} (${seen.get(name)})`;
    })
    .sort();
}

const TOLD_REDS = 12;
const TOLD_CHARS = 300;

const cutMiddle = (text) =>
  text.length <= TOLD_CHARS
    ? text
    : `${text.slice(0, TOLD_CHARS / 2 - 5)} ... ${text.slice(5 - TOLD_CHARS / 2)}`;

// quirk: nobody can fetch a machine's own log file later, so the run's log says what each red check measured.
export function toldReds({ output, reason }) {
  const lines = String(output ?? "")
    .replace(/\r/g, "")
    .split("\n");
  const told = new Set(
    lines.flatMap((line, at) => {
      if (!line.includes("-> FAIL")) return [];
      const start = startOf(lines, at);
      const text = lines.slice(start < 0 ? at : start, at + 1).map((part) => part.trim());
      return [cutMiddle(text.join(" "))];
    }),
  );
  if (told.size === 0) return [cutMiddle(`no check is red: ${reason}`)];
  const rest = told.size - TOLD_REDS;
  return [...told].slice(0, TOLD_REDS).concat(rest > 0 ? [`and ${rest} more`] : []);
}

// quirk: a test prints what its child games printed; its own verdict comes last and counts its own checks only.
export function parseSkipsAndXfails(output) {
  const clean = String(output ?? "").replace(/\r/g, "");
  const lines = clean.split("\n").map((line) => line.trim());
  const skipEntries = lines.filter((line) => /^SKIP\b/.test(line));
  const skips = skipEntries.length > 0 ? skipEntries : skipLines(clean);
  const xfails = [];
  const xpasses = [];
  for (const line of lines) {
    const xf = /^XFAIL\s+\[([^\]]+)\]/.exec(line);
    if (xf) xfails.push(xf[1]);
    const xp = /^XPASS\s+\[([^\]]+)\]/.exec(line);
    if (xp) xpasses.push(xp[1]);
  }
  const verdict = lines.findLast((line) => /^\w+: (?:PASS|FAIL) \(.*checks/.test(line));
  if (verdict && !verdict.includes(" xpass")) xpasses.length = 0;
  return { skips, xfails, xpasses };
}

// quirk: node --test's TAP marks a skipped test "ok N - <name> # SKIP <reason>", indented under its suite.
export function nodeSkipLines(tap) {
  const skips = [
    ...String(tap ?? "")
      .replace(/\r/g, "")
      .matchAll(/^\s*ok \d+ - (.*?) # SKIP ?(.*)$/gm),
  ].map(
    ([, name, reason]) => `    SKIP ${name.replace(/\\#/g, "#")} (${reason || "no reason given"})`,
  );
  return skips.length ? [`  notes for node tests: ${skips.length} skipped`, ...skips] : [];
}

export function reportNodeStage(node, nodeTests, { stage, log }) {
  const skipped = nodeSkipLines(node.stdout);
  const ok = stage("node tests", node.status === 0, {
    note: nodeTests.join(" "),
    tests: nodeTests,
    skipped: skipped.slice(1).map((line) => line.trim()),
  });
  for (const line of skipped) log(line);
  if (!ok)
    log(
      (node.stdout || "")
        .split("\n")
        .filter((line) => /^not ok|error:|location:/.test(line.trim()))
        .slice(0, 40)
        .join("\n"),
    );
  return ok;
}

export function checkLabels(source) {
  const labels = new Set();
  for (const raw of source.split("\n")) {
    const line = raw.replace(/^\s*#.*$/, "");
    for (const m of line.matchAll(
      /(?<![\w])(?:\w+\.)?_?(?:check|eq|near|report)\w*\(\s*"((?:[^"\\]|\\.)*)"/g,
    ))
      labels.add(m[1]);
  }
  return labels;
}

export function removedChecks(baseSource, headSource) {
  const head = checkLabels(headSource);
  return [...checkLabels(baseSource)].filter((label) => !head.has(label)).sort();
}

const CHECKS_REMOVED_TEST_RE = /^sketches\/core-loop\/tests\/(?:[^/]+\/)?[^/]+\.gd$/;
export const CAT_FILE_MAX_BUFFER = 256 * 1024 * 1024;
const CAT_FILE_HEADER_RE = /^[0-9a-f]{40,} \S+ (\d+)$/;

export function catFileBatch(cwd, specs, { execFile = execFileSync } = {}) {
  const out = new Map();
  const unique = [...new Set(specs)];
  if (unique.length === 0) return out;
  const buf = execFile("git", ["cat-file", "--batch"], {
    cwd,
    input: `${unique.join("\n")}\n`,
    encoding: null,
    maxBuffer: CAT_FILE_MAX_BUFFER,
  });
  let off = 0;
  for (const spec of unique) {
    const nl = buf.indexOf(0x0a, off);
    if (nl === -1) break;
    const header = buf.subarray(off, nl).toString("utf8");
    off = nl + 1;
    const match = CAT_FILE_HEADER_RE.exec(header);
    if (!match) {
      out.set(spec, null);
      continue;
    }
    const size = Number(match[1]);
    out.set(spec, buf.subarray(off, off + size).toString("utf8"));
    off += size + 1;
  }
  return out;
}

export function checksRemoved(nameStatusLines, show, baseRef, headRef) {
  return nameStatusLines
    .filter(Boolean)
    .map((line) => {
      const [status, from, to = from] = line.split("\t");
      if (status.startsWith("A") || !CHECKS_REMOVED_TEST_RE.test(from)) return null;
      const before = show(baseRef, from);
      const after = status.startsWith("D") ? "" : (show(headRef, to) ?? "");
      return before === null
        ? null
        : { test: path.posix.basename(to), labels: removedChecks(before, after) };
    })
    .filter((row) => row && row.labels.length > 0);
}

export function checksRemovedFromGit(
  nameStatusLines,
  baseRef,
  headRef,
  cwd = root,
  { batch = catFileBatch } = {},
) {
  const specs = [];
  for (const line of nameStatusLines) {
    if (!line) continue;
    const [status, from, to = from] = line.split("\t");
    if (status.startsWith("A") || !CHECKS_REMOVED_TEST_RE.test(from)) continue;
    specs.push(`${baseRef}:${from}`);
    if (!status.startsWith("D")) specs.push(`${headRef}:${to}`);
  }
  const blobs = batch(cwd, specs);
  return checksRemoved(
    nameStatusLines,
    (ref, file) => blobs.get(`${ref}:${file}`) ?? null,
    baseRef,
    headRef,
  );
}

export const ROOT_FILES_ALLOWED = new Set([".mcp.json", "GEMINI.md"]);
export const SKILL_LINK = /^\.claude\/skills\/[a-z0-9-]+$/;
export function hygieneFindings(rawLines, baseTopLevel) {
  const findings = [];
  for (const line of rawLines) {
    const match = /^:(\d+) (\d+) \S+ \S+ A\t(.+)$/.exec(line);
    if (!match) continue;
    const [, , mode, file] = match;
    if (mode === "120000" && SKILL_LINK.test(file)) continue;
    else if (mode === "120000") findings.push(`symlink added: ${file}`);
    else if (ROOT_FILES_ALLOWED.has(file)) continue;
    else if (!file.includes("/")) findings.push(`root file added: ${file}`);
    else if (!baseTopLevel.has(file.split("/")[0])) findings.push(`new top-level folder: ${file}`);
  }
  return findings;
}

export function bridgeFindings(projectGodot) {
  return /McpBridge/.test(projectGodot)
    ? ["project.godot carries the Godot MCP's McpBridge autoload: call stop_project, then commit"]
    : [];
}

export function mergedBranch(subject) {
  return (
    /\bfrom [\w.-]+\/([\w./-]+)$/.exec(subject)?.[1] ??
    /(?:remote-tracking branch '|branch ')(?:origin\/)?([\w./-]+)'/.exec(subject)?.[1] ??
    null
  );
}

export function carriedPrs(merges, { prHeads = new Map(), branchHeads = new Map() }, isAncestor) {
  const prsAt = (sha) => [...prHeads].filter(([, head]) => head === sha).map(([pr]) => pr);
  return merges.map(({ merge, carried, subject }) => {
    const exact = prsAt(carried);
    if (exact.length > 0) return { merge, carried, prs: exact, stale: false };
    const named = /#(\d+)/.exec(subject)?.[1];
    const branch = mergedBranch(subject);
    const head =
      named && prHeads.has(named)
        ? prHeads.get(named)
        : branch && branchHeads.has(branch)
          ? branchHeads.get(branch)
          : null;
    if (!head) return { merge, carried, prs: [], branch, stale: false, subject };
    const prs = named && prHeads.has(named) ? [named] : prsAt(head);
    return { merge, carried, prs, branch, stale: head !== carried && !isAncestor(head), head };
  });
}

export function isAncestorWithFetch(sha, { cwd = root, run = spawnSync } = {}) {
  const check = () =>
    run("git", ["-C", cwd, "merge-base", "--is-ancestor", sha, "HEAD"]).status === 0;
  if (check()) return true;
  const fetched = run("git", ["-C", cwd, "fetch", "-q", "origin", sha]);
  if (fetched?.error) return false;
  return check();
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

export function placeholderIncrease(baseRows, headRows) {
  const key = (row) => `${row.kind} ${row.where}`;
  const total = (rows) => {
    const map = new Map();
    for (const row of rows) map.set(key(row), (map.get(key(row)) ?? 0) + (row.count ?? 1));
    return map;
  };
  const base = total(baseRows);
  const grew = [];
  for (const [group, count] of total(headRows))
    if (count > (base.get(group) ?? 0)) grew.push(`${group}: ${base.get(group) ?? 0} -> ${count}`);
  return grew;
}

function git(args, cwd = root) {
  return gitExec(args, { cwd });
}

const FIT_FILE_RE = /\.(?:gd|gdshader|gdshaderinc|tscn|tres|json|godot)$/;
const FIT_FILES = 400;

export function guardsOnly(diff) {
  const same = diff
    .split(/^diff --git a\//m)
    .slice(1)
    .filter((part) => {
      const at = part.indexOf("\n@@");
      const lines = part.slice(at).match(/^[+-].*$/gm) ?? [];
      return at > 0 && lines.every((line) => /^[+-]# guards: /.test(line));
    });
  return new Set(same.map((part) => part.slice(SKETCH.length + 1, part.indexOf(" b/"))));
}

// quirk: a tool, a test or a list of assets says little about what broke, so only the game's own files speak.
export function readChanges(base, changed, { cwd = root, head = "HEAD" } = {}) {
  const files = changed.filter(
    (rel) =>
      FIT_FILE_RE.test(rel) && !/^(?:tests|tools)\//.test(rel) && !/^assets\/registry/.test(rel),
  );
  const kept = files.slice(0, FIT_FILES);
  if (kept.length === 0) return [];
  // quirk: a pull request's checkout has no old files; one diff over all of them fetches them in one go.
  const paths = kept.map((rel) => `${SKETCH}/${rel}`);
  const whole =
    gitOptional(["diff", "-U0", "--no-ext-diff", "--no-renames", base, head, "--", ...paths], {
      cwd,
    }) ?? "";
  const diffs = new Map(
    whole
      .split(/^diff --git a\//m)
      .slice(1)
      .map((part) => [part.slice(SKETCH.length + 1, part.indexOf(" b/")), part]),
  );
  const at = (ref, rel) =>
    gitOptional(["show", `${ref}:${SKETCH}/${rel}`], { cwd, trim: false }) ?? "";
  return kept.map((rel) => ({
    rel,
    diff: diffs.get(rel) ?? "",
    old: at(base, rel),
    now: at(head, rel),
  }));
}

export function slowNewTests(results, isNew, sourceOfTest, options) {
  const limitMs = newTestLimitMs(options);
  return results
    .filter(({ test, ok, ms }) => ok && isNew.has(test) && ms > limitMs)
    .filter(({ test }) => !/^# slow: \S+/m.test(sourceOfTest(test)))
    .map(({ test, ms }) => `${test} took ${Math.round(ms / 1000)} s`);
}

// quirk: GitHub's machines differ in speed; red over this in a batch costs everybody in it a whole new run.
export function slowTestsVerdict(slow, { joined, ciGodotOnly }) {
  if (slow.length === 0) return { ok: true };
  const limitS = Math.round(newTestLimitMs({ ciGodotOnly }) / 1000);
  const ask = `${slow.join(", ")}; ${limitS} s is the limit, or say why near its top: # slow: <why>`;
  return joined ? { ok: true, note: `only reported in a batch: ${ask}` } : { ok: false, note: ask };
}

export function guardFindings(index, known, changes, { touched, isNew }) {
  const own = touched.filter((rel) => /^tests\/[^/]+_test\.gd$/.test(rel) && index.files.has(rel));
  const scripts = changes.filter(({ rel }) => rel.endsWith(".gd") && index.files.has(rel));
  const part = changedParts(scripts).find(
    ({ rel, name }) =>
      name && functionsOf(index.files.get(rel) ?? "").some((one) => one.name === name),
  );
  const example = part ? `, such as "# guards: ${part.rel} ${part.name}"` : "";
  const texts = index.tests.map((test) => [test, index.files.get(test)]);
  return [
    ...deadGuards(texts, (rel) => index.files.get(rel)).map(
      ({ test, rel, name }) =>
        `${test}: its "# guards:" line names ${rel} ${name}, which is gone; name what does that work now`,
    ),
    ...unfoundTests(known, scripts, {
      added: own.filter((rel) => isNew.has(rel)),
      edited: own.filter((rel) => !isNew.has(rel)),
      places: FIT_ALWAYS,
    }).map(
      (test) =>
        `${test}: a later change to the code it guards would not run it; add a line naming the function${example}`,
    ),
  ];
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
    // quirk: beside other games a solo test takes up to twice its time.
    if (!row.ok || row.beside) continue;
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

function spawnText(command, args, { cwd = root, timeoutMs = 120_000 } = {}) {
  return new Promise((resolve) => {
    const child = spawn(command, args, { cwd, stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    child.stdout.setEncoding("utf8");
    child.stderr.setEncoding("utf8");
    child.stdout.on("data", (chunk) => (stdout += chunk));
    child.stderr.on("data", (chunk) => (stderr += chunk));
    let kill = null;
    const timer = timeoutMs
      ? setTimeout(() => {
          child.kill("SIGTERM");
          kill = setTimeout(() => child.kill("SIGKILL"), 5_000);
        }, timeoutMs)
      : null;
    child.on("error", (error) => {
      if (timer) clearTimeout(timer);
      if (kill) clearTimeout(kill);
      resolve({ status: null, stdout, stderr: stderr + String(error.message) });
    });
    child.on("close", (status) => {
      if (timer) clearTimeout(timer);
      if (kill) clearTimeout(kill);
      resolve({ status, stdout, stderr });
    });
  });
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

export async function placeholderGrowthAsync(readHeadRows, readBaseRows) {
  const headRows = await readHeadRows();
  if (headRows.every((row) => (row.count ?? 1) <= 0)) return [];
  const baseRows = await readBaseRows();
  return placeholderIncrease(baseRows, headRows);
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

export function receiptBaseName(label, head, startedAt) {
  return `${label}-${head.slice(0, 12)}-${startedAt.replace(/[:.]/g, "-")}`;
}

export function signalReason(signal) {
  if (!signal || signal === "SIGKILL")
    return "killed by a signal before its time limit (often the container's memory limit; see dmesg)";
  return `ended on ${signal} before its time limit (a crash in the engine or the test; the kept log has the backtrace)`;
}

export function testLine(result, quarantined = false) {
  const seconds = `${(result.ms / 1000).toFixed(1)}s`;
  let line = `${result.ok ? "PASS" : "FAIL"} ${result.test} exit=${result.exit} ${seconds}`;
  if (result.killed && !result.ok)
    line = `STOPPED ${result.test} after ${seconds}: no verdict, another red ended the lane`;
  else if (noVerdictRun(result)) line = noVerdictLine(result.test, result.ms);
  return `${line}${quarantined ? " (quarantined)" : ""}`;
}

const running = new Set();

function plantedFor(sketchDir, test) {
  try {
    return plantedScriptErrors(sourceOf(sketchDir, test));
  } catch {
    return 0;
  }
}

function fixedFpsFor(sketchDir, test) {
  try {
    return testFixedFps(sourceOf(sketchDir, test));
  } catch {
    return null;
  }
}

export const MAX_OUTPUT_CHARS = 4 * 1024 * 1024;
export const MAX_LINE_CHARS = 64 * 1024;
const IMPORTANT_OUTPUT_LINE =
  /->\s*(?:FAIL|PASS)\b|^\s*(?:SCRIPT ERROR|ERROR|FAIL|SKIP|XFAIL|XPASS)\b|\b(?:SKIP|skipped)\b|^[\w.-]+:\s*(?:PASS|FAIL)\b/;
const MAX_IMPORTANT_LINES = 250;

function createLineReader(onLine, maxLineChars = MAX_LINE_CHARS) {
  let pending = "";
  let clipped = false;
  return {
    push(chunk) {
      const text = String(chunk);
      if (!text) return;
      let start = 0;
      for (;;) {
        const nl = text.indexOf("\n", start);
        if (nl === -1) break;
        const piece = text.slice(start, nl);
        let line;
        if (pending) {
          line =
            pending.length + piece.length > maxLineChars
              ? `${pending}${piece.slice(0, Math.max(0, maxLineChars - pending.length))} ... [line clipped]`
              : pending + piece;
          pending = "";
          clipped = false;
        } else {
          line =
            piece.length > maxLineChars
              ? `${piece.slice(0, maxLineChars)} ... [line clipped from ${piece.length} chars]`
              : piece;
        }
        onLine(line.endsWith("\r") ? line.slice(0, -1) : line);
        start = nl + 1;
      }
      if (start < text.length) {
        const rem = text.slice(start);
        if (pending.length < maxLineChars) {
          const room = maxLineChars - pending.length;
          if (rem.length > room) {
            pending += rem.slice(0, room);
            clipped = true;
          } else {
            pending += rem;
          }
        } else {
          clipped = true;
        }
      }
    },
    flush() {
      if (pending || clipped) {
        const line = clipped ? `${pending} ... [line clipped]` : pending;
        pending = "";
        clipped = false;
        onLine(line.endsWith("\r") ? line.slice(0, -1) : line);
      }
    },
  };
}

export function createOutputCollector({
  maxChars = MAX_OUTPUT_CHARS,
  headLines = LOG_HEAD_LINES,
  tailLines = LOG_TAIL_LINES,
  maxLineChars = MAX_LINE_CHARS,
} = {}) {
  let totalChars = 0;
  let totalLines = 0;
  let droppedLines = 0;
  let overflowed = false;
  const lines = [];
  const head = [];
  const tail = [];
  const important = [];
  let importantChars = 0;

  const pushTail = (line) => {
    tail.push(line);
    if (tail.length > tailLines) tail.shift();
  };

  const pushLine = (rawLine) => {
    const line =
      rawLine.length > maxLineChars + 64
        ? `${rawLine.slice(0, maxLineChars)} ... [line clipped from ${rawLine.length} chars]`
        : rawLine;
    totalLines++;
    if (!overflowed) {
      if (totalChars + line.length + 1 <= maxChars) {
        lines.push(line);
        totalChars += line.length + 1;
        return;
      }
      overflowed = true;
      for (const existing of lines) {
        if (head.length < headLines) head.push(existing);
        else pushTail(existing);
      }
      lines.length = 0;
    }
    if (head.length < headLines) {
      head.push(line);
      return;
    }
    if (tail.length >= tailLines) {
      const evicted = tail.shift();
      droppedLines++;
      if (
        IMPORTANT_OUTPUT_LINE.test(evicted) &&
        !evicted.includes("-> PASS") &&
        important.length < MAX_IMPORTANT_LINES &&
        importantChars + evicted.length + 1 <= Math.floor(maxChars / 2)
      ) {
        important.push(evicted);
        importantChars += evicted.length + 1;
      }
    }
    pushTail(line);
  };

  const stdoutReader = createLineReader(pushLine, maxLineChars);
  const stderrReader = createLineReader(pushLine, maxLineChars);

  return {
    pushLine,
    pushChunk: (chunk) => stdoutReader.push(chunk),
    pushStdout: (chunk) => stdoutReader.push(chunk),
    pushStderr: (chunk) => stderrReader.push(chunk),
    finish() {
      stdoutReader.flush();
      stderrReader.flush();
      if (!overflowed) return lines.join("\n");
      const middle = [];
      if (droppedLines > 0) {
        middle.push(
          `[sketch:fast cut ${droppedLines} middle lines here; ${totalLines} lines printed, output capped at ${maxChars} chars]`,
        );
      }
      for (const line of important) middle.push(line);
      return [...head, ...middle, ...tail].join("\n");
    },
  };
}

export function createBatchCollector(tests, collectorOptions = {}) {
  const started = Date.now();
  let open = null;
  let current = null;
  const done = [];
  const outside = createOutputCollector(collectorOptions);

  const handleLine = (line) => {
    const start = /^BATCH START (\S+)/.exec(line);
    const end = /^BATCH END (\S+) exit=(-?\d+) ms=(\d+)/.exec(line);
    if (start) {
      open = start[1];
      current = createOutputCollector(collectorOptions);
    } else if (end && open === end[1]) {
      done.push({
        test: open,
        exit: Number(end[2]),
        ms: Number(end[3]),
        output: current.finish(),
      });
      open = null;
      current = null;
    } else if (open && current) {
      current.pushLine(line);
    } else if (!/^BATCH DONE\b/.test(line)) {
      outside.pushLine(line);
    }
  };

  const stdoutReader = createLineReader(handleLine, collectorOptions.maxLineChars);
  const stderrReader = createLineReader(handleLine, collectorOptions.maxLineChars);

  return {
    pushChunk: (chunk) => stdoutReader.push(chunk),
    pushStdout: (chunk) => stdoutReader.push(chunk),
    pushStderr: (chunk) => stderrReader.push(chunk),
    finish() {
      stdoutReader.flush();
      stderrReader.flush();
      return finishBatch(
        tests,
        done,
        open,
        current?.finish(),
        outside.finish(),
        Date.now() - started,
      );
    },
  };
}

const STARTS_PROGRAMS = /\bOS\.(?:create_process|create_instance|execute\w*)\b/;
const SHARED_ENDING = /\bquit\(\w+\.verdict\(\)\)/;
const GAME_FILE = /res:\/\/((?:tests|tools)\/[\w/]+\.gd)/g;

// quirk: with the ending of tests/support/t.gd one red check is enough for a red run, so a red check settles it.
// quirk: a program that a test started would live on when the test is killed.
export function redCheckSettlesIt(sketchDir, test) {
  const own = sourceOf(sketchDir, test);
  if (!own.includes("support/t.gd") || !SHARED_ENDING.test(own) || plantedScriptErrors(own))
    return false;
  const seen = new Set([test]);
  for (const rel of seen) {
    const source = sourceOf(sketchDir, rel);
    if (STARTS_PROGRAMS.test(source)) return false;
    for (const [, next] of source.matchAll(GAME_FILE))
      if (existsSync(path.join(sketchDir, next))) seen.add(next);
  }
  return true;
}

const CAUGHT_LINES = 60;
const CAUGHT_GRACE_MS = 500;

// quirk: a planted run has given its answer once every check it names is red.
// quirk: what the fault breaks later, a script error, a crash or a hang, no longer counts against the plant.
// quirk: the short wait lets a script error that came with the red still count.
export function stopWhenCaught(child, checks) {
  let stopped = false;
  const red = [];
  const recent = [];
  let wait = null;
  createInterface({ input: child.stdout }).on("line", (line) => {
    recent.push(line);
    if (recent.length > CAUGHT_LINES) recent.shift();
    if (wait || !line.includes("-> FAIL")) return;
    red.push(labelOf(recent, recent.length - 1));
    if (!checks.every((check) => red.some((name) => isNamed(check, name)))) return;
    wait = setTimeout(() => {
      stopped = child.exitCode === null && child.signalCode === null && child.kill("SIGKILL");
    }, CAUGHT_GRACE_MS);
  });
  child.on("close", () => clearTimeout(wait));
  return () => stopped;
}

export function runGodot(
  sketchDir,
  test,
  timeoutMs,
  onChild = () => {},
  fixedFps = null,
  userArgs = [],
  named = [],
) {
  return new Promise((resolve) => {
    const started = Date.now();
    const dataHome = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-"));
    const fps = fixedFps ?? fixedFpsFor(sketchDir, test);
    const fpsArgs = fps ? ["--fixed-fps", String(fps)] : [];
    const extra = userArgs.length > 0 ? ["--", ...userArgs] : [];
    const child = spawn(
      testEngine.binary,
      ["--headless", ...fpsArgs, "--path", sketchDir, "--script", "res://" + test, ...extra],
      {
        env: { ...process.env, ...testEngine.env, ...userDataEnv(dataHome) },
      },
    );
    running.add(child);
    onChild(child);
    const planted = plantedFor(sketchDir, test);
    const scriptFailed = stopOnScriptError(child, planted);
    const caught =
      named.length > 0 && redCheckSettlesIt(sketchDir, test)
        ? stopWhenCaught(child, named)
        : () => false;
    const collector = createOutputCollector();
    child.stdout.setEncoding("utf8");
    child.stderr.setEncoding("utf8");
    child.stdout.on("data", (chunk) => collector.pushStdout(chunk));
    child.stderr.on("data", (chunk) => collector.pushStderr(chunk));
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      child.kill("SIGKILL");
    }, timeoutMs);
    child.on("close", (code, signal) => {
      clearTimeout(timer);
      running.delete(child);
      rmSync(dataHome, { recursive: true, force: true });
      const output = settleScriptErrors(collector.finish(), planted, timedOut);
      const exit = scriptFailed() || (signal === "SIGKILL" && caught()) ? 1 : code;
      const verdict = judge({ test: "res://" + test, status: exit, output });
      const reason =
        exit === null && !timedOut && child.killedByLane !== true
          ? signalReason(signal)
          : verdict.reason;
      resolve({
        test,
        ok: verdict.ok,
        exit,
        signal: signal ?? null,
        ms: Date.now() - started,
        reason,
        checks: failingChecks(output),
        passes: countChecks(output).passes,
        tail: output.split("\n").slice(-30).join("\n"),
        scriptErrors: scriptErrorCount(output),
        killed: child.killedByLane === true,
        timedOut,
        leaked: leakedAtExit(output),
        notes: parseSkipsAndXfails(output),
        output,
      });
    });
  });
}

export function extractRunNotes(result, changedTests) {
  const runNotes = result.notes ?? (result.output ? parseSkipsAndXfails(result.output) : null);
  if (!runNotes) return null;
  return changedTests.has(result.test) || runNotes.xpasses.length > 0 ? runNotes : null;
}

function runBatch(sketchDir, tests, timeoutMs, onChild = () => {}, fixedFps = null) {
  return new Promise((resolve) => {
    const dataHome = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-"));
    const fpsArgs = fixedFps ? ["--fixed-fps", String(fixedFps)] : [];
    const child = spawn(
      testEngine.binary,
      ["--headless", ...fpsArgs, "--path", sketchDir, "--script", "res://tools/test_batch.gd"],
      {
        env: {
          ...process.env,
          ...testEngine.env,
          ...userDataEnv(dataHome),
          SCRAPKEEP_TEST_BATCH: tests.join(","),
        },
      },
    );
    running.add(child);
    onChild(child);
    stopOnScriptError(child);
    const collector = createBatchCollector(tests);
    child.stdout.setEncoding("utf8");
    child.stderr.setEncoding("utf8");
    child.stdout.on("data", (chunk) => collector.pushStdout(chunk));
    child.stderr.on("data", (chunk) => collector.pushStderr(chunk));
    const timer = setTimeout(() => child.kill("SIGKILL"), timeoutMs);
    child.on("close", () => {
      clearTimeout(timer);
      running.delete(child);
      rmSync(dataHome, { recursive: true, force: true });
      const { done, cut, rest, outside } = collector.finish();
      const runs = done.map((row) => {
        const verdict = judge({ test: "res://" + row.test, status: row.exit, output: row.output });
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
          scriptErrors: scriptErrorCount(row.output),
          leaked: leakedAtExit(row.output),
          killed: false,
          timedOut: false,
          notes: parseSkipsAndXfails(row.output),
          output: row.output,
          batched: true,
        };
      });
      resolve({
        runs,
        unfinished: cut ? [cut, ...rest] : rest,
        leaked: leakedAtExit(outside),
        killed: child.killedByLane === true,
      });
    });
  });
}

function runBoot(sketchDir, timeoutMs = 180_000) {
  return new Promise((resolve) => {
    const started = Date.now();
    const dataHome = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-"));
    const child = spawn(binary, ["--headless", "--path", sketchDir, "--quit-after", "300"], {
      env: { ...process.env, ...userDataEnv(dataHome) },
      stdio: ["ignore", "pipe", "pipe"],
    });
    running.add(child);
    const collector = createOutputCollector();
    child.stdout.setEncoding("utf8");
    child.stderr.setEncoding("utf8");
    child.stdout.on("data", (chunk) => collector.pushStdout(chunk));
    child.stderr.on("data", (chunk) => collector.pushStderr(chunk));
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      child.kill("SIGKILL");
    }, timeoutMs);
    let settled = false;
    const done = (status, signal, extra = "") => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      running.delete(child);
      rmSync(dataHome, { recursive: true, force: true });
      if (extra) collector.pushStderr(extra);
      const text = collector.finish();
      const verdict = judge({ status, output: text });
      resolve({
        ok: verdict.ok,
        status,
        signal: signal ?? null,
        ms: Date.now() - started,
        reason: verdict.reason,
        output: text,
        killed: child.killedByLane === true,
        timedOut,
      });
    };
    child.on("error", (error) => done(null, null, String(error.message)));
    child.on("close", (code, signal) => done(code, signal));
  });
}

export async function runBootTask({ inLane, shouldStop, run, onStop, stage, log = null }) {
  return inLane(async () => {
    if (shouldStop()) return { ok: true, killed: true };
    const boot = await run();
    if (boot.killed) return { ok: true, killed: true };
    const ok = stage("boot", boot.ok, {
      note: boot.reason ?? "300 frames",
      ...(noVerdictRun(boot) ? { no_verdict: true } : {}),
    });
    if (!ok) {
      if (log && boot.output) {
        const lines = boot.output.trim().split("\n");
        const shown =
          lines.length <= 60 ? lines : [...lines.slice(0, 40), "...", ...lines.slice(-20)];
        log(shown.join("\n"));
      }
      onStop();
    }
    return { ok, killed: false };
  });
}

function stopChild(child) {
  child.killedByLane = true;
  child.kill("SIGKILL");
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

// quirk: a quarter of the time only one of four lanes had a test left, so the planted faults go there, not after it.
export function idleWork(jobs, { inLane, shouldStop, run }) {
  const waiting = [...jobs];
  const done = new Map();
  return {
    async work() {
      while (waiting.length > 0 && !shouldStop()) {
        const job = waiting.shift();
        await inLane(async () => {
          if (!shouldStop()) done.set(job, await run(job));
        });
      }
    },
    async again(isOpen) {
      for (const job of jobs)
        if (done.has(job) && isOpen(done.get(job)) && !shouldStop()) done.set(job, await run(job));
    },
    results: () => jobs.filter((job) => done.has(job)).map((job) => done.get(job)),
  };
}

// quirk: a solo test used to hold a whole machine, for 40 % of the time a batch spent on its tests. Beside other games
// quirk: only its pass counts. Whatever else comes out is thrown away, and the test plays alone afterwards.
// quirk: measured on GitHub, they took 1.5 to 2.2 times as long beside three others, on the same work. So a test that
// quirk: would outlast its limit alone outlasts this one too. The extra time is only for a test that had company.
export const BESIDE_LIMIT = 1.5;

export function soloBeside(rows, { inLane, shouldStop, run, passed, log, doubt = () => null }) {
  const done = new Set();
  const longestFirst = [...rows].sort((a, b) => b.ms - a.ms);
  const { work } = idleWork(longestFirst, {
    inLane,
    shouldStop,
    run: async (row) => {
      const result = await run(row);
      const why = result.ok ? doubt(row, result) : result.reason;
      if (!why) {
        done.add(row);
        await passed({ ...result, beside: true });
      } else if (!result.killed)
        log(`  ${row.test} did not pass beside other games (${why}); it plays alone next`);
    },
  });
  return { work, left: () => rows.filter((row) => !done.has(row)) };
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

const INVALID_IMPORT_RE = /^valid=false$/m;

function isSafeSidecarRel(rel) {
  if (typeof rel !== "string" || !rel.endsWith(".import")) return false;
  if (rel.startsWith("/") || rel.startsWith(".godot/") || rel.includes("\0")) return false;
  return !rel.split("/").some((part) => part === "" || part === "." || part === "..");
}

function changedSketchFiles(repoRoot, sketchDir, mergeBase) {
  const resolvedRoot = path.resolve(repoRoot);
  const resolvedSketch = path.resolve(sketchDir);
  const relFromRoot = path.relative(resolvedRoot, resolvedSketch).split(path.sep).join("/");
  const sketchRel =
    relFromRoot && !relFromRoot.startsWith("..") && !path.isAbsolute(relFromRoot)
      ? relFromRoot.replace(/\/+$/, "")
      : SKETCH;
  const prefix = `${sketchRel}/`;
  const noLazyEnv = { ...process.env, GIT_NO_LAZY_FETCH: "1" };
  const diff = spawnSync(
    "git",
    ["diff", "--no-renames", "--name-only", "-z", mergeBase, "HEAD", "--", sketchRel],
    { cwd: repoRoot, env: noLazyEnv, encoding: "utf8", maxBuffer: 64 * 1024 * 1024 },
  );
  if (diff.error || diff.status !== 0) return null;
  const status = spawnSync(
    "git",
    ["status", "--porcelain", "-z", "--untracked-files=all", "--", sketchRel],
    { cwd: repoRoot, env: noLazyEnv, encoding: "utf8", maxBuffer: 64 * 1024 * 1024 },
  );
  if (status.error || status.status !== 0) return null;
  const changed = new Set();
  const addPath = (repoPath) => {
    const normalized = repoPath.split(path.sep).join("/");
    if (!normalized.startsWith(prefix)) return;
    const rel = normalized.slice(prefix.length);
    if (!rel) return;
    changed.add(rel);
    if (rel.endsWith(".import")) changed.add(rel.slice(0, -".import".length));
    else changed.add(`${rel}.import`);
  };
  for (const entry of (diff.stdout ?? "").split("\0")) {
    if (entry) addPath(entry);
  }
  const parts = (status.stdout ?? "").split("\0");
  for (let i = 0; i < parts.length; i++) {
    const entry = parts[i];
    if (entry.length < 4) continue;
    const xy = entry.slice(0, 2);
    addPath(entry.slice(3));
    if (xy[0] === "R" || xy[0] === "C" || xy[1] === "R" || xy[1] === "C") {
      i++;
      if (i < parts.length && parts[i]) addPath(parts[i]);
    }
  }
  return changed;
}

const BASE_GODOT_FILES = [
  ".gdignore",
  "extension_list.cfg",
  "global_script_class_cache.cfg",
  "uid_cache.bin",
];

function readFsCacheSecs(fsCachePaths, changed) {
  const secs = new Map();
  if (changed.size === 0 || fsCachePaths.length === 0) return secs;
  const record = (rel, raw) => {
    if (!changed.has(rel) || !/^\d+$/.test(raw)) return;
    const sec = Number(raw);
    if (Number.isSafeInteger(sec) && sec > 0 && sec > (secs.get(rel) ?? -1)) secs.set(rel, sec);
  };
  for (const cachePath of fsCachePaths) {
    const text = readFileSync(cachePath, "utf8");
    let dir = "";
    for (const rawLine of text.split("\n")) {
      const line = rawLine.endsWith("\r") ? rawLine.slice(0, -1) : rawLine;
      if (line.startsWith("::res://")) {
        const end = line.indexOf("::", 8);
        if (end !== -1) {
          const rawDir = line.slice(8, end);
          dir = rawDir && !rawDir.endsWith("/") ? `${rawDir}/` : rawDir;
        }
        continue;
      }
      const parts = line.split("::");
      if (parts.length < 5 || !parts[0]) continue;
      const rel = dir + parts[0];
      record(rel, parts[3]);
      record(`${rel}.import`, parts[4]);
    }
  }
  return secs;
}

const IMPORTED_KEY_RE = /^(.+-[0-9a-f]{32})\./;

function evictChangedImported(dstImported, changed) {
  if (changed.size === 0 || !existsSync(dstImported)) return;
  const dropKeys = new Set();
  for (const rel of changed) {
    if (rel.endsWith(".import")) continue;
    const hash = createHash("md5").update(`res://${rel}`).digest("hex");
    dropKeys.add(`${path.posix.basename(rel)}-${hash}`);
  }
  if (dropKeys.size === 0) return;
  for (const name of readdirSync(dstImported)) {
    const match = IMPORTED_KEY_RE.exec(name);
    if (match && dropKeys.has(match[1])) {
      rmSync(path.join(dstImported, name), { force: true });
    }
  }
}

// quirk: a detached base worktree lacks .godot and gitignored .import sidecars and resets asset mtimes, which forces a cold reimport;
// quirk: seeding only Godot's import cache entries without HEAD stamps or stray files keeps base --import incremental and isolated.
export function seedBaseImport(repoRoot, sketchDir, baseSketch, mergeBase, { log = null } = {}) {
  const srcGodot = path.join(sketchDir, ".godot");
  const srcImported = path.join(srcGodot, "imported");
  const dstGodot = path.join(baseSketch, ".godot");
  if (!existsSync(srcImported) || !statSync(srcImported).isDirectory() || existsSync(dstGodot)) {
    return { seeded: false, sidecarsRestored: 0, mtimesMatched: 0, changedAssets: 0 };
  }
  // quirk: Godot's .godot/imported/*.md5 files omit .import [params], so skip seeding altogether when changed files cannot be diffed.
  const changed = mergeBase ? changedSketchFiles(repoRoot, sketchDir, mergeBase) : null;
  if (!changed) {
    log?.(
      "  base import seed skipped: could not diff changed assets; falling back to clean base import",
    );
    return { seeded: false, sidecarsRestored: 0, mtimesMatched: 0, changedAssets: 0 };
  }
  let sidecarsRestored = 0;
  let mtimesMatched = 0;
  const changedAssets = [...changed].filter(
    (rel) => rel.startsWith("assets/") && !rel.endsWith(".import"),
  ).length;
  try {
    mkdirSync(dstGodot, { recursive: true });
    const dstImported = path.join(dstGodot, "imported");
    cpSync(srcImported, dstImported, {
      recursive: true,
      preserveTimestamps: true,
    });
    for (const file of BASE_GODOT_FILES) {
      const srcFile = path.join(srcGodot, file);
      if (existsSync(srcFile)) {
        cpSync(srcFile, path.join(dstGodot, file), { preserveTimestamps: true });
      }
    }
    evictChangedImported(dstImported, changed);
    const baseSketchRoot = path.resolve(baseSketch);
    const headSketchRoot = path.resolve(sketchDir);
    const srcEditor = path.join(srcGodot, "editor");
    const fsCacheEntries = [];
    let fsCacheMaxSec = -1;
    if (existsSync(srcEditor) && statSync(srcEditor).isDirectory()) {
      for (const entry of readdirSync(srcEditor, { withFileTypes: true })) {
        if (!entry.isFile() || !entry.name.startsWith("filesystem_cache")) continue;
        const srcFile = path.join(srcEditor, entry.name);
        const sec = Math.floor(statSync(srcFile).mtimeMs / 1000);
        if (sec > fsCacheMaxSec) fsCacheMaxSec = sec;
        fsCacheEntries.push({ name: entry.name, srcFile });
      }
    }
    const fsCacheSecs = readFsCacheSecs(
      fsCacheEntries.map((entry) => entry.srcFile),
      changed,
    );
    const sidecarsFile = path.join(srcGodot, "scrapkeep-sidecars.json");
    if (existsSync(sidecarsFile)) {
      let files = null;
      try {
        const parsed = JSON.parse(readFileSync(sidecarsFile, "utf8"));
        if (parsed && typeof parsed.files === "object" && !Array.isArray(parsed.files)) {
          files = parsed.files;
        }
      } catch {
        files = null;
      }
      if (files) {
        for (const [rel, content] of Object.entries(files)) {
          if (!isSafeSidecarRel(rel) || typeof content !== "string") continue;
          const sourceRel = rel.slice(0, -".import".length);
          if (changed.has(rel) || changed.has(sourceRel)) continue;
          if (INVALID_IMPORT_RE.test(content)) continue;
          const dest = path.resolve(baseSketchRoot, rel);
          if (!dest.startsWith(baseSketchRoot + path.sep)) continue;
          const baseSource = dest.slice(0, -".import".length);
          if (!existsSync(baseSource) || existsSync(dest)) continue;
          mkdirSync(path.dirname(dest), { recursive: true });
          writeFileSync(dest, content, { flag: "wx" });
          const headSidecar = path.join(sketchDir, rel);
          if (existsSync(headSidecar)) {
            const st = statSync(headSidecar);
            utimesSync(dest, st.atime, st.mtime);
          }
          if (!sourceRel.startsWith("assets/")) {
            const headSource = path.join(sketchDir, sourceRel);
            if (existsSync(headSource)) {
              const st = statSync(headSource);
              utimesSync(baseSource, st.atime, st.mtime);
              mtimesMatched++;
            }
          }
          sidecarsRestored++;
        }
      }
    }
    const baseAssetsDir = path.join(baseSketch, "assets");
    if (existsSync(baseAssetsDir)) {
      for (const { rel, full } of walkFiles(baseAssetsDir, { baseDir: baseSketch })) {
        if (changed.has(rel)) continue;
        const headFile = path.join(sketchDir, rel);
        if (!existsSync(headFile)) continue;
        const st = statSync(headFile);
        utimesSync(full, st.atime, st.mtime);
        mtimesMatched++;
      }
    }
    // quirk: Godot's filesystem_cache10 keys reimports on integer-second mtimes, so bump changed BASE files strictly past HEAD and cache timestamps before copying the cache.
    for (const rel of changed) {
      const baseFile = path.resolve(baseSketchRoot, rel);
      if (!baseFile.startsWith(baseSketchRoot + path.sep) || !existsSync(baseFile)) continue;
      const baseSt = lstatSync(baseFile);
      if (!baseSt.isFile()) continue;
      const baseSec = Math.floor(baseSt.mtimeMs / 1000);
      const headFile = path.resolve(headSketchRoot, rel);
      let headSec = -1;
      if (headFile.startsWith(headSketchRoot + path.sep) && existsSync(headFile)) {
        const headSt = lstatSync(headFile);
        if (headSt.isFile()) headSec = Math.floor(headSt.mtimeMs / 1000);
      }
      const cachedSec = fsCacheSecs.get(rel) ?? -1;
      const ceiling = Math.max(headSec, fsCacheMaxSec, cachedSec);
      if (ceiling >= 0 && baseSec <= ceiling) {
        const bumped = new Date((Math.max(baseSec, ceiling) + 2) * 1000);
        utimesSync(baseFile, bumped, bumped);
      }
    }
    if (fsCacheEntries.length > 0) {
      const dstEditor = path.join(dstGodot, "editor");
      mkdirSync(dstEditor, { recursive: true });
      for (const { name, srcFile } of fsCacheEntries) {
        cpSync(srcFile, path.join(dstEditor, name), { preserveTimestamps: true });
      }
    }
  } catch (error) {
    rmSync(dstGodot, { recursive: true, force: true });
    log?.(`  base import seed skipped (${error.message}); falling back to clean base import`);
    return { seeded: false, sidecarsRestored: 0, mtimesMatched: 0, changedAssets: 0 };
  }
  return { seeded: true, sidecarsRestored, mtimesMatched, changedAssets };
}

function importForFast(sketchDir, name, timeoutMs, log) {
  return importWithRetry(
    name,
    ["--headless", "--path", sketchDir],
    async (job) => {
      const t = Date.now();
      const dataHome = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-"));
      try {
        const result = await spawnCollect(binary, job.args, {
          timeoutMs,
          env: { ...process.env, ...userDataEnv(dataHome) },
        });
        return {
          label: job.label,
          exit: result.status,
          signal: result.signal ?? null,
          scriptErrors: scriptErrorCount(result.output),
          ok: result.status === 0,
          ms: Date.now() - t,
        };
      } finally {
        rmSync(dataHome, { recursive: true, force: true });
      }
    },
    log,
  );
}

export function uiAuditGate(repoRoot = root) {
  const sketchDir = path.join(repoRoot, SKETCH);
  const principlesPath = path.join(sketchDir, "design-v3", "ui-audit", "principles.json");
  const ledgerPath = path.join(repoRoot, "project-guide", "handoff", "UI-FINDINGS.tsv");
  if (!existsSync(principlesPath) || !existsSync(ledgerPath)) {
    return { ok: true, skipped: true, errors: [], principles: 0, rows: 0 };
  }
  const pkgPath = path.join(repoRoot, "package.json");
  const pkgScripts = existsSync(pkgPath)
    ? (JSON.parse(readFileSync(pkgPath, "utf8")).scripts ?? {})
    : {};
  const has = {
    test: (ref) => /^\w+_test\.gd$/.test(ref) && existsSync(path.join(sketchDir, "tests", ref)),
    capture: (ref) => /^\w+\.(gd|py)$/.test(ref) && existsSync(path.join(sketchDir, "tools", ref)),
    lint: (ref) => Object.hasOwn(pkgScripts, ref),
    read: (ref) =>
      /^\w+_test\.gd$/.test(ref) && existsSync(path.join(sketchDir, "tests", ref))
        ? readFileSync(path.join(sketchDir, "tests", ref), "utf8")
        : "",
  };
  let principles;
  let rows;
  try {
    principles = JSON.parse(readFileSync(principlesPath, "utf8")).principles;
    rows = parseUiLedger(readFileSync(ledgerPath, "utf8"));
  } catch (error) {
    return {
      ok: false,
      skipped: false,
      errors: [String(error?.message ?? error)],
      principles: 0,
      rows: 0,
    };
  }
  const errors = [...checkUiPrinciples(principles, has), ...checkUiLedger(rows, principles, has)];
  return {
    ok: errors.length === 0,
    skipped: false,
    errors,
    principles: principles.length,
    rows: rows.length,
  };
}

export function knownFailingOverdueGate(
  repoRoot = root,
  { today = new Date().toISOString().slice(0, 10) } = {},
) {
  const ledgerPath = path.join(repoRoot, "project-guide", "handoff", "KNOWN-FAILING.tsv");
  if (!existsSync(ledgerPath)) {
    return { ok: true, skipped: true, total: 0, overdue: [], today };
  }
  const parsed = parseKnownFailingTsv(readFileSync(ledgerPath, "utf8"), { today });
  return {
    ok: parsed.overdue.length === 0,
    skipped: false,
    total: parsed.total,
    overdue: parsed.overdue.map((row) => ({
      test: row.test,
      kind: row.kind,
      owner: row.owner,
      review: row.review,
    })),
    today,
  };
}

export function uncommittedCode(status) {
  return status
    .split("\n")
    .filter((line) => /\.(?:gd|gdshader|tscn|tres|json|mjs|js|py|sh)"?$/.test(line))
    .map((line) => line.slice(3))
    .filter((file) => !file.startsWith("artifacts/"));
}

export function unseenWork(loose, committed) {
  if (loose.length === 0) return null;
  const more = loose.length > 3 ? ` and ${loose.length - 3} more` : "";
  const text = `sketch:fast tests commits only. Not committed: ${loose.slice(0, 3).join(", ")}${more}.`;
  if (committed > 0) return { stop: false, text };
  return { stop: true, text: `${text}\nNothing would be tested. Commit first, or name --test.` };
}

// quirk: a change also names the tests it deletes, and those have no text left to read.
export const standingTests = (changed, exists) =>
  changed.filter((rel) => isTopLevelTest(rel) && exists(rel));

function sourceOf(sketchDir, test) {
  return readFileSync(path.join(sketchDir, test), "utf8");
}

async function main() {
  // quirk: process.exit() skips `finally`, so the base checkout goes on exit, whichever way the run ends.
  await runMain((cleanup) => process.on("exit", cleanup));
}

async function runMain(registerCleanup) {
  const options = parseArgs(process.argv.slice(2));
  const startedAt = new Date().toISOString();
  const started = Date.now();
  const sketchDir = path.join(root, SKETCH);
  const headSha = git(["rev-parse", "HEAD"]);
  if (options.full) {
    options.tests = readOwed(readFileSync(options.full, "utf8"), headSha);
    if (options.tests.length === 0) {
      console.log(`sketch:fast: no test owes ${headSha.slice(0, 8)} a full run`);
      process.exit(0);
    }
    Object.assign(options, { baseCheck: true, width: 1, batch: false });
  }
  const namedMode = options.tests.length > 0;
  const mergeBase =
    namedMode && !options.baseCheck ? headSha : git(["merge-base", options.base, "HEAD"]);
  for (const pr of options.pre) {
    git(["fetch", "-q", "origin", `+refs/pull/${pr}/head:refs/remotes/pr/${pr}`]);
    if (
      spawnSync("git", ["-C", root, "merge-base", "--is-ancestor", `refs/remotes/pr/${pr}`, "HEAD"])
        .status !== 0
    ) {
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
  const stage = (name, ok, detail = {}) => {
    receipt.stages.push({ name, ok, ms: Date.now() - started, ...detail });
    const word = ok ? "PASS" : detail.no_verdict ? "NO VERDICT" : "FAIL";
    log(`${word} ${name}${detail.note ? ` (${detail.note})` : ""}`);
    if (!ok) {
      receipt.ok = false;
      sayRed(name, detail.note ?? "");
    }
    return ok;
  };
  let baseTree = null;
  const cleanupBaseTree = () => {
    if (!baseTree) return;
    const dir = baseTree;
    baseTree = null;
    gitRun(["worktree", "remove", "--force", dir]);
    rmSync(dir, { recursive: true, force: true });
  };
  registerCleanup(cleanupBaseTree);
  const baseDir = () => {
    if (baseTree) return baseTree;
    const dir = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-base-"));
    rmSync(dir, { recursive: true, force: true });
    baseTree = dir;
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
        baseTree,
      );
    return baseTree;
  };
  const diffBase = options.pre.length > 0 ? git(["rev-parse", "HEAD"], baseDir()) : mergeBase;
  const changedPaths = namedMode
    ? []
    : git(["diff", "--name-only", diffBase, "HEAD"]).split("\n").filter(Boolean);
  const loose = namedMode
    ? []
    : uncommittedCode(gitOptional(["status", "--porcelain", "-uall"], { trim: false }) ?? "");
  const unseen = unseenWork(loose, changedPaths.length);
  if (unseen) console.error(unseen.text);
  if (unseen?.stop) process.exit(2);
  const changed = classify(changedPaths);
  const touchedTests = standingTests(changed.godot, (rel) => existsSync(path.join(sketchDir, rel)));
  const newTests = new Set(
    touchedTests.length > 0
      ? git(["diff", "--name-only", "--diff-filter=A", diffBase, "HEAD", "--", `${SKETCH}/tests`])
          .split("\n")
          .map((file) => file.slice(SKETCH.length + 1))
      : [],
  );
  const reworded = guardsOnly(
    touchedTests.length > 0
      ? git(["diff", "-U0", "--no-ext-diff", diffBase, "HEAD", "--", `${SKETCH}/tests/*.gd`])
      : "",
  );
  changed.godot = changed.godot.filter((rel) => !reworded.has(rel));
  const packOnlyPaths = changedPaths.filter(
    (file) => !file.startsWith(`${SKETCH}/`) && matchContractPacks([file]).length > 0,
  );
  const selectionPaths = [...changed.godot, ...packOnlyPaths];
  if (options.list) {
    const index = buildIndex(sketchDir);
    const timings = readTimings();
    const { picked, shards, hubs, contractPacks } = selectTests(index, selectionPaths, {
      handIn: true,
    });
    const rows = [...picked].sort((a, b) => a[1].tier - b[1].tier || a[0].localeCompare(b[0]));
    for (const [test, { why, required }] of rows)
      log(`${test}${required ? " [required]" : ""}  (${why})`);
    for (const [test, why] of shards) log(`${test}  (bot run, ${why})`);
    const seconds = rows.reduce((sum, [test]) => sum + estimate(timings, test) / 1000, 0);
    if (contractPacks.length > 0)
      log(
        `contract packs triggered (un-skippable): ${contractPacks.map((entry) => `${entry.id} (${entry.name})`).join(", ")}`,
      );
    if (hubs.length > 0)
      log(
        `not listed, more than ${HUB_TESTS} tests name them and the full run has those: ${hubs.join(", ")}`,
      );
    log(
      `${rows.length} tests and ${shards.size} bot runs for a hand-in against ${diffBase.slice(0, 8)}, about ${Math.ceil(seconds / 60)} min one after another. Nothing was run.`,
    );
    process.exit(0);
  }
  receipt.diff_base = diffBase;
  receipt.pre = options.pre;
  receipt.changed = changedPaths.length;
  if (options.ciGodotOnly) receipt.ci_godot_only = true;
  if (options.shard) receipt.shard = options.shard;
  if (namedMode) receipt.named_tests = options.tests;
  const leaking = new Set();
  let leakyBatches = 0;
  const finish = (code) => {
    const leaks = leakLine([...leaking].sort(), leakyBatches);
    if (leaks) log(leaks);
    receipt.wall_ms = Date.now() - started;
    cleanupBaseTree();
    const file = path.join(receiptDirectory, `${receiptName}.json`);
    writeJsonAtomic(file, receipt);
    log(`receipt ${file}`);
    if (options.owe)
      writeJsonAtomic(path.resolve(options.owe), {
        head: headSha,
        tests: receipt.owed ?? [],
        alone: receipt.owed_alone ?? [],
      });
    const onlyUnjudged = !receipt.ok && receipt.stages.every((row) => row.ok || row.no_verdict);
    log(
      `sketch:fast ${onlyUnjudged ? "NO VERDICT" : receipt.ok ? "pass" : "fail"} in ${Math.round(receipt.wall_ms / 1000)}s on ${receipt.head.slice(0, 8)} (merge base ${mergeBase.slice(0, 8)}). Fast lane only: the staging full gate and red team still judge the wave.`,
    );
    process.exit(code ?? (receipt.ok ? 0 : onlyUnjudged ? 124 : 1));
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
    if (!options.ciGodotOnly) {
      const uiGate = uiAuditGate(root);
      if (
        !uiGate.skipped &&
        !stage("ui-audit", uiGate.ok, {
          note: uiGate.ok
            ? `${uiGate.principles} principles, ${uiGate.rows} ledger rows`
            : uiGate.errors.slice(0, 3).join("; "),
          errors: uiGate.errors,
        }) &&
        !options.dryRun
      ) {
        for (const err of uiGate.errors) log(`  ui-audit: ${err}`);
        finish();
      }
      const kfGate = knownFailingOverdueGate(root);
      if (
        !kfGate.skipped &&
        !stage("known-failing review dates", kfGate.ok, {
          note: kfGate.ok
            ? `${kfGate.total} rows, 0 overdue (${kfGate.today})`
            : `${kfGate.overdue.length} overdue: ${kfGate.overdue
                .slice(0, 5)
                .map((row) => `${row.test} (${row.review})`)
                .join(", ")}`,
          overdue: kfGate.overdue,
        }) &&
        !options.dryRun
      ) {
        for (const row of kfGate.overdue) {
          log(
            `  known-failing overdue: ${row.test} [${row.kind}] review=${row.review} < ${kfGate.today} (owner=${row.owner})`,
          );
        }
        finish();
      }
    }
    if (!options.shard || options.shard.index === 1) {
      receipt.checks_removed = checksRemovedFromGit(
        git(["diff", "--name-status", "-M", diffBase, "HEAD"]).split("\n"),
        diffBase,
        "HEAD",
        root,
      );
      for (const row of receipt.checks_removed)
        log(
          `  checks removed from ${row.test}: ${row.labels.map((label) => `"${label}"`).join(", ")}`,
        );
      if (receipt.checks_removed.length > 0)
        log("  name each removed check in the pull request and say what now covers it");
    } else {
      receipt.checks_removed = [];
    }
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
          second &&
          spawnSync("git", ["-C", root, "merge-base", "--is-ancestor", second, mergeBase])
            .status !== 0,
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
      const remote = spawnSync(
        "git",
        ["-C", root, "ls-remote", "origin", "refs/pull/*/head", "refs/heads/*"],
        { encoding: "utf8", timeout: 60_000 },
      );
      if (!remote.error && remote.status === 0) {
        for (const line of (remote.stdout || "").split("\n")) {
          const pull = /^([0-9a-f]{40})\trefs\/pull\/(\d+)\/head$/.exec(line);
          if (pull) heads.prHeads.set(pull[2], pull[1]);
          const branch = /^([0-9a-f]{40})\trefs\/heads\/(.+)$/.exec(line);
          if (branch) heads.branchHeads.set(branch[2], branch[1]);
        }
      }
      const isAncestor = (sha) => isAncestorWithFetch(sha, { cwd: root });
      const carried = carriedPrs(merges, heads, isAncestor);
      receipt.carried = carried;
      const label = (row) =>
        row.prs.length
          ? row.prs.map((pr) => "#" + pr).join(", ")
          : (row.branch ?? "an unnamed branch");
      for (const row of carried)
        log(
          `  carries ${label(row)} at ${row.carried}${row.stale ? ` (its head is now ${row.head.slice(0, 8)}: newer work is left out)` : ""}${row.subject && !row.branch ? ` (${row.subject})` : ""}`,
        );
      // quirk: a head that moved on after the join is no fault of this change; the newer work goes into a later one.
      const newer = carried.filter((row) => row.stale);
      stage("carried branches", true, {
        note: newer.length
          ? `newer work is left out: ${newer.map((row) => `${label(row)} after ${row.carried.slice(0, 8)}`).join("; ")}`
          : `${carried.length} merges, none with newer work`,
      });
    }
    await recordDeepSweep();
  }

  const index = buildIndex(sketchDir);
  const timings = readTimings();
  const width = options.width ?? defaultWidth();
  let selection;
  let lanePlan;
  if (namedMode) {
    const matched = resolveNamedTests(index.tests, options.tests);
    if (matched.length === 0) {
      console.error(`sketch:fast: no tests/*.gd matched ${options.tests.join(", ")}`);
      process.exit(2);
    }
    const picked = new Map(matched.map((test) => [test, { tier: 0, why: "named (--test)" }]));
    selection = { picked, hubs: [], unmapped: [], shards: new Map(), contractPacks: [] };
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
    selection = selectTests(index, selectionPaths);
    const tooLong = (test) => outlastsPull(sourceOf(sketchDir, test), timings[test]);
    if (selectionPaths.length > 0)
      for (const test of canaries(index, timings))
        if (!selection.picked.has(test)) selection.picked.set(test, { tier: 3, why: "canary" });
    const known = readTests(index.tests.map((test) => [test, index.files.get(test)]));
    const changes = readChanges(diffBase, changed.godot);
    if (!options.shard || options.shard.index === 1) {
      const lost = guardFindings(index, known, changes, {
        touched: touchedTests.filter((rel) => !isBot(sourceOf(sketchDir, rel))),
        isNew: newTests,
      });
      for (const test of touchedTests)
        for (const flag of undeclaredPlants(
          index.files.get(test) ?? "",
          gitOptional(["show", `${diffBase}:${SKETCH}/${test}`], { trim: false }) ?? "",
        ))
          lost.push(
            `${test}: nothing ever runs ${flag}; add "# PLANT ${flag} -> [the check it turns red]"`,
          );
      for (const line of lost) log(`  to say: ${line}`);
      stage("tests say what they guard and what turns them red", lost.length === 0, {
        note: lost.length ? `${lost.length} to say` : undefined,
        findings: lost,
      });
      if (options.guardsOnly && !options.owe) finish();
    }
    const parts = changedParts(changes);
    addFitting(selection.picked, rankTests(known, parts), {
      timings,
      width,
      solo: (test) => isSolo(sourceOf(sketchDir, test)),
      bots: (test) => isBot(sourceOf(sketchDir, test)),
    });
    lanePlan = plan({
      picked: selection.picked,
      timings,
      budgetMs: budgetMsOf(options),
      width,
      solo: (test) => isSolo(sourceOf(sketchDir, test)),
      bots: (test) => isBot(sourceOf(sketchDir, test)),
      tooLong,
      apart: (test) =>
        options.owe !== null &&
        outlastsPull(sourceOf(sketchDir, test), timings[test], PULL_LIMIT_MS),
    });
    const shares = shareFiles(known.rows.map(({ test, text }) => [test, text]));
    const all = guardedButUnplayed({
      known,
      parts,
      played: new Set([...lanePlan.parallel, ...lanePlan.solo].map((row) => row.test)),
      isOwed: (test) =>
        !isBot(sourceOf(sketchDir, test)) &&
        (shares.has(test) || timings[test] > FIT_MAX_MS || tooLong(test)),
    });
    // quirk: every shard sees the same list here, and the workflow gives each of these tests a machine of its own.
    receipt.owed_alone = [...new Set([...lanePlan.alone, ...all])];
    if (lanePlan.alone.length)
      log(
        `they changed and are too long for this run, so each gets its own: ${lanePlan.alone.join(", ")}`,
      );
    if (all.length)
      log(
        `they guard what changed and are not in this run, so each is owed one to its end: ${all.join(", ")}`,
      );
    if (options.guardsOnly) finish();
  }
  // quirk: a full run is for the test itself; each of its planted faults would take as long again.
  const changedTests = new Set(
    options.full
      ? []
      : namedMode
        ? [...lanePlan.parallel, ...lanePlan.solo].map((row) => row.test)
        : changed.godot.filter((rel) => /^tests\/.*_test\.gd$/.test(rel)),
  );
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
    contract_packs: (selection.contractPacks ?? []).map((entry) => ({
      id: entry.id,
      name: entry.name,
      required: entry.required,
      matched_paths: entry.matchedPaths,
      tests: entry.tests,
    })),
    tests: Object.fromEntries([...selection.picked].map(([test, row]) => [test, row])),
    deferred_to_full_gate: lanePlan.deferred.map((row) => row.test),
    bot_shards: [...new Set([...lanePlan.bots, ...selection.shards.keys()])].sort(),
    shard_reasons: Object.fromEntries(selection.shards),
    estimate_ms: lanePlan.estimateMs,
  };
  log(
    `selected ${lanePlan.parallel.length + lanePlan.solo.length} tests (${lanePlan.solo.length} solo)${options.shard ? ` [shard ${options.shard.index}/${options.shard.total}]` : ""}, about ${Math.round((lanePlan.estimateMs * options.budgetS) / budgetMsOf(options))}s at width ${width}; ${lanePlan.deferred.length} past the budget go to the staging full gate; ${receipt.selection.bot_shards.length} for the bot shards`,
  );
  if ((selection.contractPacks ?? []).length > 0)
    log(
      `contract packs triggered (un-skippable): ${selection.contractPacks.map((entry) => `${entry.id} (${entry.name})`).join(", ")}`,
    );
  if (selection.hubs.length > 0)
    log(
      `hub files changed (each named by more than ${HUB_TESTS} tests): ${selection.hubs.join(", ")}`,
    );
  if (selection.unmapped.length > 0)
    log(
      `no test names: ${selection.unmapped.slice(0, 8).join(", ")}${selection.unmapped.length > 8 ? ", ..." : ""}`,
    );
  const isPrimaryShard = !options.shard || options.shard.index === 1;
  let nodeTests = [];
  if (!namedMode) {
    const pathNodeTests = nodeTestsForPaths(changed.godot);
    if (changed.node.length > 0 || pathNodeTests.length > 0) {
      const all = git(["ls-files", "*.test.mjs", "*.test.js"])
        .split("\n")
        .filter((file) => file && !file.startsWith(SKETCH) && !file.includes("node_modules"));
      let coveredByCi = [];
      if (options.ciGodotOnly) {
        coveredByCi = discoverCiTestFiles(root);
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
  }
  const noGame =
    !namedMode &&
    lanePlan.parallel.length + lanePlan.solo.length === 0 &&
    changed.godot.length === 0;
  if (options.dryRun) {
    for (const row of [...lanePlan.parallel, ...lanePlan.solo])
      log(
        `  ${(row.ms / 1000).toFixed(1)}s t${row.tier}${row.required ? " [required]" : ""} ${row.test} (${row.why})`,
      );
    for (const row of lanePlan.deferred) log(`  deferred t${row.tier} ${row.test}`);
    for (const test of receipt.selection.bot_shards)
      log(
        `  bot shard ${test}${selection.shards.has(test) ? ` (${selection.shards.get(test)})` : ""}`,
      );
    if (noGame && !options.full && !nodeTests.some((file) => ENGINE_TESTS.includes(file)))
      log(NO_ENGINE);
    process.exit(0);
  }

  let lint = null;
  let placeholderPair = null;
  let docs = null;
  let node = null;
  if (!namedMode) {
    const checkPlaceholders = changed.godot.length > 0 && (!options.ciGodotOnly || isPrimaryShard);
    [lint, placeholderPair, docs, node] = await Promise.all([
      options.ciGodotOnly
        ? Promise.resolve(null)
        : spawnText(process.execPath, [
            path.join(root, "scripts", "sketch-lint.mjs"),
            "--sketch",
            "core-loop",
          ]),
      checkPlaceholders
        ? placeholderGrowthAsync(
            () => placeholderRowsAsync(sketchDir),
            () => placeholderRowsAsync(path.join(baseDir(), SKETCH)),
          )
        : Promise.resolve(null),
      !options.ciGodotOnly && changed.docs.length > 0
        ? spawnText(process.execPath, [path.join(root, "scripts", "check-docs.mjs")])
        : Promise.resolve(null),
      nodeTests.length > 0
        ? spawnText(process.execPath, ["--test", "--test-reporter=tap", ...nodeTests], {
            cwd: root,
            // quirk: The gate limits its own runs in game time. This one only ends a run that hangs.
            timeoutMs: nodeTests.some((file) => ENGINE_TESTS.includes(file)) ? 1_800_000 : 300_000,
          })
        : Promise.resolve(null),
    ]);
  }
  if (
    lint &&
    !stage("sketch-lint", lint.status === 0, { note: (lint.stdout || "").trim().split("\n").pop() })
  ) {
    log(lint.stdout + lint.stderr);
    finish();
  }
  if (placeholderPair) {
    const grew = placeholderPair;
    if (
      !stage("placeholders no higher than base", grew.length === 0, {
        note: grew.length ? grew.slice(0, 5).join("; ") : "no group grew",
        grew,
      })
    )
      finish();
  }
  if (docs) {
    if (
      !stage("check:docs", docs.status === 0, { note: (docs.stdout || "").trim().split("\n")[0] })
    ) {
      log(docs.stdout + docs.stderr);
      finish();
    }
  }
  if (node && !reportNodeStage(node, nodeTests, { stage, log })) finish();
  if (noGame) {
    stage("godot", true, { note: "no sketch change" });
    finish();
  }

  const quarantineEntries = readQuarantineEntries(sketchDir);
  const quarantine = new Set(quarantineEntries.map((entry) => entry.test));
  const expired = expiredQuarantine(quarantineEntries);
  for (const entry of expired) log(expiredLine(entry));
  if (
    !stage("quarantine", expired.length === 0, {
      note: expired.length
        ? `${expired.length} expired: ${expired.map((entry) => entry.test).join(", ")}`
        : `${quarantineEntries.length} rows, none expired`,
    })
  )
    finish();
  const readPlants = (test) => parsePlantDirectives(sourceOf(sketchDir, test)).length;
  const plantWork = collectPlantWork(
    new Set([...changedTests, ...coveringPlants(selection.picked, readPlants, timings)]),
    (test) => {
      const full = path.join(sketchDir, test);
      return existsSync(full) ? sourceOf(sketchDir, test) : null;
    },
    { shard: options.shard, timings },
  );
  const runBootHere = shouldRunBoot(options);
  if (
    shouldSkipEmptyShard({
      runBootHere,
      testCount: lanePlan.parallel.length + lanePlan.solo.length,
      plantCount: plantWork.jobs.length,
      unreadCount: plantWork.unread.length,
    })
  ) {
    stage("tests", true, {
      note: options.shard
        ? `0 run (shard ${options.shard.index}/${options.shard.total} empty)`
        : "0 run",
    });
    finish();
  }
  if (!existsSync(binary)) {
    console.error(`Godot binary not found at ${binary}; set GODOT_BIN`);
    stage("godot", false, { note: "no Godot binary, so no test ran" });
    finish(2);
  }
  await acquireMachine();
  const stampOk =
    process.env.SMOKE_FORCE_IMPORT !== "1" &&
    checkImportStamp(root, SKETCH, { godot: godotIdentity(binary) }).ok;
  if (stampOk) {
    stage("import", true, { note: "cached (stamp matches HEAD)" });
  } else {
    const imported = await importForFast(sketchDir, SKETCH, 180_000, log);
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
  const ledgerRows = (await readLedger(root))?.rows ?? [];
  const flakeRows = ledgerFlakes(ledgerRows);
  const baseRed = [];
  const noVerdict = [];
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
  const redRuns = new Map();
  const keepRed = (where) => (result) =>
    keepRedResult(result, (run, output) => {
      const key = `${run.test} ${where}`;
      const attempt = (redRuns.get(key) ?? 0) + 1;
      redRuns.set(key, attempt);
      const file = path.join(
        receiptDirectory,
        `${receiptName}-logs`,
        failedRunLogName(run.test, where, attempt),
      );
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
          failedRunLog({
            ...run,
            where,
            attempt,
            head: where === "base" ? diffBase : receipt.head,
            output,
          }),
        );
        kept.log = path.relative(root, file);
        log(`  log of this red run of ${run.test}: ${kept.log}`);
      } catch (error) {
        log(
          `  log of this red run of ${run.test} not written (${error.message}); the verdict still stands`,
        );
      }
      for (const line of toldReds({ output, reason: run.reason })) log(`  red in ${key}: ${line}`);
      receipt.failed_runs.push(kept);
    });
  const limitFor = (test) =>
    pullTimeoutMs(
      sourceOf(sketchDir, test),
      timings[test],
      options.full ? { SMOKE_LONG_LIMITS: "1" } : process.env,
    );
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
    `base-runs-v2-${baseTreeId}.json`,
  );
  const runner = testEngine.binary;
  const binaryStat = existsSync(runner) ? statSync(runner) : null;
  const binaryId = `${runner} ${binaryStat?.size ?? 0} ${binaryStat?.mtimeMs ?? 0}`;
  const readBaseCache = () => {
    try {
      const stored = JSON.parse(readFileSync(baseCacheFile, "utf8"));
      return stored.binary === binaryId && stored.tree === baseTreeId ? (stored.tests ?? {}) : {};
    } catch {
      return {};
    }
  };
  const baseCache = readBaseCache();
  let baseReady = null;
  const ensureBaseReady = () =>
    (baseReady ??= inLane(async () => {
      if (shouldStop()) return null;
      const baseSketch = path.join(baseDir(), SKETCH);
      const seeded = seedBaseImport(root, sketchDir, baseSketch, diffBase, { log });
      if (seeded.seeded) {
        log(
          `  seeded base .godot (${seeded.sidecarsRestored} sidecars, ${seeded.mtimesMatched} mtimes, ${seeded.changedAssets} changed assets)`,
        );
      }
      const imported = await importForFast(baseSketch, `${SKETCH} (base)`, 600_000, log);
      return imported.ok ? baseSketch : null;
    }));
  async function onBase(test, timeoutMs) {
    if (!options.baseCheck) return null;
    if (trustedBaseEntry(baseCache[test])) {
      log(`  ${test} on the merge base: cached (${baseCache[test].ok ? "green" : "red"})`);
      return { ...baseCache[test], cached: true };
    }
    if (
      !gitOptional(
        ["--literal-pathspecs", "ls-tree", "--name-only", diffBase, "--", `${SKETCH}/${test}`],
        { cwd: root },
      )
    ) {
      return null;
    }
    if (shouldStop()) return null;
    const baseSketch = await ensureBaseReady();
    if (!baseSketch) {
      log(`  ${test} on the merge base: no verdict (the base import failed ${IMPORT_TRIES} times)`);
      return null;
    }
    if (!existsSync(path.join(baseSketch, test))) return null;
    if (shouldStop()) return null;
    log(`  running ${test} on the merge base`);
    const run = await godot(baseSketch, test, timeoutMs);
    if (cacheableBaseRun(run)) {
      const disk = readBaseCache();
      baseCache[test] = settleBaseEntry(disk[test] ?? baseCache[test], run);
      const merged = { ...disk, ...baseCache };
      try {
        writeJsonAtomic(baseCacheFile, { binary: binaryId, tree: baseTreeId, tests: merged });
      } catch (error) {
        log(`  base verdict cache not written (${error.message}); the verdict still stands`);
      }
    }
    return run;
  }

  async function confirm(first) {
    const source = sourceOf(sketchDir, first.test);
    const timeoutMs = limitFor(first.test);
    const solo = isSolo(source);
    return confirmFailure({
      first,
      baseCheck: options.baseCheck,
      stoppedIsFinal: oneStopIsFinal(options),
      rerunHead: () => {
        log(`  rerunning ${first.test}${solo ? " alone" : ""} (${first.reason})`);
        return godot(sketchDir, first.test, timeoutMs);
      },
      runOnBase: () => onBase(first.test, timeoutMs),
      isLedgerFlake: flakeRows.has(path.posix.basename(first.test, ".gd")),
      rerunLedgerFlake: (attempt) => {
        log(
          `  ${first.test} has a flake row in the known-failing ledger: head run ${attempt} of up to ${LEDGER_FLAKE_RUNS} more`,
        );
        return godot(sketchDir, first.test, timeoutMs);
      },
    });
  }

  const notesByTest = new Map();

  async function handle(result) {
    if (result.leaked) leaking.add(result.test);
    const quarantined = quarantine.has(path.posix.basename(result.test, ".gd"));
    const cut = result.killed === true && !result.ok;
    const runNotes = extractRunNotes(result, changedTests);
    if (runNotes) {
      notesByTest.set(result.test, runNotes);
    }
    results.push({
      test: result.test,
      ok: result.ok,
      exit: result.exit,
      signal: result.signal ?? null,
      failing: (result.checks ?? []).length,
      ms: result.ms,
      ...(result.beside ? { beside: true } : {}),
      reason: cut ? "lane stopped" : result.reason,
      stopped: cut,
      quarantined,
    });
    log(testLine(result, quarantined));
    if (options.full && result.ok)
      log(
        `  FULL RUN of ${receipt.head}: ${result.passes || "an unprinted number of"} checks passed`,
      );
    if (cut) return;
    if (!result.ok && quarantined) {
      const entry = quarantineEntries.find(
        (row) => row.test === path.posix.basename(result.test, ".gd"),
      );
      log(`  ${quarantineNote(entry)}`);
    }
    if (result.ok || quarantined) return;
    if (result.scriptErrors) {
      prRed ??= { test: result.test, reason: "GDScript error", tail: result.tail };
      stopRunning();
      return;
    }
    const { kind, newChecks, ledger, ledgerRuns, rerun } = await confirm(result);
    log(
      `  ${result.test}: ${kind}${ledger ? " (a known-failing ledger flake: green on a later head run)" : ""}${newChecks.length ? ` (new failing checks: ${newChecks.join("; ")})` : ""}`,
    );
    if (kind === "stopped") return;
    if (kind === "no-verdict") noVerdict.push(result.test);
    else if (kind === "flaky") {
      flaky.push(result.test);
      if (ledger) ledgerFlaky.push(result.test);
    } else if (kind === "base-red") baseRed.push(result.test);
    else if (!prRed) {
      const reason = rerun?.scriptErrors
        ? "GDScript error"
        : newChecks.length
          ? `fails checks the base passes: ${newChecks.join("; ")}`
          : result.reason;
      prRed = {
        test: result.test,
        reason: ledgerRuns
          ? `${reason}; listed as a flake in the known-failing ledger, but red on all ${ledgerRuns + 2} head runs`
          : reason,
        tail: rerun?.scriptErrors ? rerun.tail : result.tail,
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
    batchable(sourceOf(sketchDir, row.test));
  async function runBatched(rows, fixedFps = null) {
    const tests = rows.map((row) => row.test);
    const timeoutMs = batchTimeoutMs(
      rows.map((row) => ({ timeoutMs: limitFor(row.test), timedMs: timings[row.test] })),
    );
    const batch = await inLane(() =>
      shouldStop()
        ? { runs: [], unfinished: [], killed: true }
        : runBatch(sketchDir, tests, timeoutMs, () => {}, fixedFps),
    );
    receipt.batch.batches++;
    receipt.batch.tests += batch.runs.length;
    if (batch.leaked) leakyBatches++;
    for (const run of batch.runs) {
      if (shouldStop()) return;
      if (run.ok || run.scriptErrors) {
        if (!run.ok) keepRed("batch")(run);
        await handle(run);
        continue;
      }
      keepRed("batch")(run);
      log(`  ${run.test} red in a warm batch (${run.reason}); rerunning it alone`);
      const alone = await godot(sketchDir, run.test, limitFor(run.test));
      receipt.batch.reruns.push({ test: run.test, batch_reason: run.reason, alone_ok: alone.ok });
      await handle(alone);
    }
    if (!batch.killed && !shouldStop())
      for (const test of batch.unfinished.reverse())
        queue.unshift({ ...rows.find((row) => row.test === test), alone: true });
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
      const result = await godot(sketchDir, row.test, limitFor(row.test));
      await handle(result);
    }
  }
  const judgePlant = async (job) => {
    const run = await runGodot(
      sketchDir,
      job.test,
      limitFor(job.test),
      undefined,
      null,
      job.args,
      job.checks,
    );
    const judged = judgePlantRun(run, job.checks);
    if (!shouldStop())
      log(
        noVerdictRun(run)
          ? noVerdictLine(`plant ${job.test} ${job.flag}`, run.ms)
          : `${judged.caught ? "PASS" : "FAIL"} plant ${job.test} ${job.flag} exit=${run.exit} ${(run.ms / 1000).toFixed(1)}s${judged.caught ? "" : ` (${judged.reason})`}`,
      );
    return {
      test: job.test,
      flag: job.flag,
      checks: job.checks,
      caught: judged.caught,
      exit: run.exit,
      ms: run.ms,
      reason: judged.reason,
      ...(noVerdictRun(run) ? { stopped: true } : {}),
    };
  };
  const plants = idleWork(plantWork.jobs, { inLane, shouldStop, run: judgePlant });
  const beside = soloBeside(options.ciGodotOnly ? lanePlan.solo : [], {
    inLane,
    shouldStop,
    run: (row) =>
      runGodot(sketchDir, row.test, limitFor(row.test) * BESIDE_LIMIT).then(keepRed("beside")),
    // quirk: games only get fewer here, so company at the end means company all along.
    doubt: (row, { ms }) => {
      if (ms > limitFor(row.test) && running.size === 0) return "over its limit, without company";
      const slow = slowNewTests(
        [{ test: row.test, ok: true, ms }],
        newTests,
        (test) => sourceOf(sketchDir, test),
        options,
      );
      return slow.length > 0 ? "long for a new test, and only its time alone counts" : null;
    },
    passed: handle,
    log,
  });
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
        log,
      })
    : Promise.resolve({ ok: true, killed: false });
  await Promise.all([
    bootPromise,
    ...Array.from({ length: width }, async () => {
      await worker();
      await beside.work();
      await plants.work();
    }),
  ]);
  if (bootFailed) finish();
  const alone = options.ciGodotOnly && !shouldStop() ? beside.left() : lanePlan.solo;
  if (options.ciGodotOnly && lanePlan.solo.length > 0 && !shouldStop()) {
    receipt.played_again_alone = alone.map((row) => row.test);
    log(
      `solo tests: ${lanePlan.solo.length - alone.length} of ${lanePlan.solo.length} passed beside other games${alone.length ? `; again alone: ${receipt.played_again_alone.join(", ")}` : ""}`,
    );
  }
  for (const row of alone) {
    if (shouldStop()) break;
    await handle(await runGodot(sketchDir, row.test, limitFor(row.test)).then(keepRed("head")));
  }
  // quirk: a planted fault that ran out of time beside other games has shown nothing yet, so it plays once more, alone.
  if (options.ciGodotOnly) await plants.again((row) => row.stopped === true);
  receipt.results = results;
  receipt.quarantined = results
    .filter((row) => row.quarantined)
    .map((row) =>
      quarantineRecord(
        quarantineEntries.find((entry) => entry.test === path.posix.basename(row.test, ".gd")),
        { ok: row.ok, exit: row.exit, signal: row.signal, failing: row.failing },
      ),
    );
  receipt.flaky = flaky;
  receipt.ledger_flaky = ledgerFlaky;
  receipt.base_red = baseRed;
  receipt.no_verdict = noVerdict;
  receipt.changed_notes = [...notesByTest.entries()]
    .filter(
      ([test, notes]) =>
        changedTests.has(test) &&
        (notes.skips.length > 0 || notes.xfails.length > 0 || notes.xpasses.length > 0),
    )
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([test, notes]) => ({ test, ...notes }));
  for (const row of receipt.changed_notes)
    log(
      `  notes for ${row.test}: ${row.skips.length} skipped, ${row.xfails.length} xfail, ${row.xpasses.length} xpass`,
    );
  receipt.newly_passing_xfails = [...notesByTest.entries()]
    .filter(([, notes]) => notes.xpasses.length > 0)
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([test, notes]) => ({ test, xpasses: notes.xpasses }));
  if (receipt.newly_passing_xfails.length > 0) {
    const detail = receipt.newly_passing_xfails
      .map((row) => `${row.test}: ${row.xpasses.join(", ")}`)
      .join("; ");
    stage("xfails", false, {
      note: `newly passing xfail reported: ${detail}`,
      xpasses: receipt.newly_passing_xfails,
    });
  }
  const ledgerXpasses = findLedgerXpasses(
    results.filter((row) => row.ok && !row.stopped).map((row) => row.test),
    ledgerRows,
  );
  receipt.ledger_xpasses = ledgerXpasses.map((row) => ({
    test: row.test,
    owner: row.owner,
    review: row.review,
  }));
  if (ledgerXpasses.length > 0) {
    for (const line of xpassLines(ledgerXpasses)) log(`  ${line}`);
    stage("known-failing xpass", false, {
      note: `${ledgerXpasses.length} red ledger row(s) passed unexpectedly: ${ledgerXpasses.map((row) => row.test).join(", ")}`,
      xpasses: receipt.ledger_xpasses,
    });
  }
  // quirk: a new test that is played elsewhere for its length has to say why it is slow as well.
  const judged = [
    ...results,
    ...(lanePlan.alone ?? []).map((test) => ({ test, ok: true, ms: PULL_LIMIT_MS })),
  ];
  if (!namedMode && judged.some(({ test }) => newTests.has(test))) {
    const slow = slowNewTests(judged, newTests, (test) => sourceOf(sketchDir, test), options);
    const { ok, note } = slowTestsVerdict(slow, options);
    stage("new tests are quick", ok, { note });
  }
  if (prRed) {
    log(prRed.tail);
    stage("tests", false, {
      note: `${prRed.test} is the PR's red: ${prRed.reason}`,
      pr_red: prRed.test,
    });
  } else if (noVerdict.length) {
    receipt.owed = [...new Set([...(receipt.owed ?? []), ...noVerdict])];
    const told = options.full
      ? "no end even in a full run, so nothing is shown. Split them"
      : `stopped at the time limit${options.owe === null ? " twice" : ""}. This is open, not harmless: split them or show a full run`;
    stage("tests", options.owe !== null, {
      note: `${told}: ${noVerdict.join(", ")}`,
      no_verdict: true,
    });
  } else {
    stage("tests", true, {
      note: `${results.length} run, ${flaky.length} flaky, ${baseRed.length} base-red`,
    });
  }
  if (!shouldStop()) {
    for (const line of plantWork.unread) log(line);
    if (plantWork.unread.length)
      stage("plants read", false, {
        note: `PLANT lines nobody can read: ${plantWork.unread.length}`,
        unread: plantWork.unread,
      });
    if (plantWork.jobs.length > 0) {
      const plantResults = plants.results();
      const unrun = plantWork.jobs.length - plantResults.length;
      if (unrun > 0) stage("every planted fault ran", false, { note: `${unrun} never started` });
      receipt.plants = plantResults;
      // quirk: the plants of a test this change did not touch may have died before; only a plant that dies here is red.
      for (const row of plantResults.filter((one) => !one.caught && !changedTests.has(one.test))) {
        const baseSketch = await ensureBaseReady();
        if (!baseSketch) break;
        const job = plantWork.jobs.find((one) => one.test === row.test && one.flag === row.flag);
        const run = await runGodot(
          baseSketch,
          job.test,
          limitFor(job.test),
          undefined,
          null,
          job.args,
          job.checks,
        );
        row.was_dead = !judgePlantRun(run, job.checks).caught;
        log(
          `  plant ${row.test} ${row.flag} on the merge base: ${row.was_dead ? "not caught there either, so not this change" : "caught"}`,
        );
      }
      const uncaught = plantResults.filter((row) => !row.caught && !row.was_dead);
      stage("plants caught", uncaught.length === 0, {
        note: uncaught.length
          ? `uncaught plant reported: ${uncaught.map((row) => `${row.test} ${row.flag}`).join("; ")}`
          : plantNote(plantResults),
        plants: plantResults,
        ...(uncaught.length && uncaught.every((row) => row.stopped) ? { no_verdict: true } : {}),
      });
    }
  }
  if (flaky.length)
    log(`flaky (red then green on rerun; make deterministic, never skip): ${flaky.join(", ")}`);
  if (baseRed.length)
    log(`base-red (red on the merge base too; not this PR): ${baseRed.join(", ")}`);
  if (receipt.selection.bot_shards.length)
    log(
      `bot shards to run: ${receipt.selection.bot_shards.map((test) => path.posix.basename(test, ".gd")).join(" ")}`,
    );
  if (lanePlan.deferred.length)
    log(`past the budget, for the staging full gate: ${lanePlan.deferred.length} tests`);
  finish();
}

export function keepRedResult(result, onRed) {
  if (result.ok || result.killed) return result;
  const { output, ...run } = result;
  onRed?.(run, output);
  return run;
}

if (isMain(import.meta.url)) {
  if (process.argv.some((arg) => arg === "--help" || arg === "-h")) {
    console.log(HELP);
  } else if (process.argv[2] === "--fold-timings") {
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
    writeJsonAtomic(TIMINGS_FILE, {
      source,
      tests: Object.fromEntries(Object.entries(tests).sort()),
    });
    console.log(
      `sketch:fast timings: ${Object.keys(tests).length} tests after ${files.length} receipt${files.length === 1 ? "" : "s"}`,
    );
  } else {
    // quirk: a wrong word is said now and not after the wait.
    parseArgs(process.argv.slice(2));
    const job = { cores: CORES.fast, kind: "headless", label: "fast" };
    const look = (args) =>
      spawnSync(process.execPath, [...process.execArgv, process.argv[1], ...args], {
        encoding: "utf8",
      });
    if (queueTicket(job) && needsPlace(process.argv.slice(2), look)) await enterQueue(job);
    main();
  }
}
