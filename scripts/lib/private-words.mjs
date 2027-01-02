import { randomUUID } from "node:crypto";
import { existsSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { gitExec, gitOptional, gitRun } from "./git.mjs";

export const WORDS_ENV = "SCRAPKEEP_PRIVATE_WORDS";
export const WORDS_SETTING = "scrapkeep.privateWords";

const MAX_UNTRACKED_BYTES = 2 * 1024 * 1024;
const HOME_PATH = /\/(?:home|Users)\/([A-Za-z][\w.-]*)/g;
const PLACEHOLDER_USERS = new Set(
  (
    "alice bob carol ci dev example library me name person real realuser runner shared someone " +
    "somebody test tester u user username x you"
  ).split(" "),
);
const NOTE_FOLDERS = /^(?:notes|briefs|plans|references?|refs|moodboards?|inspiration|artifacts)$/i;
const PHOTO = /\.(?:jpe?g|heic)$/i;
const ASSET_ROOTS = ["sketches/core-loop/", "project-guide/"];

export function loadPrivateWords(root, env = process.env) {
  const named = env[WORDS_ENV] || gitOptional(["config", "--path", WORDS_SETTING], { cwd: root });
  if (!named) {
    return {
      words: [],
      problem: `no private word list is set, so only home paths are checked. Set it once for every worktree: git config ${WORDS_SETTING} <file with one word per line>`,
    };
  }
  const file = path.resolve(root, named);
  if (!existsSync(file)) {
    return {
      words: [],
      problem: `the private word list ${file} does not exist, so only home paths are checked`,
    };
  }
  const words = readFileSync(file, "utf8")
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => line && !line.startsWith("#"));
  return { words, problem: words.length ? "" : `the private word list ${file} is empty` };
}

export function wordHits(text, words) {
  const hits = [];
  const low = text.toLowerCase();
  for (const word of words) {
    const needle = word.toLowerCase();
    for (let at = low.indexOf(needle); at >= 0; at = low.indexOf(needle, at + needle.length)) {
      if (word.endsWith("/")) {
        const name = text.slice(at + word.length).match(/^[\w.-]+/)?.[0];
        if (name && PLACEHOLDER_USERS.has(name.toLowerCase())) continue;
      }
      hits.push(word);
    }
  }
  for (const match of text.matchAll(HOME_PATH)) {
    if (PLACEHOLDER_USERS.has(match[1].toLowerCase())) continue;
    if (words.some((word) => match[0].toLowerCase().includes(word.toLowerCase()))) continue;
    hits.push(match[0]);
  }
  return hits;
}

// quirk: some tools write a folder's path as one name, with a dash for each slash.
const HOME_NAME = /(?<!\w)-(?:home|Users)-([A-Za-z][A-Za-z0-9]*)-/g;

// quirk: reads every tracked text file as it stands, because a diff only shows what is new.
export function homesInTree(root) {
  const ran = gitRun(
    ["grep", "-I", "-n", "-E", "([/\\\\-]|%2[Ff])(home|Users)([/\\\\-]|%2[Ff])+[A-Za-z]"],
    {
      cwd: root,
      maxBuffer: 1 << 29,
    },
  );
  // quirk: git grep says 1 when it finds nothing. Anything above is a search that never happened.
  if (ran.error || ran.status > 1) throw new Error(`git grep failed: ${ran.error ?? ran.stderr}`);
  return ran.stdout.split("\n").flatMap((line) => {
    const [, where, written] = /^(.+?:\d+):(.*)$/.exec(line) ?? [];
    if (!where) return [];
    const text = written.replace(/\\+\/?|%2F/gi, "/");
    const named = [...text.matchAll(HOME_NAME)].filter(
      (match) => !PLACEHOLDER_USERS.has(match[1].toLowerCase()),
    );
    return wordHits(text, []).length || named.length ? [where] : [];
  });
}

export function parseDiff(text) {
  const files = new Map();
  let file = null;
  let line = 0;
  let inHunk = false;
  const entry = (name) => {
    if (!files.has(name)) files.set(name, { added: [], removed: [] });
    return files.get(name);
  };
  let oldName = "";
  for (const raw of text.split("\n")) {
    if (raw.startsWith("diff --git ")) {
      inHunk = false;
      file = null;
    } else if (!inHunk && raw.startsWith("--- ")) {
      oldName = raw
        .slice(4)
        .replace(/^"?a\//, "")
        .replace(/"$/, "");
    } else if (!inHunk && raw.startsWith("+++ ")) {
      const name = raw
        .slice(4)
        .replace(/^"?b\//, "")
        .replace(/"$/, "");
      file = name === "/dev/null" ? oldName : name;
    } else if (raw.startsWith("@@")) {
      inHunk = true;
      line = Number(/\+(\d+)/.exec(raw)?.[1] ?? 0);
    } else if (inHunk && file && raw.startsWith("+")) {
      entry(file).added.push({ line: line++, text: raw.slice(1) });
    } else if (inHunk && file && raw.startsWith("-")) {
      entry(file).removed.push({ text: raw.slice(1) });
    }
  }
  return files;
}

export function findWordLeaks(files, words) {
  const net = new Map();
  const perFile = [];
  for (const [file, { added, removed }] of files) {
    const balance = new Map();
    for (const { line, text } of added) {
      for (const hit of wordHits(text, words)) {
        const seen = balance.get(hit) ?? { count: 0, line, text };
        seen.count++;
        balance.set(hit, seen);
      }
    }
    for (const { text } of removed) {
      for (const hit of wordHits(text, words)) {
        const seen = balance.get(hit) ?? { count: 0, line: 0, text: "" };
        seen.count--;
        balance.set(hit, seen);
      }
    }
    for (const [word, seen] of balance) {
      net.set(word, (net.get(word) ?? 0) + seen.count);
      if (seen.count > 0) perFile.push({ file, word, line: seen.line });
    }
  }
  return perFile.filter(({ word }) => net.get(word) > 0);
}

export function findPathLeaks(addedPaths, words, baseHasFolder) {
  const leaks = [];
  for (const file of addedPaths) {
    for (const word of wordHits(
      `/${file}`,
      words.filter((w) => !w.startsWith("/")),
    )) {
      leaks.push({ file, why: `its name holds the private word "${word}"` });
    }
    const parts = file.split("/");
    const at = parts.slice(0, -1).findIndex((part) => NOTE_FOLDERS.test(part));
    if (at >= 0 && !baseHasFolder(parts.slice(0, at + 1).join("/"))) {
      leaks.push({
        file,
        why: `${parts.slice(0, at + 1).join("/")}/ is a new folder of notes, plans or references`,
      });
    } else if (PHOTO.test(file) && !ASSET_ROOTS.some((prefix) => file.startsWith(prefix))) {
      leaks.push({ file, why: "a photo outside the game's assets looks like a reference picture" });
    }
  }
  return leaks;
}

function untrackedFiles(cwd) {
  return gitExec(["ls-files", "-z", "--others", "--exclude-standard"], { cwd, trim: false })
    .split("\0")
    .filter(Boolean);
}

export function scanChanges(root, { base, head = null, words, messages = true }) {
  const range = head ? [base, head] : [base];
  const flags = ["-M", "--no-color", "--no-ext-diff", "--src-prefix=a/", "--dst-prefix=b/"];
  const files = parseDiff(
    gitExec(["-c", "core.quotePath=false", "diff", ...flags, "-U0", ...range], {
      cwd: root,
      trim: false,
      maxBuffer: 1 << 29,
    }),
  );
  const addedPaths = gitExec(
    ["-c", "core.quotePath=false", "diff", "-M", "--name-only", "--diff-filter=AR", ...range],
    { cwd: root, trim: false },
  )
    .split("\n")
    .filter(Boolean);
  if (!head) {
    for (const file of untrackedFiles(root)) {
      addedPaths.push(file);
      const full = path.join(root, file);
      let body;
      try {
        if (statSync(full).size > MAX_UNTRACKED_BYTES) continue;
        body = readFileSync(full);
      } catch {
        continue;
      }
      if (body.includes(0)) continue;
      const added = body
        .toString("utf8")
        .split("\n")
        .map((text, i) => ({ line: i + 1, text }));
      files.set(file, { added, removed: [] });
    }
  }
  const leaks = findWordLeaks(files, words).map(({ file, word, line }) => ({
    where: `${file}:${line}`,
    why: `adds the private word or home path "${word}"`,
  }));
  const baseHasFolder = (folder) =>
    gitOptional(["cat-file", "-e", `${base}:${folder}`], { cwd: root }) !== null;
  for (const { file, why } of findPathLeaks(addedPaths, words, baseHasFolder)) {
    leaks.push({ where: file, why });
  }
  if (!messages) return leaks;
  const log = gitExec(["log", "--format=%h%x00%B%x01", `${base}..${head ?? "HEAD"}`], {
    cwd: root,
    trim: false,
    maxBuffer: 1 << 26,
  });
  for (const record of log.split("\x01")) {
    const [sha, message] = record.replace(/^\n/, "").split("\0");
    if (!message) continue;
    for (const word of new Set(wordHits(message, words))) {
      leaks.push({ where: `commit ${sha}`, why: `its message holds "${word}"` });
    }
  }
  return leaks;
}

// quirk: what a merge takes from one of its parents is that parent's, so only a leak against every parent counts.
function leaksInAll(sides) {
  const keyed = sides.map(
    (leaks) => new Map(leaks.map((leak) => [`${leak.where} ${leak.why}`, leak])),
  );
  return [...(keyed[0] ?? [])].filter(([key]) => keyed.every((side) => side.has(key)));
}

function scanCommit(root, commit, words) {
  const [, ...parents] = gitExec(["rev-list", "--parents", "-n1", commit], { cwd: root }).split(
    " ",
  );
  return leaksInAll(parents.map((base) => scanChanges(root, { base, head: commit, words })));
}

// quirk: one git call for many commits; `flags` say what is printed of the changes of each.
function readCommits(root, commits, flags) {
  if (!commits.length) return [];
  const mark = `@${randomUUID()}@`;
  const text = gitExec(
    [
      "-c",
      "core.quotePath=false",
      "log",
      "--no-walk=unsorted",
      "--no-color",
      "--no-ext-diff",
      "--no-show-signature",
      `--format=${mark}%H%x00%B%x00`,
      ...flags,
      "--stdin",
    ],
    { cwd: root, trim: false, maxBuffer: 1 << 29, input: `${commits.join("\n")}\n` },
  );
  return text
    .split(mark)
    .slice(1)
    .map((record) => {
      const [sha, message, ...changes] = record.split("\0");
      return { sha, message, changes: changes.join("\0") };
    });
}

// quirk: git puts a name with a quote mark, a backslash or a control character in quotes, and some signs end a line
// quirk: for one reader and not for the next. A commit with such a name is not judged here.
const PLAIN_NAME = /^[ !#-[\]-~]+$/;

// quirk: names every commit that may leak and none it leaves out can; scanCommit gives the verdict. What this quick
// quirk: look cannot tell for certain is a suspect too, and when git fails here every commit is.
export function suspectCommits(root, { commits, words }) {
  try {
    return quickLook(root, commits, words);
  } catch {
    return new Set(commits);
  }
}

function quickLook(root, commits, words) {
  const suspects = new Set(commits);
  const single = readCommits(root, commits, [
    "--no-merges",
    "-M",
    "--raw",
    "-p",
    "-U0",
    "--src-prefix=a/",
    "--dst-prefix=b/",
  ]);
  for (const { sha, message, changes } of single) {
    const named = changes.split("\n").filter((line) => /^:\S+ \S+ \S+ \S+ [A-Z]\d*\t/.test(line));
    const added = named
      .filter((line) => /^\S+ \S+ \S+ \S+ [AR]/.test(line))
      .map((line) => line.split("\t").at(-1));
    const leaks =
      !named.every((line) =>
        line
          .split("\t")
          .slice(1)
          .every((name) => PLAIN_NAME.test(name)),
      ) ||
      wordHits(message, words).length ||
      findWordLeaks(parseDiff(changes), words).length ||
      findPathLeaks(added, words, () => false).length;
    if (!leaks) suspects.delete(sha);
  }
  // quirk: a leak in a merge has to stand against every parent, so it is in a file that differs from all of them.
  const merges = readCommits(root, commits, ["--merges", "-c", "--no-renames", "--name-only"]);
  for (const { sha, message, changes } of merges) {
    const own = changes.split("\n").filter(Boolean);
    const bodies = own.length
      ? gitExec(["cat-file", "--batch"], {
          cwd: root,
          maxBuffer: 1 << 29,
          input: own.map((file) => `${sha}:${file}\n`).join(""),
        })
      : "";
    const leaks =
      !own.every((name) => PLAIN_NAME.test(name)) ||
      wordHits(message, words).length ||
      bodies
        .split("\n")
        .some(
          (line) =>
            (line.startsWith(`${sha}:`) && line.endsWith(" missing")) ||
            wordHits(line, words).length,
        ) ||
      findPathLeaks(own, words, () => false).length;
    if (!leaks) suspects.delete(sha);
  }
  return suspects;
}

// quirk: a line added in one commit and removed in the next is still published, so each commit is read.
export function scanCommits(root, { commits, words }) {
  const suspects = suspectCommits(root, { commits, words });
  const found = new Map();
  for (const commit of commits.filter((sha) => suspects.has(sha))) {
    for (const [key, leak] of scanCommit(root, commit, words)) found.set(key, leak);
  }
  return [...found.values()];
}

// quirk: while git runs pre-merge-commit there is no MERGE_HEAD yet; the other side stands in the name of GITHEAD_<sha>.
export function scanStaged(root, { words, env = process.env }) {
  const head = gitExec(["write-tree"], { cwd: root });
  const merged = path.resolve(
    root,
    gitExec(["rev-parse", "--git-path", "MERGE_HEAD"], { cwd: root }),
  );
  const parents = [
    ...(gitOptional(["rev-parse", "--verify", "-q", "HEAD"], { cwd: root }) ? ["HEAD"] : []),
    ...(existsSync(merged)
      ? readFileSync(merged, "utf8").split("\n").filter(Boolean)
      : Object.keys(env).flatMap((name) => /^GITHEAD_([0-9a-f]{40,})$/.exec(name)?.[1] ?? [])),
  ];
  const sides = parents.map((base) => scanChanges(root, { base, head, words, messages: false }));
  return leaksInAll(sides).map(([, leak]) => leak);
}
