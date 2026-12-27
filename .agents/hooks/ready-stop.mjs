import {
  closeSync,
  existsSync,
  openSync,
  readFileSync,
  readSync,
  readdirSync,
  realpathSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { gitExec, gitOptional, gitRun } from "../../scripts/lib/git.mjs";
import { changedSince, keyNow, readReceipt } from "../../scripts/lib/ready-state.mjs";

// quirk: Stop hook: a turn that changed the game ends only with a pass of the ready check for exactly the files it leaves.
// quirk: It reads what `npm run sketch:ready` wrote and starts no engine itself.
const CHECK = "npm run sketch:ready";
const WRITES = new Set(["Edit", "Write", "MultiEdit", "NotebookEdit"]);
const SHELL_WRITES =
  /\bgit\b[^\n;|&]*\s(?:commit|merge|cherry-pick|am|apply|revert|restore|checkout|reset|pull)\b|\bsed\s[^\n|;&]*-i|\btee\b|>|\bpython3?\b|\bnode\s+-e|\bperl\b|\bcp\b|\bmv\b/;

// quirk: an output thrown away, or sent where the other one goes, writes no file.
const THROWN = /(?:&|\d)?>{1,2}\s*(?:\/dev\/(?:null|stderr|stdout)(?![\w/.-])|&\d(?!\d))/g;
// quirk: a command of nothing but these reads. What is not known here, a cd among it, may write.
const READS =
  /^\s*(?:(?:ls|du|df|head|tail|cat|wc|grep|stat|pwd|echo|printf|cut|tr|diff|true)(?![\w./-])|git\s+(?:-C\s+\S+\s+)?(?:status|log|show|rev-parse|ls-files|ls-tree|cat-file|merge-base|rev-list)(?![\w-])(?!.*\s--output))/;
const onlyReads = (command) => {
  const kept = command.replace(THROWN, " ");
  return (
    !/[<>`]|\$\(/.test(kept) &&
    kept.split(/[;|&\n]+/).every((part) => !part.trim() || READS.test(part))
  );
};

// quirk: whoever goes into a checkout may write there with the next command, by a path that does not name it.
const ENTERS = /(?:\bcd|\s-C)\s+(["']?)([^\s"';|&()]+)\1/g;
// quirk: our own jobs report when they end, and then the turn goes on. A server left running reports nothing.
const OWN_JOB =
  /\b(?:cpuq|macrun|cloudrun|shorttest)\b|\bready\.mjs\b|\bsketch:(?:ready|fast|load|smoke|bots|nightly|gate|test)\b|\bsketch-(?:fast|smoke)\b|\bimport-stamp\b|\bnode --test\b|\bnpm (?:run )?test\b/;
const reports = (task) =>
  /agent/i.test(String(task.type ?? "")) || OWN_JOB.test(String(task.command ?? ""));

// quirk: a session that looks at many pictures has logs of hundreds of megabytes, more than Node holds in one text. So a
// quirk: log is read in pieces, and only the lines with a tool call become text.
const PIECE = 4 * 1024 * 1024;
const CALL = '"tool_use"';
export function* callLines(file) {
  const at = openSync(file, "r");
  try {
    const piece = Buffer.allocUnsafe(PIECE);
    let begun = [];
    for (let size; (size = readSync(at, piece, 0, PIECE, null)) > 0;) {
      const read = piece.subarray(0, size);
      let from = 0;
      for (let end; (end = read.indexOf(10, from)) >= 0; from = end + 1) {
        const line = Buffer.concat([...begun, read.subarray(from, end)]);
        begun = [];
        if (line.includes(CALL)) yield line.toString("utf8");
      }
      if (from < size) begun.push(Buffer.from(read.subarray(from)));
    }
    const last = Buffer.concat(begun);
    if (last.includes(CALL)) yield last.toString("utf8");
  } finally {
    closeSync(at);
  }
}

export function* toolCalls(lines) {
  for (const line of lines) {
    if (!line.includes(CALL)) continue;
    let row;
    try {
      row = JSON.parse(line);
    } catch {
      continue;
    }
    for (const block of Array.isArray(row.message?.content) ? row.message.content : [])
      if (block?.type === "tool_use")
        yield { name: block.name, input: block.input ?? {}, cwd: row.cwd };
  }
}

// quirk: The other checkouts of this repository that this session wrote into: threads work there by absolute path.
export function writtenRoots(lines, roots) {
  const longest = roots.toSorted((a, b) => b.length - a.length);
  const rootOf = (file) => longest.find((root) => file === root || file.startsWith(`${root}/`));
  const written = new Set();
  for (const { name, input, cwd } of toolCalls(lines)) {
    if (WRITES.has(name)) written.add(rootOf(String(input.file_path ?? input.notebook_path ?? "")));
    if (name !== "Bash") continue;
    const command = String(input.command ?? "");
    if (onlyReads(command)) continue;
    for (const [, , place] of command.matchAll(ENTERS)) {
      const named = place.replace(/^~(?=\/|$)/, os.homedir());
      if (cwd || path.isAbsolute(named)) written.add(rootOf(path.resolve(cwd ?? "/", named)));
    }
    if (SHELL_WRITES.test(command))
      for (const [file] of command.matchAll(/\/[\w.@/-]+/g)) written.add(rootOf(file));
  }
  written.delete(undefined);
  return [...written];
}

// quirk: what a session's own subagents did stands in files of their own, in a folder named after the session.
function helpersOf(transcript) {
  const folder = path.join(transcript.replace(/\.jsonl$/, ""), "subagents");
  if (!existsSync(folder)) return [];
  return readdirSync(folder)
    .filter((name) => name.endsWith(".jsonl"))
    .map((name) => path.join(folder, name));
}

function startedAt(file) {
  const start = Buffer.alloc(65536);
  const at = openSync(file, "r");
  const head = start.toString("utf8", 0, readSync(at, start, 0, start.length, 0));
  closeSync(at);
  return Date.parse(/"timestamp":\s*"([^"]+)"/.exec(head)?.[1] ?? "");
}

// quirk: outside a repository there is nothing to check. A git that fails inside of one is another matter.
function checkouts(folder) {
  if (!existsSync(folder)) throw new Error(`the session's folder is gone: ${folder}`);
  const cwd = realpathSync(folder);
  const here = gitOptional(["rev-parse", "--show-toplevel"], { cwd });
  try {
    const listed = gitExec(["worktree", "list", "--porcelain"], { cwd: here ?? cwd });
    const roots = [...listed.matchAll(/^worktree (.+)$/gm)].map(([, root]) => root);
    return { here, roots, unlisted: [] };
  } catch (error) {
    // quirk: without the list, the checkout the session stands in is still looked at.
    if (here)
      return {
        here,
        roots: [here],
        unlisted: [`the other checkouts of ${here}: ${error.message}`],
      };
    if (inRepository(cwd) || gitRun(["--version"], { cwd }).status !== 0) throw error;
    return { here, roots: [], unlisted: [] };
  }
}

function inRepository(folder) {
  const has = (name) => existsSync(path.join(folder, name));
  if (has(".git") || (has("HEAD") && has("objects"))) return true;
  const up = path.dirname(folder);
  return up !== folder && inRepository(up);
}

function refusal(root, receipt) {
  const run = `cd ${root} && ${CHECK}`;
  const out = `If this turn ends without the work being done (you wait, ask or were stopped), say so instead: cd ${root} && ${CHECK} -- --unfinished "<why>". It is then reported as NOT DONE.`;
  if (receipt?.verdict === "red")
    return `The ready check is RED for the game files in ${root}. The work is not done. Repair what it names and run: ${run}\n${out}`;
  if (receipt?.verdict === "broken")
    return `The ready check itself is BROKEN in ${root}: it has no verdict, and that says nothing about the game. Run it once more: ${run}\n${out}`;
  return `Game files changed in ${root} and these exact files have not passed the ready check. Run: ${run}\n${out}`;
}

const broken = (why, missed) =>
  `The stop hook for the ready check is BROKEN (${why}); ${missed}. Run ${CHECK} yourself and say in the report that this hook is broken.`;
// quirk: said once to the agent, then only to the person: a broken hook may not hold a session for good.
const told = (input, said) =>
  input.stop_hook_active ? { systemMessage: said } : { decision: "block", reason: said };

export function decide(input, { look = {} } = {}) {
  const find = {
    changedSince,
    keyNow,
    readReceipt,
    hasCheck: (root) => existsSync(path.join(root, "scripts", "ready.mjs")),
    ...look,
  };
  // quirk: a turn that only waits for its own background job hands nothing over yet.
  if (input.background_tasks?.some(reports)) return {};
  const logs = [input.transcript_path, ...helpersOf(input.transcript_path)];
  const since = startedAt(input.transcript_path);
  if (!since) throw new Error("the transcript does not say when the session began");
  const { here, roots, unlisted } = checkouts(input.cwd);
  const touched = new Set(
    [here, ...logs.flatMap((log) => writtenRoots(callLines(log), roots))].filter(
      (root) => root && existsSync(root),
    ),
  );
  const refused = [];
  const open = [];
  const failed = [...unlisted];
  const check = (root) => {
    if (!find.changedSince(root, since)) return;
    if (!find.hasCheck(root)) {
      open.push(
        `${path.basename(root)}: it is older than the check; merge the trunk, then run ${CHECK}`,
      );
      return;
    }
    const receipt = find.readReceipt(find.keyNow(root));
    if (receipt?.verdict === "pass") return;
    if (receipt?.verdict === "unfinished") open.push(`${path.basename(root)}: ${receipt.why}`);
    else refused.push(refusal(root, receipt));
  };
  // quirk: a checkout that cannot be looked at does not hide what the others need.
  for (const root of touched)
    try {
      check(root);
    } catch (error) {
      console.error(error.stack);
      failed.push(`${root}: ${error.message}`);
    }
  const notChecked = failed.length ? [broken(failed.join("; "), "these were not checked")] : [];
  if (refused.length)
    return { decision: "block", reason: [...refused, ...notChecked].join("\n\n") };
  if (failed.length) {
    const notDone = open.length ? [`NOT DONE: ${open.join("; ")}`] : [];
    return told(input, [...notChecked, ...notDone].join("\n\n"));
  }
  if (open.length)
    return { systemMessage: `NOT DONE, no pass of the ready check. ${open.join("; ")}` };
  return {};
}

export function answer(raw, options) {
  let input = {};
  try {
    input = JSON.parse(raw);
    return decide(input, options);
  } catch (error) {
    console.error(error.stack);
    return told(input, broken(error.message, "nothing was checked"));
  }
}

const isMain = process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) process.stdout.write(`${JSON.stringify(answer(readFileSync(0, "utf8")))}\n`);
