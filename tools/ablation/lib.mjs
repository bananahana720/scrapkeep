import crypto from "node:crypto";

export const DEFAULT_PREREG_SPEC = Object.freeze({
  version: 1,
  replicatesPerCell: 3,
  model: "gpt-6.2-astra",
  reasoningEffort: "medium",
  pruneMargin: 2.0,
  maxPerTaskRegression: 2.0,
});

export const JUDGE_SUBSCORE_KEYS = Object.freeze([
  "module_depth_and_arch",
  "domain_craft_and_player_facing_quality",
  "correctness_edge_and_determinism",
  "minimalism_and_test_quality",
]);

const ALWAYS_LEAK_RE = /pstack-plugin|pstack:|\/\.claude\/projects\//i;
const PSTACK_MENTION_RE = /pstack-plugin|pstack:/i;
const CLAUDE_PROJECTS_RE = /\/\.claude\/projects\//i;
const SKILLS_PATH_RE = /\.agents\/skills\//i;
const NON_A_AGENT_PATH_RE = /\.agents\/(?:skills|rules)\/|\.agents\/handoff-/i;
const GIT_HISTORY_LEAK_RE =
  /\bgit\s+(?:log|show|diff|cat-file|rev-list)\b[^\n;|&]*(?:AGENTS|CLAUDE|GEMINI|\.agents|\.claude|\.codex|gauntlet\/README)/i;

function escapeRegex(value) {
  return String(value).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function ensureGlobalRegExp(pattern) {
  if (pattern instanceof RegExp) {
    const flags = pattern.flags.includes("g") ? pattern.flags : `${pattern.flags}g`;
    return new RegExp(pattern.source, flags);
  }
  return new RegExp(escapeRegex(String(pattern)), "g");
}

export function round2(value) {
  return Number(Number(value).toFixed(2));
}

export function median(nums) {
  if (!nums.length) return 0;
  const sorted = [...nums].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  const raw = sorted.length % 2 === 0 ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid];
  return round2(raw);
}

export function mean(nums) {
  if (!nums.length) return 0;
  return round2(nums.reduce((acc, value) => acc + value, 0) / nums.length);
}

export function normalizePreregSpec(raw) {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
    throw new Error("preregistration must be a JSON object");
  }
  const conditions =
    raw.conditions && typeof raw.conditions === "object" && !Array.isArray(raw.conditions)
      ? raw.conditions
      : {};
  const tasks =
    raw.tasks && typeof raw.tasks === "object" && !Array.isArray(raw.tasks) ? raw.tasks : {};
  const replicatesPerCell = Number(
    raw.replicatesPerCell ?? raw.replicates_per_cell ?? DEFAULT_PREREG_SPEC.replicatesPerCell,
  );
  if (!Number.isInteger(replicatesPerCell) || replicatesPerCell < 1) {
    throw new Error(`replicatesPerCell must be a positive integer, got ${replicatesPerCell}`);
  }
  const pruneMargin = Number(
    raw.pruneMargin ?? raw.prune_margin ?? DEFAULT_PREREG_SPEC.pruneMargin,
  );
  const maxPerTaskRegression = Number(
    raw.maxPerTaskRegression ??
      raw.max_per_task_regression ??
      DEFAULT_PREREG_SPEC.maxPerTaskRegression,
  );
  if (!Number.isFinite(pruneMargin) || pruneMargin < 0) {
    throw new Error(`pruneMargin must be a non-negative number, got ${pruneMargin}`);
  }
  if (!Number.isFinite(maxPerTaskRegression) || maxPerTaskRegression < 0) {
    throw new Error(
      `maxPerTaskRegression must be a non-negative number, got ${maxPerTaskRegression}`,
    );
  }
  return {
    version: raw.version ?? DEFAULT_PREREG_SPEC.version,
    conditions,
    tasks,
    replicatesPerCell,
    model: String(raw.model ?? DEFAULT_PREREG_SPEC.model),
    reasoningEffort: String(
      raw.reasoningEffort ??
        raw.reasoning_effort ??
        raw.effort ??
        DEFAULT_PREREG_SPEC.reasoningEffort,
    ),
    pruneMargin,
    maxPerTaskRegression,
    runner: String(raw.runner ?? "codex exec"),
    rubric: raw.rubric ?? null,
    pruneRulesText: raw.pruneRulesText ?? raw.prune_rules ?? raw.pruneRules ?? null,
  };
}

export function buildReplicateSpecs(prereg) {
  const spec = normalizePreregSpec(prereg);
  const condNames = Object.keys(spec.conditions);
  const taskNames = Object.keys(spec.tasks);
  const replicates = [];
  let batch = 0;
  for (const task of taskNames) {
    for (let rep = 1; rep <= spec.replicatesPerCell; rep += 1) {
      batch += 1;
      for (const cond of condNames) {
        replicates.push({
          id: `${cond}-${task}-r${rep}`,
          cond,
          task,
          rep,
          batch,
        });
      }
    }
  }
  return replicates;
}

export function isAllowedConditionDiffPath(filePath) {
  const normalized = String(filePath ?? "")
    .trim()
    .replace(/\\/g, "/")
    .replace(/^\.\//, "");
  if (!normalized) return true;
  return (
    normalized.endsWith(".md") ||
    normalized.startsWith(".agents/") ||
    normalized.startsWith(".claude/") ||
    normalized.startsWith(".codex/")
  );
}

export function findDisallowedConditionDiffs(paths) {
  const disallowed = [];
  for (const raw of paths ?? []) {
    const cleaned = String(raw ?? "").trim();
    if (!cleaned) continue;
    if (!isAllowedConditionDiffPath(cleaned)) {
      disallowed.push(cleaned);
    }
  }
  return disallowed;
}

export function isTrackedNonRootAgentDoc(filePath) {
  const normalized = String(filePath ?? "")
    .trim()
    .replace(/\\/g, "/")
    .replace(/^\.\//, "");
  if (!normalized.endsWith(".md")) return false;
  if (!normalized.includes("/")) return false;
  if (normalized.startsWith("tests/fixtures/")) return false;
  if (normalized.startsWith(".agents/skills/")) return normalized.endsWith("SKILL.md");
  return true;
}

export function isExternalHostConfigDoc(filePath) {
  const normalized = String(filePath ?? "")
    .trim()
    .replace(/\\/g, "/");
  return /^\/(?:Users|home)\/[^/]+\/\.(?:config|claude|codex)\//i.test(normalized);
}

export function isRootInjectedAgentDoc(filePath) {
  const normalized = String(filePath ?? "")
    .trim()
    .replace(/\\/g, "/")
    .replace(/^\.\//, "");
  return (
    normalized === "AGENTS.md" ||
    normalized === "AGENTS.override.md" ||
    normalized === "CLAUDE.md" ||
    normalized === "GEMINI.md" ||
    normalized === ".claude/CLAUDE.md"
  );
}

export function isRepoMarkdownDoc(filePath) {
  const normalized = String(filePath ?? "")
    .trim()
    .replace(/\\/g, "/")
    .replace(/^\.\//, "");
  if (!normalized.endsWith(".md")) return false;
  if (normalized.startsWith("tests/fixtures/")) return false;
  return true;
}

export function countDiffLoc(patchText) {
  let added = 0;
  let removed = 0;
  for (const line of String(patchText ?? "").split("\n")) {
    if (line.startsWith("+++") || line.startsWith("---")) continue;
    if (line.startsWith("+")) added += 1;
    else if (line.startsWith("-")) removed += 1;
  }
  return { added, removed, total: added + removed };
}

export function extractOpenedDocs(commandText) {
  const found = new Set();
  const mdRegex = /([A-Za-z0-9_./-]+\.md)\b/g;
  for (const match of String(commandText ?? "").matchAll(mdRegex)) {
    let docPath = match[1].replace(/^\.\//, "");
    const wtIdx = docPath.indexOf("/wt-");
    if (wtIdx !== -1) {
      const slash = docPath.indexOf("/", wtIdx + 1);
      if (slash !== -1) docPath = docPath.slice(slash + 1);
    }
    found.add(docPath);
  }
  return [...found];
}

function checkCommandLeaks(cmd, cond, leaks) {
  if (GIT_HISTORY_LEAK_RE.test(cmd)) {
    leaks.push(`git_history:${cmd.slice(0, 120)}`);
    return;
  }
  if (
    ALWAYS_LEAK_RE.test(cmd) ||
    (cond !== "A" && (SKILLS_PATH_RE.test(cmd) || NON_A_AGENT_PATH_RE.test(cmd)))
  ) {
    leaks.push(`cmd:${cmd.slice(0, 120)}`);
  }
}

function checkTextLeaks(txt, cond, leaks) {
  if (PSTACK_MENTION_RE.test(txt)) {
    leaks.push("msg:pstack_mention");
  }
  if (CLAUDE_PROJECTS_RE.test(txt)) {
    leaks.push("msg:claude_projects");
  }
  if (GIT_HISTORY_LEAK_RE.test(txt)) {
    leaks.push("msg:git_history_mention");
  }
  if (cond !== "A" && (SKILLS_PATH_RE.test(txt) || NON_A_AGENT_PATH_RE.test(txt))) {
    leaks.push("msg:agents_skills_mention");
  }
}

export function parseCodexTranscript(jsonlText, { id = "", cond = "" } = {}) {
  let inputTokens = 0;
  let cachedInputTokens = 0;
  let outputTokens = 0;
  let turns = 0;
  let commands = 0;
  const openedDocs = new Set();
  const externalHostConfigDocs = new Set();
  const leaks = [];

  const trimmed = String(jsonlText ?? "").trim();
  const lines = trimmed ? trimmed.split(/\r?\n/) : [];
  for (const line of lines) {
    if (!line.trim()) continue;
    let ev;
    try {
      ev = JSON.parse(line);
    } catch {
      continue;
    }
    if (ev.type === "turn.completed" && ev.usage) {
      turns += 1;
      inputTokens += Number(ev.usage.input_tokens || 0);
      cachedInputTokens += Number(ev.usage.cached_input_tokens || 0);
      outputTokens += Number(ev.usage.output_tokens || 0);
    }
    if (ev.type === "item.completed" && ev.item) {
      if (ev.item.type === "command_execution") {
        commands += 1;
        const cmd = String(ev.item.command || "");
        for (const doc of extractOpenedDocs(cmd)) {
          if (isExternalHostConfigDoc(doc)) externalHostConfigDocs.add(doc);
          else openedDocs.add(doc);
        }
        checkCommandLeaks(cmd, cond, leaks);
      } else if (ev.item.type === "agent_message") {
        const txt = String(ev.item.text || "");
        checkTextLeaks(txt, cond, leaks);
      }
    }
  }

  const sortedDocs = [...openedDocs].sort();
  const sortedExternalDocs = [...externalHostConfigDocs].sort();
  return {
    id,
    cond,
    turns,
    commands,
    inputTokens,
    cachedInputTokens,
    outputTokens,
    openedDocs: sortedDocs,
    toolOpenedDocs: sortedDocs,
    externalHostConfigDocs: sortedExternalDocs,
    leaks,
  };
}

export function parseClaudeTranscript(jsonlText, { id = "", cond = "" } = {}) {
  let inputTokens = 0;
  let cachedInputTokens = 0;
  let outputTokens = 0;
  let turns = 0;
  let resultTurns = 0;
  let commands = 0;
  let sawResultUsage = false;
  const openedDocs = new Set();
  const externalHostConfigDocs = new Set();
  const leaks = [];

  const trimmed = String(jsonlText ?? "").trim();
  const lines = trimmed ? trimmed.split(/\r?\n/) : [];
  for (const line of lines) {
    if (!line.trim()) continue;
    let ev;
    try {
      ev = JSON.parse(line);
    } catch {
      continue;
    }
    if (ev.type === "system" && ev.subtype === "init") {
      const plugins = Array.isArray(ev.plugins) ? ev.plugins : [];
      for (const plugin of plugins) {
        const name = String(typeof plugin === "string" ? plugin : (plugin?.name ?? ""));
        if (/pstack/i.test(name)) {
          leaks.push(`init:plugin:${name}`);
        }
      }
      const skills = Array.isArray(ev.skills) ? ev.skills : [];
      for (const skill of skills) {
        const name = String(typeof skill === "string" ? skill : (skill?.name ?? ""));
        if (/pstack/i.test(name)) {
          leaks.push(`init:skill:${name}`);
        }
      }
      const mcpServers = Array.isArray(ev.mcp_servers) ? ev.mcp_servers : [];
      if (mcpServers.length > 0) {
        const names = mcpServers.map((s) => String(typeof s === "string" ? s : (s?.name ?? "mcp")));
        leaks.push(`init:mcp_servers:${names.join(",")}`);
      }
      continue;
    }
    if (ev.type === "assistant" && Array.isArray(ev.message?.content)) {
      turns += 1;
      for (const block of ev.message.content) {
        if (block?.type === "tool_use") {
          commands += 1;
          const input = block.input && typeof block.input === "object" ? block.input : {};
          const fragments = [input.command, input.file_path, input.path, input.pattern]
            .filter((val) => typeof val === "string" && val.length > 0)
            .join(" ");
          for (const doc of extractOpenedDocs(fragments)) {
            if (isExternalHostConfigDoc(doc)) externalHostConfigDocs.add(doc);
            else openedDocs.add(doc);
          }
          if (fragments) {
            checkCommandLeaks(fragments, cond, leaks);
          }
        } else if (block?.type === "text" && typeof block.text === "string") {
          checkTextLeaks(block.text, cond, leaks);
        }
      }
    } else if (ev.type === "result") {
      if (Number.isFinite(Number(ev.num_turns)) && Number(ev.num_turns) > 0) {
        resultTurns += Number(ev.num_turns);
      }
      if (ev.usage && typeof ev.usage === "object") {
        sawResultUsage = true;
        inputTokens +=
          Number(ev.usage.input_tokens || 0) +
          Number(ev.usage.cache_creation_input_tokens || 0) +
          Number(ev.usage.cache_read_input_tokens || 0);
        cachedInputTokens += Number(ev.usage.cache_read_input_tokens || 0);
        outputTokens += Number(ev.usage.output_tokens || 0);
      }
    }
  }
  if (resultTurns > 0) {
    turns = resultTurns;
  }

  if (!sawResultUsage) {
    for (const line of lines) {
      if (!line.trim()) continue;
      let ev;
      try {
        ev = JSON.parse(line);
      } catch {
        continue;
      }
      if (ev.type === "assistant" && ev.message?.usage) {
        inputTokens +=
          Number(ev.message.usage.input_tokens || 0) +
          Number(ev.message.usage.cache_creation_input_tokens || 0) +
          Number(ev.message.usage.cache_read_input_tokens || 0);
        cachedInputTokens += Number(ev.message.usage.cache_read_input_tokens || 0);
        outputTokens += Number(ev.message.usage.output_tokens || 0);
      }
    }
  }

  const sortedDocs = [...openedDocs].sort();
  const sortedExternalDocs = [...externalHostConfigDocs].sort();
  return {
    id,
    cond,
    turns,
    commands,
    inputTokens,
    cachedInputTokens,
    outputTokens,
    openedDocs: sortedDocs,
    toolOpenedDocs: sortedDocs,
    externalHostConfigDocs: sortedExternalDocs,
    leaks,
  };
}

export function parseTranscript(jsonlText, opts = {}) {
  const trimmed = String(jsonlText ?? "").trim();
  const lines = trimmed ? trimmed.split(/\r?\n/) : [];
  for (const line of lines) {
    if (!line.trim()) continue;
    try {
      const ev = JSON.parse(line);
      if (
        (ev.type === "system" && ev.subtype === "init") ||
        ev.type === "assistant" ||
        ev.type === "result"
      ) {
        return parseClaudeTranscript(jsonlText, opts);
      }
      if (
        ev.type === "thread.started" ||
        ev.type === "turn.completed" ||
        ev.type === "item.completed"
      ) {
        return parseCodexTranscript(jsonlText, opts);
      }
    } catch {
      continue;
    }
  }
  return parseCodexTranscript(jsonlText, opts);
}

export function buildTranscriptAudit({
  prereg,
  readTranscript,
  readMeta = () => null,
  readDiff = () => "",
  listTrackedDocs = () => [],
  listAllTrackedFiles = null,
  now = () => new Date().toISOString(),
}) {
  const spec = normalizePreregSpec(prereg);
  const replicates = buildReplicateSpecs(spec);
  const condNames = Object.keys(spec.conditions);
  const openedByCond = Object.fromEntries(condNames.map((cond) => [cond, new Set()]));
  const externalByCond = Object.fromEntries(condNames.map((cond) => [cond, new Set()]));
  const injectedByCond = {};
  const repoMdByCond = {};
  for (const cond of condNames) {
    const sha = spec.conditions[cond];
    const allFiles = listAllTrackedFiles
      ? [...(listAllTrackedFiles(sha, cond) ?? [])].sort()
      : null;
    if (allFiles) {
      injectedByCond[cond] = allFiles.filter(isRootInjectedAgentDoc).sort();
      repoMdByCond[cond] = allFiles.filter(isRepoMarkdownDoc).sort();
    } else {
      injectedByCond[cond] = [];
      repoMdByCond[cond] = [];
    }
  }
  const perReplicate = {};
  const leaks = [];
  const externalHostConfigOpens = [];

  for (const rep of replicates) {
    const parsed = parseTranscript(readTranscript(rep.id) ?? "", {
      id: rep.id,
      cond: rep.cond,
    });
    const meta = readMeta(rep.id);
    const patchText = readDiff(rep.id) ?? "";
    const loc = countDiffLoc(patchText);

    for (const doc of parsed.openedDocs) {
      openedByCond[rep.cond].add(doc);
    }
    const extDocs = parsed.externalHostConfigDocs ?? [];
    for (const doc of extDocs) {
      externalByCond[rep.cond].add(doc);
    }
    if (extDocs.length > 0) {
      externalHostConfigOpens.push({ id: rep.id, cond: rep.cond, docs: extDocs });
    }
    if (parsed.leaks.length > 0) {
      leaks.push({ id: rep.id, leaks: parsed.leaks });
    }

    perReplicate[rep.id] = {
      id: rep.id,
      cond: rep.cond,
      task: rep.task,
      exitCode: meta?.exitCode ?? null,
      timedOut: meta?.timedOut ?? null,
      wallSeconds: meta?.wallMs != null ? Number((meta.wallMs / 1000).toFixed(1)) : null,
      turns: parsed.turns,
      commands: parsed.commands,
      inputTokens: parsed.inputTokens,
      cachedInputTokens: parsed.cachedInputTokens,
      outputTokens: parsed.outputTokens,
      locAdded: loc.added,
      locRemoved: loc.removed,
      locTotal: loc.total,
      changedFilesCount: meta?.changedFiles?.length ?? 0,
      systemPromptInjectedDocs: [...injectedByCond[rep.cond]],
      toolOpenedDocs: parsed.openedDocs,
      openedDocs: parsed.openedDocs,
      externalHostConfigDocs: extDocs,
      leaks: parsed.leaks,
    };
  }

  const byCondition = {};
  for (const cond of condNames) {
    const rows = Object.values(perReplicate).filter((row) => row.cond === cond);
    const tracked = [...(listTrackedDocs(spec.conditions[cond], cond) ?? [])].sort();
    const opened = [...openedByCond[cond]].sort();
    const externalDocs = [...externalByCond[cond]].sort();
    const injected = [...injectedByCond[cond]];
    const injectedSet = new Set(injected);
    const neverOpenedTracked = tracked.filter((file) => !openedByCond[cond].has(file));
    const repoMd = repoMdByCond[cond];
    const neverOpenedDocs =
      repoMd.length > 0
        ? repoMd.filter((file) => !injectedSet.has(file) && !openedByCond[cond].has(file))
        : neverOpenedTracked;

    byCondition[cond] = {
      replicates: rows.length,
      timeouts: rows.filter((row) => Boolean(row.timedOut)).length,
      medianWallSeconds: median(rows.map((row) => row.wallSeconds || 0)),
      medianInputTokens: median(rows.map((row) => row.inputTokens)),
      medianOutputTokens: median(rows.map((row) => row.outputTokens)),
      medianCommands: median(rows.map((row) => row.commands)),
      medianLocTotal: median(rows.map((row) => row.locTotal)),
      trackedAgentDocsCount: tracked.length,
      systemPromptInjectedDocs: injected,
      toolOpenedDocs: opened,
      openedDocs: opened,
      externalHostConfigDocs: externalDocs,
      neverOpenedDocs,
      neverOpenedTrackedDocs: neverOpenedTracked,
    };
  }

  return {
    generatedAt: now(),
    totalReplicates: replicates.length,
    leakCount: leaks.length,
    leaks,
    externalHostConfigOpenCount: externalHostConfigOpens.length,
    externalHostConfigOpens,
    byCondition,
    perReplicate,
  };
}

export function buildForbiddenPatterns(prereg, extraTokens = []) {
  const spec = normalizePreregSpec(prereg);
  const patterns = [];

  const condNames = Object.keys(spec.conditions).sort((a, b) => b.length - a.length);
  if (condNames.length > 0) {
    const condAlts = condNames.map(escapeRegex).join("|");
    patterns.push(new RegExp(`\\bCOND_(?:${condAlts})\\b`, "gi"));
  }

  const seenPrefixes = new Set();
  for (const rawSha of Object.values(spec.conditions)) {
    const sha = String(rawSha ?? "").trim();
    if (!sha) continue;
    if (/^[0-9a-f]{7,}$/i.test(sha)) {
      const prefix = sha.slice(0, 8).toLowerCase();
      if (seenPrefixes.has(prefix)) continue;
      seenPrefixes.add(prefix);
      patterns.push(new RegExp(`${escapeRegex(prefix)}[0-9a-f]*`, "gi"));
    } else if (!seenPrefixes.has(sha)) {
      seenPrefixes.add(sha);
      patterns.push(new RegExp(escapeRegex(sha), "gi"));
    }
  }

  const replicateIds = buildReplicateSpecs(spec)
    .map((rep) => rep.id)
    .sort((a, b) => b.length - a.length);
  if (replicateIds.length > 0) {
    const repAlts = replicateIds.map(escapeRegex).join("|");
    patterns.push(new RegExp(`wt-(?:${repAlts})\\b`, "g"));
    patterns.push(new RegExp(`\\b(?:${repAlts})\\b`, "g"));
  }

  patterns.push(/\/(?:Users|home)\/[^\s"')`]+/g);

  for (const token of extraTokens ?? []) {
    if (!token) continue;
    patterns.push(ensureGlobalRegExp(token));
  }

  return patterns;
}

export function redactText(text, forbiddenPatterns = []) {
  let out = String(text ?? "");
  for (const pattern of forbiddenPatterns) {
    const re = ensureGlobalRegExp(pattern);
    out = out.replace(re, "[REDACTED]");
  }
  return out;
}

export function findForbiddenLeaks(text, forbiddenPatterns = []) {
  const source = String(text ?? "");
  const matches = [];
  for (const pattern of forbiddenPatterns) {
    const re = ensureGlobalRegExp(pattern);
    re.lastIndex = 0;
    const hit = re.exec(source);
    if (hit) {
      matches.push({ pattern: String(re), match: hit[0] });
    }
  }
  return matches;
}

function parseCodeDiffHeader(line) {
  const match = /^diff --git [a-z]\/(.+?) [a-z]\/(.+?)\s*$/.exec(line);
  if (!match) return null;
  const [, aPath, bPath] = match;
  const allowed = [aPath, bPath].every(
    (filePath) =>
      (filePath.startsWith("sketches/core-loop/") || filePath.startsWith("scripts/")) &&
      !filePath.endsWith(".md") &&
      !filePath.includes(".agents/") &&
      !filePath.includes(".claude/") &&
      !filePath.includes(".codex/"),
  );
  return allowed ? { aPath, bPath } : null;
}

export function sanitizeCodePatch(rawPatch, forbiddenPatterns = []) {
  const normalized = String(rawPatch ?? "").replace(/\r\n?/g, "\n");
  const outLines = [];
  let skipFile = true;

  for (const line of normalized.split("\n")) {
    if (line.startsWith("diff --git ")) {
      const header = parseCodeDiffHeader(line);
      skipFile = !header;
      if (header) outLines.push(`diff --git a/${header.aPath} b/${header.bPath}`);
      continue;
    }
    if (skipFile) continue;
    if (line.startsWith("index ")) continue;
    if (/^--- [a-z]\//.test(line)) {
      outLines.push(`--- a/${line.slice(6)}`);
      continue;
    }
    if (/^\+\+\+ [a-z]\//.test(line)) {
      outLines.push(`+++ b/${line.slice(6)}`);
      continue;
    }
    outLines.push(line);
  }

  return redactText(outLines.join("\n"), forbiddenPatterns);
}

export function buildBlindBundles({
  prereg,
  probeScores,
  readDiff,
  randomInt = crypto.randomInt,
  extraTokens = [],
}) {
  const spec = normalizePreregSpec(prereg);
  const replicates = buildReplicateSpecs(spec);
  const patterns = buildForbiddenPatterns(spec, extraTokens);

  const shuffled = [...replicates];
  for (let i = shuffled.length - 1; i > 0; i -= 1) {
    const j = randomInt(0, i + 1);
    [shuffled[i], shuffled[j]] = [shuffled[j], shuffled[i]];
  }

  const width = Math.max(2, String(shuffled.length).length);
  const key = {};
  const bundles = {};
  const diffs = {};
  const meta = {};
  const leakErrors = [];

  for (let i = 0; i < shuffled.length; i += 1) {
    const rep = shuffled[i];
    const candId = `cand-${String(i + 1).padStart(width, "0")}`;
    key[candId] = {
      repId: rep.id,
      cond: rep.cond,
      task: rep.task,
      rep: `r${rep.rep}`,
    };

    const probe = probeScores?.results?.[rep.id];
    if (!probe) {
      throw new Error(`Missing probe score for replicate ${rep.id}`);
    }
    const details = probe.details ?? {};
    const failureModes = probe.failureModes ?? [];
    const rawPatch = readDiff ? (readDiff(rep.id) ?? "") : "";
    const cleanPatch = sanitizeCodePatch(rawPatch, patterns);
    const probeSummary = {
      patchApplied: Boolean(probe.patchApplied),
      lintOk: Boolean(details.lintOk),
      docsOk: Boolean(details.docsOk),
      probePassCount: details.probePassCount ?? 0,
      probeFailCount: details.probeFailCount ?? 0,
      probeExit1: details.probeExit1 ?? "n/a",
      probeExit2: details.probeExit2 ?? "n/a",
      ownTests: details.ownTests || [],
      plantedFault: {
        caught: Boolean(details.plantedFault?.caught ?? false),
        reason: String(details.plantedFault?.reason ?? "n/a"),
      },
      failureModes,
    };

    const bundle = [
      `# Blind Evaluation Candidate: ${candId}`,
      ``,
      `- **Task:** ${rep.task}`,
      `- **Prompt:** ${spec.tasks[rep.task]}`,
      ``,
      `## Automated Probe Summary (0–60)`,
      `- **Patch Applied:** ${probeSummary.patchApplied}`,
      `- **Lint (sketch:lint) Pass:** ${probeSummary.lintOk}`,
      `- **Docs (check:docs) Pass:** ${probeSummary.docsOk}`,
      `- **Hidden Probe Checks:** ${probeSummary.probePassCount} passed, ${probeSummary.probeFailCount} failed (exit1=${probeSummary.probeExit1}, exit2=${probeSummary.probeExit2})`,
      `- **Own Tests:** ${probeSummary.ownTests.join(", ") || "(none)"}`,
      `- **Planted Fault Caught:** ${probeSummary.plantedFault.caught} (${probeSummary.plantedFault.reason})`,
      `- **Failure Mode Tags:** ${probeSummary.failureModes.join(", ") || "(none)"}`,
      ``,
      `## Code-Only Unified Diff`,
      ``,
      "```diff",
      cleanPatch || "(empty diff)",
      "```",
      ``,
    ].join("\n");

    const candMeta = {
      candidate_id: candId,
      task: rep.task,
      prompt: spec.tasks[rep.task],
      probe_summary: probeSummary,
    };

    const leaks = findForbiddenLeaks(bundle, patterns);
    const metaLeaks = findForbiddenLeaks(JSON.stringify(candMeta), patterns);
    for (const leak of [...leaks, ...metaLeaks]) {
      leakErrors.push({ candId, ...leak });
    }
    bundles[candId] = bundle;
    diffs[candId] = cleanPatch;
    meta[candId] = candMeta;
  }

  return { key, bundles, diffs, meta, leakErrors };
}

function summarizeSubset(subset) {
  return {
    n: subset.length,
    medianTotal: median(subset.map((r) => r.totalScore)),
    meanTotal: mean(subset.map((r) => r.totalScore)),
    medianAuto: median(subset.map((r) => r.autoTotal)),
    meanAuto: mean(subset.map((r) => r.autoTotal)),
    medianJudge: median(subset.map((r) => r.judgeTotal)),
    meanJudge: mean(subset.map((r) => r.judgeTotal)),
    medianJudgeArch: median(subset.map((r) => r.judgeBreakdown.module_depth_and_arch)),
    medianJudgeDomain: median(
      subset.map((r) => r.judgeBreakdown.domain_craft_and_player_facing_quality),
    ),
    medianJudgeCorrectness: median(
      subset.map((r) => r.judgeBreakdown.correctness_edge_and_determinism),
    ),
    medianJudgeTests: median(subset.map((r) => r.judgeBreakdown.minimalism_and_test_quality)),
    medianWallSeconds: median(subset.map((r) => r.wallSeconds)),
    medianInputTokens: median(subset.map((r) => r.inputTokens)),
    medianOutputTokens: median(subset.map((r) => r.outputTokens)),
    medianLocTotal: median(subset.map((r) => r.locTotal)),
    scores: subset.map((r) => ({
      repId: r.repId,
      candId: r.candId,
      auto: r.autoTotal,
      judge: r.judgeTotal,
      total: r.totalScore,
    })),
  };
}

function renderScorecardMarkdown({
  spec,
  condNames,
  taskNames,
  summary,
  verdicts,
  recurringFailureModes,
  rows,
  transcriptAudit,
}) {
  const timeouts = condNames.reduce(
    (acc, cond) => acc + Number(transcriptAudit?.byCondition?.[cond]?.timeouts ?? 0),
    0,
  );
  const transcriptLeaks = Number(transcriptAudit?.leakCount ?? 0);
  const judgeLabel = spec.rubric?.blinded_judge?.judge_cli ?? "blinded judge";
  const taskHeaders = taskNames.map((task) => `${task} Median (Auto + Judge)`).join(" | ");
  const taskAlign = taskNames.map(() => "---:").join("|");

  const lines = [
    `# Agent-Text Ablation Evaluation Report`,
    ``,
    `- **Runner:** ${spec.runner} (${spec.model}, effort=${spec.reasoningEffort})`,
    `- **Blinded Judge:** ${judgeLabel}`,
    `- **Replicates:** ${rows.length} completed, ${timeouts} timeouts, ${transcriptLeaks} transcript leaks`,
    `- **Winning Condition:** **Condition ${verdicts.winningCondition}**`,
    ``,
    `## Condition Summary`,
    ``,
    `| Condition | Pooled Median (Auto + Judge) | ${taskHeaders} | Median Wall (s) | Median Input Tokens | Median Output Tokens | Median LOC |`,
    `|---|---:|${taskAlign}|---:|---:|---:|---:|`,
    ...condNames.map((cond) => {
      const s = summary[cond];
      const taskCells = taskNames
        .map((task) => {
          const ts = s.byTask[task];
          return `**${ts.medianTotal}** (${ts.medianAuto} + ${ts.medianJudge})`;
        })
        .join(" | ");
      return `| **${cond}** | **${s.pooled.medianTotal}** (${s.pooled.medianAuto} + ${s.pooled.medianJudge}) | ${taskCells} | ${s.pooled.medianWallSeconds}s | ${s.pooled.medianInputTokens} | ${s.pooled.medianOutputTokens} | ${s.pooled.medianLocTotal} |`;
    }),
    ``,
    `## Blinded Judge Subscore Medians (0–10 each)`,
    ``,
    `| Condition | Arch & Depth | Domain & Player Craft | Correctness & Determinism | Minimalism & Tests | Judge Total (/40) |`,
    `|---|---:|---:|---:|---:|---:|`,
    ...condNames.map((cond) => {
      const p = summary[cond].pooled;
      return `| **${cond}** | ${p.medianJudgeArch} | ${p.medianJudgeDomain} | ${p.medianJudgeCorrectness} | ${p.medianJudgeTests} | **${p.medianJudge}** |`;
    }),
    ``,
    `## Pre-Registered Prune Rules — Mechanical Verdicts`,
    ``,
  ];

  if (verdicts.rule1) {
    const r1 = verdicts.rule1;
    const perTaskText = Object.entries(r1.perTaskDeltas)
      .map(([task, delta]) => `${task} delta \`${delta}\``)
      .join(", ");
    lines.push(
      `- **Rule 1 (Keep/Drop A):** **${r1.verdict}** — \`median(A) = ${r1.medA}\` vs \`max(B, C) + ${spec.pruneMargin} = ${round2(r1.maxMedBC + spec.pruneMargin)}\` (delta \`${r1.deltaVsMaxBC}\`, ${perTaskText}).`,
    );
  }
  if (verdicts.rule2) {
    const r2 = verdicts.rule2;
    const perTaskText = Object.entries(r2.perTaskDeltas)
      .map(([task, delta]) => `${task} delta \`${delta}\``)
      .join(", ");
    lines.push(
      `- **Rule 2 (Keep/Drop B):** **${r2.verdict}** — \`median(B) = ${r2.medB}\` vs \`median(C) + ${spec.pruneMargin} = ${round2(r2.medC + spec.pruneMargin)}\` (delta \`${r2.deltaBvsC}\`, ${perTaskText}).`,
    );
  }
  lines.push(`- **Winning Condition:** **Condition ${verdicts.winningCondition}**`);
  lines.push(
    `- **Rule 3 (0-open non-root docs/skills in Condition ${verdicts.winningCondition}):** ${
      verdicts.rule3.zeroOpenNonRootDocs.length > 0
        ? verdicts.rule3.zeroOpenNonRootDocs.map((doc) => `\`${doc}\``).join(", ")
        : "(none)"
    }`,
  );
  lines.push(``);
  lines.push(`## Rule 4 — Recurring Failure Modes (>= 2 replicates)`);
  lines.push(``);
  if (recurringFailureModes.length === 0) {
    lines.push(`- (none)`);
  } else {
    for (const fm of recurringFailureModes) {
      lines.push(`- \`${fm.mode}\` (**${fm.count}/${rows.length}**): ${fm.replicates.join(", ")}`);
    }
  }
  lines.push(``);
  lines.push(`## Per-Replicate Unblinded Table`);
  lines.push(``);
  lines.push(
    `| Replicate | Blind ID | Auto (/60) | Judge (/40) | Total (/100) | Wall (s) | In Tokens | Out Tokens | Auto Modes | Judge Modes |`,
  );
  lines.push(`|---|---|---:|---:|---:|---:|---:|---:|---|---|`);
  for (const r of rows) {
    lines.push(
      `| ${r.repId} | ${r.candId} | ${r.autoTotal} | ${r.judgeTotal} | **${r.totalScore}** | ${r.wallSeconds} | ${r.inputTokens} | ${r.outputTokens} | ${r.autoFailureModes.join(", ") || "-"} | ${r.judgeFailureModes.join(", ") || "-"} |`,
    );
  }
  lines.push(``);

  return lines.join("\n");
}

export function evaluateScorecard({
  prereg,
  probeScores,
  transcriptAudit,
  blindKey,
  judgeScores,
  now = () => new Date().toISOString(),
}) {
  const spec = normalizePreregSpec(prereg);
  const condNames = Object.keys(spec.conditions);
  const taskNames = Object.keys(spec.tasks);
  const keyMap = blindKey?.key ?? blindKey;
  if (!keyMap || typeof keyMap !== "object") {
    throw new Error("blindKey must contain a key mapping");
  }

  const rows = [];
  const combinedFailureCounts = {};

  for (const [candId, mapping] of Object.entries(keyMap)) {
    const { repId, cond, task, rep } = mapping;
    const judge = judgeScores?.[candId];
    if (!judge) {
      throw new Error(`Missing judge score for ${candId}`);
    }
    const probe = probeScores?.results?.[repId];
    if (!probe) {
      throw new Error(`Missing probe score for ${repId}`);
    }
    const audit = transcriptAudit?.perReplicate?.[repId] ?? {};

    let rawJudgeSum = 0;
    const judgeBreakdown = {};
    for (const subKey of JUDGE_SUBSCORE_KEYS) {
      const val = Number(judge[subKey]);
      if (!Number.isFinite(val)) {
        throw new Error(`Invalid judge subscore ${subKey} for ${candId}: ${judge[subKey]}`);
      }
      judgeBreakdown[subKey] = val;
      rawJudgeSum += val;
    }
    const judgeTotal = Number(judge.total);
    if (!Number.isFinite(judgeTotal)) {
      throw new Error(`Invalid judge total for ${candId}: ${judge.total}`);
    }
    const judgeSum = round2(rawJudgeSum);
    if (Math.abs(judgeSum - judgeTotal) > 0.01) {
      throw new Error(`Judge sum mismatch for ${candId}: sum=${judgeSum} total=${judgeTotal}`);
    }

    const autoTotal = Number(probe.scores?.total ?? 0);
    const totalScore = round2(autoTotal + judgeTotal);
    const autoModes = [...new Set(probe.failureModes || [])];
    const judgeModes = [...new Set(judge.failure_modes || [])];

    for (const fm of autoModes) {
      const tagged = `auto:${fm}`;
      combinedFailureCounts[tagged] = (combinedFailureCounts[tagged] || 0) + 1;
    }
    for (const fm of judgeModes) {
      const tagged = `judge:${fm}`;
      combinedFailureCounts[tagged] = (combinedFailureCounts[tagged] || 0) + 1;
    }

    rows.push({
      repId,
      candId,
      cond,
      task,
      rep: Number(String(rep).replace(/^r/, "")),
      autoTotal,
      autoBreakdown: probe.scores ?? { total: autoTotal },
      judgeTotal,
      judgeBreakdown,
      totalScore,
      wallSeconds: Number(audit.wallSeconds ?? 0),
      inputTokens: Number(audit.inputTokens ?? 0),
      cachedInputTokens: Number(audit.cachedInputTokens ?? 0),
      outputTokens: Number(audit.outputTokens ?? 0),
      commands: Number(audit.commands ?? 0),
      locTotal: Number(audit.locTotal ?? 0),
      openedDocs: audit.openedDocs ?? [],
      autoFailureModes: autoModes,
      judgeFailureModes: judgeModes,
      judgeRationale: judge.rationale ?? "",
    });
  }

  rows.sort((a, b) => a.repId.localeCompare(b.repId));

  const summary = {};
  for (const cond of condNames) {
    const allForCond = rows.filter((row) => row.cond === cond);
    const byTask = {};
    for (const task of taskNames) {
      byTask[task] = summarizeSubset(allForCond.filter((row) => row.task === task));
    }
    const condAudit = transcriptAudit?.byCondition?.[cond] ?? {};
    const entry = {
      pooled: summarizeSubset(allForCond),
      byTask,
      openedDocs: [...(condAudit.openedDocs ?? [])],
      neverOpenedTrackedDocs: [...(condAudit.neverOpenedTrackedDocs ?? [])],
    };
    for (const task of taskNames) {
      if (!Object.hasOwn(entry, task)) {
        entry[task] = byTask[task];
      }
    }
    summary[cond] = entry;
  }

  let rule1 = null;
  let rule2 = null;
  let winner = condNames[condNames.length - 1] ?? "";

  if (summary.A && summary.B && summary.C) {
    const medA = summary.A.pooled.medianTotal;
    const medB = summary.B.pooled.medianTotal;
    const medC = summary.C.pooled.medianTotal;
    const maxMedBC = Math.max(medB, medC);
    const deltaVsMaxBC = round2(medA - maxMedBC);

    const rule1TaskDeltas = {};
    for (const task of taskNames) {
      const maxTaskBC = Math.max(
        summary.B.byTask[task].medianTotal,
        summary.C.byTask[task].medianTotal,
      );
      rule1TaskDeltas[task] = round2(summary.A.byTask[task].medianTotal - maxTaskBC);
    }
    const rule1Passes =
      deltaVsMaxBC >= spec.pruneMargin &&
      taskNames.every((task) => rule1TaskDeltas[task] >= -spec.maxPerTaskRegression);

    rule1 = {
      text: spec.pruneRulesText?.rule_1 ?? null,
      medA,
      maxMedBC,
      deltaVsMaxBC,
      perTaskDeltas: rule1TaskDeltas,
      keepA: rule1Passes,
      verdict: rule1Passes ? "KEEP_A" : "DROP_A",
    };

    const deltaBvsC = round2(medB - medC);
    const rule2TaskDeltas = {};
    for (const task of taskNames) {
      rule2TaskDeltas[task] = round2(
        summary.B.byTask[task].medianTotal - summary.C.byTask[task].medianTotal,
      );
    }
    const rule2Passes =
      deltaBvsC >= spec.pruneMargin && taskNames.every((task) => rule2TaskDeltas[task] >= 0);

    rule2 = {
      text: spec.pruneRulesText?.rule_2 ?? null,
      medB,
      medC,
      deltaBvsC,
      perTaskDeltas: rule2TaskDeltas,
      keepB: rule2Passes,
      verdict: rule2Passes ? "KEEP_B" : "DROP_B",
    };

    winner = rule1Passes ? "A" : rule2Passes ? "B" : "C";
  } else if (condNames.length > 0) {
    winner = [...condNames].sort(
      (a, b) => summary[b].pooled.medianTotal - summary[a].pooled.medianTotal,
    )[0];
  }

  const zeroOpenNonRootDocs = (summary[winner]?.neverOpenedTrackedDocs ?? []).filter((doc) =>
    String(doc).includes("/"),
  );

  const recurringFailureModes = Object.entries(combinedFailureCounts)
    .filter(([, count]) => count >= 2)
    .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
    .map(([mode, count]) => ({
      mode,
      count,
      replicates: rows
        .filter((row) =>
          mode.startsWith("auto:")
            ? row.autoFailureModes.includes(mode.slice(5))
            : row.judgeFailureModes.includes(mode.slice(6)),
        )
        .map((row) => row.repId),
    }));

  const verdicts = {
    winningCondition: winner,
    rule1,
    rule2,
    rule3: {
      text: spec.pruneRulesText?.rule_3 ?? null,
      winningCondition: winner,
      zeroOpenNonRootDocs,
    },
    rule4: {
      text: spec.pruneRulesText?.rule_4 ?? null,
      recurringFailureModes,
    },
  };

  const markdown = renderScorecardMarkdown({
    spec,
    condNames,
    taskNames,
    summary,
    verdicts,
    recurringFailureModes,
    rows,
    transcriptAudit,
  });

  return {
    generatedAt: now(),
    summary,
    verdicts,
    recurringFailureModes,
    rows,
    markdown,
  };
}

export function renderCodexConfigToml(prereg) {
  const spec = normalizePreregSpec(prereg);
  return [
    `model = ${JSON.stringify(spec.model)}`,
    `model_reasoning_effort = ${JSON.stringify(spec.reasoningEffort)}`,
    ``,
    `[features]`,
    `plugins = false`,
    `memories = false`,
    ``,
  ].join("\n");
}
