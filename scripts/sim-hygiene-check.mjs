const SIM_PROCESS_DIR = /^src\/(?:boss|combat|movement|world)\//;
const SESSION_NON_RUN_VARS = new Set([
  "events",
  "one_shot_guard",
  "bot_driven",
  "armor_mode",
  "scrap_per_hp",
  "armour_share",
  "wear_on",
  "mitigation",
  "_id_rng",
  "run_seed_override",
  "route_seed",
]);

function stripComment(line) {
  let quote = "";
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (quote) {
      if (c === "\\") {
        i++;
        continue;
      }
      if (c === quote) quote = "";
    } else if (c === '"' || c === "'") {
      quote = c;
    } else if (c === "#") {
      return line.slice(0, i);
    }
  }
  return line;
}

function extractTopFuncBody(lines, funcName) {
  const headRe = new RegExp(`^(?:static\\s+)?func\\s+${funcName}\\s*\\(`);
  const start = lines.findIndex((line) => headRe.test(line));
  if (start < 0) return null;
  let end = lines.length;
  for (let i = start + 1; i < lines.length; i++) {
    if (/^(?:(?:static\s+)?func|const|var|class|enum|signal)\s+/.test(lines[i])) {
      end = i;
      break;
    }
  }
  return { startLine: start + 1, body: lines.slice(start, end).join("\n") };
}

function extractConstDictKeys(text, constName) {
  const re = new RegExp(`^const\\s+${constName}\\s*:?=\\s*\\{`, "m");
  const m = re.exec(text);
  if (!m) return null;
  const open = m.index + m[0].length - 1;
  let depth = 0;
  let end = text.length;
  for (let i = open; i < text.length; i++) {
    if (text[i] === "{") depth++;
    else if (text[i] === "}") {
      depth--;
      if (depth === 0) {
        end = i + 1;
        break;
      }
    }
  }
  const block = text.slice(open, end);
  const keys = new Set();
  for (const hit of block.matchAll(/"([A-Za-z_]\w*)"\s*:/g)) keys.add(hit[1]);
  return keys;
}

function extractWrittenDocKeys(body) {
  const keys = new Set();
  let searchFrom = 0;
  while (true) {
    const mergeIdx = body.indexOf("doc.merge({", searchFrom);
    if (mergeIdx < 0) break;
    const open = body.indexOf("{", mergeIdx);
    let depth = 0;
    let end = body.length;
    for (let i = open; i < body.length; i++) {
      if (body[i] === "{") depth++;
      else if (body[i] === "}") {
        depth--;
        if (depth === 0) {
          end = i + 1;
          break;
        }
      }
    }
    const block = body.slice(open, end);
    for (const m of block.matchAll(/"([A-Za-z_]\w*)"\s*:/g)) keys.add(m[1]);
    searchFrom = end;
  }
  for (const m of body.matchAll(/\bdoc\["([A-Za-z_]\w*)"\]\s*=/g)) keys.add(m[1]);
  return keys;
}

function extractReadDocKeys(body) {
  const keys = new Set();
  for (const m of body.matchAll(/\bdoc\["([A-Za-z_]\w*)"\]/g)) keys.add(m[1]);
  for (const m of body.matchAll(/\bdoc\.(?:get|has)\s*\(\s*"([A-Za-z_]\w*)"/g)) keys.add(m[1]);
  for (const m of body.matchAll(/\bdoc\.([A-Za-z_]\w*)\b(?!\s*\()/g)) keys.add(m[1]);
  if (/\b_restore_cogs\s*\(\s*doc\s*\)/.test(body)) {
    keys.add("cogs");
    keys.add("earned_cogs");
    keys.add("spent_cogs");
  }
  return keys;
}

function extractParkDictKeys(body) {
  const keys = new Set();
  const parkIdx = body.indexOf('"park":');
  if (parkIdx < 0) return keys;
  const open = body.indexOf("{", parkIdx);
  if (open < 0) return keys;
  let depth = 0;
  let end = body.length;
  for (let i = open; i < body.length; i++) {
    if (body[i] === "{") depth++;
    else if (body[i] === "}") {
      depth--;
      if (depth === 0) {
        end = i + 1;
        break;
      }
    }
  }
  const block = body.slice(open, end);
  for (const m of block.matchAll(/"([A-Za-z_]\w*)"\s*:/g)) keys.add(m[1]);
  return keys;
}

function extractTakeUpParkKeys(body) {
  const keys = new Set();
  for (const m of body.matchAll(/\bdoc\.park\.([A-Za-z_]\w*)\b(?!\s*\()/g)) keys.add(m[1]);
  for (const m of body.matchAll(/\bdoc\.park\["([A-Za-z_]\w*)"\]/g)) keys.add(m[1]);
  for (const m of body.matchAll(/\bdoc\.park\.get\s*\(\s*"([A-Za-z_]\w*)"/g)) keys.add(m[1]);
  return keys;
}

export function lintRunStateParity(file, text) {
  const lines = text.split("\n").map(stripComment);
  const findings = [];

  const beginFn = extractTopFuncBody(lines, "begin");
  if (beginFn) {
    const hasResetMetrics = /\breset_metrics\s*\(/.test(beginFn.body);
    for (let i = 0; i < lines.length; i++) {
      const m = /^var\s+([A-Za-z_]\w*)\b/.exec(lines[i]);
      if (!m) continue;
      const name = m[1];
      if (SESSION_NON_RUN_VARS.has(name) || name.endsWith("_hook")) continue;
      if (lines[i].trimEnd().endsWith(":")) {
        let nextNonEmpty = "";
        for (let j = i + 1; j < lines.length; j++) {
          if (lines[j].trim()) {
            nextNonEmpty = lines[j];
            break;
          }
        }
        if (/^\tget\s*:/.test(nextNonEmpty)) continue;
      }
      const resetRe = new RegExp(
        `^\\t*(?:self\\.)?${name}(?:\\s*(?:\\[[^\\]]+\\])?\\s*=(?!=)|\\.(?:clear|resize)\\s*\\()`,
        "m",
      );
      const inBegin = resetRe.test(beginFn.body) || (name === "metrics" && hasResetMetrics);
      if (!inBegin) {
        findings.push({
          rule: "L72",
          path: file,
          line: i + 1,
          message: `RunState mutable var "${name}" is not reset in begin(); reset it in begin() or document as session-long`,
          unconditional: true,
        });
      }
    }
  }

  const strippedText = lines.join("\n");
  const entranceKeys = extractConstDictKeys(strippedText, "ENTRANCE_KEYS");
  const entranceOptional = extractConstDictKeys(strippedText, "ENTRANCE_OPTIONAL");
  const parkOnly = extractConstDictKeys(strippedText, "PARK_ONLY");
  const toEntrance = extractTopFuncBody(lines, "to_entrance_doc");
  const toCleared = extractTopFuncBody(lines, "to_cleared_doc");
  const fromEntrance = extractTopFuncBody(lines, "from_entrance_doc");
  const toNow = extractTopFuncBody(lines, "to_now_doc");
  const takeUpNow = extractTopFuncBody(lines, "take_up_now");

  if (entranceKeys && entranceOptional && toEntrance && fromEntrance) {
    const allSchema = new Set([...entranceKeys, ...entranceOptional]);
    const writtenEntrance = extractWrittenDocKeys(toEntrance.body);
    const writtenAll = new Set([
      ...writtenEntrance,
      ...(toCleared ? extractWrittenDocKeys(toCleared.body) : []),
    ]);
    const readAll = extractReadDocKeys(fromEntrance.body);

    for (const key of writtenAll) {
      if (!allSchema.has(key)) {
        findings.push({
          rule: "L72",
          path: file,
          line: toEntrance.startLine,
          message: `RunState serializes "${key}" in to_entrance_doc/to_cleared_doc, but "${key}" is missing from ENTRANCE_KEYS/ENTRANCE_OPTIONAL`,
          unconditional: true,
        });
      }
      if (key !== "schema" && !readAll.has(key)) {
        findings.push({
          rule: "L72",
          path: file,
          line: fromEntrance.startLine,
          message: `RunState writes "${key}" in to_entrance_doc/to_cleared_doc, but from_entrance_doc() never restores it`,
          unconditional: true,
        });
      }
    }
    for (const key of readAll) {
      if (!allSchema.has(key)) {
        findings.push({
          rule: "L72",
          path: file,
          line: fromEntrance.startLine,
          message: `RunState reads "${key}" in from_entrance_doc(), but "${key}" is missing from ENTRANCE_KEYS/ENTRANCE_OPTIONAL`,
          unconditional: true,
        });
      }
    }
    for (const key of entranceKeys) {
      if (!writtenEntrance.has(key)) {
        findings.push({
          rule: "L72",
          path: file,
          line: toEntrance.startLine,
          message: `RunState ENTRANCE_KEYS requires "${key}", but to_entrance_doc() does not write it`,
          unconditional: true,
        });
      }
    }
  }

  if (parkOnly && toNow && takeUpNow) {
    const writtenPark = extractParkDictKeys(toNow.body);
    const readPark = extractTakeUpParkKeys(takeUpNow.body);
    for (const key of parkOnly) {
      if (!writtenPark.has(key)) {
        findings.push({
          rule: "L72",
          path: file,
          line: toNow.startLine,
          message: `RunState PARK_ONLY key "${key}" is not written in to_now_doc()`,
          unconditional: true,
        });
      }
      if (!readPark.has(key)) {
        findings.push({
          rule: "L72",
          path: file,
          line: takeUpNow.startLine,
          message: `RunState PARK_ONLY key "${key}" is not restored in take_up_now()`,
          unconditional: true,
        });
      }
    }
    for (const key of writtenPark) {
      if (!parkOnly.has(key)) {
        findings.push({
          rule: "L72",
          path: file,
          line: toNow.startLine,
          message: `RunState to_now_doc() writes park key "${key}" missing from PARK_ONLY`,
          unconditional: true,
        });
      }
    }
    for (const key of readPark) {
      if (!parkOnly.has(key)) {
        findings.push({
          rule: "L72",
          path: file,
          line: takeUpNow.startLine,
          message: `RunState take_up_now() reads park key "${key}" missing from PARK_ONLY`,
          unconditional: true,
        });
      }
    }
  }

  return findings;
}

export function lintL72(file, rel, text) {
  const findings = [];
  if (SIM_PROCESS_DIR.test(rel) && text.includes("_process(")) {
    const lines = text.split("\n");
    for (let i = 0; i < lines.length; i++) {
      const code = stripComment(lines[i]);
      if (/^\t*func\s+_process\s*\(/.test(code)) {
        findings.push({
          rule: "L72",
          path: file,
          line: i + 1,
          message:
            "func _process() in simulation layer (boss/combat/movement/world); step gameplay in _physics_process() or move visuals to presentation/",
        });
      }
    }
  }
  if (rel === "src/core/run_state.gd") {
    findings.push(...lintRunStateParity(file, text));
  }
  return findings;
}
