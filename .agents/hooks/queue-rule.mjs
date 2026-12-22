import path from "node:path";

const QUEUES = new Set(["cpuq", "lookq", "macrun"]);
const PREFIXES = new Set(
  "command exec flock gamescope ionice nice nohup setsid stdbuf sudo systemd-run time timeout xvfb-run".split(
    " ",
  ),
);
const KEYWORDS = new Set("! { } coproc do elif else if then until while".split(" "));
const LOOPS = new Set(["for", "select", "until", "while"]);
const SHELLS = new Set(["bash", "sh", "zsh"]);
const ASSIGNMENT = /^([A-Za-z_]\w*)=/;
const ONE_TEST = /^(?:res:\/\/)?tests\/[\w-]+_test\.gd$/;
const INFO_FLAGS = new Set(["--version", "--help", "-h"]);

const has = (args, ...flags) => flags.some((flag) => args.includes(flag));
const verb = (args) => args.find((arg) => !arg.startsWith("-"));

const SCRIPTS = {
  "import-stamp": (args) => args[0] === "import" && ["import", 3],
  "sketch-fast": (args) => !has(args, "--dry-run", "--help", "--fold-timings") && ["fast", 4],
  "sketch-smoke": () => ["smoke", 4],
  "park-bakes": (args) => has(args, "--write") && ["bake", 2],
  "dev-console": (args) => {
    if (!["bench", "recipe", "run", "serve"].includes(verb(args))) return false;
    const drawn =
      has(args, "--drawn", "--windowed") || (verb(args) === "recipe" && !has(args, "--headless"));
    return [verb(args), drawn ? 4 : 2];
  },
  play: (args) => ![undefined, "help", "list"].includes(verb(args)) && ["play", 4],
  "agent-play": (args) =>
    (verb(args) === "start" && ["agent-play", 4]) || (verb(args) === "reach" && ["reach", 2]),
  "live-film": (args) => args.length > 0 && !has(args, "--help") && ["film", 4],
  "look-walk": (args) =>
    args.length > 0 &&
    !has(args, "--do", "--help") &&
    !args.some((a) => a.startsWith("--do=")) && ["look-walk", 4],
  "pacing-check": (args) => has(args, "--run") && ["pacing", 4],
  "frametime-check": (args) => !has(args, "--help") && ["frametime", 4],
  eyes: (args) => ["capture", "lane"].includes(args[0]) && ["eyes", 4],
};

const NPM_SCRIPTS = {
  "dev:console": ["dev-console"],
  "gauntlet:eyes": ["eyes"],
  "park:bake": ["park-bakes", "--write"],
  play: ["play"],
  "sketch:bots": ["sketch-smoke"],
  "sketch:fast": ["sketch-fast"],
  "sketch:frametime": ["frametime-check"],
  "sketch:gate": ["sketch-smoke"],
  "sketch:pacing": ["pacing-check"],
  "sketch:smoke": ["sketch-smoke"],
  "sketch:test": ["play", "test"],
};

function withoutHereDocuments(text) {
  const kept = [];
  let end = null;
  for (const line of text.split("\n")) {
    if (end !== null) {
      if (line.trim() === end) end = null;
      continue;
    }
    kept.push(line);
    end = /<<-?\s*(["']?)([A-Za-z_]\w*)\1/.exec(line)?.[2] ?? null;
  }
  return kept.join("\n");
}

export function splitCommand(command) {
  const text = withoutHereDocuments(String(command).replace(/\\\n/g, " "));
  const segments = [];
  let current = "";
  let quote = "";
  let background = false;
  const cut = () => {
    if (current.trim()) segments.push(current.trim());
    current = "";
  };
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (ch === "\\" && quote !== "'") {
      current += ch + (text[++i] ?? "");
    } else if (quote) {
      current += ch;
      if (ch === quote) quote = "";
    } else if (ch === '"' || ch === "'") {
      quote = ch;
      current += ch;
    } else if (ch === "#" && (i === 0 || /\s/.test(text[i - 1]))) {
      while (i + 1 < text.length && text[i + 1] !== "\n") i++;
    } else if (ch === "&" && (/[<>]/.test(text[i - 1] ?? "") || text[i + 1] === ">")) {
      current += ch;
    } else if (ch === "&" && text[i + 1] === "&") {
      cut();
      i++;
    } else if (ch === "&") {
      background = true;
      cut();
    } else if ("\n;|()`".includes(ch)) {
      cut();
    } else current += ch;
  }
  cut();
  return { segments, background };
}

export function shellWords(segment) {
  return (segment.match(/(?:\\.|"(?:\\.|[^"\\])*"|'[^']*'|[^\s"'\\])+/g) ?? []).map((word) =>
    word.replace(/"((?:\\.|[^"\\])*)"|'([^']*)'/g, (_, double, single) => double ?? single),
  );
}

function isQueue(words) {
  const [head = "", ...rest] = words;
  if (QUEUES.has(path.posix.basename(head))) return true;
  return head.startsWith("$") && rest.includes("--") && has(rest, "--cores", "--name");
}

function unwrap(tokens, isGodot) {
  const env = new Set();
  let words = tokens;
  let fanned = false;
  const startsSomething = (at) => {
    const name = path.posix.basename(words[at]);
    return (
      isGodot(words[at]) ||
      isQueue(words.slice(at)) ||
      SHELLS.has(name) ||
      ["env", "node", "npm"].includes(name)
    );
  };
  const jump = () => {
    const at = words.findIndex((_, i) => i > 0 && startsSomething(i));
    words = at < 0 ? [] : words.slice(at);
  };
  while (words.length) {
    const assigned = ASSIGNMENT.exec(words[0]);
    const name = path.posix.basename(words[0]);
    if (assigned) {
      env.add(assigned[1]);
      words = words.slice(1);
    } else if (KEYWORDS.has(words[0])) words = words.slice(1);
    else if (name === "env") {
      words = words.slice(1);
      while (words[0]?.startsWith("-")) words = words.slice(/^-[uC]$/.test(words[0]) ? 2 : 1);
    } else if (name === "xargs" || name === "parallel") {
      fanned = true;
      jump();
    } else if (name === "command" && /^-[vV]$/.test(words[1] ?? "")) words = [];
    else if (PREFIXES.has(name)) jump();
    else if (name === "find" && words.some((word) => /^-exec(dir)?$/.test(word))) {
      fanned = true;
      words = words.slice(words.findIndex((word) => /^-exec(dir)?$/.test(word)) + 1);
    } else break;
  }
  return { env, words, fanned };
}

function scriptRun(words) {
  const name = path.posix.basename(words[0]);
  if (name === "node") {
    const at = words.findIndex((word, i) => i > 0 && !word.startsWith("-"));
    if (at < 0 || words.slice(1, at).some((flag) => /^--(test|check)$|^-c$/.test(flag))) {
      return null;
    }
    const script = path.posix.basename(words[at], ".mjs");
    return words[at].endsWith(".mjs") ? (SCRIPTS[script]?.(words.slice(at + 1)) ?? null) : null;
  }
  if (name !== "npm") return null;
  const rest = words.slice(1).filter((word) => !["-s", "--silent"].includes(word));
  if (!["run", "run-script"].includes(rest[0])) return null;
  const known = NPM_SCRIPTS[rest[1]];
  if (!known) return null;
  const [script, ...fixed] = known;
  const passed = rest.includes("--") ? rest.slice(rest.indexOf("--") + 1) : [];
  return SCRIPTS[script]([...fixed, ...passed]) || null;
}

function singleTest(args) {
  const named = args.flatMap((arg, i) => (arg === "-s" || arg === "--script" ? [args[i + 1]] : []));
  return named.length === 1 && ONE_TEST.test(named[0] ?? "") && !has(args, "--editor", "--import");
}

function scan(command, tools, inherited, found) {
  const { segments, background } = splitCommand(command);
  if (background) found.fanned = true;
  for (const segment of segments) {
    const tokens = shellWords(segment);
    if (LOOPS.has(tokens[0])) found.fanned = true;
    const { env, words, fanned } = unwrap(tokens, tools.isGodot);
    const isolated = inherited || [...env].some((key) => tools.isolation.test(key));
    if (words[0] === "export") {
      if (words.some((word) => tools.isolation.test(word.split("=")[0]))) inherited = true;
      continue;
    }
    if (!words.length) continue;
    if (fanned) found.fanned = true;
    const name = path.posix.basename(words[0]);
    if (isQueue(words)) {
      const inner = unwrap(words.slice(words.indexOf("--") + 1), tools.isGodot);
      const safe = isolated || [...inner.env].some((key) => tools.isolation.test(key));
      if (words.includes("--") && inner.words.length && tools.isGodot(inner.words[0]) && !safe) {
        if (!inner.words.some((word) => INFO_FLAGS.has(word))) found.unisolated ??= segment;
      }
    } else if (SHELLS.has(name)) {
      const at = words.findIndex((word) => /^-[a-z]*c$/.test(word));
      if (at > 0 && words[at + 1]) scan(words[at + 1], tools, isolated, found);
    } else if (tools.isGodot(words[0])) {
      if (words.some((word) => INFO_FLAGS.has(word))) continue;
      const cores = words.includes("--import") ? 3 : words.includes("--headless") ? 2 : 4;
      const single = singleTest(words.slice(1));
      found.launches.push({ segment, label: "godot", cores, single, isolated, godot: true });
    } else {
      const run = scriptRun(words);
      if (run) found.launches.push({ segment, label: run[0], cores: run[1], isolated });
    }
  }
}

function queued(segment, label, cores, tree, isolate) {
  const [, assigned, rest] = /^((?:[A-Za-z_]\w*=(?:"[^"]*"|'[^']*'|\S)*\s+)*)(.*)$/s.exec(
    segment.replace(/^(?:(?:do|then|else|if|while|until|!|\{)\s+)+/, ""),
  );
  const home = isolate
    ? ["DATA", "CONFIG", "CACHE"]
        .map((kind) => `XDG_${kind}_HOME="$PWD/artifacts/local/h/${kind.toLowerCase()}" `)
        .join("")
    : "";
  return `${home}${assigned}~/.local/bin/cpuq --cores ${cores} --name ${tree}-${label} -- ${rest}`;
}

export function queueRefusal(command, { isGodot, isolation, root, held = false }) {
  const found = { launches: [], fanned: false, unisolated: null };
  scan(command, { isGodot, isolation }, false, found);
  const tree = path.basename(root ?? "worktree").slice(0, 11);
  if (found.unisolated) {
    const line = found.unisolated.replace(
      /\s--\s/,
      ` -- env XDG_DATA_HOME="$PWD/artifacts/local/h/data" `,
    );
    return `Refused: a queued godot call without its own save folder writes to the live saves. Run it as: ${line}`;
  }
  const [first] = found.launches;
  if (!first || held) return null;
  if (found.launches.length === 1 && first.single && !found.fanned) return null;
  if (found.fanned || found.launches.length > 1) {
    return `Refused: several Godot starts past the queue. Put them all into one queued job: XDG_DATA_HOME="$PWD/artifacts/local/h/data" ~/.local/bin/cpuq --cores ${first.cores} --name ${tree}-${first.label} -- bash -c '<your whole loop or list>'   (one test by name may run directly)`;
  }
  const line = queued(
    first.segment,
    first.label,
    first.cores,
    tree,
    first.godot && !first.isolated,
  );
  return `Refused: this starts Godot past the queue, and the PC runs out of memory that way. Run it as: ${line}`;
}
