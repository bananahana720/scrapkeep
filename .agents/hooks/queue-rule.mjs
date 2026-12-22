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
  const parts = [];
  let current = "";
  let quote = "";
  const cut = (separator) => {
    if (current.trim()) parts.push({ text: current.trim() });
    current = "";
    if (separator) parts.push({ separator });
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
    } else if ((ch === "&" || ch === "|") && text[i + 1] === ch) {
      cut(ch + text[++i]);
    } else if ("\n;&|()`".includes(ch)) {
      cut(ch === "\n" ? ";" : ch);
    } else current += ch;
  }
  cut();
  return parts;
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
    return isGodot(words[at]) || isQueue(words.slice(at)) || SHELLS.has(name) || name === "env";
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

function singleTest(args) {
  const named = args.flatMap((arg, i) => (arg === "-s" || arg === "--script" ? [args[i + 1]] : []));
  return named.length === 1 && ONE_TEST.test(named[0] ?? "") && !has(args, "--editor", "--import");
}

function scan(command, tools, inherited, found) {
  const parentheses = [];
  const blocks = [];
  let list = found.launches.length;
  for (const { text: segment, separator } of splitCommand(command)) {
    if (separator) {
      if (separator === "(") parentheses.push(found.launches.length);
      else if (separator === ")") list = parentheses.pop() ?? list;
      else if (separator === "&") {
        for (const launch of found.launches.slice(list)) launch.fanned = true;
      }
      if (separator === "&" || separator === ";") list = found.launches.length;
      continue;
    }
    const tokens = shellWords(segment);
    if (LOOPS.has(tokens[0]) || tokens[0] === "{") {
      blocks.push({ start: found.launches.length, loop: LOOPS.has(tokens[0]) });
    } else if (tokens[0] === "done" || tokens[0] === "}") list = blocks.pop()?.start ?? list;
    const { env, words, fanned } = unwrap(tokens, tools.isGodot);
    const isolated = inherited || [...env].some((key) => tools.isolation.test(key));
    if (words[0] === "export") {
      if (words.some((word) => tools.isolation.test(word.split("=")[0]))) inherited = true;
      continue;
    }
    if (!words.length) continue;
    const repeated = fanned || blocks.some((block) => block.loop);
    const name = path.posix.basename(words[0]);
    if (isQueue(words)) {
      const inner = unwrap(words.slice(words.indexOf("--") + 1), tools.isGodot);
      const safe = isolated || [...inner.env].some((key) => tools.isolation.test(key));
      if (words.includes("--") && inner.words.length && tools.isGodot(inner.words[0]) && !safe) {
        if (!inner.words.some((word) => INFO_FLAGS.has(word))) found.unisolated ??= segment;
      }
    } else if (SHELLS.has(name)) {
      const at = words.findIndex((word) => /^-[a-z]*c$/.test(word));
      if (at > 0 && words[at + 1]) {
        const before = found.launches.length;
        scan(words[at + 1], tools, isolated, found);
        if (repeated) for (const launch of found.launches.slice(before)) launch.fanned = true;
      }
    } else if (tools.isGodot(words[0])) {
      if (words.some((word) => INFO_FLAGS.has(word))) continue;
      const cores = words.includes("--import") ? 3 : words.includes("--headless") ? 2 : 4;
      const single = singleTest(words.slice(1));
      found.launches.push({ segment, cores, single, isolated, fanned: repeated });
    }
  }
}

function queued(segment, cores, tree, isolate) {
  const [, assigned, rest] = /^((?:[A-Za-z_]\w*=(?:"[^"]*"|'[^']*'|\S)*\s+)*)(.*)$/s.exec(
    segment.replace(/^(?:(?:do|then|else|if|while|until|!|\{)\s+)+/, ""),
  );
  const home = isolate
    ? ["DATA", "CONFIG", "CACHE"]
        .map((kind) => `XDG_${kind}_HOME="$PWD/artifacts/local/h/${kind.toLowerCase()}" `)
        .join("")
    : "";
  return `${home}${assigned}~/.local/bin/cpuq --cores ${cores} --name ${tree}-godot -- ${rest}`;
}

export function queueRefusal(command, { isGodot, isolation, root, held = false }) {
  const found = { launches: [], unisolated: null };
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
  if (!first) return null;
  const several = found.launches.length > 1 || found.launches.some((launch) => launch.fanned);
  if (!several && first.single) {
    if (first.isolated) return null;
    const start = first.segment.replace(/^(?:(?:do|then|else|if|while|until|!|\{)\s+)+/, "");
    return `Refused: a godot call without its own save folder writes to the live saves. Run it as: XDG_DATA_HOME="$PWD/artifacts/local/h/data" ${start}`;
  }
  if (held) return null;
  if (several) {
    return `Refused: several Godot starts past the queue. Put them all into one queued job: XDG_DATA_HOME="$PWD/artifacts/local/h/data" ~/.local/bin/cpuq --cores ${first.cores} --name ${tree}-godot -- bash -c '<your whole loop or list>'   (one test by name may run directly)`;
  }
  const line = queued(first.segment, first.cores, tree, !first.isolated);
  return `Refused: this starts Godot past the queue, and the PC runs out of memory that way. Run it as: ${line}`;
}
