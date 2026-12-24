import { spawn } from "node:child_process";
import { existsSync, readdirSync, statSync } from "node:fs";
import { homedir } from "node:os";
import path from "node:path";
import { createInterface } from "node:readline";
import { isMain, parseCliArgs } from "./lib/cli.mjs";

const HELP = `What the Claude agents of this project used, read from their own session records.

  npm run agents:cost                          the last 24 hours, one line per branch
  npm run agents:cost -- --hours 3 --by effort
  npm run agents:cost -- --by action           what the money went into: reading, waiting, git, tests
  npm run agents:cost -- --json

--by branch | model | effort | action | hour. Dollars are list prices, a measure to compare with, not a bill.
Codex and Gemini agents keep other records and are not in here.`;

// quirk: dollars per million tokens: fresh input, output, read from the cache. platform.claude.com, December 2026.
const PRICES = [
  [/opus-5-[56]/, 4, 20, 0.2],
  [/sonnet-5/, 2, 10, 0.1],
  [/haiku-5-5/, 0.1, 0.5, 0.01],
  [/fable-5-2/, 8, 40, 0.2],
];

export function dollars(model, usage) {
  const price = PRICES.find(([name]) => name.test(model));
  if (!price) return null;
  const [, fresh, out, read] = price;
  const written = usage.cache_creation_input_tokens ?? 0;
  const long = usage.cache_creation?.ephemeral_1h_input_tokens ?? 0;
  return (
    ((usage.input_tokens ?? 0) * fresh +
      long * fresh * 2 +
      (written - long) * fresh * 1.25 +
      (usage.cache_read_input_tokens ?? 0) * read +
      (usage.output_tokens ?? 0) * out) /
    1e6
  );
}

const ACTIONS = [
  ["wait", /--list\b|pool\/line|\/tasks\/\w+\.output|\bsleep \d|\btail\b[^|]*\.(?:log|out)\b/],
  ["test, film, import", /shorttest|macrun|cpuq|lookq|sketch:|agent-play|node --test|\bnpm /],
  ["git", /\bgit /],
  ["read", /\b(?:sed -n|cat|head|tail|grep|rg|ls|find)\b/],
];

export function actionOf(tool) {
  if (/background_wait|TaskStop|t3_queue/.test(tool.name)) return "wait";
  if (/thread_|delegate/.test(tool.name)) return "messages";
  if (tool.name === "Read") return "read";
  if (tool.name !== "Bash") return "other";
  return ACTIONS.find(([, ask]) => ask.test(tool.input?.command ?? ""))?.[0] ?? "other";
}

// quirk: one answer is written as several rows that repeat its usage, so rows are joined by the answer's id.
export function addRow(answers, line) {
  let row;
  try {
    row = JSON.parse(line);
  } catch {
    return;
  }
  const { id, model, usage, content = [] } = row.message ?? {};
  if (row.type !== "assistant" || !id || !usage || model === "<synthetic>") return;
  const seen = answers.get(id) ?? { tools: [], usage };
  if ((usage.output_tokens ?? 0) >= (seen.usage.output_tokens ?? 0)) seen.usage = usage;
  seen.tools.push(...content.filter((part) => part.type === "tool_use").map(actionOf));
  Object.assign(seen, { model, effort: row.effort ?? "?", at: row.timestamp });
  seen.branch = row.gitBranch || path.basename(row.cwd ?? "?");
  answers.set(id, seen);
}

const KEYS = {
  branch: (a) => a.branch,
  model: (a) => a.model,
  effort: (a) => `${a.model} ${a.effort}`,
  hour: (a) => a.at.slice(0, 13),
};

export function summary(answers, { by = "branch", since = "" } = {}) {
  const rows = new Map();
  for (const answer of answers.values()) {
    if (answer.at < since) continue;
    const { usage } = answer;
    const cost = dollars(answer.model, usage);
    const actions = answer.tools.length ? answer.tools : ["end of a turn"];
    const names = by === "action" ? actions : [KEYS[by](answer)];
    const context =
      (usage.input_tokens ?? 0) +
      (usage.cache_creation_input_tokens ?? 0) +
      (usage.cache_read_input_tokens ?? 0);
    for (const name of names) {
      const row = rows.get(name) ?? { name, calls: 0, dollars: 0, waits: 0, context: 0, out: 0 };
      const share = 1 / names.length;
      row.calls += share;
      row.dollars += (cost ?? 0) * share;
      row.waits += actions.every((action) => action === "wait") ? share : 0;
      row.context += context * share;
      row.out += (usage.output_tokens ?? 0) * share;
      row.unpriced ||= cost === null;
      rows.set(name, row);
    }
  }
  return [...rows.values()].sort((a, b) => b.dollars - a.dollars);
}

export function render(rows, limit = 30) {
  const total = rows.reduce((sum, row) => sum + row.dollars, 0);
  const calls = rows.reduce((sum, row) => sum + row.calls, 0);
  const lines = rows
    .slice(0, limit)
    .map((row) =>
      [
        `$${row.dollars.toFixed(0)}`.padStart(6),
        `${((100 * row.dollars) / (total || 1)).toFixed(0)}%`.padStart(5),
        row.calls.toFixed(0).padStart(7),
        `${(row.context / row.calls / 1000).toFixed(0)}k`.padStart(8),
        `${((100 * row.waits) / row.calls).toFixed(0)}%`.padStart(9),
        `  ${row.name}${row.unpriced && !row.dollars ? " (no price known)" : ""}`,
      ].join(""),
    );
  if (rows.length > limit) lines.push(`       and ${rows.length - limit} more`);
  return [
    "  list share  calls  memory only waits",
    ...lines,
    `$${total.toFixed(0)} at list price, ${calls.toFixed(0)} calls`,
  ].join("\n");
}

function recordsSince(base, since) {
  if (!existsSync(base)) return [];
  return readdirSync(base, { recursive: true })
    .filter((file) => file.includes("scrapkeep") && file.endsWith(".jsonl"))
    .map((file) => path.join(base, file))
    .filter((file) => statSync(file).mtimeMs >= since);
}

// quirk: a record holds every picture the agent saw and reaches 1 GB; grep hands over only the answers.
async function readRecord(file, answers) {
  const grep = spawn("grep", ["-a", '"type":"assistant"', file], {
    env: { ...process.env, LC_ALL: "C" },
    stdio: ["ignore", "pipe", "inherit"],
  });
  for await (const line of createInterface({ input: grep.stdout })) addRow(answers, line);
}

export async function collect(base, since) {
  const files = recordsSince(base, since);
  const answers = new Map();
  const next = async () => {
    for (let file = files.pop(); file; file = files.pop()) await readRecord(file, answers);
  };
  await Promise.all(Array.from({ length: 6 }, next));
  return answers;
}

async function main() {
  const { values: args } = parseCliArgs(process.argv.slice(2), {
    flags: ["json", "help"],
    values: ["hours", "by"],
  });
  const hours = Number(args.hours ?? 24);
  const by = args.by ?? "branch";
  if (args.help || !(hours > 0) || !(by in KEYS || by === "action")) {
    console.log(HELP);
    process.exitCode = args.help ? 0 : 2;
    return;
  }
  const since = Date.now() - hours * 3_600_000;
  const base = path.join(
    process.env.CLAUDE_CONFIG_DIR ?? path.join(homedir(), ".claude"),
    "projects",
  );
  const rows = summary(await collect(base, since), { by, since: new Date(since).toISOString() });
  console.log(args.json ? JSON.stringify(rows, null, 2) : render(rows));
}

if (isMain(import.meta.url)) await main();
