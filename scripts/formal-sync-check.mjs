#!/usr/bin/env node

import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { CONTRACT_PACKS, matchContractPacks } from "./ci/contract-packs.mjs";
import { FORMAL_CONFIGS_REL, listFormalConfigs, loadFormalConfigs } from "./gate/formal-configs.ts";
import {
  FORMAL_DIR,
  MANIFEST_REL,
  ROWS,
  checkDrift,
  syncMovesWithoutFixtures,
} from "./gate/model-receipts.mjs";
import { REPO_ROOT, isMain, parseKeyValueFlags } from "./lib/cli.ts";
import { gitExec, gitOptional } from "./lib/git.ts";

const SPEC_NAME_RE = /^[A-Za-z0-9_]+\.tla$/;
const SHA40_RE = /^[0-9a-f]{40}$/;
const SRC_FILE_RE = /^sketches\/core-loop\/src\/[A-Za-z0-9_/-]+\.gd$/;
const SRC_REF_GLOBAL_RE = /sketches\/core-loop\/src\/[A-Za-z0-9_/-]+\.gd/g;
const RUNFLOW_CFG_RE = /^(?:broken|guarded|reach|today)-.+\.cfg$|^untimed\.cfg$/;

const CFG_PREFIX_TO_SPEC = Object.freeze([
  ["brindlereel-", "BrindleReel.tla"],
  ["deferred-", "DeferredEffects.tla"],
  ["destructibles-", "Destructibles.tla"],
  ["earnedsave-", "EarnedSave.tla"],
  ["economy-", "EconomyTransaction.tla"],
  ["hazard-", "HazardCycle.tla"],
  ["flood-", "ParkFlood.tla"],
  ["rewards-", "Rewards.tla"],
  ["sound-", "SoundArbiter.tla"],
  ["weaponcadence-", "WeaponCadence.tla"],
  ["yardlock-", "YardLock.tla"],
]);

const CFG_DIRECTIVES = new Set([
  "SPECIFICATION",
  "INIT",
  "NEXT",
  "INVARIANT",
  "INVARIANTS",
  "PROPERTY",
  "PROPERTIES",
  "CONSTANT",
  "CONSTANTS",
  "CONSTRAINT",
  "CONSTRAINTS",
  "ACTION_CONSTRAINT",
  "ACTION_CONSTRAINTS",
  "SYMMETRY",
  "VIEW",
  "CHECK_DEADLOCK",
  "ALIAS",
  "POSTCONDITION",
]);

const TLA_DECL_STOP_RE =
  /^(?:EXTENDS|CONSTANTS?|VARIABLES?|ASSUME|THEOREM|LOCAL\s|INSTANCE\s|={4,}|-{4,})\b|==/;

function stripTlaComments(text) {
  let out = "";
  let i = 0;
  let blockDepth = 0;
  let inString = false;
  while (i < text.length) {
    const ch = text[i];
    const next = text[i + 1] ?? "";
    if (blockDepth > 0) {
      if (ch === "(" && next === "*") {
        blockDepth += 1;
        i += 2;
      } else if (ch === "*" && next === ")") {
        blockDepth -= 1;
        i += 2;
      } else {
        if (ch === "\n") out += "\n";
        i += 1;
      }
      continue;
    }
    if (inString) {
      out += ch;
      if (ch === "\\" && i + 1 < text.length) {
        out += next;
        i += 2;
        continue;
      }
      if (ch === '"') inString = false;
      i += 1;
      continue;
    }
    if (ch === '"') {
      inString = true;
      out += ch;
      i += 1;
      continue;
    }
    if (ch === "(" && next === "*") {
      blockDepth = 1;
      i += 2;
      continue;
    }
    if (ch === "\\" && next === "*") {
      while (i < text.length && text[i] !== "\n") i += 1;
      continue;
    }
    out += ch;
    i += 1;
  }
  return out;
}

function collectDeclNames(lines, startIndex, firstRest, target) {
  const chunks = [firstRest];
  let idx = startIndex + 1;
  while (idx < lines.length) {
    const trimmed = lines[idx].trim();
    if (!trimmed) {
      idx += 1;
      continue;
    }
    if (TLA_DECL_STOP_RE.test(trimmed)) break;
    chunks.push(trimmed);
    idx += 1;
  }
  const joined = chunks.join(" ").replace(/\([^)]*\)/g, "");
  for (const part of joined.split(",")) {
    const name = part.trim();
    if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(name)) target.add(name);
  }
  return idx - 1;
}

export function parseTlaModule(text) {
  const raw = String(text ?? "");
  const srcRefs = [...new Set(raw.match(SRC_REF_GLOBAL_RE) ?? [])].sort();
  const stripped = stripTlaComments(raw);
  const moduleMatch = /^-{4,}\s*MODULE\s+([A-Za-z0-9_]+)\s*-{4,}/m.exec(stripped);
  const moduleName = moduleMatch ? moduleMatch[1] : null;
  const hasEnd = /^={4,}\s*$/m.test(stripped);

  const constants = new Set();
  const variables = new Set();
  const defs = new Set();

  const lines = stripped.split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const trimmed = line.trim();
    const constMatch = /^CONSTANTS?\b(.*)$/.exec(trimmed);
    if (constMatch) {
      i = collectDeclNames(lines, i, constMatch[1], constants);
      continue;
    }
    const varMatch = /^VARIABLES?\b(.*)$/.exec(trimmed);
    if (varMatch) {
      i = collectDeclNames(lines, i, varMatch[1], variables);
      continue;
    }
    const defMatch = /^(?:LOCAL\s+)?([A-Za-z_][A-Za-z0-9_]*)(?:\s*\([^)]*\))?\s*==/.exec(line);
    if (defMatch) {
      defs.add(defMatch[1]);
    }
  }

  return { moduleName, hasEnd, constants, variables, defs, srcRefs };
}

export function parseTlaCfg(text) {
  const stripped = stripTlaComments(String(text ?? ""));
  const specSymbols = [];
  const invariants = [];
  const properties = [];
  const constants = [];
  let hasSpec = false;
  let hasInit = false;
  let specOrInitSymbols = 0;
  let section = null;

  const pushTokens = (target, content) => {
    let added = 0;
    for (const token of content.trim().split(/\s+/).filter(Boolean)) {
      if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(token)) {
        target.push(token);
        added += 1;
      }
    }
    return added;
  };

  const pushConstantLine = (content) => {
    const trimmed = content.trim();
    if (!trimmed) return;
    const assign = /^([A-Za-z_][A-Za-z0-9_]*)\s*(?:<-|=)/.exec(trimmed);
    if (assign) {
      constants.push(assign[1]);
      return;
    }
    if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(trimmed)) {
      constants.push(trimmed);
    }
  };

  for (const rawLine of stripped.split(/\r?\n/)) {
    const trimmed = rawLine.trim();
    if (!trimmed) continue;
    const firstWord = trimmed.split(/\s+/, 1)[0];
    if (CFG_DIRECTIVES.has(firstWord)) {
      section = firstWord;
      const rest = trimmed.slice(firstWord.length).trim();
      if (firstWord === "SPECIFICATION") hasSpec = true;
      if (firstWord === "INIT") hasInit = true;
      if (!rest) continue;
      if (firstWord === "SPECIFICATION" || firstWord === "INIT") {
        specOrInitSymbols += pushTokens(specSymbols, rest);
      } else if (firstWord === "NEXT") {
        pushTokens(specSymbols, rest);
      } else if (firstWord === "INVARIANT" || firstWord === "INVARIANTS") {
        pushTokens(invariants, rest);
      } else if (firstWord === "PROPERTY" || firstWord === "PROPERTIES") {
        pushTokens(properties, rest);
      } else if (firstWord === "CONSTANT" || firstWord === "CONSTANTS") {
        pushConstantLine(rest);
      }
      continue;
    }
    if (section === "SPECIFICATION" || section === "INIT") {
      specOrInitSymbols += pushTokens(specSymbols, trimmed);
    } else if (section === "NEXT") {
      pushTokens(specSymbols, trimmed);
    } else if (section === "INVARIANT" || section === "INVARIANTS") {
      pushTokens(invariants, trimmed);
    } else if (section === "PROPERTY" || section === "PROPERTIES") {
      pushTokens(properties, trimmed);
    } else if (section === "CONSTANT" || section === "CONSTANTS") {
      pushConstantLine(trimmed);
    }
  }

  return {
    hasSpecOrInit: (hasSpec || hasInit) && specOrInitSymbols > 0 && specSymbols.length > 0,
    specSymbols: [...new Set(specSymbols)],
    invariants: [...new Set(invariants)],
    properties: [...new Set(properties)],
    constants: [...new Set(constants)],
  };
}

export function inferSpecForCfg(cfgName, rows = ROWS) {
  for (const [id, row] of Object.entries(rows ?? {})) {
    const listed = [...(row.real ?? []), ...(row.plants ?? [])];
    if (listed.some((entry) => entry.cfg === cfgName)) {
      return { spec: row.spec, modelId: id };
    }
  }
  const bySpec = new Map(Object.entries(rows ?? {}).map(([id, row]) => [row.spec, id]));
  for (const [prefix, spec] of CFG_PREFIX_TO_SPEC) {
    if (cfgName.startsWith(prefix)) {
      return { spec, modelId: bySpec.get(spec) ?? null };
    }
  }
  if (RUNFLOW_CFG_RE.test(cfgName)) {
    return { spec: "RunFlow.tla", modelId: bySpec.get("RunFlow.tla") ?? null };
  }
  return null;
}

function defaultGitRunner(root, args) {
  return gitExec(args, { cwd: root });
}

export function checkFormalSync({
  root = REPO_ROOT,
  rows = ROWS,
  contractPacks = CONTRACT_PACKS,
  base = null,
  checkGitDrift = false,
  gitRunner = defaultGitRunner,
} = {}) {
  const errors = [];
  const addError = (code, detail, extra = {}) => {
    errors.push({ code, ...extra, detail });
  };

  const manifestAbs = path.join(root, MANIFEST_REL);
  const modelsDir = path.join(root, FORMAL_DIR, "models");

  if (!existsSync(manifestAbs)) {
    addError("MANIFEST_JSON", `missing manifest at ${MANIFEST_REL}`, { file: MANIFEST_REL });
    return {
      ok: false,
      summary: { models: 0, specs: 0, cfgs: 0, coveredFiles: 0, errors: errors.length },
      errors,
    };
  }

  let manifest;
  try {
    manifest = JSON.parse(readFileSync(manifestAbs, "utf8"));
  } catch (error) {
    addError("MANIFEST_JSON", `failed to parse ${MANIFEST_REL}: ${error.message}`, {
      file: MANIFEST_REL,
    });
    return {
      ok: false,
      summary: { models: 0, specs: 0, cfgs: 0, coveredFiles: 0, errors: errors.length },
      errors,
    };
  }

  if (!manifest || typeof manifest !== "object" || Array.isArray(manifest)) {
    addError("MANIFEST_SCHEMA", `${MANIFEST_REL} must be a JSON object`, { file: MANIFEST_REL });
    return {
      ok: false,
      summary: { models: 0, specs: 0, cfgs: 0, coveredFiles: 0, errors: errors.length },
      errors,
    };
  }

  const manifestIds = Object.keys(manifest).sort();
  if (manifestIds.length === 0) {
    addError("MANIFEST_SCHEMA", `${MANIFEST_REL} must contain at least one model`, {
      file: MANIFEST_REL,
    });
  }

  const rowIds = Object.keys(rows ?? {}).sort();
  const rowIdSet = new Set(rowIds);
  const manifestIdSet = new Set(manifestIds);

  for (const id of rowIds) {
    if (!manifestIdSet.has(id)) {
      addError("SPEC_PARITY", `model "${id}" in ROWS is missing from ${MANIFEST_REL}`, {
        model: id,
        file: MANIFEST_REL,
      });
    }
  }
  for (const id of manifestIds) {
    if (!rowIdSet.has(id)) {
      addError("SPEC_PARITY", `model "${id}" in ${MANIFEST_REL} is missing from ROWS`, {
        model: id,
        file: MANIFEST_REL,
      });
    }
  }

  const diskEntries = existsSync(modelsDir) ? readdirSync(modelsDir).sort() : [];
  const diskTla = diskEntries.filter((name) => name.endsWith(".tla"));
  const diskCfg = diskEntries.filter((name) => name.endsWith(".cfg"));
  const diskTlaSet = new Set(diskTla);

  const manifestSpecs = new Set();
  const parsedBySpec = new Map();
  const uniqueCoveredFiles = new Set();

  for (const id of manifestIds) {
    const entry = manifest[id];
    if (!entry || typeof entry !== "object" || Array.isArray(entry)) {
      addError("MANIFEST_SCHEMA", `model "${id}" entry must be an object`, {
        model: id,
        file: MANIFEST_REL,
      });
      continue;
    }

    if (typeof entry.spec !== "string" || !SPEC_NAME_RE.test(entry.spec)) {
      addError("MANIFEST_SCHEMA", `model "${id}" has invalid spec "${String(entry.spec)}"`, {
        model: id,
        file: MANIFEST_REL,
      });
    } else {
      manifestSpecs.add(entry.spec);
      if (rows?.[id] && rows[id].spec !== entry.spec) {
        addError(
          "SPEC_PARITY",
          `model "${id}" spec "${entry.spec}" does not match ROWS spec "${rows[id].spec}"`,
          { model: id, file: MANIFEST_REL },
        );
      }
      if (!diskTlaSet.has(entry.spec)) {
        addError("SPEC_PARITY", `model "${id}" spec "${entry.spec}" is missing on disk`, {
          model: id,
          file: `${FORMAL_DIR}/models/${entry.spec}`,
        });
      }
    }

    if (typeof entry.sync !== "string" || !SHA40_RE.test(entry.sync)) {
      addError(
        "MANIFEST_SCHEMA",
        `model "${id}" has invalid 40-hex sync SHA "${String(entry.sync)}"`,
        { model: id, file: MANIFEST_REL },
      );
    }

    const fileSet = new Set();
    if (!Array.isArray(entry.files) || entry.files.length === 0) {
      addError("MANIFEST_SCHEMA", `model "${id}" files must be a non-empty array`, {
        model: id,
        file: MANIFEST_REL,
      });
    } else {
      for (const rel of entry.files) {
        if (typeof rel !== "string" || !SRC_FILE_RE.test(rel)) {
          addError(
            "MANIFEST_SCHEMA",
            `model "${id}" contains invalid covered path "${String(rel)}"`,
            { model: id, file: MANIFEST_REL },
          );
          continue;
        }
        if (fileSet.has(rel)) {
          addError("MANIFEST_SCHEMA", `model "${id}" lists duplicate covered path "${rel}"`, {
            model: id,
            file: rel,
          });
          continue;
        }
        fileSet.add(rel);
        uniqueCoveredFiles.add(rel);

        const abs = path.join(root, rel);
        if (!existsSync(abs)) {
          addError("SRC_FILE_EXISTS", `model "${id}" covered source file is missing: ${rel}`, {
            model: id,
            file: rel,
          });
        } else {
          const stat = statSync(abs);
          if (!stat.isFile()) {
            addError("SRC_FILE_EXISTS", `model "${id}" covered source path is not a file: ${rel}`, {
              model: id,
              file: rel,
            });
          } else if (stat.size === 0) {
            addError("SRC_FILE_EXISTS", `model "${id}" covered source file is empty: ${rel}`, {
              model: id,
              file: rel,
            });
          }
        }

        if (contractPacks !== null) {
          const matched = matchContractPacks([rel], contractPacks);
          if (!matched.some((pack) => pack.required === true)) {
            addError(
              "CONTRACT_PACK_COVERAGE",
              `model "${id}" covered file "${rel}" is not matched by any required C1-C7 contract pack`,
              { model: id, file: rel },
            );
          }
        }
      }
    }

    if (typeof entry.spec === "string" && diskTlaSet.has(entry.spec)) {
      const specRel = `${FORMAL_DIR}/models/${entry.spec}`;
      const specText = readFileSync(path.join(modelsDir, entry.spec), "utf8");
      const parsed = parseTlaModule(specText);
      parsedBySpec.set(entry.spec, parsed);

      const expectedStem = entry.spec.replace(/\.tla$/, "");
      if (parsed.moduleName !== expectedStem) {
        addError(
          "TLA_SYNTAX",
          `${specRel} declares MODULE "${String(parsed.moduleName)}", expected "${expectedStem}"`,
          { model: id, file: specRel },
        );
      }
      if (!parsed.hasEnd) {
        addError("TLA_SYNTAX", `${specRel} is missing closing "====" delimiter`, {
          model: id,
          file: specRel,
        });
      }
      if (parsed.variables.size === 0) {
        addError("TLA_SYNTAX", `${specRel} declares zero VARIABLES`, {
          model: id,
          file: specRel,
        });
      }
      if (parsed.defs.size === 0) {
        addError("TLA_SYNTAX", `${specRel} defines zero operators`, {
          model: id,
          file: specRel,
        });
      }
      for (const ref of parsed.srcRefs) {
        const refAbs = path.join(root, ref);
        if (!existsSync(refAbs) || !statSync(refAbs).isFile()) {
          addError("SRC_FILE_EXISTS", `${specRel} cites missing source file: ${ref}`, {
            model: id,
            file: specRel,
          });
        }
        if (fileSet.size > 0 && !fileSet.has(ref)) {
          addError(
            "SRC_FILE_EXISTS",
            `${specRel} cites "${ref}" which is missing from model "${id}" files[] in ${MANIFEST_REL}`,
            { model: id, file: specRel },
          );
        }
      }
    }
  }

  for (const tla of diskTla) {
    if (!manifestSpecs.has(tla)) {
      addError(
        "SPEC_PARITY",
        `unmanifested TLA+ spec on disk: ${FORMAL_DIR}/models/${tla} (missing from ${MANIFEST_REL})`,
        { file: `${FORMAL_DIR}/models/${tla}` },
      );
    }
  }

  const allCfgs = new Map();
  const catalogAbs = path.join(root, FORMAL_CONFIGS_REL);
  if (existsSync(catalogAbs)) {
    try {
      const catalog = loadFormalConfigs(root);
      for (const item of listFormalConfigs(catalog)) {
        allCfgs.set(item.cfgName, {
          text: item.text,
          file: `${FORMAL_CONFIGS_REL}#${item.cfgName}`,
          owner: { spec: item.spec, modelId: item.modelId },
        });
      }
    } catch (error) {
      addError("CFG_PARITY", `failed to load ${FORMAL_CONFIGS_REL}: ${error.message}`, {
        file: FORMAL_CONFIGS_REL,
      });
    }
  }
  for (const cfgName of diskCfg) {
    const cfgRel = `${FORMAL_DIR}/models/${cfgName}`;
    allCfgs.set(cfgName, {
      text: readFileSync(path.join(modelsDir, cfgName), "utf8"),
      file: cfgRel,
      owner: inferSpecForCfg(cfgName, rows),
    });
  }

  const parsedCfgByName = new Map();
  for (const [cfgName, { text, file: cfgRel, owner }] of allCfgs.entries()) {
    if (!owner || !manifestSpecs.has(owner.spec)) {
      addError("CFG_PARITY", `orphan TLC config "${cfgRel}" does not map to a manifested model`, {
        file: cfgRel,
      });
      continue;
    }
    const parsedCfg = parseTlaCfg(text);
    parsedCfgByName.set(cfgName, parsedCfg);
    if (!parsedCfg.hasSpecOrInit) {
      addError("CFG_SYMBOLS", `${cfgRel} is missing SPECIFICATION or INIT`, {
        model: owner.modelId ?? undefined,
        file: cfgRel,
      });
    }
    const parsedTla = parsedBySpec.get(owner.spec);
    if (!parsedTla) continue;

    for (const sym of [
      ...parsedCfg.specSymbols,
      ...parsedCfg.invariants,
      ...parsedCfg.properties,
    ]) {
      if (!parsedTla.defs.has(sym)) {
        addError("CFG_SYMBOLS", `${cfgRel} references undefined symbol "${sym}" in ${owner.spec}`, {
          model: owner.modelId ?? undefined,
          file: cfgRel,
        });
      }
    }
    for (const constant of parsedCfg.constants) {
      if (!parsedTla.constants.has(constant) && !parsedTla.defs.has(constant)) {
        addError(
          "CFG_SYMBOLS",
          `${cfgRel} sets undefined CONSTANT "${constant}" in ${owner.spec}`,
          {
            model: owner.modelId ?? undefined,
            file: cfgRel,
          },
        );
      }
    }
  }

  for (const [id, row] of Object.entries(rows ?? {})) {
    const parsedTla = parsedBySpec.get(row.spec);
    for (const real of row.real ?? []) {
      if (!allCfgs.has(real.cfg)) {
        addError("ROWS_PLANT_PARITY", `model "${id}" real config "${real.cfg}" is missing`, {
          model: id,
          file: `${FORMAL_DIR}/models/${real.cfg}`,
        });
      }
    }
    for (const plant of row.plants ?? []) {
      const cfgRel = allCfgs.get(plant.cfg)?.file ?? `${FORMAL_DIR}/models/${plant.cfg}`;
      if (!allCfgs.has(plant.cfg)) {
        addError("ROWS_PLANT_PARITY", `model "${id}" plant config "${plant.cfg}" is missing`, {
          model: id,
          file: cfgRel,
        });
        continue;
      }
      if (parsedTla && !parsedTla.defs.has(plant.rule)) {
        addError(
          "ROWS_PLANT_PARITY",
          `model "${id}" plant rule "${plant.rule}" is not defined in ${row.spec}`,
          { model: id, file: `${FORMAL_DIR}/models/${row.spec}` },
        );
      }
      const parsedCfg = parsedCfgByName.get(plant.cfg);
      if (
        parsedCfg &&
        !parsedCfg.invariants.includes(plant.rule) &&
        !parsedCfg.properties.includes(plant.rule)
      ) {
        addError(
          "ROWS_PLANT_PARITY",
          `model "${id}" plant config "${cfgRel}" does not check rule "${plant.rule}"`,
          { model: id, file: cfgRel },
        );
      }
    }
  }

  if (base) {
    try {
      const changedPaths = gitRunner(root, ["diff", "--name-only", `${base}...HEAD`])
        .split("\n")
        .map((line) => line.trim())
        .filter(Boolean);
      const readAt = (ref) => (file) => {
        if (gitRunner === defaultGitRunner) {
          return gitOptional(["show", `${ref}:${file}`], { cwd: root, trim: false }) ?? "";
        }
        try {
          return gitRunner(root, ["show", `${ref}:${file}`]);
        } catch (error) {
          const message = error instanceof Error ? error.message : String(error);
          if (/exists on disk, but not in|does not exist|not found/i.test(message)) return "";
          throw error;
        }
      };
      const moved = syncMovesWithoutFixtures({
        changedPaths,
        readBase: readAt(base),
        readHead: (file) =>
          existsSync(path.join(root, file)) ? readFileSync(path.join(root, file), "utf8") : "",
        rows,
      });
      if (!moved.ok) {
        for (const entry of moved.unbacked) {
          addError("SYNC_WITHOUT_FIXTURES", `sync SHA moved without TLC fixture update: ${entry}`, {
            file: MANIFEST_REL,
          });
        }
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      addError("SYNC_WITHOUT_FIXTURES", `failed to inspect --base ${base}: ${message}`, {
        file: MANIFEST_REL,
      });
    }
  }

  let driftReport = null;
  if (checkGitDrift) {
    try {
      driftReport = checkDrift({ root, rows, gitRunner });
      if (!driftReport.ok) {
        for (const entry of [...driftReport.drifted, ...driftReport.missing_sync]) {
          const reason =
            entry.status === "git_error"
              ? entry.error
              : entry.status === "drifted"
                ? `changed since ${entry.sync.slice(0, 12)}: ${entry.changed_files.join(", ")}`
                : entry.status;
          addError("GIT_DRIFT", `model "${entry.id}" (${entry.spec ?? "?"}): ${reason}`, {
            model: entry.id,
            file: MANIFEST_REL,
          });
        }
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      addError("GIT_DRIFT", `failed to check git drift: ${message}`, {
        file: MANIFEST_REL,
      });
    }
  }

  return {
    ok: errors.length === 0,
    summary: {
      models: manifestIds.length,
      specs: diskTla.length,
      cfgs: allCfgs.size,
      coveredFiles: uniqueCoveredFiles.size,
      errors: errors.length,
    },
    ...(driftReport ? { drift: driftReport } : {}),
    errors,
  };
}

export function formatFormalSyncReport(report) {
  const { models, specs, cfgs, coveredFiles, errors } = report.summary;
  const header = `formal-sync ${report.ok ? "PASS" : "FAIL"}: ${models} models, ${specs} specs, ${cfgs} cfgs, ${coveredFiles} covered src files, ${errors} errors`;
  if (report.ok) return header;
  const lines = [header];
  for (const err of report.errors) {
    const scope = [err.model, err.file].filter(Boolean).join(" ");
    lines.push(`  [${err.code}]${scope ? ` ${scope}:` : ""} ${err.detail}`);
  }
  return lines.join("\n");
}

function main(argv) {
  let args;
  try {
    args = parseKeyValueFlags(argv, { booleanFlags: ["json", "check-git-drift"] });
  } catch (error) {
    console.error(`formal-sync-check: ${error.message}`);
    return 2;
  }
  const root = args.root ? path.resolve(args.root) : REPO_ROOT;
  const report = checkFormalSync({
    root,
    base: args.base ?? null,
    checkGitDrift: Boolean(args["check-git-drift"]),
  });
  if (args.json) {
    console.log(JSON.stringify(report, null, 2));
  } else {
    console.log(formatFormalSyncReport(report));
  }
  return report.ok ? 0 : 1;
}

if (isMain(import.meta.url)) process.exit(main(process.argv.slice(2)));
