import { existsSync, readFileSync, readdirSync, statSync, writeFileSync } from "node:fs";
import path from "node:path";
import { deserialize, serialize } from "node:v8";
import { sideOf } from "./asset-preset.mjs";
import { Worker, isMainThread, parentPort, workerData } from "node:worker_threads";
import { checkPreset, openedFiles } from "./export-include-check.mjs";
import { REPO_ROOT, isMain, writeJsonAtomic } from "./lib/cli.mjs";
import { lintDeviceRoom } from "./lib/device-room.mjs";
import { bareCover, measureLinings, offGround, readTrianglesFlat } from "./lib/linings.mjs";
import { parkIds, staleMaps } from "./park-bakes.mjs";
import { runModelCheck } from "./model-check.mjs";
import { runPromiseCheck } from "./promise-check.mjs";
import { walkEntries } from "./lib/fs-walk.mjs";
import { gitOptional } from "./lib/git.mjs";
import { filesPrint, keepPass, passBefore } from "./lib/same-files.mjs";
import {
  ARCH_COUNT_RULES,
  ARCH_LIST_RULES,
  isSccSubsetOfAny,
  lintArch,
  lintL25File,
  stripGdLineComment,
} from "./sketch-lint-arch.mjs";
export { lintL25File, stripGdLineComment };
import { CONTEXT_FILE, contextNames, contextReads } from "./sketch-lint-context.mjs";
import { NO_ROW, goneModels, trackedAssets, unlisted } from "./asset-rows.mjs";
import { glibcFindings } from "./glibc-floor.mjs";
import { isleFindings, solidShapeFindings } from "./solid-shapes.mjs";
import {
  definedMethodsAndSignals,
  methodFindings,
  signalFindings,
} from "./sketch-lint-methods.mjs";
import { WORD_RULES, lintWords } from "./sketch-lint-words.mjs";
import { L20_STRICT_TYPED_FILES, lintL20 } from "./sketch-lint-types.mjs";
export { L20_STRICT_TYPED_FILES, lintL20 };
import { lintNames, sketchSources } from "./source-names.mjs";
import { lintShaderText } from "./shader-text.mjs";
import { lintSignalRed } from "./signal-red.mjs";
import { COLOUR_KEEPS_RULES, lintColourKeeps } from "./colour-keeps.mjs";
import { lintThreadForms } from "./thread-forms.mjs";
import { lintOldLook } from "./old-look.mjs";
import { lintBallHarm } from "./ball-harm.mjs";
import { lintPictureLayers } from "./picture-layers.mjs";
import { lintPlaceBus } from "./place-bus.mjs";
import { lintLayeredTextures } from "./layered-textures.mjs";
import { lintGrain, lintLensOrder } from "./near-lens-paint.mjs";
import { OLD_MAP_RULE, oldMapStarts, rawWordFilters } from "./old-maps.mjs";
import { namedParkBranches } from "./park-names.mjs";
import { allStalePlants, parsePlantDirectives, unreadPlant } from "./plant-lines.mjs";
import { PARK_FOLDER, lintPropSizes } from "./prop-sizes.mjs";
import { BINDINGS, lintKeyDefaults } from "./key-defaults.mjs";
import {
  checkCollectedShaderParams,
  collectShaderParamCalls,
  discoverAudioBuses,
  discoverInputActions,
  discoverPilotIds,
  discoverShaderGlobals,
  discoverShaderUniforms,
  lintSymbolIntegrityFile,
  trackedSketchFiles,
} from "./symbol-integrity-check.mjs";
import {
  lintColourMeanings,
  lintCopiedFunctions,
  lintIdentityValue,
  lintNewWorldCost,
  lintEventRows,
  lintOutsideReach,
  lintParkBakeSpikes,
  lintPresentationRandom,
  lintRegexBackslashB,
} from "./static-safety-check.mjs";
import {
  collectMetaSymmetryState,
  extractResourceMetaKeys,
  resolveMetaSymmetry,
} from "./meta-symmetry-check.mjs";
import { lintL67 } from "./signal-lifetime-check.mjs";
import { collectProdDeadState, collectTestRefs, lintL69 } from "./dead-code-check.mjs";
import {
  UNUSED_LIST,
  partFindings,
  readUnusedList,
  shrunkList,
  unusedPart,
} from "./unused-names.mjs";
import { lintFailedLoads, lintL71 } from "./runtime-footguns-check.mjs";
import { lintL72 } from "./sim-hygiene-check.mjs";
import { lintL73, lintOwnEnd } from "./test-quality-check.mjs";

const root = REPO_ROOT;
const BASELINE_FILE = path.join(root, "scripts", "sketch-lint.baseline.json");
const KEY_DEFAULTS = JSON.parse(
  readFileSync(path.join(root, "scripts", "key-defaults.json"), "utf8"),
).actions;
const SIZE_OFFENDERS = JSON.parse(
  readFileSync(path.join(root, "scripts", "prop-size-offenders.json"), "utf8"),
).offences;
const REAL_SIZES = JSON.parse(
  readFileSync(path.join(root, "scripts", "prop-real-sizes.json"), "utf8"),
).kinds;
const NAMES_DATA_FILE = path.join(root, "scripts", "sketch-lint-names.json");
const BASELINED_RULES = ["L1", "L2", "L3", "L4"];
const LIST_BASELINED_RULES = [...BASELINED_RULES, ...ARCH_LIST_RULES];
const COUNT_BASELINED_RULES = [
  ...WORD_RULES,
  ...ARCH_COUNT_RULES,
  "L18",
  "L19",
  "L20",
  "L26",
  "L41",
  "L42",
  "L43",
  "L44",
  "L45",
  "L46",
  "L47",
  "L49",
  "L53",
  "L54",
  OLD_MAP_RULE,
  "L64s",
  "L65b",
  "L65w",
  "L66",
  "L67",
  "L69",
  "L71",
  "L72",
  "L73",
  "L83",
  ...Object.values(COLOUR_KEEPS_RULES),
];
const MAX_QUARANTINE = 0;
const QUARANTINE_HEADER = "test\towner\treason\tadded\tdeadline";
const TEST_FOLDERS = new Set([
  "unit",
  "support",
  "doubles",
  "fixtures",
  "trees",
  "workshop",
  "balance_sim",
]);
const launchesGame = /SMOKE_FLAGS|--flags|tuning\.gd/;
const SOURCE_EXTENSIONS = new Set([".gd", ".mjs", ".js", ".sh", ".py"]);

const finding = (rule, file, line, message, extra = {}) => ({
  rule,
  path: file,
  line,
  message,
  ...extra,
});

export function formatFinding(item) {
  return `${item.rule} ${item.path}:${item.line} ${item.message}`;
}

// quirk: the rules ask for one file after another. Keeping every file's lines costs more to hold than to split again.
const KEPT_TEXTS = 4;
const codeLinesCache = new Map();

function codeLines(text) {
  let cached = codeLinesCache.get(text);
  if (cached) return cached;
  cached = text
    .split("\n")
    .map((raw, index) => ({ raw, number: index + 1, code: raw.trim() }))
    .filter((line) => !line.code.startsWith("#") && !line.code.startsWith("//"));
  if (codeLinesCache.size >= KEPT_TEXTS) codeLinesCache.clear();
  codeLinesCache.set(text, cached);
  return cached;
}

const wallClock =
  /Time\.get_ticks_(?:msec|usec)|Time\.get_unix_time_from_system|Time\.get_datetime_\w+|OS\.delay_(?:msec|usec)|\bcreate_timer\b/;

export function lintL1(file, text) {
  if (!wallClock.test(text)) return [];
  return codeLines(text)
    .filter((line) => wallClock.test(line.raw))
    .map((line) =>
      finding(
        "L1",
        file,
        line.number,
        `wall-clock read (${line.raw.match(wallClock)[0]}); step frames or use the sim clock`,
      ),
    );
}

const writeOpen = /FileAccess\.open\([^)]*\b(?:WRITE|READ_WRITE|WRITE_READ)\b/;
const storeCall =
  /\.store_(?:string|line|buffer|var|8|16|32|64|float|double|half|real|csv_line|pascal_string)\(/;

export function lintL2(file, text) {
  if (!text.includes("FileAccess.open(") && !text.includes(".store_")) return [];
  return codeLines(text)
    .filter((line) => writeOpen.test(line.raw) || storeCall.test(line.raw))
    .map((line) =>
      finding("L2", file, line.number, "raw file write; saves go through SafeStore.write_atomic"),
    );
}

const toolsLoad = /res:\/\/tools\//;

const selfPlayLine = /^const SELF_PLAY := "res:\/\/tools\/self_play\.gd"$/;
export function lintL7(file, text) {
  if (!text.includes("res://tools/")) return [];
  const guarded =
    /(^|\/)src\/game\.gd$/.test(file) && text.includes("ResourceLoader.exists(script_path)");
  return codeLines(text)
    .filter((line) => toolsLoad.test(line.raw) && !(guarded && selfPlayLine.test(line.code)))
    .map((line) =>
      finding(
        "L7",
        file,
        line.number,
        "game code names a res://tools/ path, which the release pack leaves out; move the shared code under src/",
      ),
    );
}

export function parseTuning(text) {
  const table = text.match(/const FLAGS\s*:?=\s*\{([\s\S]*?)\n\}/);
  const flags = table
    ? [...table[1].matchAll(/^\s*"([a-z][a-z0-9-]*)"\s*:/gm)].map((match) => match[1])
    : [];
  const keys = [...text.matchAll(/\{"key":\s*"([^"]+)"/g)].map((match) => match[1]);
  if (flags.length === 0 || keys.length === 0) {
    throw new Error(
      `sketch-lint: parsed ${flags.length} FLAGS names and ${keys.length} row keys from tuning.gd; the lint cannot check flags without both`,
    );
  }
  return { flags: new Set(flags), keys: new Set(keys) };
}

const flagLiteral = /--([a-z][a-z0-9-]*)=/g;
const parsedFlag =
  /(?:begins_with|trim_prefix|startsWith|startswith|replace)\(\s*["']--([a-z][a-z0-9-]*)=/g;
const tuningCall = /\.(?:option|set_option|f|set_value)\(\s*"([^"]+)"/g;

function isParsedFlagPrefix(text, quoteIndex) {
  let k = quoteIndex - 1;
  while (k >= 0) {
    const code = text.charCodeAt(k);
    if (code <= 32 || code > 127) k -= 1;
    else break;
  }
  return (
    k >= 7 &&
    text.charCodeAt(k) === 40 &&
    (text.endsWith("begins_with", k) ||
      text.endsWith("trim_prefix", k) ||
      text.endsWith("startsWith", k) ||
      text.endsWith("startswith", k) ||
      text.endsWith("replace", k))
  );
}

function hasTuningCallHint(text) {
  let pos = 0;
  while ((pos = text.indexOf("(", pos)) !== -1) {
    if (pos >= 2) {
      const prev = text.charCodeAt(pos - 1);
      if (prev === 102 && text.charCodeAt(pos - 2) === 46) return true;
      if (prev === 110 && (text.endsWith(".option", pos) || text.endsWith(".set_option", pos)))
        return true;
      if (prev === 101 && text.endsWith(".set_value", pos)) return true;
    }
    pos += 1;
  }
  return false;
}

export function lintL3(files, tuning) {
  const parsed = new Set();
  const flagsOf = new Map();
  for (const file of files) {
    const { text } = file;
    if (!text.includes("--")) continue;
    let unknown = null;
    let mayParse = false;
    for (const match of text.matchAll(flagLiteral)) {
      const name = match[1];
      if (!tuning.flags.has(name)) {
        unknown ??= [];
        unknown.push(name);
      }
      if (!mayParse && match.index > 0) {
        const before = text.charCodeAt(match.index - 1);
        if ((before === 34 || before === 39) && isParsedFlagPrefix(text, match.index - 1))
          mayParse = true;
      }
    }
    if (unknown !== null) flagsOf.set(file, unknown);
    if (mayParse) {
      for (const line of codeLines(text)) {
        if (!line.raw.includes("--")) continue;
        for (const match of line.raw.matchAll(parsedFlag)) parsed.add(match[1]);
      }
    }
  }
  const asked = new Set();
  for (const names of flagsOf.values()) {
    for (const name of names) if (!parsed.has(name)) asked.add(name);
  }
  const quoted = new Set();
  if (asked.size > 0) {
    const quotedFlagName = new RegExp(`"(${[...asked].join("|")})(?=")`, "g");
    for (const file of files) {
      const hits = file.text.match(quotedFlagName);
      if (hits) for (const hit of hits) quoted.add(hit.slice(1));
    }
  }
  const owned = (name) => parsed.has(name) || quoted.has(name);
  const findings = [];
  for (const file of files) {
    const fileFlags = flagsOf.get(file);
    const hasDash = fileFlags !== undefined && fileFlags.some((name) => !owned(name));
    const { text } = file;
    let hasParen = false;
    if (hasTuningCallHint(text)) {
      for (const match of text.matchAll(tuningCall)) {
        if (!tuning.keys.has(match[1])) {
          hasParen = true;
          break;
        }
      }
    }
    if (!hasDash && !hasParen) continue;
    for (const line of codeLines(text)) {
      if (hasDash && line.raw.includes("--")) {
        for (const match of line.raw.matchAll(flagLiteral)) {
          if (!tuning.flags.has(match[1]) && !owned(match[1])) {
            findings.push(
              finding(
                "L3",
                file.path,
                line.number,
                `launch flag --${match[1]}= is not a FLAGS name in tuning.gd`,
              ),
            );
          }
        }
      }
      if (hasParen && line.raw.includes("(")) {
        for (const match of line.raw.matchAll(tuningCall)) {
          if (!tuning.keys.has(match[1])) {
            findings.push(
              finding(
                "L3",
                file.path,
                line.number,
                `tuning key "${match[1]}" is not a row key in tuning.gd`,
              ),
            );
          }
        }
      }
    }
  }
  return findings;
}

export function lintOrphanUids(entries, basePath = "sketches/core-loop", targetExists = null) {
  const fileSet = targetExists
    ? null
    : new Set(entries.filter((entry) => !entry.dir).map((entry) => entry.rel));
  const checkExists = targetExists ?? ((rel) => fileSet.has(rel));
  const findings = [];
  for (const entry of entries) {
    if (entry.dir || !entry.rel.endsWith(".uid")) continue;
    const target = entry.rel.slice(0, -4);
    if (!checkExists(target)) {
      findings.push(
        finding(
          "L4",
          `${basePath}/${entry.rel}`,
          1,
          `orphan .uid file without matching target "${target}"; delete the stale .uid file`,
          { unconditional: true },
        ),
      );
    }
  }
  return findings;
}

export function lintL4(entries, testsPath = "sketches/core-loop/tests") {
  const findings = [];
  for (const entry of entries) {
    const parts = entry.rel.split("/");
    const name = parts[parts.length - 1];
    if (parts.length === 1) {
      const known = entry.dir
        ? TEST_FOLDERS.has(name)
        : /^\w+\.gd(?:\.uid)?$/.test(name) || name === "QUARANTINE.tsv";
      if (!known)
        findings.push(
          finding(
            "L4",
            `${testsPath}/${entry.rel}`,
            1,
            "stray entry under tests/; allowed: NAME.gd, NAME.gd.uid, QUARANTINE.tsv, unit, support, doubles, fixtures, trees, workshop, balance_sim",
          ),
        );
    } else if (
      parts[0] === "unit" &&
      parts.length === 2 &&
      !entry.dir &&
      !/^\w+_case\.gd(?:\.uid)?$/.test(name)
    ) {
      findings.push(
        finding("L4", `${testsPath}/${entry.rel}`, 1, "file under tests/unit/ is not NAME_case.gd"),
      );
    }
  }
  findings.push(...lintOrphanUids(entries, testsPath));
  return findings;
}

export function lintL5(text, tests, file = "sketches/core-loop/tests/QUARANTINE.tsv") {
  const lines = text
    .split("\n")
    .map((line) => line.replace(/\r$/, ""))
    .filter((line) => line.trim() !== "");
  if (lines[0] !== QUARANTINE_HEADER)
    return [
      finding("L5", file, 1, `header must be: ${QUARANTINE_HEADER.replaceAll("\t", " TAB ")}`),
    ];
  const entries = lines.slice(1);
  const findings = [];
  if (entries.length > MAX_QUARANTINE)
    findings.push(
      finding(
        "L5",
        file,
        1,
        `${entries.length} entries; QUARANTINE.tsv is retired (max ${MAX_QUARANTINE}), use KNOWN-FAILING.tsv`,
      ),
    );
  const seen = new Set();
  entries.forEach((entry, index) => {
    const number = index + 2;
    const cells = entry.split("\t");
    if (cells.length !== 5 || cells.some((cell) => cell.trim() === "")) {
      findings.push(
        finding("L5", file, number, "entry needs test, owner, reason, added and deadline"),
      );
      return;
    }
    const [test, , , added] = cells;
    if (!tests.has(test))
      findings.push(finding("L5", file, number, `${test} is not an existing top-level test`));
    if (seen.has(test)) findings.push(finding("L5", file, number, `${test} is listed twice`));
    seen.add(test);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(added))
      findings.push(finding("L5", file, number, `added date "${added}" is not YYYY-MM-DD`));
  });
  return findings;
}

export const LIGHT_OWNERS = {
  "src/build/hook_racks.gd": {
    sites: 1,
    owner:
      "the racks module under build, session-lived; its one lamp is moved and hidden, never freed",
  },
  "src/presentation/hero_assets.gd": {
    sites: 1,
    owner:
      "HeroAssets under presentation, session-lived; one light behind the zinc Warden, moved with him and hidden while there is none, never freed with him",
  },
  "src/presentation/great_show.gd": {
    sites: 2,
    owner: "the lights of the great ball and its arena, freed with the fight",
  },
  "src/presentation/graphics_preset.gd": {
    sites: 2,
    owner: "SkyFill beside the world sun and GroundBounce under it, both session-lived",
  },
  "src/presentation/active_fx_relay.gd": {
    sites: 1,
    owner:
      "the one lamp of the side arms' leap, under PanelFx's InductionVanes, session-lived; moved to the machine it bites and hidden, never freed with it",
  },
  "src/presentation/hit_light.gd": {
    sites: 1,
    owner: "one lamp under ctx.root with vfx's marks, session-lived; moved and hidden, never freed",
  },
  "src/presentation/heat_view.gd": {
    sites: 1,
    owner:
      "six lights that go to the nearest fires and one on the glowing ball, under presentation, session-lived",
  },
  "src/presentation/world_look.gd": {
    sites: 3,
    owner:
      "the Dig's LampPool under its stage geometry root, kept across stage changes; Night Shift's NightLights under the stage roots' parent, session-lived and darkened when the day returns",
  },
  "src/presentation/brindle_at_work.gd": {
    sites: 1,
    owner:
      "BrindleAtWork under presentation, session-lived; one lantern, hidden when he leaves a stage",
  },
  "src/presentation/daylight.gd": {
    sites: 1,
    owner:
      "daylight lamps under the session-lived Presentation node, hidden when the stage's roof goes",
  },
  "src/presentation/window_lamps.gd": {
    sites: 1,
    owner: "presentation's WindowLamps, session-lived; a room only aims them and lets go",
  },
  "src/presentation/title_stage.gd": {
    sites: 2,
    owner: "presentation's title stage, session-lived",
  },
  "src/presentation/title_intro_player.gd": {
    sites: 1,
    owner:
      "the light on Brindle's face, under the title's stage, session-lived; hidden outside his openings",
  },
  "src/ui/class_preview.gd": {
    sites: 2,
    owner: "class select screen, directional, closes before any stage",
  },
  "src/ui/build_read.gd": {
    sites: 1,
    owner: "pause menu's build read, its own-world SubViewport under the session-lived pause menu",
  },
  "src/ui/ending_sequence.gd": {
    sites: 1,
    owner: "ending screen, directional, after the last stage",
  },
  "src/presentation/ending_stage.gd": {
    sites: 3,
    owner:
      "the ending screen's own SubViewport world, never under a stage and freed whole with the screen",
  },
  "src/dev/dev_turntable.gd": {
    sites: 3,
    owner: "dev console studio rig, directional key/fill/rim, session-lived under DevConsole",
  },
  "src/world/flood.gd": {
    sites: 1,
    owner: "world.gd Flood, session-lived and reconfigured per stage",
  },
  "src/world/map_gorge.gd": {
    sites: 1,
    owner: "landmark under its stage geometry root, kept across stage changes",
  },
  "src/world/map_reach.gd": {
    sites: 1,
    owner: "landmark under its stage geometry root, kept across stage changes",
  },
  "src/world/terrain.gd": { sites: 1, owner: "the world sun, session-lived" },
  "src/world/camp_lamps.gd": {
    sites: 2,
    owner: "Camp's places under the camp hub's root, session-lived and hidden outside the walk",
  },
  "src/presentation/title_view.gd": {
    sites: 1,
    owner: "the sun over the title's view of Camp, in the title stage's own world, session-lived",
  },
  "src/presentation/arena_bowl_lighting.gd": {
    sites: 1,
    owner:
      "BrindlePour and BrindleThroat under ctx.root, session-lived and darkened on closure or exit",
  },
  "src/presentation/arena_waking_dress.gd": {
    sites: 4,
    owner:
      "WakingLightPool under ctx.root, session-lived; lent to the arena and floors, darkened and returned before exit or drop",
  },
  "src/presentation/park_scenes.gd": {
    sites: 1,
    owner:
      "session-lived SceneLampPool under park_props; darkened and hidden on reset, never freed with a stage-freed scene node",
  },
};

const LIGHT_NEW = "Light3D.new(";
const lightNew = /\b(?:Omni|Spot|Directional)Light3D\.new\(/;

export function lintL6(file, rel, text, owners = LIGHT_OWNERS) {
  if (!text.includes(LIGHT_NEW)) return [];
  const sites = codeLines(text).filter((line) => lightNew.test(line.raw));
  if (sites.length === 0) return [];
  const listed = owners[rel];
  if (listed === undefined) {
    return sites.map((line) =>
      finding(
        "L6",
        file,
        line.number,
        "runtime Light3D in a file LIGHT_OWNERS does not list; a light freed with a stage-freed node crashes Forward+, so glow on the node's own mesh or list an owner that outlives the stage",
      ),
    );
  }
  if (sites.length !== listed.sites) {
    return sites.map((line) =>
      finding(
        "L6",
        file,
        line.number,
        `${sites.length} runtime Light3D sites, LIGHT_OWNERS lists ${listed.sites}; classify the new light's owner`,
      ),
    );
  }
  return [];
}

export function lintL6Owners(counts, relative, owners = LIGHT_OWNERS) {
  return Object.keys(owners)
    .filter((rel) => !counts.has(rel))
    .map((rel) =>
      finding(
        "L6",
        `${relative}/${rel}`,
        1,
        "LIGHT_OWNERS lists a file with no runtime Light3D: remove the entry",
      ),
    );
}

export const SIM_READS = {
  "src/presentation/great_fight.gd": {
    sites: 1,
    why: "the updraft and the floor that lifts a pressed ball are rules of the fight, asked at the tick",
  },
  "src/presentation/audio.gd": {
    sites: 1,
    why: "the landing-sound guard repeats the director's own clearance check, so it asks about the same ball the director does",
  },
  "src/presentation/hero_assets.gd": {
    sites: 1,
    why: "the Warden's lens asks its Sight, which answers with the last seen place while the ball is cloaked and has no drawn place",
  },
  "src/presentation/reward_ceremony.gd": {
    sites: 1,
    why: "calm() decides whether a ceremony may stop the world: a rule read against threats and enemies at the tick",
  },
};

const tickGuard = /has_method\(\s*["']ball_position["']\s*\)/g;
const tickRead = /\bball_position\b|\b(?:active_)?body\(\)\s*\.\s*global_(?:position|transform)\b/g;

export function lintL8(file, rel, text, allowed = SIM_READS) {
  if (!/^src\/(?:presentation|ui)\//.test(rel)) return [];
  if (!allowed[rel] && text.search(tickRead) < 0) return [];
  const reads = codeLines(text).flatMap((line) =>
    (line.raw.replace(tickGuard, "").match(tickRead) ?? []).map(() => line),
  );
  const listed = allowed[rel]?.sites ?? 0;
  if (reads.length === listed) return [];
  if (reads.length === 0)
    return [
      finding(
        "L8",
        file,
        1,
        "SIM_READS lists a file with no tick read of the ball left: remove the entry",
      ),
    ];
  const message =
    listed === 0
      ? "drawing code reads the ball's place at the physics tick (ball_position(), or the body's global_position); read shown_position(), where the ball is drawn this frame"
      : `${reads.length} tick reads of the ball, SIM_READS lists ${listed}; a new read takes shown_position()`;
  return reads.map((line) => finding("L8", file, line.number, message));
}

const ownPlace =
  /(?<![\w.])(?:\w+\s*\.\s*)*_?player\s*\.\s*(?:global_position|global_transform|position)\b/;
const placeGuard = /has_method\(\s*["'](?:ball_position|shown_position)["']\s*\)/;
const playerArgExpr =
  /^(?:\(\s*)?(?:[A-Za-z_]\w*\s*\.\s*)*_?player(?:\s+as\s+[A-Za-z_]\w*)?(?:\s*\))?$/;

function splitTopLevelCommas(raw) {
  const parts = [];
  let depth = 0;
  let start = 0;
  for (let i = 0; i < raw.length; i++) {
    const ch = raw[i];
    if (ch === "(" || ch === "[" || ch === "{") depth++;
    else if (ch === ")" || ch === "]" || ch === "}") depth = Math.max(0, depth - 1);
    else if (ch === "," && depth === 0) {
      parts.push(raw.slice(start, i));
      start = i + 1;
    }
  }
  const tail = raw.slice(start);
  if (tail.trim() || parts.length > 0) parts.push(tail);
  return parts;
}

function parseCallArgsAt(text, openParenIdx) {
  let depth = 1;
  let argStart = openParenIdx + 1;
  const args = [];
  for (let i = openParenIdx + 1; i < text.length && depth > 0; i++) {
    const ch = text[i];
    if (ch === "(" || ch === "[" || ch === "{") {
      depth++;
    } else if (ch === ")" || ch === "]" || ch === "}") {
      depth--;
      if (depth === 0) {
        const piece = text.slice(argStart, i);
        if (piece.trim() || args.length > 0) args.push(piece);
      }
    } else if (ch === "," && depth === 1) {
      args.push(text.slice(argStart, i));
      argStart = i + 1;
    }
  }
  return args;
}

const placeReadOf =
  /(?<![\w.])([A-Za-z_]\w*)(?=\s*\.\s*(?:global_position|global_transform|position)\b)/g;
const placeRead = /\.\s*(?:global_position|global_transform|position)\b/;

const depthOf = (line) => {
  let depth = 0;
  while (line.charCodeAt(depth) === 9 || line.charCodeAt(depth) === 32) depth += 1;
  return depth;
};

function findUnsafePlaceHelpers(maskedLines) {
  const helpers = new Map();
  const read = new Set(
    Array.from(maskedLines.join("\n").matchAll(placeReadOf), (match) => match[1]),
  );
  const fnHeader = /^([ \t]*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(([^)]*)\)(.*)$/;
  for (let i = 0; i < maskedLines.length; i++) {
    if (!maskedLines[i].includes("func")) continue;
    const match = maskedLines[i].match(fnHeader);
    if (!match) continue;
    const indent = match[1].length;
    const fnName = match[2];
    const params = splitTopLevelCommas(match[3]).map((part) => {
      const m = part.trim().match(/^([A-Za-z_]\w*)/);
      return m ? m[1] : "";
    });
    if (!params.some((param) => read.has(param))) continue;
    const bodyLines = [];
    const colonIdx = match[4].indexOf(":");
    if (colonIdx !== -1 && match[4].slice(colonIdx + 1).trim()) {
      bodyLines.push(match[4].slice(colonIdx + 1));
    }
    for (let j = i + 1; j < maskedLines.length; j++) {
      const raw = maskedLines[j];
      const lineIndent = depthOf(raw);
      if (lineIndent === raw.length || !raw.trim()) continue;
      if (lineIndent <= indent) break;
      bodyLines.push(raw);
    }
    const body = bodyLines.join("\n");
    if (!placeRead.test(body)) continue;
    const unsafeIndices = [];
    for (let idx = 0; idx < params.length; idx++) {
      const param = params[idx];
      if (!param) continue;
      const readRe = new RegExp(
        `(?<![\\w.])${param}\\s*\\.\\s*(?:global_position|global_transform|position)\\b`,
      );
      if (!readRe.test(body)) continue;
      const safeRe = new RegExp(
        `(?<![\\w.])${param}\\s*\\.\\s*(?:shown_position|ball_position)\\s*\\(|(?<![\\w.])${param}\\s*\\.\\s*has_method\\s*\\(\\s*["'](?:shown_position|ball_position)["']\\s*\\)`,
      );
      if (safeRe.test(body)) continue;
      unsafeIndices.push({ idx, param });
    }
    if (unsafeIndices.length > 0) helpers.set(fnName, unsafeIndices);
  }
  return helpers;
}

// quirk: an export skips every assert, and its folders list imported files as NAME.import and packed ones as NAME.remap.
// quirk: these files list only .json, a folder of the player's, or the music.
export const FOLDER_READERS = [
  "src/core/content_registry.gd",
  "src/core/scrapbook_store.gd",
  "src/game.gd",
  "src/presentation/music_credit.gd",
  "src/presentation/park_assets.gd",
  "src/world/pockets/pocket_library.gd",
];
const debugOnly =
  /\b(?:OS\.is_debug_build\(\)|EngineDebugger\b|OS\.has_feature\(\s*["'](?:debug|release|template)\w*["'])/;
const folderRead = /\bDirAccess\.(?:open|get_files_at|get_directories_at)\(/;
const assertWork =
  /(?:\.|\b)(?:connect|append|append_array|assign|clear|emit|erase|insert|_?load\w*|make_dir\w*|merge|pop_\w+|push_\w+|remove\w*|resize|save\w*|set|start|store_\w+|add_\w+|set_\w+)\s*\(/;

function assertsAt(masked) {
  return [...masked.matchAll(/\bassert\s*\(/g)].map(({ index, 0: call }) => {
    let end = index + call.length;
    for (let open = 1; end < masked.length && open > 0; end++)
      open += masked[end] === "(" ? 1 : masked[end] === ")" ? -1 : 0;
    const line = masked.slice(0, index).split("\n").length;
    return { line, inside: masked.slice(index + call.length, end) };
  });
}

export function lintExportOnly(file, rel, text) {
  if (!rel.startsWith("src/") || rel.startsWith("src/dev/")) return [];
  if (!/assert|DirAccess|is_debug_build|has_feature|EngineDebugger/.test(text)) return [];
  const masked = maskGdStringsAndComments(text);
  const raw = text.split("\n");
  const working = new Set(
    assertsAt(masked)
      .filter(({ inside }) => assertWork.test(inside))
      .map(({ line }) => line),
  );
  return masked.split("\n").flatMap((line, i) => {
    const said = [];
    if (working.has(i + 1))
      said.push("an exported game skips the whole assert: do the work before it");
    if (
      debugOnly.test(line.includes("has_feature") ? raw[i] : line) &&
      rel !== "src/core/game_events.gd"
    )
      said.push("this runs only in a debug build, so the player's game does something else");
    if (folderRead.test(line) && !FOLDER_READERS.includes(rel))
      said.push(
        "an exported game's folders list NAME.import and NAME.remap: use ResourceLoader.list_directory, or add the file to FOLDER_READERS when it lists only .json or user://",
      );
    return said.map((message) => finding("export-only", file, i + 1, message));
  });
}

export function lintL9(file, text, rel = "") {
  const results = (text.includes("player") && placeRead.test(text) ? codeLines(text) : [])
    .filter(
      (line) =>
        line.raw.includes("player") &&
        placeRead.test(line.raw) &&
        ownPlace.test(line.raw) &&
        !placeGuard.test(line.raw),
    )
    .map((line) =>
      finding(
        "L9",
        file,
        line.number,
        "the player node never leaves the origin: ask ball_position() for a rule or shown_position() for a picture, not the node's own place",
      ),
    );
  const checkHelpers =
    /^src\/(?:ui|presentation)\//.test(rel) ||
    (!rel && /(?:^|\/)src\/(?:ui|presentation)\//.test(file));
  if (!checkHelpers || !placeRead.test(text)) return results;

  const masked = maskGdStringsAndComments(text);
  const maskedLines = masked.split("\n");
  const helpers = findUnsafePlaceHelpers(maskedLines);
  if (helpers.size === 0) return results;

  const flaggedLines = new Set(results.map((r) => r.line));
  for (const [fnName, unsafeParams] of helpers) {
    const callRe = new RegExp(`(?:(?<![\\w.])|\\bself\\s*\\.\\s*)${fnName}\\s*\\(`, "g");
    const defRe = new RegExp(`(?:static\\s+)?func\\s+${fnName}\\s*\\(`);
    for (let i = 0; i < maskedLines.length; i++) {
      const line = maskedLines[i];
      if (!line.includes(fnName) || defRe.test(line)) continue;
      callRe.lastIndex = 0;
      let match;
      while ((match = callRe.exec(line)) !== null) {
        const openIdx = match.index + match[0].length - 1;
        const args = parseCallArgsAt(line, openIdx);
        for (const { idx, param } of unsafeParams) {
          const arg = (args[idx] ?? "").trim();
          if (!arg || !playerArgExpr.test(arg)) continue;
          const lineNum = i + 1;
          if (flaggedLines.has(lineNum)) continue;
          flaggedLines.add(lineNum);
          results.push(
            finding(
              "L9",
              file,
              lineNum,
              `helper ${fnName}() reads ${param}.position/global_position on a player argument: the player node never leaves the origin; read shown_position() or ball_position() instead`,
            ),
          );
        }
      }
    }
  }
  return results;
}

export const HAND_MOVED = {
  "src/combat/kest_kit.gd": {
    sites: 1,
    why: "an ultimate's flight leg ends exactly on its mark and the next leg leaves from there with the kit, the chain and the speed intact, which a reset would clear",
  },
};

const handMove =
  /\b(?:(?:active_|_ball_)?body\(\)|_rigid)\s*\.\s*(?:(?:global_)?(?:position|transform)\b(?:\s*\.\s*\w+)*\s*[-+*/]?=(?!=)|(?:set_(?:global_)?(?:position|transform)|global_translate|translate)\s*\()/g;

export function lintL10(file, rel, text, allowed = HAND_MOVED) {
  if (!allowed[rel] && text.search(handMove) < 0) return [];
  const writes = codeLines(text).flatMap((line) =>
    (line.raw.match(handMove) ?? []).map(() => line),
  );
  const listed = allowed[rel]?.sites ?? 0;
  if (writes.length === listed) return [];
  if (writes.length === 0)
    return [
      finding(
        "L10",
        file,
        1,
        "HAND_MOVED lists a file that no longer moves the ball's body by hand: remove the entry",
      ),
    ];
  const message =
    listed === 0
      ? "the ball's body is moved by hand: PlayerBall.reset_to(point, velocity) places it in one call and it reads at the new spot at once"
      : `${writes.length} writes to the ball's body, HAND_MOVED lists ${listed}; a placement takes reset_to(point, velocity)`;
  return writes.map((line) => finding("L10", file, line.number, message));
}

export const ID_COMPARE_OWNERS = new Set([
  "src/core/class_def.gd",
  "src/core/park_defs.gd",
  "src/core/alpha_defs.gd",
  "src/core/stage_defs.gd",
  "src/core/slice_defs.gd",
]);

export const CANONICAL_IDS = [
  "park_dam",
  "park_flume",
  "park_pit",
  "park_sinkhole",
  "park_islands",
  "park_crown",
  "spillway",
  "reach",
  "dig",
  "dig_deep",
  "highdraft",
  "highdraft_crown",
  "pylon_engineer",
  "runner_gunner",
  "demolitions_caster",
  "tarn",
  "tally",
  "remembered_cannon",
  "line_splicer",
];

export const ID_COMPARE_LEGACY = {
  "src/boss/mind.gd": { sites: 1, why: "pre-MG-16 pilot branch" },
  "src/combat/combat.gd": { sites: 8, why: "pre-MG-16 pilot branches" },
  "src/combat/kest_kit.gd": { sites: 1, why: "pre-MG-16 pilot branch" },
  "src/combat/rivet_kit.gd": { sites: 1, why: "pre-MG-16 pilot branch" },
  "src/combat/tarn_claw.gd": { sites: 1, why: "pre-MG-16 pilot branch" },
  "src/core/pilot_story.gd": {
    sites: 7,
    why: "pre-MG-16 pilot story branches",
  },
  "src/movement/player_ball.gd": {
    sites: 4,
    why: "pre-MG-16 pilot/map branches",
  },
  "src/presentation/audio.gd": { sites: 1, why: "pre-MG-16 park prefix check" },
  "src/presentation/dig_scenery.gd": {
    sites: 3,
    why: "pre-MG-16 dig map checks",
  },
  "src/presentation/grapple_rig.gd": {
    sites: 2,
    why: "pre-MG-16 pilot match arms",
  },
  "src/presentation/hero_assets.gd": { sites: 1, why: "pre-MG-16 pilot check" },
  "src/presentation/park_props.gd": {
    sites: 1,
    why: "pre-MG-16 park prefix check",
  },
  "src/presentation/quiet_gun.gd": { sites: 1, why: "pre-MG-16 pilot check" },
  "src/presentation/sfx_bank.gd": {
    sites: 3,
    why: "pre-MG-16 map check and pilot match arms",
  },
  "src/presentation/world_look.gd": {
    sites: 1,
    why: "pre-MG-16 park prefix check",
  },
  "src/ui/class_preview.gd": { sites: 10, why: "pre-MG-16 pilot match arms" },
  "src/ui/ending_sequence.gd": {
    sites: 2,
    why: "pre-MG-16 pilot branch for the quiet gun and park prefix check for the picture order",
  },
  "src/world/director.gd": { sites: 2, why: "pre-MG-16 park prefix checks" },
  "src/world/terrain.gd": { sites: 2, why: "pre-MG-16 park prefix checks" },
};

export const ID_FAMILY_PREFIXES = ["park_"];

const escapeRe = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

function extractBalancedBlock(text, headerRe) {
  const match = text.match(headerRe);
  if (!match) return "";
  const start = match.index + match[0].length - 1;
  const open = text[start];
  const close = open === "[" ? "]" : "}";
  let depth = 0;
  let quote = null;
  for (let i = start; i < text.length; i++) {
    const ch = text[i];
    if (quote) {
      if (ch === "\\") i++;
      else if (ch === quote) quote = null;
    } else if (ch === '"' || ch === "'") {
      quote = ch;
    } else if (ch === "#") {
      while (i < text.length && text[i] !== "\n") i++;
    } else if (ch === open) {
      depth++;
    } else if (ch === close) {
      depth--;
      if (depth === 0) return text.slice(start, i + 1);
    }
  }
  return "";
}

export function parseCanonicalIds({ parkDefs = "", alphaDefs = "", classDef = "" }) {
  const ids = [];
  const parkBlock = extractBalancedBlock(parkDefs, /^const\s+PARKS\b[^=\n]*=\s*\[/m);
  for (const match of parkBlock.matchAll(/"map"\s*:\s*"([^"]+)"/g)) ids.push(match[1]);
  const alphaBlock = extractBalancedBlock(alphaDefs, /^const\s+DEFS\b[^=\n]*=\s*\[/m);
  for (const match of alphaBlock.matchAll(/"map"\s*:\s*"([^"]+)"/g)) ids.push(match[1]);
  for (const match of classDef.matchAll(/\bmake\s*\(\s*\{[^}]*"id"\s*:\s*"([^"]+)"/g))
    ids.push(match[1]);
  return [...new Set(ids)];
}

export function loadCanonicalIds(sketchDir) {
  const parkPath = path.join(sketchDir, "src", "core", "park_defs.gd");
  const alphaPath = path.join(sketchDir, "src", "core", "alpha_defs.gd");
  const classPath = path.join(sketchDir, "src", "core", "class_def.gd");
  const parsed = parseCanonicalIds({
    parkDefs: existsSync(parkPath) ? readFileSync(parkPath, "utf8") : "",
    alphaDefs: existsSync(alphaPath) ? readFileSync(alphaPath, "utf8") : "",
    classDef: existsSync(classPath) ? readFileSync(classPath, "utf8") : "",
  });
  if (parsed.length === 0) {
    throw new Error(
      "sketch-lint: parsed 0 canonical IDs from park_defs.gd / alpha_defs.gd / class_def.gd; L11 cannot check ID branches",
    );
  }
  return parsed;
}

const l11MatcherCache = new Map();

function l11Matchers(canonicalIds = CANONICAL_IDS) {
  const key = canonicalIds.join("\u0000");
  let cached = l11MatcherCache.get(key);
  if (cached) return cached;
  const idAlternation = canonicalIds.map(escapeRe).join("|");
  const idLiteral = `(?:&|StringName\\(\\s*)?["'](?:${idAlternation})["']`;
  const prefixAlternation = [...canonicalIds, ...ID_FAMILY_PREFIXES].map(escapeRe).join("|");
  cached = {
    rawIdCompare: new RegExp(
      `(?:==|!=)\\s*${idLiteral}|${idLiteral}\\s*\\)?\\s*(?:==|!=)|\\bin\\s*\\[[^\\]]*${idLiteral}`,
    ),
    rawIdPrefix: new RegExp(`\\.begins_with\\(\\s*&?["'](?:${prefixAlternation})["']\\s*\\)`),
    rawIdPattern: new RegExp(idLiteral),
  };
  l11MatcherCache.set(key, cached);
  return cached;
}

const matchOpen = /^match\s.+:\s*(?:#.*)?$/;

function armPatterns(code) {
  let quote = null;
  let depth = 0;
  for (let i = 0; i < code.length; i++) {
    const ch = code[i];
    if (quote) {
      if (ch === "\\") i++;
      else if (ch === quote) quote = null;
    } else if (ch === '"' || ch === "'") quote = ch;
    else if (ch === "#") return null;
    else if ("([{".includes(ch)) depth++;
    else if (")]}".includes(ch)) depth--;
    else if (ch === ":" && depth === 0) return code.slice(0, i);
  }
  return null;
}

export function idMatchArms(text, rawIdPattern = l11Matchers().rawIdPattern) {
  const arms = new Set();
  const open = [];
  for (const line of codeLines(text)) {
    if (line.code === "") continue;
    const indent = line.raw.length - line.raw.trimStart().length;
    while (open.length > 0 && indent <= open.at(-1).indent) open.pop();
    const block = open.at(-1);
    if (block) {
      block.arm ??= indent;
      const patterns = indent === block.arm ? armPatterns(line.code) : null;
      if (patterns !== null && rawIdPattern.test(patterns)) arms.add(line.number);
    }
    if (matchOpen.test(line.code)) open.push({ indent, arm: null });
  }
  return arms;
}

export function lintL11(
  file,
  rel,
  text,
  allowed = ID_COMPARE_LEGACY,
  owners = ID_COMPARE_OWNERS,
  canonicalIds = CANONICAL_IDS,
) {
  if (owners.has(rel) || rel.startsWith("src/dev/")) return [];
  const { rawIdCompare, rawIdPrefix, rawIdPattern } = l11Matchers(canonicalIds);
  if (!allowed[rel] && !rawIdPattern.test(text) && !rawIdPrefix.test(text)) return [];
  const arms = idMatchArms(text, rawIdPattern);
  const sites = codeLines(text).filter(
    (line) => rawIdCompare.test(line.raw) || rawIdPrefix.test(line.raw) || arms.has(line.number),
  );
  const listed = allowed[rel]?.sites ?? 0;
  if (sites.length === listed) return [];
  if (sites.length === 0) {
    return [
      finding(
        "L11",
        file,
        1,
        "ID_COMPARE_LEGACY lists a file with no raw map/pilot ID comparison left: remove the entry",
      ),
    ];
  }
  const message =
    listed === 0
      ? "raw map or pilot ID branch (string or StringName compare, match arm, or begins_with) outside owning table (MG-16); query the owning def/capability instead of branching on ID strings"
      : `${sites.length} raw map/pilot ID branches, ID_COMPARE_LEGACY lists ${listed}; move branching to owning table fields (MG-16)`;
  return sites.map((line) => finding("L11", file, line.number, message));
}

export function applyBaseline(findings, baseline, exists) {
  const kept = [];
  const offending = new Map();
  const counted = new Map();
  for (const item of findings) {
    if (item.unconditional) {
      kept.push(item);
      continue;
    }
    if (COUNT_BASELINED_RULES.includes(item.rule)) {
      const key = `${item.rule} ${item.path}`;
      if (!counted.has(key)) counted.set(key, []);
      counted.get(key).push(item);
      continue;
    }
    const listed = baseline[item.rule] ?? [];
    if (LIST_BASELINED_RULES.includes(item.rule) && listed.includes(item.path)) {
      offending.set(`${item.rule} ${item.path}`, true);
    } else {
      kept.push(item);
    }
  }
  for (const rule of LIST_BASELINED_RULES) {
    for (const file of baseline[rule] ?? []) {
      if (offending.has(`${rule} ${file}`)) continue;
      const missingNote = ARCH_LIST_RULES.includes(rule)
        ? ""
        : exists(file)
          ? ""
          : " (file is gone)";
      kept.push(
        finding(
          "BASELINE",
          file,
          1,
          `${rule} no longer offends${missingNote}: remove from baseline`,
        ),
      );
    }
  }
  for (const rule of COUNT_BASELINED_RULES) {
    const listed = baseline[rule] ?? {};
    for (const [key, items] of counted) {
      if (!key.startsWith(`${rule} `)) continue;
      const allowed = listed[items[0].path] ?? 0;
      if (items.length > allowed) {
        kept.push(
          ...items.map((item) => ({
            ...item,
            message: `${item.message}${allowed > 0 ? ` (${items.length} in this file, baseline ${allowed})` : ""}`,
          })),
        );
      }
    }
    for (const [file, allowed] of Object.entries(listed)) {
      const now = counted.get(`${rule} ${file}`)?.length ?? 0;
      if (now === 0)
        kept.push(
          finding(
            "BASELINE",
            file,
            1,
            `${rule} no longer offends${exists(file) ? "" : " (file is gone)"}: remove from baseline`,
          ),
        );
      else if (now < allowed)
        kept.push(
          finding(
            "BASELINE",
            file,
            1,
            `${rule} fell to ${now} from ${allowed}: lower the baseline to ${now}`,
          ),
        );
    }
  }
  return kept;
}

export function baselineFrom(findings) {
  const baseline = {};
  for (const rule of LIST_BASELINED_RULES) {
    baseline[rule] = [
      ...new Set(
        findings
          .filter((item) => item.rule === rule && !item.unconditional)
          .map((item) => item.path),
      ),
    ].sort();
  }
  for (const rule of COUNT_BASELINED_RULES) {
    const counts = {};
    for (const item of findings.filter((entry) => entry.rule === rule && !entry.unconditional))
      counts[item.path] = (counts[item.path] ?? 0) + 1;
    baseline[rule] = Object.fromEntries(
      Object.entries(counts).sort(([a], [b]) => a.localeCompare(b)),
    );
  }
  return baseline;
}

export function syncBaseline(findings, currentBaseline) {
  const fresh = baselineFrom(findings);
  const violations = [];
  const next = {};
  let lowered = 0;
  let removed = 0;

  for (const item of findings) {
    if (
      item.unconditional ||
      (!LIST_BASELINED_RULES.includes(item.rule) && !COUNT_BASELINED_RULES.includes(item.rule))
    ) {
      violations.push(item);
    }
  }

  for (const rule of BASELINED_RULES) {
    const oldSet = new Set(currentBaseline[rule] ?? []);
    const keptPaths = [];
    for (const file of fresh[rule]) {
      if (!oldSet.has(file)) {
        violations.push(...findings.filter((item) => item.rule === rule && item.path === file));
      } else {
        keptPaths.push(file);
      }
    }
    for (const oldFile of oldSet) {
      if (!fresh[rule].includes(oldFile)) removed += 1;
    }
    next[rule] = keptPaths.sort();
  }

  for (const rule of ARCH_LIST_RULES) {
    const oldList = currentBaseline[rule] ?? [];
    const oldSet = new Set(oldList);
    const nextList = [];
    for (const sccKey of fresh[rule]) {
      if (oldSet.has(sccKey)) {
        nextList.push(sccKey);
      } else if (isSccSubsetOfAny(sccKey, oldList)) {
        nextList.push(sccKey);
        lowered += 1;
      } else {
        violations.push(...findings.filter((item) => item.rule === rule && item.path === sccKey));
      }
    }
    for (const oldKey of oldList) {
      if (!fresh[rule].includes(oldKey)) removed += 1;
    }
    next[rule] = nextList.sort();
  }

  for (const rule of COUNT_BASELINED_RULES) {
    const oldCounts = currentBaseline[rule] ?? {};
    const freshCounts = fresh[rule] ?? {};
    const updated = {};
    for (const [file, now] of Object.entries(freshCounts)) {
      const allowed = oldCounts[file] ?? 0;
      if (now > allowed) {
        violations.push(
          ...findings
            .filter((item) => item.rule === rule && !item.unconditional && item.path === file)
            .map((item) => ({
              ...item,
              message: `${item.message}${allowed > 0 ? ` (${now} in this file, baseline ${allowed})` : ""}`,
            })),
        );
      } else {
        updated[file] = now;
        if (now < allowed) lowered += 1;
      }
    }
    for (const file of Object.keys(oldCounts)) {
      if (!(file in freshCounts)) removed += 1;
    }
    next[rule] = Object.fromEntries(Object.entries(updated).sort(([a], [b]) => a.localeCompare(b)));
  }

  return {
    ok: violations.length === 0,
    violations,
    baseline: violations.length === 0 ? next : currentBaseline,
    lowered,
    removed,
  };
}

const SKIP_MODEL_CHECK = "--skip-model-check";
const SKIP_UNUSED = "--skip-unused-names";
// quirk: on a machine with two cores the whole lint takes too long for one line of the lint job. The first call reads
// quirk: half of it and judges nothing, the second reads the rest, joins both and judges everything at once.
const FIRST_HALF = "--first-half";
const SECOND_HALF = "--second-half";
const MODEL_CHECK_SKIPPED =
  "models: NOT CHECKED here (--skip-model-check), nor the texture import settings (L31) of files that are not checked out; a missing file is looked up in git. The push hook and sketch:fast check them all";

export function parseLintArgs(argv) {
  const options = {
    sketch: null,
    writeBaseline: false,
    syncBaseline: false,
    skipModelCheck: false,
    skipUnused: false,
    firstHalf: null,
    secondHalf: null,
    fresh: false,
  };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--sketch" && argv[i + 1]) options.sketch = argv[++i];
    else if (argv[i] === "--write-baseline") options.writeBaseline = true;
    else if (argv[i] === "--sync-baseline" || argv[i] === "--update-arch-baseline")
      options.syncBaseline = true;
    else if (argv[i] === SKIP_MODEL_CHECK) options.skipModelCheck = true;
    else if (argv[i] === SKIP_UNUSED) options.skipUnused = true;
    else if (argv[i] === FIRST_HALF || argv[i] === SECOND_HALF) {
      const key = argv[i] === FIRST_HALF ? "firstHalf" : "secondHalf";
      options[key] = argv[++i];
      if (!options[key] || options[key].startsWith("--"))
        throw new Error("sketch-lint: a half needs the name of its file");
    } else if (argv[i] === "--fresh") options.fresh = true;
  }
  return options;
}

export const FAULT_SWITCHES = {
  _reel_plant: {
    home: "src/boss/boss.gd",
    why: "brindle_reel_test stops or unbraces the reel to prove each guard holds the fight",
  },
  lead_plant: {
    home: "src/combat/pack_pressure.gd",
    why: "boss_lead_line_test leads every ball or none to prove the lead rule is what spares a turning ball",
  },
  test_pad_scale: {
    home: "src/combat/warning_bound.gd",
    why: "warning_bound_containment_test shrinks a ground pad to watch the containment check fail",
  },
  test_skip_hazard_merge: {
    home: "src/combat/warning_bound.gd",
    why: "warning_bound_park_ground_test skips the merge to prove it is what holds hazards on real ground",
  },
  _test_pending: {
    home: "src/core/cosmetics.gd",
    why: "the customize tests name extra pending art to reach the pending paths while the list is empty",
  },
  test_no_warn: {
    home: "src/world/contraptions.gd",
    why: "works_surge_test fires a surge with no warning to fail the warning predicate",
  },
  plant_ignore_lines: {
    home: "src/world/park/footings.gd",
    why: "park_flume_piers_test casts a sole on a ridden line to prove the footing check sees it",
  },
  keep_one_placement: {
    home: "src/combat/terrain_faces.gd",
    why: "rivet_warm_hitch_test restores the old one-build keying to prove the warm-up hitch fix",
  },
};

const collectionWrite =
  "append|append_array|push_back|push_front|insert|erase|clear|assign|resize|merge|fill|pop_back|pop_front|pop_at|remove_at|sort|reverse|shuffle";
const faultReset = /^(?:static\s+)?func\s+reset_for_tests\s*\(/;
const topLevel = /^(?:static\s+)?(?:func|var|const|class|signal|enum)\b|^@/;

const faultSubscript = "(?:\\s*\\[(?:[^\\[\\]]|\\[[^\\[\\]]*\\])*\\])*";

const faultWriteCache = new Map();

function faultWrite(name) {
  let re = faultWriteCache.get(name);
  if (!re) {
    re = new RegExp(
      `(?<!\\w)${name}\\b${faultSubscript}\\s*(?:[-+*/%]?=(?!=)|\\.\\s*(?:${collectionWrite})\\s*\\()|\\bset(?:_deferred|_indexed)?\\(\\s*&?["']${name}["']`,
    );
    faultWriteCache.set(name, re);
  }
  return re;
}

const anyOf = new Map();

function namedIn(text, names) {
  const key = names.join("|");
  if (!key) return [];
  if (!anyOf.has(key)) anyOf.set(key, new RegExp(key));
  return anyOf.get(key).test(text) ? names.filter((name) => text.includes(name)) : [];
}

export function lintL12f(file, rel, text, switches = FAULT_SWITCHES) {
  const out = [];
  const names = Object.keys(switches);
  const activeNames = namedIn(text, names);
  if (activeNames.length > 0) {
    let resetting = false;
    for (const line of codeLines(text)) {
      if (line.raw.length > 0 && !/^\s/.test(line.raw) && topLevel.test(line.raw))
        resetting = faultReset.test(line.raw);
      for (const name of activeNames) {
        if (!line.raw.includes(name) || !faultWrite(name).test(line.raw)) continue;
        if (resetting && switches[name].home === rel) continue;
        out.push(
          finding(
            "L12f",
            file,
            line.number,
            `game code writes the fault switch ${name}; only a test or a tool may set it, and ${switches[name].home} clears it in reset_for_tests()`,
            { unconditional: true },
          ),
        );
      }
    }
  }
  for (const name of names) {
    if (switches[name].home !== rel) continue;
    const declared = new RegExp(`^(?:static\\s+)?var\\s+${name}\\b`, "m");
    if (!declared.test(text))
      out.push(
        finding(
          "L12f",
          file,
          1,
          `FAULT_SWITCHES lists ${name}, which this file no longer declares: remove the entry`,
          { unconditional: true },
        ),
      );
  }
  return out;
}

const displayNameRead = /\bDisplayServer\s*\.\s*get_name\s*\(/;

export function lintL13(file, rel, text) {
  if (rel === "src/core/app_shell.gd" || !text.includes("DisplayServer")) return [];
  return codeLines(text)
    .filter((line) => displayNameRead.test(line.raw))
    .map((line) =>
      finding(
        "L13",
        file,
        line.number,
        "raw DisplayServer.get_name() read; call AppShell.headless() (src/core/app_shell.gd) instead",
      ),
    );
}

const CROWD_BASE = "src/combat/enemy.gd";
const STEP_READ = String.raw`(?:[\w.]+\.)?get_physics_process_delta_time\(\)`;
const ENGINE_STEPS = new Set(["_notification", "_physics_process"]);

function crowdScripts(files) {
  const byRel = new Map(files.map((file) => [file.rel, file]));
  const reaches = (rel, seen) => {
    if (rel === CROWD_BASE) return true;
    const base = byRel.get(rel)?.text.match(/^extends\s+"res:\/\/([^"]+\.gd)"/m)?.[1];
    return Boolean(base) && !seen.has(base) && reaches(base, seen.add(rel));
  };
  return files.filter((file) => file.rel.startsWith("src/combat/") && reaches(file.rel, new Set()));
}

function functionBodies(text) {
  const bodies = new Map();
  let body = null;
  text.split("\n").forEach((raw, index) => {
    const code = stripGdLineComment(raw).trimEnd();
    const name = code.match(/^(?:static\s+)?func\s+(\w+)/)?.[1];
    if (name) bodies.set(name, (body = []));
    else if (/^\S/.test(code)) body = null;
    else if (body && code) body.push({ code, number: index + 1 });
  });
  return bodies;
}

function drawingFunctions(bodies) {
  const drawing = new Set([...bodies.keys()].filter((name) => name.startsWith("_pose")));
  const callers = (name) => {
    const use = new RegExp(String.raw`(?:(?<![\w.])|\bself\.)${name}\b`);
    return [...bodies.keys()].filter(
      (other) => other !== name && bodies.get(other).some((line) => use.test(line.code)),
    );
  };
  for (let grew = true; grew;) {
    grew = false;
    for (const name of bodies.keys()) {
      if (drawing.has(name)) continue;
      const from = callers(name);
      if (from.length && from.every((other) => drawing.has(other))) {
        drawing.add(name);
        grew = true;
      }
    }
  }
  return drawing;
}

function countsByStep(code, locals) {
  if (!/[+-]/.test(code)) return false;
  const span = `(?:${[STEP_READ, ...[...locals].map((name) => String.raw`(?<![\w.])${name}\b`)].join("|")})`;
  // quirk: Divided by the step, a push becomes the force of one step.
  const line = code.replace(
    new RegExp(String.raw`/\s*(?:maxf\(\s*)?${span}(?:\s*,[^()]*\))?`, "g"),
    "/ 1",
  );
  const added = line.match(/(?<![\w.])[\w.]+\s*[+-]=(.*)$/);
  if (added) return new RegExp(span).test(added[1]);
  const set = line.match(/^\s*([\w.]+)\s*=(?!=)(.*)$/);
  if (!set) return false;
  const own = String.raw`(?<![\w.])${set[1].replaceAll(".", "\\.")}\b`;
  const times = String.raw`(?:[\w.]+\s*\*\s*)?`;
  return new RegExp(
    String.raw`${own}\s*[+-]\s*${times}${span}|${span}(?:\s*\*\s*[\w.]+)?\s*\+\s*${own}`,
  ).test(set[2]);
}

// quirk: A machine in a crowd decides only every few steps and gets the whole span as `delta`. A clock counted by
// quirk: get_physics_process_delta_time() on that path takes the whole span for one step, and runs that much too slowly.
export function lintL82(files) {
  const local = new RegExp(
    String.raw`^\s*(?:var\s+)?(\w+)\s*(?::\s*float\s*)?:?=\s*(?:(?:maxf|minf)\(\s*)?${STEP_READ}(?:\s*,.*\))?\s*$`,
  );
  return crowdScripts(files).flatMap((file) => {
    if (!file.text.includes("get_physics_process_delta_time")) return [];
    const bodies = functionBodies(file.text);
    const drawing = drawingFunctions(bodies);
    const found = [];
    for (const [name, body] of bodies) {
      if (drawing.has(name) || ENGINE_STEPS.has(name)) continue;
      const locals = new Set();
      for (const { code, number } of body) {
        const read = code.match(local);
        if (read) locals.add(read[1]);
        else if (countsByStep(code, locals))
          found.push(
            finding(
              "L82",
              file.path,
              number,
              `${name}() counts time by one physics step, but in a crowd one decision spans many; count the delta the decision was given`,
            ),
          );
      }
    }
    return found;
  });
}

export const L14_STATIC_VAR_BASELINE = new Set([
  "src/boss/arena.gd:_ahead_bowl",
  "src/boss/arena.gd:_looks_warm",
  "src/boss/boss.gd:_pickup_materials",
  "src/boss/boss.gd:_pickup_mesh",
  "src/boss/requisition.gd:_ahead",
  "src/boss/requisition.gd:_ahead_reads",
  "src/boss/requisition.gd:_dressing",
  "src/build/crafted_ball_gear.gd:_mesh_cache",
  "src/combat/ballast_heavy.gd:_shared",
  "src/combat/bolts.gd:_outline_shader",
  "src/combat/combat.gd:_arc_mark_mesh",
  "src/combat/combat.gd:_exposure_material",
  "src/combat/combat.gd:_exposure_mesh",
  "src/combat/enemy.gd:_ring_out_kept",
  "src/combat/gap_net.gd:_shared",
  "src/combat/hooker.gd:_shared",
  "src/combat/hooker.gd:_warned_asset",
  "src/combat/jolt_layer.gd:_shared",
  "src/combat/lamp_swarm.gd:_painted",
  "src/combat/lamp_swarm.gd:_shared",
  "src/combat/lamp_swarm.gd:_warned_asset",
  "src/combat/lobber.gd:_shared",
  "src/combat/miniboss.gd:_asset_warned",
  "src/combat/miniboss.gd:_hazard_stripe",
  "src/combat/miniboss.gd:_shared",
  "src/combat/monster_heft.gd:_doc",
  "src/combat/netcaster.gd:_net_shader",
  "src/combat/plated_brute.gd:_mask",
  "src/combat/plated_brute.gd:_shared",
  "src/combat/plated_brute.gd:_warned_asset",
  "src/combat/rivet_kit.gd:_cap_unit",
  "src/combat/rivet_kit.gd:_strip_unit",
  "src/combat/rogue.gd:_model_warned",
  "src/combat/roster.gd:ROWS",
  "src/combat/roster.gd:SPECIALS",
  "src/combat/roster_dig.gd:_shared_capsule",
  "src/combat/splitter.gd:_parts",
  "src/combat/swarm_remnant.gd:_asset_warned",
  "src/combat/swarm_remnant.gd:_hazard_stripe",
  "src/combat/swarm_remnant.gd:_shared",
  "src/combat/threat_grammar.gd:_stripes",
  "src/combat/vault.gd:_asset_warned",
  "src/combat/vault.gd:_shared",
  "src/combat/warden_look.gd:_seam_shader",
  "src/combat/warden_reactor.gd:_sheet_shader",
  "src/core/ability_state.gd:KEYS",
  "src/core/build_stamp.gd:_stamp",
  "src/core/content_registry.gd:_pass",
  "src/core/content_registry.gd:_pass_depth",
  "src/core/layered_textures.gd:_lock",
  "src/core/own_jobs.gd:_lock",
  "src/core/shift_variants.gd:_forced",
  "src/core/thread_guard.gd:_lock",
  "src/core/trees/cannon.gd:NODES_WORLD_ONE",
  "src/core/trees/kest.gd:NODES_WORLD_ONE",
  "src/core/trees/rivet.gd:NODES_WORLD_ONE",
  "src/core/trees/sable.gd:NODES_WORLD_ONE",
  "src/core/trees/tally.gd:NODES_WORLD_ONE",
  "src/core/trees/tarn.gd:NODES_WORLD_ONE",
  "src/presentation/ace_sequencer.gd:_kept_lock",
  "src/presentation/ambient_life.gd:_painted",
  "src/presentation/arena_bowl_dress.gd:_ahead",
  "src/presentation/arena_bowl_dress.gd:_reading",
  "src/presentation/arena_mind_dress.gd:_kit_ahead",
  "src/presentation/arena_mind_dress.gd:_panorama_out",
  "src/presentation/arena_mind_dress.gd:_panorama_task",
  "src/presentation/bake_look.gd:_lift",
  "src/presentation/bake_look.gd:_ramp",
  "src/presentation/bake_look.gd:_twins",
  "src/presentation/ball_looks.gd:CUTAWAY_SHADER",
  "src/presentation/ball_looks.gd:_canopy_material",
  "src/presentation/ball_looks.gd:_enamels",
  "src/presentation/ball_looks.gd:_inside",
  "src/presentation/ball_looks.gd:_platings",
  "src/presentation/ball_looks.gd:_shaders",
  "src/presentation/codex_style.gd:_icons",
  "src/presentation/companion_body.gd:_painted_materials",
  "src/presentation/companion_body.gd:_warned_empty_mesh",
  "src/presentation/craft/craft_lookdev.gd:_cache",
  "src/presentation/craft/craft_lookdev.gd:_unmasked_cache",
  "src/presentation/crew_lamp_field.gd:_lens",
  "src/presentation/deck_fx.gd:_cache",
  "src/presentation/deck_fx.gd:_notch_sos",
  "src/presentation/deck_fx.gd:_snare_bp_sos",
  "src/presentation/deck_fx.gd:_viking_click_hp_sos",
  "src/presentation/density.gd:_live",
  "src/presentation/density.gd:last_published",
  "src/presentation/enemy_motion.gd:_enemy_script",
  "src/presentation/enemy_motion.gd:motion_scale",
  "src/presentation/foley_audio.gd:_streams",
  "src/presentation/fx_library.gd:_meshes",
  "src/presentation/fx_library.gd:_shaders",
  "src/presentation/graphics_preset.gd:_target_server_active",
  "src/presentation/harpoon_physics_rig.gd:_body_mesh",
  "src/presentation/harpoon_physics_rig.gd:_cable_ink_mat",
  "src/presentation/harpoon_physics_rig.gd:_core_mesh",
  "src/presentation/harpoon_physics_rig.gd:_ink_mat",
  "src/presentation/harpoon_physics_rig.gd:_jaw_mesh",
  "src/presentation/harpoon_physics_rig.gd:_metal_mat",
  "src/presentation/harpoon_physics_rig.gd:_spool_mat",
  "src/presentation/harpoon_physics_rig.gd:_spool_mesh",
  "src/presentation/highdraft_finishes.gd:_pieces",
  "src/presentation/highdraft_finishes.gd:_warned_aerial",
  "src/presentation/highdraft_fx.gd:MOTE_COUNTS",
  "src/presentation/highdraft_fx.gd:STREAK_COUNTS",
  "src/presentation/highdraft_fx.gd:preferred",
  "src/presentation/ink_outline.gd:_shaders",
  "src/presentation/jolt_layer_audio.gd:_streams",
  "src/presentation/landmark_proxy.gd:_materials",
  "src/presentation/music_engine.gd:_park_tasks",
  "src/presentation/music_engine.gd:_park_warm",
  "src/presentation/music_engine.gd:_park_warm_lock",
  "src/presentation/music_engine.gd:_rest_lock",
  "src/presentation/music_engine.gd:_stinger_tasks",
  "src/presentation/park_props.gd:_cache_owner",
  "src/presentation/park_props.gd:_far_sources",
  "src/presentation/park_props.gd:_material",
  "src/presentation/park_props.gd:_meshes",
  "src/presentation/park_props.gd:_stand_ins_lock",
  "src/presentation/pilot_antics.gd:reduced_motion",
  "src/presentation/recipe_props.gd:_pieces",
  "src/presentation/set_dressing.gd:_broken_rock",
  "src/presentation/set_dressing.gd:_route_warned",
  "src/presentation/sfx_bank.gd:_cache_lock",
  "src/presentation/sfx_bank.gd:_lock",
  "src/presentation/site_markers.gd:_materials",
  "src/presentation/site_markers.gd:_meshes",
  "src/presentation/spillway_scenery.gd:_prop_shaders",
  "src/presentation/spillway_scenery.gd:_prop_warnings",
  "src/presentation/spillway_scenery.gd:flow_scale",
  "src/presentation/synth.gd:_lock",
  "src/presentation/synth.gd:_notes",
  "src/presentation/synth.gd:score_step",
  "src/presentation/title_intro_player.gd:_finishes",
  "src/presentation/tune_moments.gd:_available",
  "src/presentation/weapon_rig_fx.gd:_mesh_cache",
  "src/presentation/work_machines.gd:_painted",
  "src/presentation/work_machines.gd:_rows",
  "src/presentation/work_machines.gd:_scenes",
  "src/presentation/world_fx/world_fx.gd:preferred",
  "src/presentation/world_fx/world_fx_word.gd:_hushed",
  "src/presentation/world_fx/world_fx_word.gd:_live",
  "src/ui/ability_bar.gd:reduced_motion",
  "src/ui/aim_reticle.gd:reduced_motion",
  "src/ui/boss_plate.gd:reduced_motion",
  "src/ui/caller_tile.gd:reduced_motion",
  "src/ui/class_card.gd:reduced_motion",
  "src/ui/field_notes.gd:CONTROLS",
  "src/ui/icons.gd:_cache",
  "src/ui/icons.gd:_from_file",
  "src/ui/moss_bubble.gd:reduced_motion",
  "src/ui/radio_dial.gd:_fits",
  "src/ui/reward_view.gd:reduced_motion",
  "src/ui/wordmark.gd:_texture",
  "src/world/activities.gd:_find_wet",
  "src/world/activities.gd:_interior_block",
  "src/world/activities.gd:_parts",
  "src/world/activities.gd:_shared_graphs",
  "src/world/activities.gd:_wall",
  "src/world/activity_view.gd:_shared",
  "src/world/director.gd:_parks",
  "src/world/events/natural.gd:_marks_job",
  "src/world/events/natural.gd:_plans",
  "src/world/park/park_recipes.gd:_anchor_fit",
  "src/world/park/park_recipes.gd:_anchor_fit_lock",
  "src/world/park/park_recipes.gd:_anchor_fit_read",
  "src/world/park/park_recipes.gd:_anchor_hull_lock",
  "src/world/park/park_recipes.gd:_anchor_hulls",
  "src/world/park/park_recipes.gd:_anchor_meshes",
  "src/world/park/park_recipes.gd:_budgets",
  "src/world/park/park_recipes.gd:_ends",
  "src/world/park/park_recipes.gd:_origins_lock",
  "src/world/park/park_recipes.gd:_tiles",
  "src/world/park/park_schema.gd:_checking",
  "src/world/park/park_schema.gd:_registry_ids",
  "src/world/park/park_schema.gd:_registry_lock",
  "src/world/park/park_schema.gd:_registry_read",
  "src/world/park/park_terrain.gd:_patch_noise",
  "src/world/park/regions.gd:_maps",
  "src/world/radio_cache.gd:_parts",
]);

const staticVarDecl = /^static\s+var\s+([A-Za-z_]\w*)\b/;
const gdFuncDecl = /^(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(/;
const resetFuncName = /^_?reset/i;

export function parseBatchDriverRefs(text) {
  return new Set([...text.matchAll(/res:\/\/(src\/[^"']+\.gd)/g)].map((match) => match[1]));
}

export function parseBatchDriverVars(text) {
  const aliases = new Map();
  for (const match of text.matchAll(
    /\bconst\s+([A-Za-z_]\w*)\s*:?=\s*preload\(\s*"res:\/\/(src\/[^"']+\.gd)"\s*\)/g,
  )) {
    aliases.set(match[1], match[2]);
  }
  const direct = new Set();
  for (const [alias, rel] of aliases) {
    for (const match of text.matchAll(new RegExp(`\\b${alias}\\.([A-Za-z_]\\w*)\\b`, "g"))) {
      direct.add(`${rel}:${match[1]}`);
    }
  }
  return direct;
}

function resetMethodText(text) {
  let inReset = false;
  const kept = [];
  for (const raw of text.split("\n")) {
    const code = stripGdLineComment(raw);
    const fn = code.match(gdFuncDecl);
    if (fn) {
      inReset = resetFuncName.test(fn[1]);
      continue;
    }
    if (/^\S/.test(code) && code.trim()) inReset = false;
    if (inReset) kept.push(code);
  }
  return kept.join("\n");
}

export function lintL14(
  file,
  rel,
  text,
  driverRefs,
  baseline = L14_STATIC_VAR_BASELINE,
  driverVars = new Set(),
) {
  const prefix = `${rel}:`;
  const listedForFile = [];
  for (const key of baseline) {
    if (key.startsWith(prefix)) listedForFile.push(key);
  }
  const hasStaticVar = text.includes("static") && /\bstatic\s+var\b/.test(text);
  if (!hasStaticVar && listedForFile.length === 0) return [];
  const registered = driverRefs.has(rel);
  const resetBody = registered ? resetMethodText(text) : "";
  const unresetInFile = new Set();
  const out = [];
  if (hasStaticVar) {
    for (const line of codeLines(text)) {
      const match = line.code.match(staticVarDecl);
      if (!match) continue;
      const varName = match[1];
      const key = `${rel}:${varName}`;
      const clearedInReset =
        registered &&
        (driverVars.has(key) ||
          new RegExp(`\\b${varName}\\b\\s*(?:=|\\.clear\\(|\\.erase\\()`).test(resetBody));
      if (clearedInReset) continue;
      unresetInFile.add(key);
      if (baseline.has(key)) continue;
      out.push(
        finding(
          "L14",
          file,
          line.number,
          `mutable static var ${varName} is not reset per-variable: register ${rel} in sketches/core-loop/tools/test_batch_driver.gd _reset() and clear ${varName} in the script's reset method`,
        ),
      );
    }
  }
  for (const key of listedForFile) {
    if (!unresetInFile.has(key)) {
      out.push(
        finding(
          "L14",
          file,
          1,
          `L14_STATIC_VAR_BASELINE lists ${key} which is no longer an unreset static var: remove the entry`,
        ),
      );
    }
  }
  return out;
}

export function lintL14Baseline(seenSrcRels, relative, baseline = L14_STATIC_VAR_BASELINE) {
  const out = [];
  for (const key of baseline) {
    const rel = key.split(":")[0];
    if (!seenSrcRels.has(rel)) {
      out.push(
        finding(
          "L14",
          `${relative}/${rel}`,
          1,
          `L14_STATIC_VAR_BASELINE lists ${key} whose file is gone: remove the entry`,
        ),
      );
    }
  }
  return out;
}

export const L15_HZ_BASELINE = {
  "tests/active_torch_test.gd": 2,
  "tests/activities_camp_test.gd": 1,
  "tests/activity_signpost_test.gd": 1,
  "tests/audio_momentum_test.gd": 1,
  "tests/body_run_warning_test.gd": 5,
  "tests/boss_brindle_read_test.gd": 1,
  "tests/boss_bughunt_test.gd": 1,
  "tests/boss_charge_tear_test.gd": 1,
  "tests/boss_fixwave_test.gd": 1,
  "tests/boss_flow_test.gd": 1,
  "tests/boss_lead_line_test.gd": 1,
  "tests/boss_posture_test.gd": 1,
  "tests/boss_scaling_test.gd": 1,
  "tests/boss_spill_cogs_test.gd": 1,
  "tests/boss_telegraph_test.gd": 1,
  "tests/bot_brindle_rings_test.gd": 1,
  "tests/bot_cadence_band_test.gd": 1,
  "tests/bot_chain_hand_test.gd": 10,
  "tests/bot_hands_flag_test.gd": 2,
  "tests/bot_relay_stake_test.gd": 4,
  "tests/bot_run_end_test.gd": 3,
  "tests/bot_skill_bar_test.gd": 1,
  "tests/brindle_beats_test.gd": 1,
  "tests/brindle_death_test.gd": 1,
  "tests/brindle_fall_place_test.gd": 1,
  "tests/brindle_held_bank_test.gd": 1,
  "tests/brindle_phase_preview_test.gd": 1,
  "tests/brindle_reel_test.gd": 1,
  "tests/build_behaviour_test.gd": 1,
  "tests/camera_aim_rest_test.gd": 1,
  "tests/camera_glance_test.gd": 1,
  "tests/camera_tight_test.gd": 1,
  "tests/camp_skee_test.gd": 1,
  "tests/cannon_ultimate_test.gd": 1,
  "tests/cast_motion_test.gd": 1,
  "tests/challenge_dials_brindle_test.gd": 2,
  "tests/challenge_dials_stage_test.gd": 1,
  "tests/challenge_dials_warden_test.gd": 1,
  "tests/chaser_lobber_plated_brute_hooker_secondary_test.gd": 1,
  "tests/combat_bolt_test.gd": 3,
  "tests/combat_codex_test.gd": 2,
  "tests/combat_seams_test.gd": 1,
  "tests/companion_drivers_test.gd": 1,
  "tests/dam_gates_test.gd": 1,
  "tests/damage_numbers_test.gd": 1,
  "tests/danger_read_grammar_test.gd": 1,
  "tests/destructibles_hooks_test.gd": 2,
  "tests/destructibles_test.gd": 1,
  "tests/device_caps_test.gd": 1,
  "tests/dig_combat_test.gd": 1,
  "tests/dig_fx_test.gd": 1,
  "tests/director_stage_packs_test.gd": 1,
  "tests/discovery_skill_bar_test.gd": 1,
  "tests/dress_arb_yard_test.gd": 3,
  "tests/dress_bosses_wiring_test.gd": 1,
  "tests/durability_test.gd": 6,
  "tests/eject_mark_test.gd": 1,
  "tests/elite_affix_test.gd": 2,
  "tests/enemies_bughunt_test.gd": 2,
  "tests/enemy_axis_errors_test.gd": 1,
  "tests/enemy_clips_test.gd": 7,
  "tests/enemy_counters_test.gd": 1,
  "tests/enemy_gait_test.gd": 2,
  "tests/enemy_linker_test.gd": 1,
  "tests/enemy_tenacity_test.gd": 1,
  "tests/entrance_closeup_test.gd": 1,
  "tests/exp04_grapple_sling_test.gd": 1,
  "tests/fight_phases_test.gd": 1,
  "tests/flume_side_spots_test.gd": 3,
  "tests/grapple_muts_test.gd": 1,
  "tests/hazard_land_test.gd": 1,
  "tests/hero_assets_missing_glb_test.gd": 5,
  "tests/highdraft_combat_test.gd": 1,
  "tests/highdraft_fx_test.gd": 5,
  "tests/horde_correctness_regression_test.gd": 6,
  "tests/impact_families_test.gd": 3,
  "tests/int_arena_standdown_test.gd": 2,
  "tests/jolt_layer_test.gd": 1,
  "tests/jukebox_tunes_test.gd": 1,
  "tests/kest_kit_test.gd": 2,
  "tests/kest_set_piece_test.gd": 1,
  "tests/landing_owner_test.gd": 3,
  "tests/lenticular_items_test.gd": 1,
  "tests/line_skill_hook_test.gd": 1,
  "tests/look_frames_test.gd": 2,
  "tests/matchup_lab_driver_test.gd": 1,
  "tests/moment_voices_test.gd": 1,
  "tests/music_params_trace_game_test.gd": 2,
  "tests/pack_pressure_test.gd": 10,
  "tests/pack_stagger_test.gd": 1,
  "tests/pack_telegraph_record_test.gd": 1,
  "tests/park_recipes_tunnels_test.gd": 1,
  "tests/patch_relics_test.gd": 1,
  "tests/pilot_antics_test.gd": 1,
  "tests/pocket_entry_test.gd": 1,
  "tests/pocket_kinds_test.gd": 1,
  "tests/reach_secret_test.gd": 1,
  "tests/regen_rolling_test.gd": 1,
  "tests/rivet_kit_test.gd": 1,
  "tests/sable_bot_hands_test.gd": 1,
  "tests/sable_kit_test.gd": 1,
  "tests/shot_bits_live_test.gd": 2,
  "tests/sim_elements_chains_test.gd": 1,
  "tests/sitting_world_end_test.gd": 1,
  "tests/skill_bar_select_test.gd": 1,
  "tests/spillway_fx_test.gd": 1,
  "tests/spillway_roster_test.gd": 1,
  "tests/spine_warden_gate_test.gd": 1,
  "tests/stage_terrain_events_test.gd": 1,
  "tests/stage_transitions_test.gd": 1,
  "tests/stand_crew_test.gd": 4,
  "tests/step5_enemy_boss_craft_test.gd": 6,
  "tests/tally_set_piece_test.gd": 1,
  "tests/tarn_claw_drag_test.gd": 1,
  "tests/telegraph_timing_mind_test.gd": 1,
  "tests/telegraph_timing_pack_test.gd": 1,
  "tests/telegraph_timing_swarm_test.gd": 1,
  "tests/threat_grammar_test.gd": 1,
  "tests/threat_sites_test.gd": 1,
  "tests/tree_bot_test.gd": 2,
  "tests/ui_edge_marker_pocket_test.gd": 1,
  "tests/ui_objective_board_test.gd": 1,
  "tests/ultimate_set_piece_test.gd": 1,
  "tests/w1_stall_replay_test.gd": 1,
  "tests/w2_w3_kishotenketsu_test.gd": 2,
  "tests/w45_combat_formal_fixes_test.gd": 3,
  "tests/w45_evolutions_test.gd": 1,
  "tests/w45_exploration_test.gd": 3,
  "tests/w45_neon_hardening_test.gd": 1,
  "tests/w45_plate_seat_test.gd": 1,
  "tests/w45_tarn_relics_test.gd": 1,
  "tests/w45_visual_flair_test.gd": 1,
  "tests/w47_h1_heroes_test.gd": 1,
  "tests/w47_h2_heroes_test.gd": 1,
  "tests/w50_isaac_relics_test.gd": 1,
  "tests/waking_mind_phase_preview_test.gd": 1,
  "tests/wall_grip_test.gd": 4,
  "tests/warden_counter_pulse_test.gd": 1,
  "tests/warden_meltdown_slag_test.gd": 1,
  "tests/warden_mind_test.gd": 1,
  "tests/warden_variants_test.gd": 1,
  "tests/weapon_cadence_test.gd": 2,
  "tests/weapon_driver_test.gd": 1,
  "tests/works_surge_test.gd": 1,
  "tests/world_one_mass_s_test.gd": 2,
  "tests/world_one_stree_test.gd": 1,
};

const physicsTestSignal = /\b(?:physics_frame|_physics_process)\b/;
const hardcodedHz = /\b1\.0\s*\/\s*(?:60|90|120)(?:\.0)?\b|\*\s*(?:60|90|120)\.0\b/g;
const anyHardcodedHz = new RegExp(hardcodedHz.source);

export function lintL15(file, rel, text, baseline = L15_HZ_BASELINE) {
  const listed = baseline[rel] ?? 0;
  if ((!anyHardcodedHz.test(text) || !physicsTestSignal.test(text)) && listed === 0) return [];
  const lines = codeLines(text);
  const isPhysics = lines.some((line) => physicsTestSignal.test(line.raw));
  const sites = isPhysics
    ? lines.flatMap((line) =>
        (stripGdLineComment(line.raw).match(hardcodedHz) ?? []).map(() => line),
      )
    : [];
  if (sites.length === listed) return [];
  if (sites.length < listed) {
    const message =
      sites.length === 0
        ? "L15_HZ_BASELINE lists a file with no hardcoded 60/90/120 Hz physics frame literal left: remove the entry"
        : `hardcoded 60/90/120 Hz physics frame literals fell to ${sites.length} from ${listed}: lower L15_HZ_BASELINE to ${sites.length}`;
    return [finding("L15", file, 1, message)];
  }
  const message =
    listed === 0
      ? "hardcoded 60/90/120 Hz physics frame literal in a physics test; derive ticks from Engine.physics_ticks_per_second instead"
      : `${sites.length} hardcoded 60/90/120 Hz physics frame literals, L15_HZ_BASELINE allows ${listed}; derive ticks from Engine.physics_ticks_per_second instead`;
  return sites.map((line) => finding("L15", file, line.number, message));
}

export function lintL15Baseline(seenTestRels, relative, baseline = L15_HZ_BASELINE) {
  return Object.keys(baseline)
    .filter((rel) => !seenTestRels.has(rel))
    .map((rel) =>
      finding(
        "L15",
        `${relative}/${rel}`,
        1,
        "L15_HZ_BASELINE lists a test file that is gone: remove the entry",
      ),
    );
}

const L15_SRC_HZ_BASELINE = {
  "src/boss/boss.gd": 1,
  "src/build/part_flight.gd": 1,
  "src/combat/warden_islands.gd": 1,
  "src/presentation/ball_break.gd": 1,
  "src/presentation/carried_thing.gd": 1,
  "src/presentation/juice.gd": 1,
  "src/presentation/work_machines.gd": 1,
  "src/presentation/world_fx/world_fx.gd": 2,
  "src/world/activities.gd": 1,
  "src/world/destructibles.gd": 2,
  "src/world/pit_props.gd": 2,
  "src/world/scene_set.gd": 1,
};
const hardcodedSrcHz =
  /\b1(?:\.0)?\s*\/\s*(?:60|90|120)(?:\.0)?\b|\b(?:delta|dt)\s*\*\s*(?:60|90|120)(?:\.0)?\b|\b(?:60|90|120)(?:\.0)?\s*\*\s*(?:delta|dt)\b/g;
const anyHardcodedSrcHz = new RegExp(hardcodedSrcHz.source);
const rateSpeedArgRe = /\b(?:move_toward|limit_length)\s*\([^)\n]*$/;

function isDirectPowSecondArg(prefix) {
  let i = prefix.length - 1;
  while (i >= 0 && (prefix[i] === " " || prefix[i] === "\t")) i--;
  if (i < 0 || prefix[i] !== ",") return false;
  const commaIdx = i;
  let depth = 0;
  let openIdx = -1;
  for (i = commaIdx - 1; i >= 0; i--) {
    const ch = prefix[i];
    if (ch === ")" || ch === "]" || ch === "}") depth++;
    else if (ch === "(" || ch === "[" || ch === "{") {
      if (depth > 0) depth--;
      else if (ch === "(") {
        openIdx = i;
        break;
      } else return false;
    } else if (depth === 0 && ch === ",") {
      return false;
    }
  }
  if (openIdx < 0) return false;
  if (!prefix.slice(openIdx + 1, commaIdx).trim()) return false;
  const beforeOpen = prefix.slice(0, openIdx).trimEnd();
  if (!beforeOpen.endsWith("pow")) return false;
  const beforePow = beforeOpen.slice(0, -3);
  if (beforePow.length > 0 && /\w/.test(beforePow[beforePow.length - 1])) return false;
  if (beforePow.trimEnd().endsWith(".")) return false;
  return true;
}

export function lintL15Src(file, rel, text, baseline = L15_SRC_HZ_BASELINE) {
  const listed = baseline[rel] ?? 0;
  if (!anyHardcodedSrcHz.test(text) && listed === 0) return [];
  const maskedLines = maskGdStringsAndComments(text).split("\n");
  const sites = [];
  for (let i = 0; i < maskedLines.length; i++) {
    const ln = maskedLines[i];
    hardcodedSrcHz.lastIndex = 0;
    let m;
    while ((m = hardcodedSrcHz.exec(ln)) !== null) {
      if (/^(?:60|90|120)/.test(m[0]) && rateSpeedArgRe.test(ln.slice(0, m.index))) continue;
      if (
        /\b(?:delta|dt)\b/.test(m[0]) &&
        isDirectPowSecondArg(ln.slice(0, m.index)) &&
        /^\s*\)/.test(ln.slice(m.index + m[0].length))
      )
        continue;
      sites.push(i + 1);
    }
  }
  if (sites.length === listed) return [];
  if (sites.length < listed) {
    const message =
      sites.length === 0
        ? "L15_SRC_HZ_BASELINE lists a src file with no hardcoded 60/90/120 Hz tick literal left: remove the entry"
        : `hardcoded 60/90/120 Hz tick literals in src fell to ${sites.length} from ${listed}: lower L15_SRC_HZ_BASELINE to ${sites.length}`;
    return [finding("L15", file, 1, message)];
  }
  const message =
    listed === 0
      ? "hardcoded 60/90/120 Hz tick literal in src/; derive step from Engine.physics_ticks_per_second instead"
      : `${sites.length} hardcoded 60/90/120 Hz tick literals in src/, L15_SRC_HZ_BASELINE allows ${listed}; derive step from Engine.physics_ticks_per_second instead`;
  return sites.map((lineNum) => finding("L15", file, lineNum, message));
}

export function lintL15SrcBaseline(seenSrcRels, relative, baseline = L15_SRC_HZ_BASELINE) {
  return Object.keys(baseline)
    .filter((rel) => !seenSrcRels.has(rel))
    .map((rel) =>
      finding(
        "L15",
        `${relative}/${rel}`,
        1,
        "L15_SRC_HZ_BASELINE lists a src file that is gone: remove the entry",
      ),
    );
}

const directSrcSha = /FileAccess\.get_sha256\s*\([^)\n]*["']res:\/\/src\//;
const readsSrcString = /FileAccess\.get_file_as_string\s*\([^)\n]*(?:["']res:\/\/src\/|\bSOURCE\b)/;
const preloadLine = /^(?:const|var)\s+\w+\s*:?=\s*preload\(/;
const srcGdConst = /["']res:\/\/src\/[^"'\n]+\.gd["']/;
const sha256TextCall = /\.sha256_text\s*\(/;
const sourceSliceHashCall =
  /\b(?:source|src|logic|body|body_source|tail|text)\s*\.\s*(?:sha256|md5)_text\s*\(|\b(?:get_slice|substr|_source_function|_mechanic_source)\s*\([^)\n]*\)\s*(?:\.[^.\n]+)*\.(?:sha256|md5)_text\s*\(/;
const L16_MESSAGE =
  "source-text SHA-pinning of res://src/ in tests creates hidden diff coupling; assert behavioral invariants instead";

export function lintL16(file, text) {
  if (!text.includes("get_sha256") && !text.includes("get_file_as_string")) return [];
  const lines = codeLines(text);
  const results = [];
  const seenLines = new Set();
  for (const line of lines) {
    if (directSrcSha.test(line.raw)) {
      seenLines.add(line.number);
      results.push(finding("L16", file, line.number, L16_MESSAGE));
    }
  }
  const hasSrcRead =
    lines.some((line) =>
      /FileAccess\.get_file_as_string\s*\([^)\n]*["']res:\/\/src\//.test(line.raw),
    ) ||
    (lines.some((line) => readsSrcString.test(line.raw)) &&
      lines.some((line) => !preloadLine.test(line.code) && srcGdConst.test(line.raw)));
  if (hasSrcRead) {
    for (const line of lines) {
      if (seenLines.has(line.number)) continue;
      if (sha256TextCall.test(line.raw) || sourceSliceHashCall.test(line.raw)) {
        seenLines.add(line.number);
        results.push(finding("L16", file, line.number, L16_MESSAGE));
      }
    }
  }
  return results;
}

const sessionResidueComment =
  /^(?:(?:removed|deleted|dropped|stripped)\s+(?:old|legacy|former|unused|dead|previous|redundant|obsolete|the\s+old)\b|(?:removed|deleted)\b(?!\s+(?:from|by|at|on|in|when|after|before|if|while|parts?\b|items?\b|enemies\b|nodes?\b))|used\s+to\s+(?:be|do|have|call|check|live|hold|run|take|return|set|store|use|share|read|write)\b|previously\s+(?:this|it|we|held|used|called|lived|was|had)\b|formerly\s+(?:called|known|named|used|was)\b|no\s+longer\s+(?:exists?|needed|used|here|present|required)\b|replaced\s+(?:old|the\s+old|legacy|former)\b|old\s+(?:code|logic|impl|implementation|behavior|version|path|helper)\s+(?:was|removed|deleted|lived|used)\b)/i;
const L17_MESSAGE =
  "edit-watcher or session-residue comment narrates deleted or former code; describe how the code works now and keep change history in commits";

function extractGdComment(line) {
  if (!line.includes("#")) return null;
  let quote = null;
  for (let i = 0; i < line.length; i++) {
    const ch = line[i];
    if (quote) {
      if (ch === "\\") i++;
      else if (ch === quote) quote = null;
    } else if (ch === '"' || ch === "'") {
      quote = ch;
    } else if (ch === "#") {
      return {
        text: line.slice(i + 1).trim(),
        fullLine: line.slice(0, i).trim() === "",
      };
    }
  }
  return null;
}

export function lintL17(file, text) {
  if (!text.includes("#")) return [];
  const lines = text.split("\n");
  const results = [];
  let prevFullComment = null;
  for (let i = 0; i < lines.length; i++) {
    const comment = extractGdComment(lines[i]);
    if (!comment || !comment.text) {
      prevFullComment = null;
      continue;
    }
    const isWrappedContinuation =
      comment.fullLine &&
      prevFullComment !== null &&
      prevFullComment.length > 0 &&
      !/[.!?:;]$/.test(prevFullComment) &&
      /^[a-z]/.test(comment.text);
    if (!isWrappedContinuation && sessionResidueComment.test(comment.text)) {
      results.push(finding("L17", file, i + 1, L17_MESSAGE));
      prevFullComment = null;
      continue;
    }
    prevFullComment = comment.fullLine ? comment.text : null;
  }
  return results;
}

const transparencyAssign = /\.transparency\s*=[^=]/;
const materialTransparencyEnum = /BaseMaterial3D\.TRANSPARENCY_/;

export function lintL18(file, text) {
  if (!text.includes(".transparency")) return [];
  return codeLines(text)
    .filter((line) => {
      const code = stripGdLineComment(line.raw);
      return transparencyAssign.test(code) && !materialTransparencyEnum.test(code);
    })
    .map((line) =>
      finding(
        "L18",
        file,
        line.number,
        "GeometryInstance3D.transparency write triggers a Forward+ blended-pass shader compile hitch; use material/shader fade or visibility instead",
      ),
    );
}

const nodeSubclassExtends =
  /^extends\s+(?:Node(?:2D|3D)?|Control|CanvasItem|CharacterBody3D|RigidBody3D|StaticBody3D|Area3D|MeshInstance3D|Camera3D|PanelContainer|VBoxContainer|HBoxContainer|MarginContainer|ColorRect|Label|Button)\b/m;
const workerPoolTaskCall = /WorkerThreadPool\.add_(?:group_)?task\s*\(\s*([^,)]+)/;

export function lintL19(file, text) {
  if (!text.includes("WorkerThreadPool.") || !nodeSubclassExtends.test(text)) return [];
  const nonStaticMethods = new Set();
  for (const match of text.matchAll(/^func\s+([A-Za-z_]\w*)\s*\(/gm)) {
    nonStaticMethods.add(match[1]);
  }
  const results = [];
  for (const line of codeLines(text)) {
    const code = stripGdLineComment(line.raw);
    const match = code.match(workerPoolTaskCall);
    if (!match) continue;
    const arg = match[1].trim();
    const isLambda = /^func\s*\(/.test(arg);
    const isCallableSelf = /^Callable\s*\(\s*self\b/.test(arg);
    const localMethod = arg.match(/^(?:self\.)?([A-Za-z_]\w*)(?:\.bind\b|\s*$)/)?.[1];
    if (isLambda || isCallableSelf || (localMethod && nonStaticMethods.has(localMethod))) {
      results.push(
        finding(
          "L19",
          file,
          line.number,
          "WorkerThreadPool task on a Node subclass binds a non-static method or lambda capturing self, which can deadlock free(); pass a static func instead",
        ),
      );
    }
  }
  return results;
}

export function lintL21(sketchDir, relative, presets = ["Linux x64", "Linux x64 proof"]) {
  const presetPath = path.join(sketchDir, "export_presets.cfg");
  if (!existsSync(presetPath)) return [];
  const presetText = readFileSync(presetPath, "utf8");
  const results = [];
  const opened = openedFiles(sketchDir);
  for (const presetName of presets) {
    const { problems } = checkPreset({
      sketch: sketchDir,
      presetText,
      presetName,
      opened,
    });
    for (const problem of problems) {
      results.push(
        finding("L21", `${relative}/export_presets.cfg`, 1, `[${presetName}] ${problem}`),
      );
    }
  }
  return results;
}

const maskedTexts = new Map();

export function maskGdStringsAndComments(text) {
  let masked = maskedTexts.get(text);
  if (masked === undefined) {
    masked = maskText(text);
    if (maskedTexts.size >= KEPT_TEXTS) maskedTexts.clear();
    maskedTexts.set(text, masked);
  }
  return masked;
}

// quirk: a quote that never closes blanks the rest of its line.
const gdString = /(["'])((?:\\[^]|(?!\1)[^\\]|\\$)*)(\1?)/g;

function maskText(text) {
  return text
    .split("\n")
    .map((line) => {
      const code = stripGdLineComment(line);
      if (!code.includes('"') && !code.includes("'")) return code;
      return code.replace(
        gdString,
        (_string, open, inside, close) => open + "_".repeat(inside.length) + close,
      );
    })
    .join("\n");
}

export const L22_CAPTION_MIN_PX = 15;
const uiFontSizeLiteral =
  /add_theme_font_size_override\s*\([^,]+,\s*(\d+)\s*\)|(?:font_size|FONT(?:_SIZE)?)\s*:?=\s*(\d+)\b/;
const drawStringCall = /\bdraw_string(?:_outline)?\s*\(/g;

function findDrawStringFontSizeSites(text) {
  const masked = maskGdStringsAndComments(text);
  const hits = [];
  let match;
  drawStringCall.lastIndex = 0;
  while ((match = drawStringCall.exec(masked)) !== null) {
    const startIdx = match.index + match[0].length;
    let depth = 1;
    let argStart = startIdx;
    const args = [];
    for (let i = startIdx; i < masked.length && depth > 0; i++) {
      const ch = masked[i];
      if (ch === "(" || ch === "[" || ch === "{") {
        depth++;
      } else if (ch === ")" || ch === "]" || ch === "}") {
        depth--;
        if (depth === 0) args.push({ raw: masked.slice(argStart, i), start: argStart });
      } else if (ch === "," && depth === 1) {
        args.push({ raw: masked.slice(argStart, i), start: argStart });
        argStart = i + 1;
      }
    }
    if (args.length < 6) continue;
    const fontArg = args[5];
    const trimmed = fontArg.raw.trim();
    if (!/^\d+$/.test(trimmed)) continue;
    const px = Number(trimmed);
    if (px > 0 && px < L22_CAPTION_MIN_PX) {
      const leadingWs = fontArg.raw.length - fontArg.raw.trimStart().length;
      const line = masked.slice(0, fontArg.start + leadingWs).split("\n").length;
      hits.push({ line, px });
    }
  }
  return hits;
}

export function lintL22(file, rel, text) {
  if (!rel.startsWith("src/ui/") && !rel.startsWith("src/presentation/")) return [];
  const results = [];
  for (const line of uiFontSizeLiteral.test(text) ? codeLines(text) : []) {
    const code = stripGdLineComment(line.raw);
    const match = code.match(uiFontSizeLiteral);
    if (!match) continue;
    const px = Number(match[1] ?? match[2]);
    if (px > 0 && px < L22_CAPTION_MIN_PX) {
      results.push(
        finding(
          "L22",
          file,
          line.number,
          `hardcoded UI font size ${px}px is below WordBudget.CAPTION_MIN_PX (${L22_CAPTION_MIN_PX}px); use UiTokens or >= ${L22_CAPTION_MIN_PX}px`,
        ),
      );
    }
  }
  if (text.includes("draw_string")) {
    for (const site of findDrawStringFontSizeSites(text)) {
      results.push(
        finding(
          "L22",
          file,
          site.line,
          `draw_string font size ${site.px}px is below WordBudget.CAPTION_MIN_PX (${L22_CAPTION_MIN_PX}px); use UiTokens or >= ${L22_CAPTION_MIN_PX}px`,
        ),
      );
    }
  }
  return results;
}

const typedNodeParam =
  /:\s*(?:Node(?:2D|3D)?|Control|CanvasItem|MeshInstance3D|RigidBody3D|CharacterBody3D|Area3D|StaticBody3D|Camera3D|SubViewport|Window|SceneTree)\b/;

export function lintL23(file, text) {
  if (!text.includes("call_deferred")) return [];
  const typedNodeFuncs = new Set();
  for (const match of text.matchAll(/^(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(([^)]+)\)/gm)) {
    if (typedNodeParam.test(match[2])) typedNodeFuncs.add(match[1]);
  }
  if (typedNodeFuncs.size === 0) return [];
  const results = [];
  for (const line of codeLines(text)) {
    const code = stripGdLineComment(line.raw);
    if (!code.includes("call_deferred")) continue;
    for (const fn of typedNodeFuncs) {
      if (
        code.includes(fn) &&
        new RegExp(
          `call_deferred\\s*\\(\\s*["']${fn}["']|\\b${fn}\\s*\\.\\s*call_deferred\\s*\\(`,
        ).test(code)
      ) {
        results.push(
          finding(
            "L23",
            file,
            line.number,
            `call_deferred targets ${fn}() which has a typed Node parameter; untype the parameter or guard against freed objects`,
          ),
        );
      }
    }
  }
  return results;
}

const bannedNetworkClass = /\b(?:HTTPRequest|WebSocketPeer|ENetMultiplayerPeer|MultiplayerAPI)\b/;

export function lintL24(file, text) {
  if (!bannedNetworkClass.test(text)) return [];
  const results = [];
  for (const line of codeLines(text)) {
    const code = stripGdLineComment(line.raw);
    const match = code.match(bannedNetworkClass);
    if (!match) continue;
    results.push(
      finding(
        "L24",
        file,
        line.number,
        `networking class ${match[0]} is banned in sketches/core-loop/src/ (offline-only contract)`,
      ),
    );
  }
  return results;
}

const testSubclassesTest = /^\s*extends\s+["']res:\/\/tests\/[^"']+_test\.gd["']/;
const testAssertionOrVerdict =
  /\b(?:assert\s*\(|\.(?:check|eq|near|ne|gt|lt|ge|le|ok|fail|verdict|expect|assert_\w+)\s*\(|_report\s*\(|push_error\s*\(|quit\s*\(\s*(?:1\b|_?failures\b|errors\.size\s*\(|verdict\b|code\b|exit_code\b|rc\b|status\b|0\s+if\b|1\s+if\b))/;

export function lintL26(file, text) {
  if (!file.endsWith("_test.gd")) return [];
  for (const line of text.split("\n")) {
    if (/^\s*(?:#|\/\/)/.test(line)) continue;
    const code = stripGdLineComment(line);
    if (testSubclassesTest.test(code) || testAssertionOrVerdict.test(code)) return [];
  }
  return [
    finding(
      "L26",
      file,
      1,
      "test script has no assertion or verdict call; add real assertions (_t.check/_t.eq/assert/verdict) so faults cannot pass silently",
    ),
  ];
}

// quirk: a bracket may open on a later line inside another bracket, so the search crosses line ends.
const newWithoutCall = /\.new\b(?![ \t]*(?:\\?\n[ \t]*)*\()/g;
const boundToScript = [
  /\b(\w+)[ \t]*(?::[ \t]*(?:GD)?Script\b[ \t]*)?:?=[ \t]*(?:pre)?load\(/g,
  /\b(\w+)[ \t]*:[ \t]*(?:GD)?Script\b/g,
  /\b(\w+)[ \t]*:?=[^\n]*\bas[ \t]+(?:GD)?Script\b/g,
];
const boundToContainer =
  /\b(?:const|var)[ \t]+(\w+)[ \t]*(?::[ \t]*[\w[\], ]+?)?[ \t]*:?=[ \t]*(?=[[{])/g;

function closing(code, at) {
  let depth = 0;
  for (let i = at; i < code.length; i++) {
    if ("([{".includes(code[i])) depth++;
    else if (")]}".includes(code[i]) && --depth === 0) return i;
  }
  return code.length;
}

function opening(code, at) {
  let depth = 0;
  for (let i = at; i >= 0; i--) {
    if (")]}".includes(code[i])) depth++;
    else if ("([{".includes(code[i]) && --depth === 0) return i;
  }
  return 0;
}

const nameBefore = (code, at) =>
  /([\w.]*?)(\w+)[ \t]*$/.exec(code.slice(Math.max(0, at - 200), at));

export function lintL40(file, text) {
  if (text.search(newWithoutCall) < 0) return [];
  const code = maskGdStringsAndComments(text);
  const passed = [...code.matchAll(newWithoutCall)];
  if (passed.length === 0) return [];
  const scripts = new Set(
    boundToScript.flatMap((pattern) => [...code.matchAll(pattern)].map((match) => match[1])),
  );
  const containers = new Set();
  const tables = new Set();
  for (const match of code.matchAll(boundToContainer)) {
    const from = match.index + match[0].length;
    containers.add(match[1]);
    if (/\b(?:pre)?load\(/.test(code.slice(from, closing(code, from)))) tables.add(match[1]);
  }
  // quirk: A class or a preloaded script is PascalCase; an all-capitals name is data unless this file loads it.
  const namesScript = (name) =>
    scripts.has(name) || (/^[A-Z].*[a-z]/.test(name) && !containers.has(name));
  const isScript = (at) => {
    const last = code[at - 1];
    if (last === "]") return tables.has(nameBefore(code, opening(code, at - 1))?.[2]);
    if (last !== ")") return namesScript(/(\w*)$/.exec(code.slice(Math.max(0, at - 200), at))[1]);
    const open = opening(code, at - 1);
    const callee = nameBefore(code, open);
    if (callee?.[2] === "load" || callee?.[2] === "preload") return true;
    if (callee?.[2] === "get") return tables.has(callee[1].split(".").at(-2));
    return /\bas[ \t]+(?:GD)?Script[ \t]*$/.test(code.slice(open + 1, at - 1));
  };
  return passed
    .filter((match) => isScript(match.index))
    .map((match) =>
      finding(
        "L40",
        file,
        code.slice(0, match.index).split("\n").length,
        'a script\'s .new passed as a value does not compile in the exported game (the editor accepts it); write Callable(Script, "new"), because a lambda kept in a static var crashes the game when it quits',
      ),
    );
}

export const CONTACT_OWNERS = {
  "src/boss/waking.gd": {
    sites: 1,
    why: "one site only asks whether there is any contact",
  },
  "src/movement/ball_rules.gd": {
    sites: 1,
    why: "contacts reduced with deterministic _faced_first tie-break",
  },
  "src/movement/player_ball.gd": {
    sites: 1,
    why: "overlapping bodies sorted deterministically with sort_custom before iteration",
  },
  "src/movement/rigid_ball.gd": {
    sites: 7,
    why: "contacts sorted deterministically via Contact.meets_first; two sites only ask whether there is any contact; one takes the highest normal and whether any contact has friction; the touch of a large machine sorts its normals",
  },
  "src/movement/solid_watch.gd": {
    sites: 1,
    why: "maximum point speed across all contacts with a lexical diagnostic tie-break",
  },
};

const contactQuery =
  /\b(?:get_contact_count|get_colliding_bodies|get_overlapping_bodies|get_overlapping_areas)\s*\(/g;
const hasContactQuery =
  /\b(?:get_contact_count|get_colliding_bodies|get_overlapping_bodies|get_overlapping_areas)\s*\(/;

const hasContactHint = (text) =>
  /get_(?:contact_count|colliding_bodies|overlapping_(?:bodies|areas))/.test(text);

export function lintL27(file, rel, text, owners = CONTACT_OWNERS) {
  if (!hasContactHint(text)) return [];
  const sites = [];
  const lines = maskGdStringsAndComments(text).split("\n");
  for (let i = 0; i < lines.length; i++) {
    const matches = lines[i].match(contactQuery);
    if (!matches) continue;
    for (let j = 0; j < matches.length; j++) sites.push(i + 1);
  }
  if (sites.length === 0) return [];
  const listed = owners[rel];
  if (listed === undefined) {
    return sites.map((line) =>
      finding(
        "L27",
        file,
        line,
        "Jolt contact/overlap query in a file CONTACT_OWNERS does not list; sort contacts deterministically (or verify order-independence) and register the site count in CONTACT_OWNERS",
      ),
    );
  }
  if (sites.length !== listed.sites) {
    return sites.map((line) =>
      finding(
        "L27",
        file,
        line,
        `${sites.length} Jolt contact/overlap query sites, CONTACT_OWNERS lists ${listed.sites}; verify deterministic sorting and update CONTACT_OWNERS`,
      ),
    );
  }
  return [];
}

export function lintL27Owners(contactFiles, relative, owners = CONTACT_OWNERS) {
  return Object.keys(owners)
    .filter((rel) => !contactFiles.has(rel))
    .map((rel) =>
      finding(
        "L27",
        `${relative}/${rel}`,
        1,
        "CONTACT_OWNERS lists a file with no Jolt contact/overlap query: remove the entry",
      ),
    );
}

export const L28_SHOWN_POS_MOCK_BASELINE = {
  "tests/cableway_hanger_test.gd": 1,
  "tests/harpoon_prop_physics_test.gd": 1,
  "tests/line_view_test.gd": 1,
  "tests/tom2_neutral_world_life_test.gd": 1,
};

const shownPosFuncHeader = /^([ \t]*)func\s+shown_position\s*\(\s*\)\s*(?:->\s*[^:\n]+)?\s*:(.*)$/;
const aliasedPosReturn = /\breturn\s+(?:\(\s*)?(?:self\s*\.\s*)?(?:global_)?position(?:\s*\))?\s*$/;

export function lintL28(file, rel, text, baseline = L28_SHOWN_POS_MOCK_BASELINE) {
  const listed = baseline[rel] ?? 0;
  if (!text.includes("shown_position") && listed === 0) return [];
  const rawLines = text.split("\n");
  const sites = [];
  for (let i = 0; i < rawLines.length; i++) {
    const code = stripGdLineComment(rawLines[i]);
    const match = code.match(shownPosFuncHeader);
    if (!match) continue;
    const indent = match[1].length;
    const inlineBody = match[2].trim();
    if (inlineBody) {
      if (aliasedPosReturn.test(inlineBody)) sites.push(i + 1);
      continue;
    }
    for (let j = i + 1; j < rawLines.length; j++) {
      const bodyCode = stripGdLineComment(rawLines[j]);
      if (!bodyCode.trim()) continue;
      const bodyIndent = bodyCode.match(/^[ \t]*/)[0].length;
      if (bodyIndent <= indent) break;
      if (aliasedPosReturn.test(bodyCode.trim())) {
        sites.push(j + 1);
      }
    }
  }
  if (sites.length === listed) return [];
  if (sites.length < listed) {
    const message =
      sites.length === 0
        ? "L28_SHOWN_POS_MOCK_BASELINE lists a test file with no aliased shown_position() mock left: remove the entry"
        : `aliased shown_position() mocks fell to ${sites.length} from ${listed}: lower L28_SHOWN_POS_MOCK_BASELINE to ${sites.length}`;
    return [finding("L28", file, 1, message)];
  }
  const message =
    listed === 0
      ? "test mock shown_position() returns node position/global_position, hiding PlayerBall.shown_position() bugs; return an independent field instead"
      : `${sites.length} aliased shown_position() mocks, L28_SHOWN_POS_MOCK_BASELINE allows ${listed}; return an independent field instead`;
  return sites.map((line) => finding("L28", file, line, message));
}

export function lintL28Baseline(seenTestRels, relative, baseline = L28_SHOWN_POS_MOCK_BASELINE) {
  return Object.keys(baseline)
    .filter((rel) => !seenTestRels.has(rel))
    .map((rel) =>
      finding(
        "L28",
        `${relative}/${rel}`,
        1,
        "L28_SHOWN_POS_MOCK_BASELINE lists a test file that is gone: remove the entry",
      ),
    );
}

const directFlashGuardHeadRe =
  /^(?:[A-Za-z_]\w*\.)?FlashGuard\s*\.\s*(spike|info|emit|alpha|whiten)\s*\(/;
const lowEmissionLiteralRe = /^\s*(?:\(\s*)?(\d+(?:\.\d+)?)(?:\s*\))?\s*$/;
const bareIdentRe = /^[A-Za-z_]\w*$/;
const safeAttenuationIdentRe =
  /^_?(?:life|fade|alpha|tension|awake|pulse|weight|frac|ratio|progress|strength|t|u|v|w|mix|blend|factor|mask|vis|visibility)$/i;
const safeClampCallRe = /^(?:clampf|smoothstep)\s*\(/;
const safeBlendCallRe = /^(lerpf|minf|clampf)\s*\(/;
const flashGuardOnDirectPosRe =
  /^(?:[A-Za-z_]\w*\.)?FlashGuard\.on(?:\s*\(\s*\))?(?:\s*==\s*true)?$/;
const flashGuardOnDirectNegRe =
  /^(?:(?:not\s+|!\s*)(?:[A-Za-z_]\w*\.)?FlashGuard\.on(?:\s*\(\s*\))?|(?:[A-Za-z_]\w*\.)?FlashGuard\.on(?:\s*\(\s*\))?\s*==\s*false)$/;
const emissionAssignRe =
  /(?:\.emission_energy_multiplier|\[\s*&?["']emission_energy_multiplier["']\s*\]|^\s*emission_energy_multiplier)\s*([-+*/]?=)(?!=)\s*(.+)$/;
const emissionTweenRe = /\btween_property\s*\(/g;
const emissionReflectSetRe = /\.set(?:_deferred|_indexed)?\s*\(/g;
const emissionPropLiteralRe = /^&?["']:?emission_energy_multiplier["']$/;
const localVarAssignRe = /^[ \t]*var\s+([A-Za-z_]\w*)\s*(?::[^=\n]*)?=\s*(.+)$/;
const localIdentAssignRe = /^[ \t]*([A-Za-z_]\w*)\s*([-+*/]?=)(?!=)\s*(.+)$/;

function findClosingParenIndex(expr, openIdx) {
  let depth = 0;
  let quote = "";
  for (let i = openIdx; i < expr.length; i++) {
    const ch = expr[i];
    if (quote) {
      if (ch === "\\") {
        i++;
        continue;
      }
      if (ch === quote) quote = "";
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      continue;
    }
    if (ch === "(") depth++;
    else if (ch === ")") {
      depth--;
      if (depth === 0) return i;
    }
  }
  return -1;
}

function splitTopLevelTernary(expr) {
  let depth = 0;
  let quote = "";
  let ifAt = -1;
  let elseAt = -1;
  for (let i = 0; i < expr.length; i++) {
    const ch = expr[i];
    if (quote) {
      if (ch === "\\") {
        i++;
        continue;
      }
      if (ch === quote) quote = "";
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      continue;
    }
    if (ch === "(" || ch === "[" || ch === "{") {
      depth++;
      continue;
    }
    if (ch === ")" || ch === "]" || ch === "}") {
      depth--;
      continue;
    }
    if (depth !== 0) continue;
    if (ifAt < 0 && expr.startsWith(" if ", i)) {
      ifAt = i;
    } else if (ifAt >= 0 && elseAt < 0 && expr.startsWith(" else ", i)) {
      elseAt = i;
      break;
    }
  }
  if (ifAt < 0 || elseAt < 0) return null;
  return {
    whenTrue: expr.slice(0, ifAt).trim(),
    cond: expr.slice(ifAt + 4, elseAt).trim(),
    whenFalse: expr.slice(elseAt + 6).trim(),
  };
}

function stripOuterParens(expr) {
  let cur = expr.trim();
  while (cur.startsWith("(") && cur.endsWith(")")) {
    let depth = 0;
    let balanced = true;
    for (let i = 0; i < cur.length; i++) {
      if (cur[i] === "(") depth++;
      else if (cur[i] === ")") {
        depth--;
        if (depth === 0 && i < cur.length - 1) {
          balanced = false;
          break;
        }
      }
    }
    if (!balanced) break;
    cur = cur.slice(1, -1).trim();
  }
  return cur;
}

function matchDirectFlashGuardCall(expr) {
  const m = directFlashGuardHeadRe.exec(expr);
  if (!m) return null;
  const openIdx = m[0].length - 1;
  const closeIdx = findClosingParenIndex(expr, openIdx);
  if (closeIdx !== expr.length - 1) return null;
  return { method: m[1], openIdx, args: parseCallArgsAt(expr, openIdx) };
}

function splitTopLevelOps(expr) {
  const ops = [];
  const parts = [];
  let start = 0;
  let depth = 0;
  let quote = "";
  for (let i = 0; i < expr.length; i++) {
    const ch = expr[i];
    if (quote) {
      if (ch === "\\") {
        i++;
        continue;
      }
      if (ch === quote) quote = "";
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      continue;
    }
    if (ch === "(" || ch === "[" || ch === "{") {
      depth++;
      continue;
    }
    if (ch === ")" || ch === "]" || ch === "}") {
      depth = Math.max(0, depth - 1);
      continue;
    }
    if (depth === 0 && (ch === "+" || ch === "-" || ch === "*" || ch === "/")) {
      const left = expr.slice(start, i).trim();
      if (!left && (ch === "+" || ch === "-")) continue;
      parts.push(left);
      ops.push(ch);
      start = i + 1;
    }
  }
  parts.push(expr.slice(start).trim());
  return { parts, ops };
}

function parseNumericLiteral(expr) {
  if (!expr) return null;
  const m = lowEmissionLiteralRe.exec(stripOuterParens(expr));
  return m ? Number(m[1]) : null;
}

function isSafeAttenuationFactor(factor) {
  const trimmed = stripOuterParens(factor);
  if (!trimmed) return false;
  const num = lowEmissionLiteralRe.exec(trimmed);
  if (num) return Number(num[1]) <= 1.0;
  if (safeAttenuationIdentRe.test(trimmed)) return true;
  const cm = safeClampCallRe.exec(trimmed);
  if (cm) {
    const openIdx = cm[0].length - 1;
    if (findClosingParenIndex(trimmed, openIdx) === trimmed.length - 1) {
      if (trimmed.startsWith("smoothstep")) return true;
      const args = parseCallArgsAt(trimmed, openIdx);
      const lo = parseNumericLiteral(args[1]);
      const hi = parseNumericLiteral(args[2]);
      return lo !== null && lo <= 1.0 && hi !== null && hi <= 1.0;
    }
  }
  return false;
}

function isGuardedEmissionValue(rhs, localGuarded) {
  const trimmed = stripOuterParens(rhs);
  if (!trimmed) return false;
  const numMatch = trimmed.match(lowEmissionLiteralRe);
  if (numMatch) return Number(numMatch[1]) <= 1.0;
  if (bareIdentRe.test(trimmed) && localGuarded.get(trimmed) === true) return true;
  const ternary = splitTopLevelTernary(trimmed);
  if (ternary) {
    const cond = stripOuterParens(ternary.cond);
    if (flashGuardOnDirectPosRe.test(cond)) {
      return isGuardedEmissionValue(ternary.whenTrue, localGuarded);
    }
    if (flashGuardOnDirectNegRe.test(cond)) {
      return isGuardedEmissionValue(ternary.whenFalse, localGuarded);
    }
    return (
      isGuardedEmissionValue(ternary.whenTrue, localGuarded) &&
      isGuardedEmissionValue(ternary.whenFalse, localGuarded)
    );
  }
  if (matchDirectFlashGuardCall(trimmed)) return true;

  const blend = safeBlendCallRe.exec(trimmed);
  if (blend) {
    const openIdx = blend[0].length - 1;
    if (findClosingParenIndex(trimmed, openIdx) === trimmed.length - 1) {
      const args = parseCallArgsAt(trimmed, openIdx);
      if (blend[1] === "lerpf" && args.length >= 2) {
        if (
          isGuardedEmissionValue(args[0], localGuarded) &&
          isGuardedEmissionValue(args[1], localGuarded)
        ) {
          return true;
        }
        const fgB = matchDirectFlashGuardCall(stripOuterParens(args[1]));
        if (fgB && fgB.method === "spike" && fgB.args[0]?.trim() === args[0].trim()) {
          return true;
        }
        return false;
      }
      if (blend[1] === "minf" && args.length >= 2) {
        return (
          isGuardedEmissionValue(args[0], localGuarded) ||
          isGuardedEmissionValue(args[1], localGuarded)
        );
      }
      if (blend[1] === "clampf" && args.length >= 3) {
        return (
          isGuardedEmissionValue(args[1], localGuarded) &&
          (isGuardedEmissionValue(args[0], localGuarded) ||
            isGuardedEmissionValue(args[2], localGuarded))
        );
      }
    }
  }

  const { parts, ops } = splitTopLevelOps(trimmed);
  if (ops.length === 0) return false;
  if (ops.includes("+") || ops.includes("/")) return false;
  if (ops.includes("-")) {
    if (ops.length === 1 && ops[0] === "-") {
      const rhsLit = lowEmissionLiteralRe.exec(parts[1]);
      if (rhsLit && !parts[1].includes("-")) {
        return isGuardedEmissionValue(parts[0], localGuarded);
      }
    }
    return false;
  }
  let hasGuardedBase = false;
  for (const part of parts) {
    if (!hasGuardedBase && isGuardedEmissionValue(part, localGuarded)) {
      hasGuardedBase = true;
    } else if (!isSafeAttenuationFactor(part)) {
      return false;
    }
  }
  return hasGuardedBase;
}

export function lintL29(file, rel, text) {
  if (rel === "src/core/flash_guard.gd" || !text.includes("emission_energy_multiplier")) return [];
  const results = [];
  const rawLines = text.split("\n");
  const localGuarded = new Map();
  const emissionTweenVars = new Map();
  for (let i = 0; i < rawLines.length; i += 1) {
    const code = stripGdLineComment(rawLines[i]);
    if (!code.trim()) continue;
    if (/^[ \t]*(?:static\s+)?func\s+/.test(code)) {
      localGuarded.clear();
      emissionTweenVars.clear();
      continue;
    }
    const lineNum = i + 1;

    if (emissionTweenVars.size > 0 && code.includes(".as_relative(")) {
      for (const [tweenVar] of emissionTweenVars) {
        if (new RegExp(`\\b${tweenVar}\\.as_relative\\s*\\(`).test(code)) {
          results.push(
            finding(
              "L29",
              file,
              lineNum,
              "unguarded tween_property on emission_energy_multiplier; wrap the target energy in FlashGuard.spike()/emit()/info() or use <= 1.0 without .as_relative()",
              { unconditional: true },
            ),
          );
        }
      }
    }

    const varMatch = code.match(localVarAssignRe);
    if (varMatch) {
      localGuarded.set(varMatch[1], isGuardedEmissionValue(varMatch[2], localGuarded));
    } else {
      const assignVar = code.match(localIdentAssignRe);
      if (assignVar && localGuarded.has(assignVar[1])) {
        const isPlain = assignVar[2] === "=";
        const ok = isPlain
          ? localGuarded.get(assignVar[1]) && isGuardedEmissionValue(assignVar[3], localGuarded)
          : false;
        localGuarded.set(assignVar[1], ok);
      }
    }

    if (!code.includes("emission_energy_multiplier")) continue;

    const direct = code.match(emissionAssignRe);
    if (direct) {
      const isPlain = direct[1] === "=";
      if (!isPlain || !isGuardedEmissionValue(direct[2], localGuarded)) {
        results.push(
          finding(
            "L29",
            file,
            lineNum,
            "unguarded emission_energy_multiplier write outside FlashGuard; route through FlashGuard.set_emission()/spike()/emit()/info() or use a rest literal <= 1.0",
            { unconditional: true },
          ),
        );
      }
      continue;
    }

    if (code.includes("tween_property")) {
      let tweenSpan = code;
      for (let k = i; k + 1 < rawLines.length && k - i < 4; k++) {
        const curLine = stripGdLineComment(rawLines[k]).trimEnd();
        const nextLine = stripGdLineComment(rawLines[k + 1]).trim();
        if (curLine.endsWith("\\") || nextLine.startsWith(".")) {
          tweenSpan += " " + nextLine;
        } else {
          break;
        }
      }
      emissionTweenRe.lastIndex = 0;
      let match;
      while ((match = emissionTweenRe.exec(code)) !== null) {
        const openIdx = match.index + match[0].length - 1;
        const args = parseCallArgsAt(code, openIdx);
        if (args.length >= 3 && emissionPropLiteralRe.test(args[1].trim())) {
          const assignedTween = varMatch?.[1] ?? code.match(localIdentAssignRe)?.[1] ?? null;
          if (assignedTween) emissionTweenVars.set(assignedTween, lineNum);
          if (
            tweenSpan.includes(".as_relative(") ||
            !isGuardedEmissionValue(args[2], localGuarded)
          ) {
            results.push(
              finding(
                "L29",
                file,
                lineNum,
                "unguarded tween_property on emission_energy_multiplier; wrap the target energy in FlashGuard.spike()/emit()/info() or use <= 1.0 without .as_relative()",
                { unconditional: true },
              ),
            );
          }
        }
      }
    }

    if (code.includes(".set")) {
      emissionReflectSetRe.lastIndex = 0;
      let match;
      while ((match = emissionReflectSetRe.exec(code)) !== null) {
        const openIdx = match.index + match[0].length - 1;
        const args = parseCallArgsAt(code, openIdx);
        if (args.length >= 2 && emissionPropLiteralRe.test(args[0].trim())) {
          if (!isGuardedEmissionValue(args[1], localGuarded)) {
            results.push(
              finding(
                "L29",
                file,
                lineNum,
                "unguarded reflective set on emission_energy_multiplier; route through FlashGuard.set_emission()/spike()/emit()/info() or use <= 1.0",
                { unconditional: true },
              ),
            );
          }
        }
      }
    }
  }
  return results;
}

// quirk: these four millisecond stamps are diagnostics. Microseconds also measure CPU budgets.
const diagnosticTimes = new Set([
  "src/ui/screens.gd:print(ready_line(Time.get_ticks_msec()))",
  "src/presentation/launch_take.gd:shown_ms = Time.get_ticks_msec()",
  "src/presentation/audio.gd:var started := Time.get_ticks_msec()",
  'src/presentation/audio.gd:print("AUDIO_SETTLE ms=%d" % (Time.get_ticks_msec() - started))',
]);
export function lintL30(file, rel, text) {
  if (!/^src\/(presentation|ui|combat|movement|world)\//.test(rel)) return [];
  if (!text.includes("Time.get_")) return [];
  return codeLines(text)
    .filter(
      ({ code }) =>
        /Time\.(get_ticks_msec|get_unix_time_from_system)\s*\(/.test(stripGdLineComment(code)) &&
        !diagnosticTimes.has(rel + ":" + code),
    )
    .map(({ number }) =>
      finding(
        "L30",
        file,
        number,
        "wall time advances between movie inputs. Use SimClock.display_msec() for visible or audible timing",
        { unconditional: true },
      ),
    );
}

const velocitySites = new Map(
  Object.entries({
    "src/combat/combat.gd:_on_cannon_dashed": ["Piton intentionally stakes the player's dash"],
    "src/combat/combat.gd:_fire_sonic_snap_sling": ["Player-triggered sonic sling release"],
    "src/combat/consumables_runtime.gd:_step_nitro_siphon": [
      "Nitro consumable raises the speed floor",
    ],
    "src/combat/deflector.gd:_on_jumped": ["Player jumps off a deflector"],
    "src/combat/kest_kit.gd:_fly": ["Player steers Kest's flight"],
    "src/combat/kest_kit.gd:_land": ["Kest releases banked speed"],
    "src/combat/pit_jaw.gd:_fire_bench_skip_cannon": ["Bench cannon launch"],
    "src/combat/ramp_flipper.gd:_turbo_launch": ["Ramp launch"],
    "src/combat/rivet_kit.gd:on_world": ["Rivet takes a rail from the world"],
    "src/combat/rivet_kit.gd:_start_rail_ride": ["Rivet boards a rail"],
    "src/combat/rivet_kit.gd:_step_rail_grind": ["Rail grind follows its tangent"],
    "src/combat/rivet_kit.gd:_end_rail_ride": ["Rivet exits a rail"],
    "src/combat/rivet_kit.gd:_step_haul": ["Haul follows the grapple ride"],
    "src/combat/rivet_kit.gd:_end_haul": ["Haul releases the grapple"],
    "src/combat/swatter.gd:_springboard_vault": ["Swatter springboard launch"],
    "src/combat/tarn_claw.gd:trigger_beat3_lunge": ["Player starts Tarn's lunge"],
    "src/combat/tarn_claw.gd:_step_beat3_lunge": ["Lunge follows the player's aim"],
    "src/combat/ultimate.gd:_plant": ["Player plants the ultimate"],
    "src/combat/ultimate.gd:_begin_flight": ["Ultimate takes off"],
    "src/combat/ultimate.gd:_fly": ["Ultimate steers in flight"],
    "src/combat/ultimate.gd:_land": ["Ultimate releases into a roll"],
    "src/combat/warden_glaze.gd:_send": [
      "The glazed Warden's flank, its wheel and its steam send the ball on, never slower",
    ],
    "src/dev/dev_fight.gd:_cmd_vel": ["Developer velocity command"],
    "src/dev/dev_fight.gd:_cmd_speed": ["Developer speed command"],
    "src/presentation/great_fight.gd:_throw": [
      "The great ball, its steam and the updraft throw the ball",
    ],
    "src/dev/heat_yard.gd:_throw": ["Steam or a heavy ball throws you on a grey yard"],
    "src/game.gd:_fire_gate": ["Gate launches the next stage"],
    "src/movement/player_ball.gd:set_velocity_now": ["Player API forwards to Jolt"],
    "src/movement/player_ball.gd:_bank_release": ["Player releases stored speed"],
    "src/movement/player_ball.gd:apply_spire_vault": ["Player vaults a spire"],
    "src/movement/player_ball.gd:_pole_exit": ["Pole swing exit", "Pole launch exit"],
    "src/movement/player_ball.gd:_fling": ["Player releases the grapple"],
    "src/movement/player_ball.gd:_on_enemy_touched": [
      "Stomp rebounds from contact",
      "Bowl restores pre-contact momentum",
      "A light machine knocked aside takes a share of the speed",
    ],
    "src/movement/player_ball.gd:roll_through": [
      "A body that gives way restores pre-contact momentum",
    ],
    "src/movement/player_ball.gd:_rebound": ["Heavy contact rebounds"],
    "src/movement/player_ball.gd:_bounces_back": ["A light machine that stays up bounces the ball"],
    "src/movement/player_ball.gd:_rolls_on_through": [
      "A ram that ends a machine restores pre-contact momentum",
    ],
    "src/movement/player_ball.gd:_step_kest_wall_kick": ["Player wall kick"],
    "src/presentation/reward_ceremony.gd:_hold": ["Ceremony restores the held roll"],
    "src/world/victory_lap.gd:_vent": ["Victory vent launch"],
    "src/world/world.gd:_lay_heat": ["Steam throws a glowing ball"],
    "src/world/world.gd:_on_stage_entered": ["Stage entry launch"],
    "src/world/world.gd:_roll_great_ball": ["The great ball throws whoever is in its way"],
    "src/world/world.gd:_physics_process": ["Launch rail follows its path"],
    "src/world/world.gd:_on_reward_chosen": ["Reward gate starts a ride"],
    "src/world/world.gd:_hold_ride": ["Ride follows its path", "Ride restores exit velocity"],
    "src/world/world.gd:_contraption_fact": ["Contraption boards a ride"],
  }),
);

export function lintL38(file, rel, text) {
  if (!text.includes("set_velocity_now")) return [];
  const findings = [];
  const used = new Map();
  let caller = "";
  const lines = maskGdStringsAndComments(text).split("\n");
  for (const [i, line] of lines.entries()) {
    const declaration = line.match(/^\s*(?:static\s+)?func\s+(\w+)\s*\(/);
    if (declaration) caller = declaration[1];
    else if (/^\S/.test(line)) caller = "";
    const key = rel + ":" + caller;
    const body = line.slice(declaration?.[0].length ?? 0);
    for (const match of body.matchAll(/\bset_velocity_now\s*\(/g)) {
      const index = used.get(key) ?? 0;
      used.set(key, index + 1);
      if (!velocitySites.get(key)?.[index])
        findings.push(
          finding(
            "L38",
            file,
            i + 1,
            "Unexpected " +
              match[0].trimEnd() +
              ") in " +
              key +
              ". Use add_external_accel for forces or DamageRule.shove for hits.",
            { unconditional: true },
          ),
        );
    }
  }
  return findings;
}

const backgroundLoadOwners = new Set(["src/boot/boot.gd", "src/core/background_loads.gd"]);

export function lintL39(file, rel, text) {
  if (backgroundLoadOwners.has(rel) || !text.includes("load_threaded_request")) return [];
  return maskGdStringsAndComments(text)
    .split("\n")
    .flatMap((line, i) =>
      /\bload_threaded_request\b/.test(line)
        ? [
            finding(
              "L39",
              file,
              i + 1,
              "Use BackgroundLoads.request (src/core/background_loads.gd). Loads side by side can freeze the game for good.",
              { unconditional: true },
            ),
          ]
        : [],
    );
}

export function lintL50(file, rel, text) {
  if (rel === "src/core/background_loads.gd" || !text.includes("background_loads.gd")) return [];
  const names = [
    ...text.matchAll(
      /\b(\w+)\s*:?=\s*(?:preload|load)\("res:\/\/src\/core\/background_loads\.gd"\)/g,
    ),
  ]
    .map((match) => match[1])
    .join("|");
  if (!names) return [];
  const code = maskGdStringsAndComments(text);
  if (new RegExp(`\\b(?:${names})\\.request\\(`).test(code)) return [];
  const leave = new RegExp(`\\b(?:${names})\\.(?:take|drop)\\(`);
  return code
    .split("\n")
    .flatMap((line, i) =>
      leave.test(line)
        ? [
            finding(
              "L50",
              file,
              i + 1,
              "takes or drops a background load this file never asked for, so another owner loses it and may freeze loading it again. Call request() for the path here first",
              { unconditional: true },
            ),
          ]
        : [],
    );
}

export function lintL52(file, rel, text) {
  if (!/^tests\/[^/]+\.gd$/.test(rel)) return [];
  const header = text.split("\n", 5).some((line) => /^#\s*smoke:.*\bfixed-fps=\d+\b/.test(line));
  if (!header || /^extends\s+"res:\/\/tests\//m.test(text)) return [];
  if (/preload\("res:\/\/tests\/support\/t\.gd"\)\.new\(/.test(text)) return [];
  const helper = /\b(\w+)\s*:?=\s*preload\("res:\/\/tests\/support\/t\.gd"\)/.exec(text)?.[1];
  if (helper && new RegExp(`\\b${helper}\\.new\\(`).test(maskGdStringsAndComments(text))) return [];
  return [
    finding(
      "L52",
      file,
      1,
      'its header asks for fixed frames and nothing in it says so when they are missing, so started without --fixed-fps it goes red for no fault. Start _initialize() with: if T.new("name").refused: return (T is res://tests/support/t.gd)',
      { unconditional: true },
    ),
  ];
}

export function lintL53(file, text, names) {
  if (!text.includes("ctx")) return [];
  return contextReads(maskGdStringsAndComments(text), text)
    .filter(({ name }) => !names.has(name))
    .map(({ line, name }) =>
      finding(
        "L53",
        file,
        line,
        `the context has no "${name}" (${CONTEXT_FILE}), so this reads null, or writes nothing, without an error. Use the name it has (the scene root is ctx.root) or add it there`,
      ),
    );
}

const worldTexture = /\/assets\/(textures|models|cosmetics|park)\/.*\.import$/;
const surfaceTexture = /\/assets\/textures\/pbr\/(?!.*_mask\.)/;
// quirk: these hold measurements or stencil edges, which a compressed format would bend: shadows would get holes, puddles corners.
const MEASUREMENTS = /\/(reach|spillway_skylight|camp\/marks|worn_digits)\.\w+\.import$/;
const loadedTexture = /\/assets\/(textures|models|cosmetics|park|ui\/title)\//;
const LARGE_PX = 1024;
const LARGE_BUMP_PX = 2048;
// quirk: RGTC coarsens the fine veins of these leaves, seen in tenths of a degree.
const BUMP_KEEPS_BPTC = /\/w1_leaf_n\./;

export function lintL31(file, text, readSide = () => 0) {
  if (!/^importer="texture"$/m.test(text)) return [];
  const results = [];
  const uncompressed =
    loadedTexture.test(file) && !MEASUREMENTS.test(file) && !/^compress\/mode=2$/m.test(text);
  const slowBump =
    /^compress\/normal_map=1$/m.test(text) &&
    /^compress\/high_quality=true$/m.test(text) &&
    !BUMP_KEEPS_BPTC.test(file);
  const side = uncompressed || slowBump ? readSide() : 0;
  if (uncompressed && side >= LARGE_PX)
    results.push(
      finding(
        "L31",
        file,
        1,
        `picture of ${side} pixels sits uncompressed in video memory, four times what it needs. Run npm run asset:preset -- <picture>`,
        { unconditional: true },
      ),
    );
  if (slowBump && side >= LARGE_BUMP_PX)
    results.push(
      finding(
        "L31",
        file,
        1,
        "bump map in the format that takes seconds to import and looks no better. Run npm run asset:preset -- <picture>",
        { unconditional: true },
      ),
    );
  if (!worldTexture.test(file)) return results;
  if (!/^mipmaps\/generate=true$/m.test(text))
    results.push(
      finding(
        "L31",
        file,
        1,
        "texture imports without mipmaps, so it shimmers at a distance. Set mipmaps/generate=true, and let .gitignore keep the file",
        { unconditional: true },
      ),
    );
  if (surfaceTexture.test(file) && !/^compress\/mode=2$/m.test(text))
    results.push(
      finding(
        "L31",
        file,
        1,
        "surface texture sits uncompressed in video memory. Set compress/mode=2, as its neighbours do",
        { unconditional: true },
      ),
    );
  return results;
}

export function lintL32(sketchDir, prefix) {
  return staleMaps(sketchDir).map(({ id, meta, reasons }) =>
    finding(
      "L32",
      `${prefix}/assets/park/${id}/${meta}`,
      1,
      `baked map is out of date (${reasons.join(", ")}). Run npm run park:bake`,
      { unconditional: true },
    ),
  );
}

const BUILD_LININGS =
  "blender --background --python tools/blender/park/flume_works.py -- --liners, then the same with --cover";

export function lintL60(sketchDir, prefix, { groundCache } = {}) {
  const read = new Map();
  const triangles = (file) => {
    if (!read.has(file)) read.set(file, readTrianglesFlat(file));
    return read.get(file);
  };
  const hung = offGround(measureLinings(sketchDir, undefined, triangles, { groundCache })).map(
    ({ park, id, model, high, low, at }) =>
      finding(
        "L60",
        `${prefix}/assets/models/park/${model}`,
        1,
        `${park}: the drawn lining ${id} is ${high.toFixed(1)} m over to ${(-low).toFixed(1)} m under the ground that holds the ball, worst at (${at.join(", ")}). Its ground changed: ${BUILD_LININGS}`,
        { unconditional: true },
      ),
  );
  const bare = parkIds(sketchDir).flatMap((park) => {
    const points = bareCover(sketchDir, park, triangles);
    return points.length === 0
      ? []
      : [
          finding(
            "L60",
            `${prefix}/assets/park/${park}/lining_cover.bin`,
            1,
            `${points.length} ground points are left undrawn with no lining over them, first at (${points[0].join(", ")}): ${BUILD_LININGS}`,
            { unconditional: true },
          ),
        ];
  });
  return [...hung, ...bare];
}

const RESOURCE_PATH = /^\[ext_resource\b.*\bpath="res:\/\/([^"]+)"/;

export function lintL55(file, text, exists) {
  return codeLines(text).flatMap(({ raw, number }) => {
    const target = raw.match(RESOURCE_PATH)?.[1];
    return target && !exists(target)
      ? [
          finding(
            "L55",
            file,
            number,
            `names res://${target}, which does not exist, so the whole file fails to load; take the entry out or name the new file`,
            { unconditional: true },
          ),
        ]
      : [];
  });
}

function sources(directory, extensions) {
  return walkEntries(directory)
    .filter((entry) => !entry.dir && extensions.has(path.extname(entry.rel)))
    .map((entry) => ({
      path: path.relative(root, entry.full).split(path.sep).join("/"),
      text: readFileSync(entry.full, "utf8"),
    }));
}

export function lintL61(files, prefix) {
  return oldMapStarts(files).map(({ rel, line, why }) =>
    finding(
      OLD_MAP_RULE,
      /^(?:tests|tools)\//.test(rel) ? `${prefix}/${rel}` : rel,
      line,
      `${why}: no player gets those maps, so a pass says little about the game. Set game.table = "park" (or pass --table=park), or give the reason in one line: # old map: <reason>`,
    ),
  );
}

export function lintL62(file) {
  return rawWordFilters(file.text).map((line) =>
    finding(
      "L62",
      file.path,
      line,
      "takes --table=park for the name of one of its parts, so it runs none of them: ask T.own_words() (tests/support/t.gd), which leaves the game's words out",
    ),
  );
}

function lintOldMaps(testFiles, toolFiles, relative, scriptFiles) {
  const gdscript = [...testFiles, ...toolFiles]
    .filter((file) => file.path.endsWith(".gd"))
    .map((file) => ({ rel: file.path.slice(relative.length + 1), text: file.text }));
  const launchers = scriptFiles
    .filter((file) => {
      const ext = path.extname(file.path);
      return (ext === ".mjs" || ext === ".sh") && !file.path.endsWith(".test.mjs");
    })
    .map((file) => ({ rel: file.path, text: file.text }));
  return lintL61([...gdscript, ...launchers], relative);
}

function parkFiles(directory) {
  const folder = path.join(directory, PARK_FOLDER);
  if (!existsSync(folder)) return [];
  return readdirSync(folder)
    .filter((name) => name.startsWith("park_") && name.endsWith(".json"))
    .sort()
    .map((name) => `${PARK_FOLDER}/${name}`);
}

function lintScripts(sketch) {
  const directory = path.join(root, "sketches", sketch);
  const relative = `sketches/${sketch}`;
  const findings = [];
  const testFiles = sources(path.join(directory, "tests"), new Set([".gd"]));
  const contextFile = path.join(directory, CONTEXT_FILE);
  const declaredContext = existsSync(contextFile)
    ? contextNames(readFileSync(contextFile, "utf8"))
    : null;
  const toolScripts = sources(path.join(directory, "tools"), new Set([".gd"]));
  if (declaredContext) {
    for (const file of toolScripts)
      findings.push(...lintL53(file.path, file.text, declaredContext));
  }
  const lit = new Set();
  const contacted = new Set();
  const seenSrcRels = new Set();
  const srcFiles = sources(path.join(directory, "src"), new Set([".gd"]));
  const canonicalIds = sketch === "core-loop" ? loadCanonicalIds(directory) : CANONICAL_IDS;
  const batchDriverPath = path.join(directory, "tools", "test_batch_driver.gd");
  const driverText =
    sketch === "core-loop" && existsSync(batchDriverPath)
      ? readFileSync(batchDriverPath, "utf8")
      : "";
  const driverRefs = driverText ? parseBatchDriverRefs(driverText) : new Set();
  const driverVars = driverText ? parseBatchDriverVars(driverText) : new Set();
  for (const file of srcFiles) {
    if (file.path !== `${relative}/src/core/safe_store.gd`)
      findings.push(...lintL2(file.path, file.text));
    findings.push(...lintL7(file.path, file.text));
    if (declaredContext) findings.push(...lintL53(file.path, file.text, declaredContext));
    if (sketch !== "core-loop") continue;
    const rel = file.path.slice(relative.length + 1);
    seenSrcRels.add(rel);
    if (
      file.text.includes(LIGHT_NEW) &&
      codeLines(file.text).some((line) => lightNew.test(line.raw))
    )
      lit.add(rel);
    if (hasContactHint(file.text) && hasContactQuery.test(maskGdStringsAndComments(file.text)))
      contacted.add(rel);
    findings.push(...lintL6(file.path, rel, file.text));
    findings.push(...lintL8(file.path, rel, file.text));
    findings.push(...lintL9(file.path, file.text, rel));
    findings.push(...lintExportOnly(file.path, rel, file.text));
    findings.push(...lintL10(file.path, rel, file.text));
    findings.push(
      ...lintL11(file.path, rel, file.text, ID_COMPARE_LEGACY, ID_COMPARE_OWNERS, canonicalIds),
    );
    findings.push(...lintL12f(file.path, rel, file.text));
    findings.push(...lintL13(file.path, rel, file.text));
    findings.push(
      ...lintL14(file.path, rel, file.text, driverRefs, L14_STATIC_VAR_BASELINE, driverVars),
    );
    findings.push(...lintL17(file.path, file.text));
    findings.push(...lintL18(file.path, file.text));
    findings.push(...lintL19(file.path, file.text));
    findings.push(...lintL20(file.path, rel, file.text));
    findings.push(...lintL22(file.path, rel, file.text));
    findings.push(...lintL23(file.path, file.text));
    findings.push(...lintL24(file.path, file.text));
    findings.push(...lintL27(file.path, rel, file.text));
    findings.push(...lintL29(file.path, rel, file.text));
    findings.push(...lintL30(file.path, rel, file.text));
    findings.push(...lintL38(file.path, rel, file.text));
    findings.push(...lintL39(file.path, rel, file.text));
    findings.push(...lintL50(file.path, rel, file.text));
    findings.push(...lintL40(file.path, file.text));
  }
  let mainTestFiles = null;
  if (sketch === "core-loop") {
    // quirk: The proof export and the self-play pack carry tools/, so it has to compile in an export too.
    for (const file of toolScripts) findings.push(...lintL40(file.path, file.text));
    const srcWithRel = srcFiles.map((file) => ({
      ...file,
      rel: file.path.slice(relative.length + 1),
    }));
    const toolWithRel = toolScripts.map((file) => ({
      ...file,
      rel: file.path.slice(relative.length + 1),
    }));
    const testWithRel = testFiles.map((file) => ({
      ...file,
      rel: file.path.slice(relative.length + 1),
    }));
    mainTestFiles = testWithRel;
    findings.push(...lintIdentityValue(srcWithRel, { relative }));
    findings.push(...lintPresentationRandom(srcWithRel, { relative }));
    findings.push(...lintColourMeanings(srcWithRel, { relative }));
    const scripts = [...testWithRel, ...srcWithRel, ...toolWithRel];
    const addons = sources(path.join(directory, "addons"), new Set([".gd"]));
    const { methods: defined, signals } = definedMethodsAndSignals([...scripts, ...addons]);
    for (const { file, line, message } of [
      ...methodFindings(scripts, defined, maskGdStringsAndComments),
      ...signalFindings(scripts, signals, maskGdStringsAndComments),
    ])
      findings.push(finding("L57", file, line, message, { unconditional: true }));
    findings.push(...lintL14Baseline(seenSrcRels, relative));
    findings.push(...lintL6Owners(lit, relative));
    findings.push(...lintL27Owners(contacted, relative));
  }
  return { findings, testFiles: mainTestFiles };
}

function lintTests(sketch, { skipModelCheck = false, trackedFiles = null } = {}) {
  const directory = path.join(root, "sketches", sketch);
  const relative = `sketches/${sketch}`;
  const tuning = parseTuning(
    readFileSync(path.join(directory, "src", "movement", "tuning.gd"), "utf8"),
  );
  const findings = [];
  const testFiles = sources(path.join(directory, "tests"), new Set([".gd"]));
  const toolFiles = sources(path.join(directory, "tools"), SOURCE_EXTENSIONS);
  const seenTestRels = new Set();
  const parks = parkFiles(directory).map((rel) => /park_(\w+)\.json$/.exec(rel)[1]);

  let shaderGlobals = null;
  let inputActions = null;
  let audioBuses = null;
  let tracked = trackedFiles ? new Set(trackedFiles) : null;
  const existsCache = new Map();
  const existsTarget = (rel) => {
    let hit = existsCache.get(rel);
    if (hit !== undefined) return hit;
    hit = existsSync(path.join(directory, rel));
    if (!hit && skipModelCheck) {
      tracked ??= trackedSketchFiles(root, relative);
      hit = tracked.has(`${relative}/${rel}`);
    }
    existsCache.set(rel, hit);
    return hit;
  };
  const testShaderParamCalls = [];
  if (sketch === "core-loop") {
    const projText = readFileSync(path.join(directory, "project.godot"), "utf8");
    const bindText = readFileSync(path.join(directory, "src", "core", "bindings.gd"), "utf8");
    const mixRowsText = readFileSync(
      path.join(directory, "src", "presentation", "mix_rows.gd"),
      "utf8",
    );
    const audioText = readFileSync(path.join(directory, "src", "presentation", "audio.gd"), "utf8");
    const musicDspText = readFileSync(
      path.join(directory, "src", "presentation", "music_dsp.gd"),
      "utf8",
    );
    shaderGlobals = discoverShaderGlobals(projText);
    inputActions = discoverInputActions(bindText, projText);
    audioBuses = discoverAudioBuses({ mixRowsText, audioText, musicDspText });
  }

  for (const file of testFiles) {
    findings.push(...lintL1(file.path, file.text));
    if (sketch === "core-loop") {
      const rel = file.path.slice(relative.length + 1);
      seenTestRels.add(rel);
      findings.push(...lintL15(file.path, rel, file.text));
      findings.push(...lintL16(file.path, file.text));
      findings.push(...lintL17(file.path, file.text));
      findings.push(...lintL23(file.path, file.text));
      findings.push(...lintL25File(file.path, file.text));
      findings.push(...lintL26(file.path, file.text));
      findings.push(...lintL28(file.path, rel, file.text));
      findings.push(...lintL52(file.path, rel, file.text));
      findings.push(...lintL73(file.path, file.text));
      findings.push(...lintOwnEnd(file.path, file.text));
      findings.push(...lintFailedLoads(file.path, file.text));
      findings.push(...lintRegexBackslashB(file.path, file.text));
      findings.push(
        ...lintSymbolIntegrityFile({
          file: file.path,
          rel,
          text: file.text,
          shaderGlobals,
          inputActions,
          existsTarget,
          audioBuses,
          checkShaderParams: false,
          checkLegacySignals: false,
        }),
      );
      if (file.text.includes("_shader_parameter")) {
        testShaderParamCalls.push(...collectShaderParamCalls(file.path, file.text));
      }
      for (const row of parsePlantDirectives(file.text))
        if (row.problem)
          findings.push(
            finding("L59", file.path, row.line, unreadPlant(row), { unconditional: true }),
          );
      for (const item of namedParkBranches(rel, file.text, parks))
        findings.push(finding(item.rule, file.path, item.line, item.message));
    }
  }
  if (sketch === "core-loop") {
    for (const { rel, line, say } of allStalePlants(directory))
      findings.push(
        finding("L59", `${relative}/${rel}`, line, `this planted fault is outdated: ${say}`, {
          unconditional: true,
        }),
      );
    for (const file of toolFiles) {
      if (!file.path.endsWith(".gd")) continue;
      const rel = file.path.slice(relative.length + 1);
      findings.push(...lintRegexBackslashB(file.path, file.text));
      findings.push(
        ...lintSymbolIntegrityFile({
          file: file.path,
          rel,
          text: file.text,
          shaderGlobals,
          inputActions,
          existsTarget,
          audioBuses,
          checkShaderParams: false,
          checkLegacySignals: false,
        }),
      );
      if (file.text.includes("_shader_parameter")) {
        testShaderParamCalls.push(...collectShaderParamCalls(file.path, file.text));
      }
    }
    findings.push(...lintL15Baseline(seenTestRels, relative));
    findings.push(...lintL28Baseline(seenTestRels, relative));
  }
  const scriptFiles = sources(path.join(root, "scripts"), SOURCE_EXTENSIONS);
  const lintSelf = new Set(["scripts/sketch-lint.mjs", "scripts/sketch-lint.test.mjs"]);
  const flagFiles = [
    ...testFiles,
    ...toolFiles,
    ...scriptFiles.filter((file) => !lintSelf.has(file.path) && launchesGame.test(file.text)),
  ];
  findings.push(...lintL3(flagFiles, tuning));
  if (sketch === "core-loop") {
    const texts = new Map(
      [...testFiles, ...toolFiles].map((file) => [file.path.slice(relative.length + 1), file.text]),
    );
    const scripts = [...texts.keys()].filter((rel) => rel.endsWith(".gd"));
    const read = (name) => texts.get(name);
    for (const { rule, rel, line, message, unconditional } of [
      ...lintNames(scripts, read),
      ...lintPictureLayers(scripts, read, maskGdStringsAndComments),
    ])
      findings.push(finding(rule, `${relative}/${rel}`, line, message, { unconditional }));
    findings.push(...lintOldMaps(testFiles, toolFiles, relative, scriptFiles));
  }
  findings.push(...testFiles.filter((file) => file.path.endsWith(".gd")).flatMap(lintL62));
  const tests = walkEntries(path.join(directory, "tests"));
  findings.push(...lintL4(tests, `${relative}/tests`));
  const quarantine = path.join(directory, "tests", "QUARANTINE.tsv");
  if (existsSync(quarantine)) {
    const names = new Set(
      tests
        .filter((entry) => !entry.dir && /^[^/]+\.gd$/.test(entry.rel))
        .map((entry) => entry.rel.replace(/\.gd$/, "")),
    );
    findings.push(
      ...lintL5(readFileSync(quarantine, "utf8"), names, `${relative}/tests/QUARANTINE.tsv`),
    );
  }
  const extraShaderUniforms =
    sketch === "core-loop"
      ? [
          ...discoverShaderUniforms(
            [],
            [...testFiles, ...toolFiles.filter((file) => file.path.endsWith(".gd"))].map(
              (file) => file.text,
            ),
          ),
        ]
      : [];
  return { findings, testShaderParamCalls, extraShaderUniforms };
}

function lintRecords(directory, relative, { skipModelCheck, trackedFiles = null }) {
  const findings = [];
  const out = { findings };
  findings.push(...lintL21(directory, relative));
  const registry = readFileSync(path.join(directory, "assets", "registry.json"), "utf8");
  const assetList = trackedFiles
    ? trackedFiles.filter((file) => file.startsWith(`${relative}/assets/`))
    : trackedAssets(root);
  for (const file of unlisted(assetList, registry))
    findings.push(finding("L54", file, 1, `this picture or model ${NO_ROW}`));
  for (const { file, line, message } of solidShapeFindings(directory))
    findings.push(
      finding("L56", `${relative}/${file}`, line, message, {
        unconditional: true,
      }),
    );
  for (const { file, message } of glibcFindings(directory))
    findings.push(
      finding("L61b", `${relative}/${file}`, 1, message, {
        unconditional: true,
      }),
    );
  const namesPath = existsSync(NAMES_DATA_FILE)
    ? NAMES_DATA_FILE
    : path.join(directory, "design-v3", "NAMES.md");
  const words = lintWords({
    sketchDir: directory,
    prefix: relative,
    names: readFileSync(namesPath, "utf8"),
    bindings: readFileSync(path.join(directory, "src", "core", "bindings.gd"), "utf8"),
  });
  findings.push(...words.findings);
  out.words = { read: words.read, total: words.total };
  findings.push(...lintL32(directory, relative));
  const groundCache = new Map();
  findings.push(...lintL60(directory, relative, { groundCache }));
  findings.push(...lintParkBakeSpikes(directory, relative, { groundCache }));
  let trackedAllSet = trackedFiles ? new Set(trackedFiles) : null;
  const targetExistsCache = new Map();
  const targetExistsAll = (rel) => {
    let hit = targetExistsCache.get(rel);
    if (hit !== undefined) return hit;
    hit = existsSync(path.join(directory, rel));
    if (!hit && skipModelCheck) {
      trackedAllSet ??= trackedSketchFiles(root, relative);
      hit = trackedAllSet.has(`${relative}/${rel}`);
    }
    targetExistsCache.set(rel, hit);
    return hit;
  };
  const allUidEntries = ["assets", "src", "tools", "native"].flatMap((folder) => {
    const abs = path.join(directory, folder);
    if (!existsSync(abs)) return [];
    return walkEntries(abs)
      .filter((entry) => !entry.dir && entry.rel.endsWith(".uid"))
      .map((entry) => ({ dir: false, rel: `${folder}/${entry.rel}` }));
  });
  findings.push(...lintOrphanUids(allUidEntries, relative, targetExistsAll));
  if (!skipModelCheck)
    for (const file of goneModels(root))
      findings.push(
        finding(
          "L33",
          file,
          1,
          "git tracks this model and it is not here: put it back, or git rm it",
          {
            unconditional: true,
          },
        ),
      );
  const modelsDir = path.join(directory, "assets", "models");
  if (!skipModelCheck && existsSync(modelsDir)) {
    const models = runModelCheck({ sketchDir: directory, modelsDir });
    for (const err of models.errors) {
      findings.push(
        finding("L33", err.file, 1, `could not read model: ${err.error}`, {
          unconditional: true,
        }),
      );
    }
    for (const v of models.violations) {
      findings.push(
        finding(v.rule, v.file, 1, `${v.count} finding(s), baseline ${v.baseline} (+${v.delta})`, {
          unconditional: true,
        }),
      );
    }
    for (const s of models.stale) {
      findings.push(
        finding(
          "BASELINE",
          s.file,
          1,
          `${s.rule} dropped from ${s.baseline} to ${s.count}; update scripts/model-check.baseline.json`,
          { unconditional: true },
        ),
      );
    }
    out.models = {
      raised: models.violations.length,
      stale: models.stale.length,
      errors: models.errors.length,
      files: models.stats.files,
      skippedHangingFiles: models.stats.skippedHangingFiles,
    };
  }
  return out;
}

function lintLayers(directory, relative) {
  const srcFiles = sources(path.join(directory, "src"), new Set([".gd"])).map((file) => ({
    ...file,
    rel: file.path.slice(relative.length + 1),
  }));
  const toolFiles = sources(path.join(directory, "tools"), new Set([".gd"])).map((file) => ({
    ...file,
    rel: file.path.slice(relative.length + 1),
  }));
  const sceneFiles = sources(path.join(directory, "src"), new Set([".tscn"])).map((file) => ({
    ...file,
    rel: file.path.slice(relative.length + 1),
  }));
  const mainTscn = path.join(directory, "main.tscn");
  if (existsSync(mainTscn)) {
    sceneFiles.push({
      rel: "main.tscn",
      path: `${relative}/main.tscn`,
      text: readFileSync(mainTscn, "utf8"),
    });
  }
  const preloadedFiles = [...srcFiles, ...toolFiles, ...sceneFiles];
  const arch = lintArch({
    sketchDir: directory,
    prefix: relative,
    preloadedFiles,
  });
  return {
    findings: arch.findings,
    texts: new Map(preloadedFiles.map(({ rel, text }) => [rel, text])),
    srcFiles,
    toolFiles,
    sceneFiles,
  };
}

function lintPromises(directory, relative) {
  const { findings, texts, srcFiles, toolFiles, sceneFiles } = lintLayers(directory, relative);
  const promises = runPromiseCheck({ sketchDir: directory, texts });
  for (const item of promises.findings) {
    findings.push(
      finding(
        item.kind === "stale-baseline" ? "BASELINE" : "PROMISE",
        item.path,
        1,
        `${item.id} [${item.kind}] ${item.key}: ${item.detail}`,
        { unconditional: true },
      ),
    );
  }
  const events = srcFiles.find((file) => file.rel === "src/core/game_events.gd");
  const kinds = srcFiles.find((file) => file.rel === "src/core/event_kinds.gd");
  if (events && kinds) findings.push(...lintEventRows(events, kinds));
  const parks = path.join(directory, "src/world/park");
  for (const name of existsSync(parks) ? readdirSync(parks) : []) {
    if (!/^park_\w+\.json$/.test(name)) continue;
    const file = `${relative}/src/world/park/${name}`;
    const text = readFileSync(path.join(parks, name), "utf8");
    findings.push(...lintDeviceRoom({ path: file, text }));
  }
  const seenSrcRels = new Set();
  for (const file of srcFiles) {
    seenSrcRels.add(file.rel);
    findings.push(...lintL15Src(file.path, file.rel, file.text));
    findings.push(...lintRegexBackslashB(file.path, file.text));
    findings.push(...lintNewWorldCost(file.path, file.rel, file.text));
    findings.push(...lintOutsideReach(file.path, file.rel, file.text));
    findings.push(...lintL67(file.path, file.rel, file.text));
    findings.push(...lintL71(file.path, file.rel, file.text));
    findings.push(...lintL72(file.path, file.rel, file.text));
  }
  findings.push(...lintL15SrcBaseline(seenSrcRels, relative));
  findings.push(...lintL82(srcFiles));
  findings.push(...lintCopiedFunctions(srcFiles));
  const metaState = collectMetaSymmetryState({ srcFiles, toolFiles });
  const prodDeadState = collectProdDeadState({ srcFiles, toolFiles, sceneFiles });
  const sums = {
    active: promises.active.length,
    stale: promises.stale.length,
    baselined: promises.baselineCount,
  };
  return { findings, promises: sums, prodDeadState, metaState };
}

const IN_TESTS_THREAD = /^(?:tests|tools)\/.*[^/]\.gd$/;

function lintForms(directory, relative, { skipModelCheck, trackedFiles = null }) {
  const findings = [];
  const imports = sources(path.join(directory, "assets"), new Set([".import"]));
  for (const file of imports)
    findings.push(...lintL31(file.path, file.text, () => sideOf(path.join(root, file.path))));
  let trackedAssetsSet = trackedFiles ? new Set(trackedFiles) : null;
  const inSketch = (rel) => {
    if (existsSync(path.join(directory, rel))) return true;
    if (!skipModelCheck) return false;
    trackedAssetsSet ??= new Set(trackedAssets(root));
    return trackedAssetsSet.has(`${relative}/${rel}`);
  };
  const prodResources = ["assets", "src", "tools"].flatMap((folder) =>
    sources(path.join(directory, folder), new Set([".tres", ".tscn"])),
  );
  const testResources = sources(path.join(directory, "tests"), new Set([".tres", ".tscn"]));
  const resources = [...prodResources, ...testResources];
  for (const file of resources) findings.push(...lintL55(file.path, file.text, inSketch));
  const resourceMetaKeys = extractResourceMetaKeys(prodResources.map((file) => file.text));
  const resourceScriptRefSet = new Set();
  for (const file of prodResources) {
    if (!file.text.includes("res://")) continue;
    for (const m of file.text.matchAll(/res:\/\/([^\s"'`<>)}\]]+\.gd)\b/g)) {
      resourceScriptRefSet.add(m[1]);
    }
  }
  const resourceReferencedScripts = [...resourceScriptRefSet];
  const inside = (file) => ({ rel: file.path.slice(relative.length + 1), text: file.text });
  const texts = new Map();
  const read = (rel) => {
    if (!texts.has(rel)) texts.set(rel, readFileSync(path.join(directory, rel), "utf8"));
    return texts.get(rel);
  };
  // quirk: the tests' thread holds the scripts of tests/ and tools/, so their names are read there.
  const godotFiles = sketchSources(directory).filter((rel) => !IN_TESTS_THREAD.test(rel));
  const srcScriptRels = godotFiles.filter(
    (file) => file.startsWith("src/") && file.endsWith(".gd"),
  );
  for (const { rule, rel, line, message, unconditional } of [
    ...lintNames(godotFiles, read),
    ...lintShaderText(godotFiles, read),
    ...lintSignalRed(godotFiles, read),
    ...lintColourKeeps(godotFiles, read),
    ...lintOldLook(godotFiles, read),
    ...lintPlaceBus(godotFiles, read),
    ...lintPictureLayers(godotFiles, read, maskGdStringsAndComments),
    ...lintBallHarm(godotFiles, read),
    ...lintThreadForms(godotFiles, read),
    ...lintLayeredTextures({
      imports: imports.map(inside),
      resources: resources.map(inside),
      scripts: srcScriptRels.map((file) => ({ rel: file, text: read(file) })),
    }),
    ...lintGrain({ files: godotFiles, read, resources: resources.map(inside) }),
    ...lintLensOrder({ files: godotFiles, read }),
    ...lintPropSizes(parkFiles(directory), read, REAL_SIZES, SIZE_OFFENDERS),
    ...lintKeyDefaults(read(BINDINGS), KEY_DEFAULTS),
  ])
    findings.push(finding(rule, `${relative}/${rel}`, line, message, { unconditional }));

  const shaderTexts = godotFiles
    .filter((rel) => /\.gdshader(?:inc)?$/.test(rel))
    .map((rel) => read(rel));
  const srcWithRel = srcScriptRels.map((rel) => ({
    path: `${relative}/${rel}`,
    rel,
    text: read(rel),
  }));
  const srcTexts = srcWithRel.map((file) => file.text);
  const shaderUniforms = discoverShaderUniforms(shaderTexts, srcTexts);

  const projectGodotText = readFileSync(path.join(directory, "project.godot"), "utf8");
  const shaderGlobals = discoverShaderGlobals(projectGodotText);
  const inputActions = discoverInputActions(texts.get(BINDINGS) ?? "", projectGodotText);
  const audioBuses = discoverAudioBuses({
    mixRowsText: texts.get("src/presentation/mix_rows.gd") ?? "",
    audioText: texts.get("src/presentation/audio.gd") ?? "",
    musicDspText: texts.get("src/presentation/music_dsp.gd") ?? "",
  });
  const pilotIds = discoverPilotIds(texts.get("src/core/class_def.gd") ?? "");
  let trackedAllSet = trackedFiles ? new Set(trackedFiles) : null;
  const targetExistsCache = new Map();
  const existsTarget = (rel) => {
    let hit = targetExistsCache.get(rel);
    if (hit !== undefined) return hit;
    hit = existsSync(path.join(directory, rel));
    if (!hit && skipModelCheck) {
      trackedAllSet ??= trackedSketchFiles(root, relative);
      hit = trackedAllSet.has(`${relative}/${rel}`);
    }
    targetExistsCache.set(rel, hit);
    return hit;
  };
  const srcShaderParamCalls = [];
  for (const file of srcWithRel) {
    findings.push(
      ...lintSymbolIntegrityFile({
        file: file.path,
        rel: file.rel,
        text: file.text,
        shaderGlobals,
        inputActions,
        existsTarget,
        audioBuses,
        pilotIds,
        checkShaderParams: false,
      }),
    );
    if (file.text.includes("_shader_parameter")) {
      srcShaderParamCalls.push(...collectShaderParamCalls(file.path, file.text));
    }
  }
  if (srcShaderParamCalls.length) {
    findings.push(...checkCollectedShaderParams(srcShaderParamCalls, shaderUniforms));
  }

  return {
    findings,
    resourceMetaKeys,
    resourceReferencedScripts,
    shaderUniforms: [...shaderUniforms],
  };
}

const lintUnused = (directory) => unusedPart(root, directory);

const ASIDE = {
  unused: lintUnused,
  forms: lintForms,
  records: lintRecords,
  promises: lintPromises,
  tests: (directory, _relative, options) => lintTests(path.basename(directory), options),
};

function lintAside(part, sketch, options) {
  return ASIDE[part](path.join(root, "sketches", sketch), `sketches/${sketch}`, options);
}

function joined(mainState, asides) {
  const { findings, testFiles: mainTestFiles } = mainState;
  let prodDeadState = null;
  let testRefs = null;
  let metaState = null;
  let resourceMetaKeys = null;
  let resourceReferencedScripts = null;
  let shaderUniforms = null;
  let extraShaderUniforms = null;
  let testShaderParamCalls = null;
  for (const {
    findings: more,
    prodDeadState: pds,
    testRefs: tr,
    metaState: ms,
    resourceMetaKeys: rmk,
    resourceReferencedScripts: rrs,
    shaderUniforms: su,
    extraShaderUniforms: esu,
    testShaderParamCalls: tspc,
    ...sums
  } of asides) {
    findings.push(...more);
    if (pds) prodDeadState = pds;
    if (tr) testRefs = tr;
    if (ms) metaState = ms;
    if (rmk) resourceMetaKeys = rmk;
    if (rrs) resourceReferencedScripts = rrs;
    if (su) shaderUniforms = su;
    if (esu) extraShaderUniforms = esu;
    if (tspc) testShaderParamCalls = tspc;
    Object.assign(findings, sums);
  }
  if (prodDeadState) {
    const resolvedTestRefs =
      testRefs ??
      (mainTestFiles
        ? collectTestRefs({ testFiles: mainTestFiles, prodState: prodDeadState })
        : null);
    if (resolvedTestRefs) {
      findings.push(
        ...lintL69({
          prodState: prodDeadState,
          testRefs: resolvedTestRefs,
          resourceReferencedScripts: resourceReferencedScripts ?? [],
        }),
      );
    }
  }
  if (metaState) {
    findings.push(...resolveMetaSymmetry(metaState, resourceMetaKeys ?? []));
  }
  if (shaderUniforms && testShaderParamCalls?.length) {
    const allUniforms = new Set([...shaderUniforms, ...(extraShaderUniforms ?? [])]);
    findings.push(...checkCollectedShaderParams(testShaderParamCalls, allUniforms));
  }
  return findings;
}

const asidesOf = (sketch) => (sketch === "core-loop" ? Object.keys(ASIDE) : ["tests"]);

function sharedLintOptions(sketch, options) {
  if (!options.skipModelCheck || options.trackedFiles) return options;
  return {
    ...options,
    trackedFiles: [...trackedSketchFiles(root, `sketches/${sketch}`)],
  };
}

export function lintSketch(sketch, options = {}) {
  const shared = sharedLintOptions(sketch, options);
  return joined(
    lintScripts(sketch),
    asidesOf(sketch).map((part) => lintAside(part, sketch, shared)),
  );
}

function lintInWorker(part, sketch, options, script = import.meta.url) {
  return new Promise((resolve, reject) => {
    const worker = new Worker(new URL(script, import.meta.url), {
      workerData: { lintPart: part, sketch, options },
    });
    worker.once("message", resolve);
    worker.once("error", reject);
    worker.once("exit", () => reject(new Error(`sketch-lint: ${part} ended without a result`)));
  });
}

const FIRST_PARTS = new Set(["forms", "records"]);

async function readParts(sketch, options, isWanted, withScripts) {
  const parts = asidesOf(sketch).filter(
    (part) => isWanted(part) && (part !== "unused" || !options.skipUnused),
  );
  // quirk: this part needs neither the options nor the other rules, so it starts while git is asked for them.
  const early = parts.includes("unused")
    ? lintInWorker("unused", sketch, {}, "./unused-names.mjs")
    : null;
  const shared = sharedLintOptions(sketch, options);
  const rest = Promise.all(
    parts.map((part) => (part === "unused" ? early : lintInWorker(part, sketch, shared))),
  );
  rest.catch(() => {});
  const scripts = withScripts ? lintScripts(sketch) : null;
  const read = await rest;
  return { scripts, asides: Object.fromEntries(parts.map((part, at) => [part, read[at]])) };
}

const joinedParts = (sketch, { scripts, asides }) =>
  joined(
    scripts,
    asidesOf(sketch).flatMap((part) => asides[part] ?? []),
  );

export async function lintSketchInParallel(sketch, options = {}) {
  return joinedParts(sketch, await readParts(sketch, options, () => true, true));
}

function halfStamp(sketch, options) {
  const print = lintPrint(sketch, options);
  if (!print) throw new Error("sketch-lint: git or a file cannot be read, so no half can be told");
  return print;
}

export async function writeFirstHalf(sketch, options, file) {
  const stamp = halfStamp(sketch, options);
  const half = await readParts(sketch, options, (part) => FIRST_PARTS.has(part), true);
  writeFileSync(file, serialize({ stamp, half }));
}

export async function lintWithFirstHalf(sketch, options, file) {
  const { stamp, half } = deserialize(readFileSync(file));
  if (stamp !== halfStamp(sketch, options))
    throw new Error(
      `sketch-lint: ${file} holds the first half of another run, or a file has changed since`,
    );
  const rest = await readParts(sketch, options, (part) => !FIRST_PARTS.has(part), false);
  return joinedParts(sketch, {
    scripts: half.scripts,
    asides: { ...half.asides, ...rest.asides },
  });
}

// quirk: all the lint reads. trackedAssets asks git for its list, and isleFindings for the state and the commits, so
// quirk: that rule runs every time: a finding of its own gives a print no pass was kept with. Null when a file or git
// quirk: cannot be read: then no pass is looked up or kept and the whole lint runs.
export function lintPrint(
  sketch,
  { skipModelCheck = false, skipUnused = false, repo = root } = {},
) {
  try {
    const list = gitOptional(["ls-files", "-s", "--", `sketches/${sketch}`], { cwd: repo });
    if (!list) return null;
    return filesPrint(
      [path.join(repo, "sketches", sketch), path.join(repo, "scripts")],
      [
        `${sketch} ${skipModelCheck} ${skipUnused}`,
        list,
        JSON.stringify(isleFindings(path.join(repo, "sketches", sketch))),
      ],
    );
  } catch {
    return null;
  }
}

async function main() {
  const options = parseLintArgs(process.argv.slice(2));
  if (
    !options.sketch ||
    !existsSync(path.join(root, "sketches", options.sketch, "project.godot"))
  ) {
    console.error("sketch-lint: pass --sketch NAME for a folder under sketches/");
    process.exit(2);
  }
  const started = Date.now();
  if (options.skipModelCheck && (options.writeBaseline || options.syncBaseline)) {
    console.error(`sketch-lint: ${SKIP_MODEL_CHECK} does not go with a change of the baseline`);
    process.exit(2);
  }
  if (options.skipUnused && (options.writeBaseline || options.syncBaseline)) {
    console.error(`sketch-lint: ${SKIP_UNUSED} does not go with a change of the baseline`);
    process.exit(2);
  }
  const { skipModelCheck, skipUnused, firstHalf, secondHalf } = options;
  if ((firstHalf || secondHalf) && (options.writeBaseline || options.syncBaseline)) {
    console.error("sketch-lint: a half does not go with a change of the baseline");
    process.exit(2);
  }
  if (firstHalf && secondHalf) {
    console.error(`sketch-lint: ${FIRST_HALF} and ${SECOND_HALF} are two calls`);
    process.exit(2);
  }
  if (firstHalf) {
    await writeFirstHalf(options.sketch, options, firstHalf);
    console.log(
      `sketch-lint: first half read, NOTHING JUDGED yet: ${SECOND_HALF} does it, ${Date.now() - started}ms`,
    );
    process.exit(0);
  }
  // quirk: GitHub throws the checkout away, so a pass kept there would only cost time.
  const report = !secondHalf && !options.writeBaseline && !options.syncBaseline && !process.env.CI;
  const passFile = path.join(root, "artifacts", "local", "sketch-lint", `${options.sketch}.json`);
  const print = report ? lintPrint(options.sketch, options) : null;
  const before = print && !options.fresh ? passBefore(passFile, print) : null;
  if (before) {
    for (const line of before.lines) console.log(line);
    const time = new Date(before.at).toTimeString().slice(0, 5);
    console.log(
      `sketch-lint pass: no file has changed since the pass at ${time}, ${Date.now() - started}ms (--fresh reads all again)`,
    );
    return;
  }
  const lines = [];
  const say = (line) => {
    lines.push(line);
    console.log(line);
  };
  const parts = { skipModelCheck, skipUnused };
  const raw = secondHalf
    ? await lintWithFirstHalf(options.sketch, parts, secondHalf)
    : await lintSketchInParallel(options.sketch, parts);
  const listed = options.syncBaseline
    ? shrunkList(raw.unused ?? [], readUnusedList(root))
    : readUnusedList(root);
  const unused = raw.unused ? partFindings(raw, listed) : [];
  for (const { rule, rel, line, message } of unused)
    raw.push(
      finding(rule, `sketches/${options.sketch}/${rel}`, line, message, { unconditional: true }),
    );
  if (options.writeBaseline) {
    const baseline = baselineFrom(raw);
    writeJsonAtomic(BASELINE_FILE, baseline);
    for (const rule of LIST_BASELINED_RULES)
      console.log(`${rule} ${baseline[rule].length} baseline entries`);
    for (const rule of COUNT_BASELINED_RULES)
      console.log(
        `${rule} ${Object.values(baseline[rule]).reduce((a, b) => a + b, 0)} baseline offences in ${Object.keys(baseline[rule]).length} files`,
      );
    return;
  }
  const baseline = existsSync(BASELINE_FILE) ? JSON.parse(readFileSync(BASELINE_FILE, "utf8")) : {};
  if (options.syncBaseline) {
    const synced = syncBaseline(raw, baseline);
    if (!synced.ok) {
      for (const item of synced.violations) console.log(formatFinding(item));
      console.error(
        `sketch-lint --sync-baseline refused: ${synced.violations.length} new or raised violation(s); baselines only ratchet downward`,
      );
      process.exit(1);
    }
    writeJsonAtomic(BASELINE_FILE, synced.baseline);
    if (raw.unused) writeJsonAtomic(path.join(root, UNUSED_LIST), listed);
    console.log(
      `sketch-lint --sync-baseline ok: lowered ${synced.lowered}, removed ${synced.removed} entries (${Date.now() - started}ms)`,
    );
    return;
  }
  const findings = applyBaseline(
    raw,
    baseline,
    (file) => existsSync(path.join(root, file)) && statSync(path.join(root, file)).isFile(),
  );
  for (const item of findings) say(formatFinding(item));
  if (options.sketch === "core-loop") {
    for (const [rel, entry] of Object.entries(LIGHT_OWNERS).filter(([, info]) => info.open)) {
      say(`L6 open: sketches/core-loop/${rel} ${entry.sites} sites, ${entry.owner}`);
    }
  }
  if (raw.words) {
    for (const entry of raw.words.read)
      say(`words read ${String(entry.count).padStart(4)} ${entry.source}`);
    const byRule = WORD_RULES.map(
      (rule) => `${rule}=${raw.filter((item) => item.rule === rule).length}`,
    ).join(" ");
    say(`words: ${raw.words.total} player strings read; offences before baseline ${byRule}`);
  }
  if (raw.promises) {
    say(
      `promises: ${raw.promises.active} new, ${raw.promises.stale} stale, ${raw.promises.baselined} baselined`,
    );
  }
  if (skipModelCheck) say(MODEL_CHECK_SKIPPED);
  if (skipUnused) say("L75: NOT CHECKED here, node scripts/unused-names.mjs does it");
  if (raw.models) {
    say(
      `models: ${raw.models.raised} raised, ${raw.models.stale} stale, ${raw.models.errors} errors (${raw.models.files} GLBs, ${raw.models.skippedHangingFiles} chunk/detail files skipped for L35)`,
    );
  }
  const countBaseline = COUNT_BASELINED_RULES.map(
    (rule) => `${rule}=${Object.values(baseline[rule] ?? {}).reduce((a, b) => a + b, 0)}`,
  ).join(" ");
  const baselined = `${LIST_BASELINED_RULES.map((rule) => `${rule}=${(baseline[rule] ?? []).length}`).join(" ")} ${countBaseline}`;
  say(
    `sketch-lint ${findings.length === 0 ? "pass" : "fail"}: ${findings.length} findings, baseline entries ${baselined}, ${Date.now() - started}ms`,
  );
  // quirk: a file written while the lint ran may have been read before or after.
  if (print && findings.length === 0 && lintPrint(options.sketch, options) === print)
    keepPass(passFile, print, lines);
  process.exit(findings.length === 0 ? 0 : 1);
}

if (!isMainThread && workerData?.lintPart) {
  // oxlint-disable-next-line unicorn/require-post-message-target-origin -- Node worker_threads MessagePort, not window.postMessage
  parentPort.postMessage(lintAside(workerData.lintPart, workerData.sketch, workerData.options));
} else if (isMain(import.meta.url)) await main();
